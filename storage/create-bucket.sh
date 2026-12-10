#!/usr/bin/env bash
# Create and secure the Task Manager assessment S3 bucket.
# Run with an AWS identity allowed to create/configure S3 buckets.
set -Eeuo pipefail

usage() {
  echo "Usage: $0 <globally-unique-bucket-name> <aws-region>" >&2
  echo "Example: $0 task-manager-assessment-123456789012-eu-west-1 eu-west-1" >&2
  exit 2
}

[[ $# -eq 2 ]] || usage
BUCKET_NAME="$1"
AWS_REGION="$2"

if ! command -v aws >/dev/null 2>&1; then
  echo "ERROR: AWS CLI is not installed. Install AWS CLI v2 first." >&2
  exit 1
fi

# S3 general-purpose bucket names must be 3-63 characters and use lowercase
# letters, numbers, periods, and hyphens. The example avoids periods.
if [[ ! "$BUCKET_NAME" =~ ^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$ ]]; then
  echo "ERROR: Bucket name does not match the basic S3 naming rules (3-63 lowercase letters, numbers, periods or hyphens)." >&2
  exit 1
fi

if [[ ! "$AWS_REGION" =~ ^[a-z]{2}(-gov)?-[a-z]+-[0-9]+$ ]]; then
  echo "ERROR: '$AWS_REGION' does not look like an AWS Region identifier." >&2
  exit 1
fi

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text --no-cli-pager)"
echo "Authenticated AWS account: ${ACCOUNT_ID}"
echo "Target bucket: ${BUCKET_NAME}"
echo "Target region: ${AWS_REGION}"

# Make the script safe to re-run for a bucket owned by the current account.
if aws s3api head-bucket --bucket "$BUCKET_NAME" --region "$AWS_REGION" >/dev/null 2>&1; then
  echo "Bucket already exists and is accessible to this identity; skipping creation."
else
  echo "Creating bucket..."
  if [[ "$AWS_REGION" == "us-east-1" ]]; then
    aws s3api create-bucket \
      --bucket "$BUCKET_NAME" \
      --region "$AWS_REGION" \
      --no-cli-pager
  else
    aws s3api create-bucket \
      --bucket "$BUCKET_NAME" \
      --region "$AWS_REGION" \
      --create-bucket-configuration "LocationConstraint=${AWS_REGION}" \
      --no-cli-pager
  fi
fi

# Keep all four S3 Block Public Access controls enabled.
aws s3api put-public-access-block \
  --bucket "$BUCKET_NAME" \
  --region "$AWS_REGION" \
  --public-access-block-configuration \
  'BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true' \
  --no-cli-pager

# Use policy-based permissions and disable object ACLs.
aws s3api put-bucket-ownership-controls \
  --bucket "$BUCKET_NAME" \
  --region "$AWS_REGION" \
  --ownership-controls 'Rules=[{ObjectOwnership=BucketOwnerEnforced}]' \
  --no-cli-pager

# Explicitly set server-side encryption with Amazon S3-managed keys (SSE-S3).
aws s3api put-bucket-encryption \
  --bucket "$BUCKET_NAME" \
  --region "$AWS_REGION" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' \
  --no-cli-pager

echo
echo "Bucket setup completed. Current public-access-block configuration:"
aws s3api get-public-access-block --bucket "$BUCKET_NAME" --region "$AWS_REGION" --no-cli-pager

echo "Current default encryption configuration:"
aws s3api get-bucket-encryption --bucket "$BUCKET_NAME" --region "$AWS_REGION" --no-cli-pager
