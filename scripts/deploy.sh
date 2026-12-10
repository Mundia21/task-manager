#!/usr/bin/env bash
# CodeDeploy AfterInstall hook. Deploys the checked-out application using Compose.
set -Eeuo pipefail

APP_HOME="/opt/task-manager"
APP_ROOT="${APP_HOME}/current"
ENV_FILE="${APP_HOME}/shared/.env"
LOG_FILE="/var/log/task-manager-deploy.log"

exec > >(tee -a "${LOG_FILE}") 2>&1

[[ -s "${ENV_FILE}" ]] || { echo "ERROR: ${ENV_FILE} is missing." >&2; exit 1; }
[[ -f "${APP_ROOT}/compose.yaml" ]] || { echo "ERROR: compose.yaml was not deployed." >&2; exit 1; }
[[ -f "${APP_ROOT}/nginx/task-manager-proxy.conf" ]] || { echo "ERROR: Nginx proxy configuration is missing." >&2; exit 1; }
[[ -s "${APP_ROOT}/task-manager-image.tar" ]] || { echo "ERROR: CodeBuild Docker image artifact is missing." >&2; exit 1; }

cd "${APP_ROOT}"

# Load the exact Docker image that passed the CodeBuild tests.
docker load --input task-manager-image.tar

# Validate Compose interpolation before changing the running services.
docker compose --env-file "${ENV_FILE}" -f compose.yaml config --quiet

# Promote the tested image and start/update the app and MySQL services.
# The named mysql_data volume is retained; never run 'down --volumes' here.
docker compose --env-file "${ENV_FILE}" -f compose.yaml up --no-build --detach --remove-orphans

# Switch the Task 3 Nginx landing page to the application reverse proxy.
install -o root -g root -m 0644 nginx/task-manager-proxy.conf /etc/nginx/sites-available/task-manager
ln -sfn /etc/nginx/sites-available/task-manager /etc/nginx/sites-enabled/task-manager
nginx -t
systemctl reload nginx

echo "Task Manager deployment commands completed."
