#!/usr/bin/env bash
# CodeDeploy ValidateService hook. Waits for the app and its database health endpoint.
set -Eeuo pipefail

APP_HOME="/opt/task-manager"
ENV_FILE="${APP_HOME}/shared/.env"
APP_ROOT="${APP_HOME}/current"

for attempt in $(seq 1 24); do
  if curl --fail --silent --show-error http://127.0.0.1/health.php 2>/dev/null | grep -q '"database":"connected"'; then
    echo "SUCCESS: Task Manager and MySQL health check passed."
    exit 0
  fi
  echo "Waiting for Task Manager health check (attempt ${attempt}/24)..."
  sleep 5
done

echo "ERROR: Task Manager did not become healthy." >&2
if [[ -f "${APP_ROOT}/compose.yaml" && -s "${ENV_FILE}" ]]; then
  docker compose --env-file "${ENV_FILE}" -f "${APP_ROOT}/compose.yaml" ps >&2 || true
  docker compose --env-file "${ENV_FILE}" -f "${APP_ROOT}/compose.yaml" logs --tail=100 app db >&2 || true
fi
exit 1
