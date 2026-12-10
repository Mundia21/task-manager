#!/usr/bin/env bash
# CodeDeploy BeforeInstall hook. Runs as root on the EC2 target.
set -Eeuo pipefail

APP_HOME="/opt/task-manager"
SHARED_DIR="${APP_HOME}/shared"
ENV_FILE="${SHARED_DIR}/.env"

mkdir -p "${SHARED_DIR}"
chmod 0750 "${APP_HOME}" "${SHARED_DIR}"

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: Docker is not installed. Recreate/update the EC2 instance using the Task 6-enabled CloudFormation template." >&2
  exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
  echo "ERROR: Docker Compose plugin is missing on the EC2 instance." >&2
  exit 1
fi

if [[ ! -s "${ENV_FILE}" ]]; then
  cat >&2 <<'MESSAGE'
ERROR: Application environment file is missing or empty.
Create /opt/task-manager/shared/.env on the EC2 instance before the first deployment.
It must contain DB_NAME, DB_USER, DB_PASSWORD, DB_ROOT_PASSWORD, and APP_PORT=8080.
Do not put this file in GitHub or in the deployment artifact.
MESSAGE
  exit 1
fi

chmod 0600 "${ENV_FILE}"
echo "Pre-deployment checks passed."
