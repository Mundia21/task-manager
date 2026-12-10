#!/usr/bin/env bash
# Install CloudWatch Agent, configure host/log telemetry, and publish app health.
# Run on the Ubuntu EC2 instance after the first successful Task Manager deployment.
set -Eeuo pipefail

fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }
[[ "${EUID}" -eq 0 ]] || fail "Run with sudo: sudo ./monitoring/install-monitoring.sh"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_SOURCE="${SCRIPT_DIR}/amazon-cloudwatch-agent.json"
HEALTH_SOURCE="${SCRIPT_DIR}/task-manager-healthcheck.sh"
SERVICE_SOURCE="${SCRIPT_DIR}/task-manager-healthcheck.service"
TIMER_SOURCE="${SCRIPT_DIR}/task-manager-healthcheck.timer"
APP_LOG_SERVICE_SOURCE="${SCRIPT_DIR}/task-manager-app-logs.service"
DB_LOG_SERVICE_SOURCE="${SCRIPT_DIR}/task-manager-db-logs.service"

for file in "$CONFIG_SOURCE" "$HEALTH_SOURCE" "$SERVICE_SOURCE" "$TIMER_SOURCE" "$APP_LOG_SERVICE_SOURCE" "$DB_LOG_SERVICE_SOURCE"; do
  [[ -f "$file" ]] || fail "Required monitoring file is missing: $file"
done

command -v curl >/dev/null 2>&1 || fail "curl is required. Install it with: sudo apt-get install curl"
if ! command -v aws >/dev/null 2>&1; then
  echo "AWS CLI is missing; installing the Ubuntu package..."
  export DEBIAN_FRONTEND=noninteractive
  apt-get update
  apt-get install --yes awscli
fi
command -v aws >/dev/null 2>&1 || fail "AWS CLI installation did not complete successfully."

ARCH="$(dpkg --print-architecture)"
case "$ARCH" in
  amd64) AGENT_ARCH="amd64" ;;
  arm64) AGENT_ARCH="arm64" ;;
  *) fail "Unsupported architecture: ${ARCH}. Expected amd64 or arm64." ;;
esac

TMP_DEB="$(mktemp /tmp/amazon-cloudwatch-agent.XXXXXX.deb)"
trap 'rm -f "$TMP_DEB"' EXIT
AGENT_URL="https://amazoncloudwatch-agent.s3.amazonaws.com/ubuntu/${AGENT_ARCH}/latest/amazon-cloudwatch-agent.deb"

echo "Downloading CloudWatch Agent for Ubuntu (${AGENT_ARCH})..."
curl --fail --location --silent --show-error "$AGENT_URL" --output "$TMP_DEB"
dpkg -i -E "$TMP_DEB"

install -d -o root -g root -m 0755 /opt/aws/amazon-cloudwatch-agent/etc
install -o root -g root -m 0644 "$CONFIG_SOURCE" \
  /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
install -o root -g root -m 0750 "$HEALTH_SOURCE" \
  /usr/local/sbin/task-manager-healthcheck.sh
install -o root -g root -m 0644 "$SERVICE_SOURCE" \
  /etc/systemd/system/task-manager-healthcheck.service
install -o root -g root -m 0644 "$TIMER_SOURCE" \
  /etc/systemd/system/task-manager-healthcheck.timer
install -o root -g root -m 0644 "$APP_LOG_SERVICE_SOURCE" \
  /etc/systemd/system/task-manager-app-logs.service
install -o root -g root -m 0644 "$DB_LOG_SERVICE_SOURCE" \
  /etc/systemd/system/task-manager-db-logs.service

python3 -m json.tool /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json >/dev/null
systemctl daemon-reload
systemctl enable --now task-manager-healthcheck.timer
systemctl enable --now task-manager-app-logs.service
systemctl enable --now task-manager-db-logs.service

/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config -m ec2 \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json \
  -s

systemctl is-active --quiet amazon-cloudwatch-agent \
  || fail "CloudWatch Agent did not become active. Check its log under /opt/aws/amazon-cloudwatch-agent/logs/."
systemctl is-active --quiet task-manager-healthcheck.timer \
  || fail "Task Manager health-check timer did not become active."

echo "Monitoring installation completed. Metrics and logs will begin appearing in CloudWatch shortly."
echo "Confirm the HealthStatus metric and log groups before deploying the alarm stack."
