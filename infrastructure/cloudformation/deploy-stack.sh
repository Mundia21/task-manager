#!/usr/bin/env bash
# Create the Task Manager assessment stack. Run from the project root.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_FILE="${SCRIPT_DIR}/task-manager-stack.yaml"
STACK_NAME="${1:-task-manager-assessment}"
SSH_CIDR="${2:-}"
KEY_PAIR_NAME="${3:-}"
S3_BUCKET_NAME="${4:-}"
AWS_REGION="${AWS_REGION:-$(aws configure get region 2>/dev/null || true)}"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }

command -v aws >/dev/null 2>&1 || fail "AWS CLI is not installed."
[[ -f "$TEMPLATE_FILE" ]] || fail "CloudFormation template not found: $TEMPLATE_FILE"
[[ -n "$AWS_REGION" ]] || fail "Set AWS_REGION, for example: export AWS_REGION=eu-west-1"
[[ -n "$SSH_CIDR" ]] || fail "Supply your public IPv4 CIDR as argument 2, e.g. 198.51.100.25/32"
[[ -n "$KEY_PAIR_NAME" ]] || fail "Supply an existing EC2 key pair name as argument 3."

if [[ ! "$SSH_CIDR" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/([0-9]|[12][0-9]|3[0-2])$ ]]; then
  fail "SSH CIDR must be IPv4 CIDR notation, preferably x.x.x.x/32."
fi
if [[ "$SSH_CIDR" == "0.0.0.0/0" ]]; then
  fail "Refusing to open SSH to the entire internet. Use your public IP with /32."
fi

printf 'Checking AWS identity...\n'
aws sts get-caller-identity --region "$AWS_REGION" >/dev/null

printf 'Validating CloudFormation template...\n'
aws cloudformation validate-template \
  --template-body "file://${TEMPLATE_FILE}" \
  --region "$AWS_REGION" >/dev/null

PARAMETERS=(
  "ParameterKey=KeyPairName,ParameterValue=${KEY_PAIR_NAME}"
  "ParameterKey=SSHLocation,ParameterValue=${SSH_CIDR}"
)
if [[ -n "$S3_BUCKET_NAME" ]]; then
  PARAMETERS+=("ParameterKey=S3BucketName,ParameterValue=${S3_BUCKET_NAME}")
fi

if aws cloudformation describe-stacks --stack-name "$STACK_NAME" --region "$AWS_REGION" >/dev/null 2>&1; then
  printf 'Updating existing stack %s in %s...\n' "$STACK_NAME" "$AWS_REGION"
  set +e
  UPDATE_OUTPUT="$(aws cloudformation update-stack \
    --stack-name "$STACK_NAME" \
    --template-body "file://${TEMPLATE_FILE}" \
    --parameters "${PARAMETERS[@]}" \
    --capabilities CAPABILITY_IAM \
    --tags Key=Project,Value=TaskManagerAssessment \
    --region "$AWS_REGION" 2>&1)"
  UPDATE_STATUS=$?
  set -e
  if [[ $UPDATE_STATUS -ne 0 ]]; then
    if grep -q 'No updates are to be performed' <<<"$UPDATE_OUTPUT"; then
      printf 'No infrastructure changes are required.\n'
    else
      printf '%s\n' "$UPDATE_OUTPUT" >&2
      exit "$UPDATE_STATUS"
    fi
  else
    printf '%s\n' "$UPDATE_OUTPUT"
    printf 'Waiting for stack update to complete...\n'
    aws cloudformation wait stack-update-complete \
      --stack-name "$STACK_NAME" \
      --region "$AWS_REGION"
  fi
else
  printf 'Creating stack %s in %s...\n' "$STACK_NAME" "$AWS_REGION"
  aws cloudformation create-stack \
    --stack-name "$STACK_NAME" \
    --template-body "file://${TEMPLATE_FILE}" \
    --parameters "${PARAMETERS[@]}" \
    --capabilities CAPABILITY_IAM \
    --tags Key=Project,Value=TaskManagerAssessment \
    --region "$AWS_REGION"

  printf 'Waiting for stack creation. This can take several minutes...\n'
  aws cloudformation wait stack-create-complete \
    --stack-name "$STACK_NAME" \
    --region "$AWS_REGION"
fi

printf '\nStack created. Outputs:\n'
aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
  --output table \
  --region "$AWS_REGION"
