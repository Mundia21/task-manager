#!/usr/bin/env bash
# Deploy or update the CloudWatch alarms, SNS topic, and dashboard.
# Run from the project root in AWS CloudShell or another authenticated AWS CLI terminal.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_FILE="${SCRIPT_DIR}/task-manager-monitoring-stack.yaml"
STACK_NAME="${1:-task-manager-sre}"
INSTANCE_ID="${2:-}"
ALERT_EMAIL="${3:-}"
AWS_REGION="${AWS_REGION:-$(aws configure get region 2>/dev/null || true)}"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }
command -v aws >/dev/null 2>&1 || fail "AWS CLI is not installed. Use AWS CloudShell or install AWS CLI."
[[ -f "$TEMPLATE_FILE" ]] || fail "Template not found: $TEMPLATE_FILE"
[[ -n "$AWS_REGION" ]] || fail "Set AWS_REGION, for example: export AWS_REGION=eu-west-1"
[[ "$INSTANCE_ID" =~ ^i-[0-9a-f]{8,17}$ ]] || fail "Supply the EC2 instance ID as argument 2."

aws sts get-caller-identity --region "$AWS_REGION" >/dev/null
aws cloudformation validate-template \
  --template-body "file://${TEMPLATE_FILE}" \
  --region "$AWS_REGION" >/dev/null

PARAMETERS=("ParameterKey=InstanceId,ParameterValue=${INSTANCE_ID}")
if [[ -n "$ALERT_EMAIL" ]]; then
  PARAMETERS+=("ParameterKey=AlertEmail,ParameterValue=${ALERT_EMAIL}")
fi

if aws cloudformation describe-stacks --stack-name "$STACK_NAME" --region "$AWS_REGION" >/dev/null 2>&1; then
  echo "Updating existing monitoring stack ${STACK_NAME} in ${AWS_REGION}..."
  set +e
  UPDATE_OUTPUT="$(aws cloudformation update-stack \
    --stack-name "$STACK_NAME" \
    --template-body "file://${TEMPLATE_FILE}" \
    --parameters "${PARAMETERS[@]}" \
    --tags Key=Project,Value=TaskManagerAssessment \
    --region "$AWS_REGION" 2>&1)"
  UPDATE_STATUS=$?
  set -e
  if [[ $UPDATE_STATUS -ne 0 ]]; then
    if grep -q 'No updates are to be performed' <<<"$UPDATE_OUTPUT"; then
      echo "The monitoring stack is already up to date."
    else
      printf '%s\n' "$UPDATE_OUTPUT" >&2
      exit "$UPDATE_STATUS"
    fi
  else
    printf '%s\n' "$UPDATE_OUTPUT"
    aws cloudformation wait stack-update-complete --stack-name "$STACK_NAME" --region "$AWS_REGION"
  fi
else
  echo "Creating monitoring stack ${STACK_NAME} in ${AWS_REGION}..."
  aws cloudformation create-stack \
    --stack-name "$STACK_NAME" \
    --template-body "file://${TEMPLATE_FILE}" \
    --parameters "${PARAMETERS[@]}" \
    --tags Key=Project,Value=TaskManagerAssessment \
    --region "$AWS_REGION"
  aws cloudformation wait stack-create-complete --stack-name "$STACK_NAME" --region "$AWS_REGION"
fi

printf '\nMonitoring stack outputs:\n'
aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
  --output table \
  --region "$AWS_REGION"
