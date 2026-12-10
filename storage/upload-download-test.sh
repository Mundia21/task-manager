#!/usr/bin/env bash
# Upload a harmless assessment sample file to S3, download it, and compare bytes.
# Run on EC2 after attaching the scoped S3 permissions policy to its instance role.
set -Eeuo pipefail

usage() {
  echo "Usage: $0 <bucket-name> <aws-region>" >&2
  exit 2
}

[[ $# -eq 2 ]] || usage
BUCKET_NAME="$1"
AWS_REGION="$2"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_FILE="${SCRIPT_DIR}/sample-upload.txt"
DOWNLOAD_DIR="${SCRIPT_DIR}/downloaded"
DOWNLOADED_FILE="${DOWNLOAD_DIR}/sample-upload.txt"
OBJECT_KEY="assessment/sample-upload.txt"
S3_URI="s3://${BUCKET_NAME}/${OBJECT_KEY}"

if ! command -v aws >/dev/null 2>&1; then
  echo "ERROR: AWS CLI is not installed. Install AWS CLI v2 first." >&2
  exit 1
fi
if [[ ! -f "$SOURCE_FILE" ]]; then
  echo "ERROR: Sample file not found: $SOURCE_FILE" >&2
  exit 1
fi

# This confirms which IAM identity/EC2 instance role is being used.
echo "AWS identity used for S3 access:"
aws sts get-caller-identity --no-cli-pager

echo
echo "Uploading ${SOURCE_FILE} to ${S3_URI} ..."
aws s3 cp "$SOURCE_FILE" "$S3_URI" \
  --region "$AWS_REGION" \
  --sse AES256 \
  --no-progress

echo
echo "Listing the assessment prefix:"
aws s3 ls "s3://${BUCKET_NAME}/assessment/" --region "$AWS_REGION"

echo
echo "Downloading the object to ${DOWNLOADED_FILE} ..."
mkdir -p "$DOWNLOAD_DIR"
aws s3 cp "$S3_URI" "$DOWNLOADED_FILE" \
  --region "$AWS_REGION" \
  --no-progress

if ! cmp --silent "$SOURCE_FILE" "$DOWNLOADED_FILE"; then
  echo "ERROR: Downloaded file differs from the original." >&2
  exit 1
fi

echo
echo "SUCCESS: Downloaded object exactly matches the original file."
echo "Source SHA-256:      $(sha256sum "$SOURCE_FILE" | awk '{print $1}')"
echo "Downloaded SHA-256:  $(sha256sum "$DOWNLOADED_FILE" | awk '{print $1}')"
echo "S3 object: ${S3_URI}"
