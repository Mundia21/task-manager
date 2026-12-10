#!/usr/bin/env bash
# Deploy/update the Task Manager CodePipeline, CodeBuild and CodeDeploy resources.
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_FILE="${SCRIPT_DIR}/task-manager-pipeline.yaml"
STACK_NAME="${1:-task-manager-cicd}"
CONNECTION_ARN="${2:-}"
GITHUB_REPOSITORY="${3:-}"
GITHUB_BRANCH="${4:-main}"
AWS_REGION="${AWS_REGION:-eu-west-1}"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }

command -v aws >/dev/null 2>&1 || fail "AWS CLI is not installed. Use AWS CloudShell or an authenticated terminal."
[[ -f "${TEMPLATE_FILE}" ]] || fail "CloudFormation template not found: ${TEMPLATE_FILE}"
[[ -n "${CONNECTION_ARN}" ]] || fail "Supply the authenticated GitHub connection ARN as argument 2."
[[ -n "${GITHUB_REPOSITORY}" ]] || fail "Supply the GitHub repository as owner/name in argument 3."

if [[ ! "${GITHUB_REPOSITORY}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  fail "GitHub repository must use owner/name format, for example candidate/task-manager."
fi

printf 'Checking AWS identity in %s...\n' "${AWS_REGION}"
aws sts get-caller-identity --region "${AWS_REGION}" >/dev/null

printf 'Validating Task 6 CloudFormation template...\n'
aws cloudformation validate-template \
  --template-body "file://${TEMPLATE_FILE}" \
  --region "${AWS_REGION}" >/dev/null

printf 'Deploying CI/CD stack %s in %s...\n' "${STACK_NAME}" "${AWS_REGION}"
aws cloudformation deploy \
  --stack-name "${STACK_NAME}" \
  --template-file "${TEMPLATE_FILE}" \
  --parameter-overrides \
    "GitHubConnectionArn=${CONNECTION_ARN}" \
    "GitHubRepository=${GITHUB_REPOSITORY}" \
    "GitHubBranch=${GITHUB_BRANCH}" \
  --capabilities CAPABILITY_IAM \
  --tags Key=Project,Value=TaskManagerAssessment \
  --region "${AWS_REGION}"

printf '\nCI/CD stack deployed. Outputs:\n'
aws cloudformation describe-stacks \
  --stack-name "${STACK_NAME}" \
  --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
  --output table \
  --region "${AWS_REGION}"
