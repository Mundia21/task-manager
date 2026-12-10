# Task 5 — Infrastructure as Code with AWS CloudFormation

## Assessment objective

Task 5 asks for an Infrastructure-as-Code tool that defines and deploys a virtual machine, networking components (for example a VPC and subnets), and appropriate security configurations. This project uses AWS CloudFormation YAML.

## Important relationship to Task 3

The CloudFormation stack below provisions the EC2 server and its supporting network. Treat this stack as the **single source of truth** for the Task 3 EC2 environment. When you are ready to deploy, use this stack instead of manually launching a second EC2 instance for Task 3. It includes the Task 3 Ubuntu, SSH, user-data/Nginx, HTTP, and static-IP requirements.

If you have already manually created a Task 3 EC2 instance in AWS, do not deploy this stack until you decide which instance to keep. Otherwise, you could run two instances and incur unnecessary charges. You do not currently have AWS access, so no resources have been created by this template yet.

## Files

- `infrastructure/cloudformation/task-manager-stack.yaml` — complete CloudFormation template.
- `infrastructure/cloudformation/deploy-stack.sh` — validates and creates a stack through AWS CLI.
- `infrastructure/ec2/user-data.sh` — standalone Task 3 user-data script retained for reference/manual EC2 launches.
- `infrastructure/ec2/verify-task-3.sh` — local checks to run on the provisioned Ubuntu instance.

## Resources defined in the template

| CloudFormation resource | Purpose |
|---|---|
| `AWS::EC2::VPC` | Creates an isolated VPC using `10.20.0.0/16` by default. |
| `AWS::EC2::Subnet` | Creates one public subnet in the first available Availability Zone. |
| `AWS::EC2::InternetGateway` and `AWS::EC2::VPCGatewayAttachment` | Connect the VPC to the internet. |
| `AWS::EC2::RouteTable`, `AWS::EC2::Route`, `AWS::EC2::SubnetRouteTableAssociation` | Route outbound internet traffic from the public subnet through the internet gateway. |
| `AWS::EC2::SecurityGroup` | Allows SSH only from the supplied admin CIDR and HTTP from the internet. Egress is limited to DNS in the VPC and outbound TCP 80/443. |
| `AWS::IAM::Role` and `AWS::IAM::InstanceProfile` | Give the EC2 instance an instance role without embedding long-lived credentials. The updated role also allows reads from the regional CodeDeploy resource-kit bucket and the private Task 6 pipeline-artifact bucket. |
| `AWS::IAM::Policy` (conditional) | If `S3BucketName` is supplied, allows only listing the `assessment/` prefix and getting/putting objects beneath it. |
| `AWS::EC2::Instance` | Launches Ubuntu Server 24.04 LTS, requires IMDSv2, encrypts a 20 GB gp3 root volume, and installs Nginx, Docker/Compose, and the CodeDeploy agent in user data. |
| `AWS::EC2::EIP` | Allocates and associates a static public IPv4 address with the EC2 instance. |

The instance also receives the tag `DeploymentTarget=task-manager-ec2`. Task 6's CodeDeploy deployment group uses this tag to select the correct EC2 host. The pipeline artifact bucket name is deterministic (`task-manager-pipeline-artifacts-ACCOUNTID-REGION`) so the EC2 role can be scoped to read only that bucket. Deploy the updated Task 5 template before creating the Task 6 pipeline stack.

### Network design

```text
Internet
   |
Internet Gateway
   |
VPC (10.20.0.0/16)
   |
Public subnet (10.20.1.0/24, one Availability Zone)
   |
EC2 Ubuntu 24.04 + Nginx + Elastic IP
   |
Security group:
  - TCP 22 from SSHLocation only
  - TCP 80 from 0.0.0.0/0
  - outbound DNS to VPC, TCP 80 and 443
```

This is a deliberately small single-AZ assessment environment, not a highly available production design. A production architecture would normally consider multiple Availability Zones, private application subnets, managed ingress, TLS, and additional controls.

## Parameters you must supply at deployment

| Parameter | Required? | Example / behavior |
|---|---|---|
| `KeyPairName` | Yes | The name of an EC2 key pair already created in the target Region. Keep the private key secure; it is not included in this project. |
| `SSHLocation` | Yes | Your current public IPv4 address with `/32`, e.g. `198.51.100.25/32`. Do not use `0.0.0.0/0`. |
| `LatestUbuntuAmiId` | No | Defaults to Canonical's public SSM parameter for the latest Ubuntu 24.04 LTS AMD64 AMI. |
| `InstanceType` | No | Defaults to `t3.small`; `t3.medium` is also allowed. |
| `S3BucketName` | No | If provided, CloudFormation grants the EC2 role access only to the `assessment/` prefix in that Task 4 bucket. Leave blank if the bucket has not been created. |
| `VpcCidr` / `PublicSubnetCidr` | No | Defaults to `10.20.0.0/16` and `10.20.1.0/24`. |

`SSHLocation` is required so that SSH is not accidentally exposed to the entire internet. If your public IP changes, update the stack's `SSHLocation` parameter.

## Before deployment

1. Choose one AWS Region for the assessment. Use the same Region for EC2, the key pair, CloudFormation, and the Task 4 S3 bucket. For the planned GitHub CodeConnections source action, use a supported Region such as `eu-west-1`; AWS currently lists `af-south-1` as unsupported for that source action.
2. Create an EC2 key pair in that Region. Download and protect the private key. Never commit it to GitHub or upload it to this project.
3. Find your current public IPv4 address and format it as a single-host CIDR (`x.x.x.x/32`).
4. If Task 4's bucket has already been created, copy its exact bucket name. Supplying it to `S3BucketName` enables the EC2 role's restricted S3 policy. This replaces the manual IAM role-policy attachment described as an alternative in the Task 4 guide. Do not attach duplicate policies unnecessarily.
5. Confirm that the AWS identity deploying CloudFormation has permission to create EC2/VPC resources, Elastic IPs, IAM roles/instance profiles/policies, and CloudFormation stacks.

## Deploy with AWS CloudShell (recommended)

CloudShell is an authenticated terminal in the AWS Console. Upload or clone the project into CloudShell, extract it, and change to the project root. CloudShell and EC2 are separate machines; project files and shell variables do not automatically transfer between them.

Set the Region and values (replace the examples):

```bash
export AWS_REGION="eu-west-1"
STACK_NAME="task-manager-assessment"
KEY_PAIR_NAME="task-manager-key"
SSH_CIDR="198.51.100.25/32"
S3_BUCKET_NAME=""  # optional: paste the Task 4 bucket name if already created
```

Check the active identity and the key pair:

```bash
aws sts get-caller-identity --region "$AWS_REGION"
aws ec2 describe-key-pairs --key-names "$KEY_PAIR_NAME" --region "$AWS_REGION"
```

Validate and create the stack:

```bash
./infrastructure/cloudformation/deploy-stack.sh \
  "$STACK_NAME" "$SSH_CIDR" "$KEY_PAIR_NAME" "$S3_BUCKET_NAME"
```

The script runs `aws cloudformation validate-template`, creates the stack, acknowledges IAM resource creation with `CAPABILITY_IAM`, waits for completion, and displays the outputs. It creates a new stack; it intentionally does not attempt to update an existing stack. For changes to an existing stack, review a CloudFormation change set before executing it.

Alternatively, create the stack in the AWS Console: CloudFormation → Stacks → Create stack → With new resources (standard) → upload `task-manager-stack.yaml` → enter the parameters → acknowledge that the template creates IAM resources → review and create.

## After deployment: verification

Read the CloudFormation outputs:

```bash
aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
  --output table \
  --region "$AWS_REGION"
```

Use the `ElasticIp` / `WebsiteUrl` output to open the customized Nginx landing page in a browser. Then SSH using the key pair's private key (which remains on your own computer, not in CloudShell unless you deliberately and securely transfer it):

```bash
ssh -i /secure/path/task-manager-key.pem ubuntu@<ELASTIC_IP>
```

On the EC2 instance, run the Task 3 verification script if the project is present, or run these direct checks:

```bash
sudo cloud-init status --long
sudo nginx -t
sudo systemctl is-active nginx
curl --fail --silent --show-error http://127.0.0.1/
```

From a browser, visit `http://<ELASTIC_IP>/`. Capture evidence showing the CloudFormation stack resources/outputs, VPC and subnet, security group inbound rules, instance details, Elastic IP association, SSH access, and the HTTP landing page.

## What CloudFormation is doing

CloudFormation reads the YAML template and creates AWS resources in dependency order. References such as `!Ref` and `!GetAtt` connect the resources. For example, the route table route references the internet gateway, and the EC2 instance references the subnet, security group, and instance profile. CloudFormation tracks these resources as one stack so they can be reviewed and managed together.

The `LatestUbuntuAmiId` parameter uses an AWS Systems Manager public parameter maintained by Canonical. This avoids hardcoding an AMI ID that can differ by Region or become outdated.

## Security notes

- SSH is limited to the `SSHLocation` CIDR. Do not set it to `0.0.0.0/0`.
- HTTP port 80 is public because the assessment requires a functioning web server. HTTPS is not enabled in this basic task; add TLS before treating the site as production-ready.
- MySQL port 3306 and the application container port 8080 are not exposed by the security group.
- EC2 uses an IAM instance profile, not embedded access keys. When `S3BucketName` is set, the policy grants only `s3:ListBucket` for the `assessment/` prefix and `s3:GetObject` / `s3:PutObject` for objects below that prefix.
- IMDSv2 is required, and the root EBS volume is encrypted.
- The security group allows outbound TCP 80/443 and DNS to the VPC for package installation and outbound AWS/container access. This is narrower than unrestricted outbound access but is not a complete egress policy for every possible workload.

## Cleanup and costs

This stack creates billable resources, including an EC2 instance, EBS volume, and public IPv4 Elastic IP. Keep the instance running only while you need it for the assessment. After capturing evidence and ensuring no later task needs the server, delete the stack:

```bash
aws cloudformation delete-stack --stack-name "$STACK_NAME" --region "$AWS_REGION"
aws cloudformation wait stack-delete-complete --stack-name "$STACK_NAME" --region "$AWS_REGION"
```

Deleting the stack removes the VPC, subnet, internet gateway, route table, security group, instance, Elastic IP, and IAM resources it created. It does **not** delete the S3 bucket from Task 4 because that bucket is created separately. Review S3 storage and remove test data/bucket separately if no longer needed.

## Evidence checklist

- [ ] CloudFormation stack shows `CREATE_COMPLETE`.
- [ ] Stack template displays the VPC, subnet, internet gateway, route table, security group, EC2 instance, IAM role and Elastic IP resources.
- [ ] Security group shows TCP 22 from your own `/32` (or necessary admin CIDR) and TCP 80 from `0.0.0.0/0`.
- [ ] EC2 instance is in the public subnet and has the Elastic IP attached.
- [ ] SSH connection succeeds using the key pair.
- [ ] `cloud-init`, Nginx and local HTTP checks succeed.
- [ ] Browser displays the customized landing page at the Elastic IP.
- [ ] If Task 4 S3 bucket was passed to the stack, verify the instance role has only the assessment-prefix permissions and rerun the Task 4 upload/download test.

## AI-use declaration prompt for the candidate

Record accurately that AI assistance was used to draft/review the CloudFormation YAML, deployment helper script, and runbook. Before submission, understand the VPC/subnet/route/Internet Gateway relationships, why SSH is restricted, how the EC2 instance profile supplies permissions, and what each resource deletion would remove. Write your own account of the decisions and any issues you actually encountered.

## Status before AWS access

The CloudFormation template, deploy helper, and instructions are prepared and locally inspected. The stack has **not** been created or deployed in an AWS account. Live CloudFormation validation, resource creation, SSH connectivity, Elastic IP association, and HTTP verification remain pending.
