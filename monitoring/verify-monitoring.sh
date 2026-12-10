#!/usr/bin/env bash
# Run on EC2 to verify the local monitoring agent and health-check timer.
set -Eeuo pipefail

fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }
command -v systemctl >/dev/null 2>&1 || fail "Run this script on the Ubuntu EC2 host."

printf '\n== CloudWatch Agent ==\n'
systemctl is-active amazon-cloudwatch-agent || true
systemctl status amazon-cloudwatch-agent --no-pager --full || true

printf '\n== Application health timer ==\n'
systemctl is-active task-manager-healthcheck.timer || true
systemctl list-timers task-manager-healthcheck.timer --no-pager || true

printf '\n== Container log forwarders ==\n'
systemctl is-active task-manager-app-logs.service || true
systemctl is-active task-manager-db-logs.service || true

printf '\n== Application health endpoint ==\n'
curl --fail --silent --show-error http://127.0.0.1/health.php || true
printf '\n\n== Recent health-check log ==\n'
tail -n 20 /var/log/task-manager-healthcheck.log 2>/dev/null || true

printf '\n== CloudWatch Agent log tail ==\n'
tail -n 40 /opt/aws/amazon-cloudwatch-agent/logs/amazon-cloudwatch-agent.log 2>/dev/null || true
