# Task 4 — Cloud storage and networking with Amazon S3

## Assessment objective

Create and configure cloud storage, upload a file, set suitable access permissions, and retrieve the file using command-line tools.

This implementation uses a private Amazon S3 general-purpose bucket. It does not make the bucket or its objects public.

## Design decisions

- Create the bucket in the **same AWS Region as the Task 3 EC2 instance**. This keeps the assessment resources together and avoids unnecessary cross-Region transfers.
- Keep all four S3 Block Public Access settings enabled.
- Use S3 Object Ownership `BucketOwnerEnforced`, which disables ACLs. Access is granted through IAM policies instead.
- Enable default server-side encryption with SSE-S3 (`AES256`).
- Attach a narrowly scoped IAM policy to the EC2 instance role. It permits listing only the `assessment/` prefix and reading/writing objects under that prefix. It does not grant public access or permission to delete objects.
- Use AWS CLI v2 for the upload, list, download, and verification steps.

## Files added

- `storage/create-bucket.sh` — creates the bucket and applies the security settings.
- `storage/upload-download-test.sh` — uploads the sample, lists the prefix, downloads it, and compares the downloaded bytes with the original.
- `storage/sample-upload.txt` — harmless test object; do not use credentials or private application data as the test file.
- `storage/iam/ec2-s3-access-policy.template.json` — least-privilege policy template for the EC2 instance role.

## Prerequisites

1. An AWS account and an AWS Region selected for the Task 3 EC2 instance.
2. AWS CLI v2 installed on the machine from which the scripts will be run.
3. An authenticated AWS identity. The identity that creates/configures the bucket needs permissions for `s3:CreateBucket`, `s3:PutPublicAccessBlock`, `s3:PutBucketOwnershipControls`, `s3:PutEncryptionConfiguration`, and `s3:HeadBucket`/the related read operations. It also needs `sts:GetCallerIdentity`.
4. For the transfer test on EC2, an IAM role attached to the EC2 instance with the policy below. Do not put long-lived AWS access keys in the project, `.env`, user data, or source control.

Check the CLI and active identity:

```bash
aws --version
aws sts get-caller-identity
```

On EC2, prefer an attached IAM instance role. Do not run `aws configure` with long-lived personal access keys on the server.

## Step 1 — Choose a bucket name and create the bucket

S3 bucket names are globally unique within an AWS partition. Use lowercase letters, numbers, and hyphens. For example, derive a name from your AWS account ID and the Region:

```bash
AWS_REGION="<same-region-as-your-ec2-instance>"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
BUCKET_NAME="task-manager-assessment-${ACCOUNT_ID}-${AWS_REGION}"
```

Check the values, then run the script from the project root:

```bash
chmod +x storage/create-bucket.sh storage/upload-download-test.sh
./storage/create-bucket.sh "$BUCKET_NAME" "$AWS_REGION"
```

For `us-east-1`, the script uses the S3 create-bucket syntax without a LocationConstraint. For other Regions, it passes the requested Region as the LocationConstraint.

The script applies these settings:

- BlockPublicAcls = true
- IgnorePublicAcls = true
- BlockPublicPolicy = true
- RestrictPublicBuckets = true
- Object Ownership = BucketOwnerEnforced (ACLs disabled)
- Default encryption = SSE-S3 / AES256

The bucket creation/configuration script is an administrative setup operation. Run it with an appropriately authorized AWS identity. The EC2 application role should receive only the limited data access policy in the next step.

## Step 2 — Grant the EC2 instance role access to the assessment prefix

**Recommended when using Task 5 CloudFormation:** pass the exact Task 4 bucket name as the `S3BucketName` parameter when creating the CloudFormation stack. The template creates the EC2 role and conditionally attaches the same narrowly scoped `assessment/` permissions to it. In that case, you do not need to create or attach a second policy manually. See `docs/task-5-cloudformation.md`.

**Alternative for a manually created EC2 instance:** Find the IAM role attached to the EC2 instance in the EC2 console under the instance's **Security** tab. In IAM, create a customer-managed policy from `storage/iam/ec2-s3-access-policy.template.json`, replacing every occurrence of `REPLACE_WITH_BUCKET_NAME` with the exact bucket name. Attach that policy to the EC2 instance role.

The policy grants:

| IAM action | Resource | Why it is needed |
|---|---|---|
| `s3:ListBucket` | The bucket ARN, constrained to `assessment` / `assessment/*` | Lists the test object under the allowed prefix |
| `s3:PutObject` | `arn:aws:s3:::<bucket>/assessment/*` | Uploads the sample object |
| `s3:GetObject` | `arn:aws:s3:::<bucket>/assessment/*` | Downloads the sample object |

It does not grant `s3:*`, public access, bucket deletion, or object deletion. This is an identity-based policy attached to the EC2 role; a public bucket policy is not needed for this same-account use case.

An administrator can create the policy with the AWS CLI after replacing the placeholder:

```bash
sed "s/REPLACE_WITH_BUCKET_NAME/${BUCKET_NAME}/g" \
  storage/iam/ec2-s3-access-policy.template.json \
  > /tmp/task-manager-s3-access-policy.json

aws iam create-policy \
  --policy-name TaskManagerS3AssessmentAccess \
  --policy-document file:///tmp/task-manager-s3-access-policy.json
```

Then attach the returned policy ARN to the EC2 instance role (replace the role name):

```bash
aws iam attach-role-policy \
  --role-name <EC2_INSTANCE_ROLE_NAME> \
  --policy-arn "arn:aws:iam::${ACCOUNT_ID}:policy/TaskManagerS3AssessmentAccess"
```

The identity running these IAM commands needs appropriate IAM policy-management permissions. Alternatively, create and attach the policy in the IAM console.

## Step 3 — Upload and retrieve the file from EC2

Copy or clone the project onto EC2, enter its project directory, and ensure AWS CLI v2 is installed. Confirm that the instance role is active:

```bash
aws sts get-caller-identity
```

Set the same bucket and Region values, then run:

```bash
BUCKET_NAME="<your-bucket-name>"
AWS_REGION="<same-region-as-your-ec2-instance>"
./storage/upload-download-test.sh "$BUCKET_NAME" "$AWS_REGION"
```

The script performs these actions:

1. Uploads `storage/sample-upload.txt` to `s3://<bucket>/assessment/sample-upload.txt` using SSE-S3.
2. Lists the `assessment/` prefix.
3. Downloads the object to `storage/downloaded/sample-upload.txt`.
4. Uses `cmp` and SHA-256 hashes to verify that the downloaded bytes match the original file.

The downloaded directory is excluded from Git so generated evidence does not get committed accidentally.

## Step 4 — Verify the bucket configuration

Run these commands with an identity that can inspect bucket settings:

```bash
aws s3api get-public-access-block --bucket "$BUCKET_NAME" --region "$AWS_REGION"
aws s3api get-bucket-encryption --bucket "$BUCKET_NAME" --region "$AWS_REGION"
aws s3api get-bucket-ownership-controls --bucket "$BUCKET_NAME" --region "$AWS_REGION"
aws s3 ls "s3://${BUCKET_NAME}/assessment/" --region "$AWS_REGION"
```

The expected result is that all four public-access-block values are `true`, default encryption is `AES256`, object ownership is `BucketOwnerEnforced`, and the uploaded sample object appears in the listing.

## Evidence to capture for the assessment

Capture screenshots or terminal output showing:

1. The S3 bucket name and Region in the AWS console.
2. Block Public Access enabled and Object Ownership set to Bucket owner enforced.
3. Default encryption set to SSE-S3.
4. The IAM policy attached to the EC2 role, with the bucket ARN and allowed prefix visible (do not expose credentials).
5. The successful `aws s3 cp` upload, `aws s3 ls` listing, and download/byte comparison output.

Do not include access keys, secret keys, session tokens, private keys, or `.env` contents in screenshots or submission files.

## Cleanup and costs

S3 storage and requests can incur charges, although a small text object should use very little storage. If you no longer need the test object, remove it with an authorized identity:

```bash
aws s3 rm "s3://${BUCKET_NAME}/assessment/sample-upload.txt" --region "$AWS_REGION"
```

Only delete the bucket after confirming it contains no assessment data you need. Bucket deletion is intentionally not included in the test script.

## Status before AWS access

The scripts, sample object, and IAM policy template are prepared. The bucket has **not** been created, the EC2 role policy has **not** been attached, and upload/download have **not** been run against AWS. Complete those live steps and capture the evidence after AWS account access is available.

## AI-use declaration prompt for the candidate

Record accurately that AI assistance was used to draft/review the S3 setup script, scoped IAM policy template, AWS CLI transfer test, and Task 4 runbook. Before submission, review the policy and explain why public access is blocked, ACLs are disabled, and permissions are limited to the assessment prefix.
