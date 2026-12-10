#!/usr/bin/env bash
# Publishes an application + database health metric from the EC2 instance.
set -Eeuo pipefail

LOG_FILE="/var/log/task-manager-healthcheck.log"
mkdir -p "$(dirname "$LOG_FILE")"
exec >>"$LOG_FILE" 2>&1

log() { printf '[%s] %s\n' "$(date --utc --iso-8601=seconds)" "$*"; }

IMDS_TOKEN="$(curl --fail --silent --show-error --request PUT \
  --header 'X-aws-ec2-metadata-token-ttl-seconds: 21600' \
  http://169.254.169.254/latest/api/token)"
INSTANCE_ID="$(curl --fail --silent --show-error \
  --header "X-aws-ec2-metadata-token: ${IMDS_TOKEN}" \
  http://169.254.169.254/latest/meta-data/instance-id)"
AWS_REGION="$(curl --fail --silent --show-error \
  --header "X-aws-ec2-metadata-token: ${IMDS_TOKEN}" \
  http://169.254.169.254/latest/meta-data/placement/region)"

HEALTH_STATUS=0
if curl --fail --silent --show-error --max-time 5 http://127.0.0.1/health.php \
  | grep --extended-regexp --quiet '"status"[[:space:]]*:[[:space:]]*"ok"'; then
  HEALTH_STATUS=1
  log "Application health check passed (application and database are connected)."
else
  log "Application health check failed (HTTP endpoint or database is unavailable)."
fi

aws cloudwatch put-metric-data \
  --region "$AWS_REGION" \
  --namespace 'TaskManager/Application' \
  --metric-data "MetricName=HealthStatus,Dimensions=[{Name=InstanceId,Value=${INSTANCE_ID}}],Value=${HEALTH_STATUS},Unit=None"

log "Published TaskManager/Application HealthStatus=${HEALTH_STATUS} for ${INSTANCE_ID}."
