# Master Execution Checklist — Task Manager DevOps Take-Home Assessment

**Project:** Savannah Informatics — DevOps Engineer Take-Home Assessment 2026  
**Working package:** `task-manager-final-prep.zip` (the latest combined project, containing Tasks 1–7 preparation files)  
**Recommended AWS Region:** `eu-west-1` (Europe/Ireland)  
**Application stack found in the supplied ZIP:** Native PHP with PDO + MySQL. It is not a Laravel application: the archive did not contain Laravel markers such as `artisan`, `composer.json`, or the Laravel directory structure. Do not describe it as Laravel in the submission unless you replace it with a Laravel application.

---

## A. The recommended run order at a glance

Follow this order rather than treating the assessment task numbers as seven isolated deployments:

| Order | Assessment task(s) | What you do | Where you do it |
|---:|---|---|---|
| 1 | Task 1 | Prepare the latest project, create a Git repository, make meaningful commits, and push to GitHub. | Laptop — Windows PowerShell / Git Bash and GitHub website |
| 2 | Preparation | Secure the AWS account, choose `eu-west-1`, set a cost budget, and create an EC2 key pair. | AWS Console |
| 3 | Task 4 (bucket setup) | Create the private assessment S3 bucket. Do this before the EC2 CloudFormation stack so its name can be passed to the EC2 role. | AWS CloudShell |
| 4 | Tasks 3 and 5 together | Deploy the **latest** CloudFormation EC2 stack. It creates the VPC, subnet, routes, security group, Ubuntu EC2 host, IAM role, User Data setup, and Elastic IP. This single stack satisfies the EC2 infrastructure requirements for both tasks. | AWS CloudShell |
| 5 | Task 3 | Verify the EC2 instance, Nginx landing page, SSH access, security group, and Elastic IP. | Laptop browser / PowerShell and EC2 Ubuntu terminal |
| 6 | Task 2 | Create the EC2 runtime `.env`, build and run the Docker Compose application, and verify the PHP/MySQL health endpoint. | EC2 Ubuntu terminal |
| 7 | Task 4 (transfer test) | Use the EC2 instance role to upload, list, download, and compare the sample S3 object. | EC2 Ubuntu terminal |
| 8 | Task 6 prerequisites | Create and authorize the GitHub connection in `eu-west-1`. Confirm it is `Available`. Ensure the EC2 `.env` exists before the first deployment. | AWS Console and EC2 Ubuntu terminal |
| 9 | Task 6 | Deploy the CodePipeline/CodeBuild/CodeDeploy stack. Push a test commit and verify Source → Build → Deploy succeeds. | AWS CloudShell, GitHub, AWS Console |
| 10 | Task 7 | Install the CloudWatch Agent and app health timer on EC2; verify metrics and logs are arriving. | EC2 Ubuntu terminal and CloudWatch Console |
| 11 | Task 7 | Deploy CloudWatch alarms, SNS email notification, and dashboard. Confirm the SNS email subscription. | AWS CloudShell and email |
| 12 | All tasks | Capture evidence, complete your own documentation, incident procedure and AI reflection, and record actual time spent. | Laptop, AWS Console and your own notes |
| 13 | Optional bonus | Attempt the Linux virtualization / hypervisor task only after the seven required tasks are complete. | A Linux-capable host with hardware virtualization |

**Key dependency decision:** create the Task 4 S3 bucket before the Task 3/5 CloudFormation stack. Pass its name into that stack so the EC2 IAM role receives the restricted access policy automatically. This avoids having to attach a second, duplicate IAM policy manually.

---

## B. Important architecture and execution rules

1. **Use only the latest combined project.** Start from `task-manager-final-prep.zip`. Do not mix files from the older Task 2, Task 3, Task 4, Task 5, or Task 6 ZIPs. The latest project includes the updated Task 5 CloudFormation template with the later CodeDeploy, S3 and CloudWatch permissions.
2. **Use one AWS Region: `eu-west-1`.** Keep the EC2 instance, key pair, Task 4 bucket, CloudFormation stacks, GitHub connection, CodePipeline, CodeBuild, CodeDeploy, CloudWatch and SNS in this Region. AWS lists Africa (Cape Town), `af-south-1`, among the Regions where the GitHub connection source action is unavailable; `eu-west-1` is not on that excluded list.
3. **One EC2 instance satisfies Tasks 3 and 5.** Do not manually launch a separate EC2 instance and then create another through CloudFormation. The latest `infrastructure/cloudformation/task-manager-stack.yaml` is the single source of truth for the EC2 environment.
4. **There are two separate S3 buckets.** The Task 4 bucket stores the assessment sample object. The Task 6 CloudFormation template creates a different private bucket for CodePipeline artifacts. They serve different purposes.
5. **Use three terminals for different jobs:**
   - **Laptop / Windows PowerShell:** Git commands, SCP file transfer, and SSH connection.
   - **AWS CloudShell:** AWS administrative commands and CloudFormation deployments. Upload the project ZIP to CloudShell first, or clone the repository using an appropriately configured GitHub credential.
   - **EC2 Ubuntu terminal:** Docker/Compose, application `.env`, S3 transfer test using the EC2 role, and CloudWatch Agent installation.
6. **Never put secrets in GitHub or the ZIP.** Do not commit `.env`, AWS access keys, session tokens, SSH private keys, or real passwords. Keep the application runtime file at `/opt/task-manager/shared/.env` on EC2.
7. **Do not expose MySQL or the app container to the internet.** Public inbound rules should be SSH TCP/22 from your current public IP `/32` and HTTP TCP/80 from the internet. Do not add public rules for TCP/3306 or TCP/8080.
8. **The AWS work is not complete until verified.** Prepared scripts and templates are not evidence of a successful AWS deployment. Capture the actual console screens and command output after execution.

---

## C. Phase 1 — Prepare the project and complete Task 1 (Git)

### Where

Laptop — Windows PowerShell or Git Bash, plus the GitHub website.

### Checklist

- [ ] Download and extract `task-manager-final-prep.zip`.
- [ ] Open the extracted `task-manager` directory (the folder containing `Dockerfile`, `compose.yaml`, `buildspec.yml`, `app/`, and `database/`).
- [ ] Install/verify Git on the laptop: `git --version`.
- [ ] Inspect `.gitignore`. The current project ignores `.env`, `.env.*` (except `.env.example`), `.pem`, `.key`, logs and S3 downloaded test files.
- [ ] Confirm that no real `.env` file, password, key, or credential is in the project.
- [ ] Create an empty GitHub repository named something like `task-manager`. Choose visibility according to the assessment submission instructions; if private, ensure the assessor can be granted access.
- [ ] Initialize Git, commit the project in logical steps, add the GitHub remote and push the `main` branch.

Example commands (run from the project root in PowerShell or Git Bash):

```bash
git init -b main

git status --short

git add app database .env.example .gitignore README.md
git commit -m "Add Task Manager PHP application and MySQL schema"

git add Dockerfile compose.yaml docker docs/task-2-containerization.md
git commit -m "Containerize Task Manager with Docker Compose"

git add infrastructure/ec2 infrastructure/cloudformation/task-manager-stack.yaml docs/task-3-ec2-deployment.md docs/task-5-cloudformation.md
git commit -m "Add EC2 bootstrap and CloudFormation infrastructure"

git add storage docs/task-4-s3-storage.md
git commit -m "Add private S3 storage and transfer verification"

git add buildspec.yml appspec.yml scripts nginx infrastructure/cloudformation/task-manager-pipeline.yaml infrastructure/cloudformation/deploy-pipeline-stack.sh docs/task-6-cicd.md
git commit -m "Add CodePipeline build and EC2 deployment workflow"

git add monitoring docs/task-7-sre-monitoring.md
git commit -m "Add CloudWatch monitoring and alert configuration"
```

Then create the empty remote repository on GitHub and connect/push it:

```bash
git remote add origin https://github.com/<GITHUB_OWNER>/task-manager.git
git push -u origin main
```

Replace `<GITHUB_OWNER>` with your GitHub username or organization. If your first commit already includes all files, do not try to recreate the same commits; make additional meaningful commits for later changes instead.

### Verify Task 1

```bash
git status --short
git log --oneline
git remote -v
git ls-files .env
```

Expected: the working tree is clean, the commit history is descriptive, the `origin` remote points to your GitHub repository, and `git ls-files .env` prints nothing.

**Evidence to save:** GitHub repository page, commit history, branch name, and successful push. Do not show secrets or private keys.

---

## D. Phase 2 — Prepare the AWS account and Region

### Where

AWS Management Console.

### Checklist

- [ ] Obtain access to the AWS account.
- [ ] Enable MFA for the account's privileged sign-in identity.
- [ ] Do not create or use root-user access keys. Use the console identity / an appropriately authorized IAM Identity Center or IAM identity for administration.
- [ ] Create an AWS Budget or billing alert before provisioning resources.
- [ ] Select **Europe (Ireland), `eu-west-1`**, and keep the console in this Region while creating the regional resources.
- [ ] Create an EC2 key pair in `eu-west-1`, for example `task-manager-key`.
- [ ] Download the `.pem` private key to a safe location on your laptop. Do not upload it to GitHub, CloudShell, EC2, or the project ZIP.
- [ ] Determine your current public IPv4 address and record it as a single-host CIDR: `YOUR_PUBLIC_IP/32`. This becomes the CloudFormation `SSHLocation` parameter. If the ISP/public IP changes, update the CloudFormation parameter before reconnecting.
- [ ] Check that the identity you use can create the required CloudFormation, EC2/VPC, IAM, S3, CodePipeline, CodeBuild, CodeDeploy, CodeConnections, CloudWatch and SNS resources. If you lack permissions, ask the account owner/admin before starting.

### Prepare AWS CloudShell

Open CloudShell from the AWS Console. CloudShell is a separate computer from your laptop and EC2; it cannot automatically see files on either of them.

Upload `task-manager-final-prep.zip` using CloudShell's **Actions → Upload file** option, then run:

```bash
unzip task-manager-final-prep.zip -d ~
cd ~/task-manager
export AWS_REGION="eu-west-1"
aws sts get-caller-identity --region "$AWS_REGION"
```

If you prefer to clone from GitHub, use a secure GitHub authentication method; do not put a personal access token directly into a clone URL or shell history.

**Evidence to save:** AWS Region selector showing `eu-west-1`, key pair name (not the private key), and the AWS identity/account output with sensitive identifiers redacted if appropriate.

---

## E. Phase 3 — Task 4, create the private S3 assessment bucket

### Why this comes before EC2 CloudFormation

The latest EC2 CloudFormation template accepts an optional `S3BucketName`. Supplying the Task 4 bucket name causes the EC2 instance role to receive the narrowly scoped `assessment/` prefix permissions. This is cleaner than creating and attaching a duplicate policy manually after the instance launches.

### Where

AWS CloudShell, from the `~/task-manager` project root.

### Commands

```bash
export AWS_REGION="eu-west-1"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text --region "$AWS_REGION")"
BUCKET_NAME="task-manager-assessment-${ACCOUNT_ID}-${AWS_REGION}"

chmod +x storage/*.sh
./storage/create-bucket.sh "$BUCKET_NAME" "$AWS_REGION"

echo "S3 bucket: $BUCKET_NAME"
```

Save the exact value of `BUCKET_NAME`; you will need it when deploying the EC2 stack and when running the transfer test.

The script creates/configures a private bucket with all four Block Public Access settings enabled, ACLs disabled through `BucketOwnerEnforced`, and default SSE-S3 encryption. It does **not** upload the sample file yet.

### Verify bucket configuration

```bash
aws s3api get-public-access-block --bucket "$BUCKET_NAME" --region "$AWS_REGION"
aws s3api get-bucket-encryption --bucket "$BUCKET_NAME" --region "$AWS_REGION"
aws s3api get-bucket-ownership-controls --bucket "$BUCKET_NAME" --region "$AWS_REGION"
```

Expected: all four public-access block values are `true`, encryption is `AES256`, and ownership is `BucketOwnerEnforced`.

**Evidence to save:** bucket name/Region, Block Public Access settings, ownership controls, and encryption settings.

---

## F. Phase 4 — Tasks 3 and 5 together: deploy EC2 using CloudFormation

### Where

AWS CloudShell, from the project root.

### Important

Use the latest template inside this combined project:

`infrastructure/cloudformation/task-manager-stack.yaml`

It incorporates the Task 3 EC2/User Data requirements and the Task 5 networking/IaC requirements, plus the IAM permissions later needed for S3, CodeDeploy artifacts and CloudWatch. Do not use a separate older template from an earlier ZIP.

### Set deployment values

```bash
export AWS_REGION="eu-west-1"
STACK_NAME="task-manager-assessment"
KEY_PAIR_NAME="task-manager-key"
SSH_CIDR="YOUR_PUBLIC_IP/32"
S3_BUCKET_NAME="task-manager-assessment-${ACCOUNT_ID}-${AWS_REGION}"
```

Use the exact key-pair name created in the console. Set `SSH_CIDR` to your real public IPv4 `/32`, not the illustrative placeholder.

### Deploy

```bash
chmod +x infrastructure/cloudformation/deploy-stack.sh

./infrastructure/cloudformation/deploy-stack.sh \
  "$STACK_NAME" \
  "$SSH_CIDR" \
  "$KEY_PAIR_NAME" \
  "$S3_BUCKET_NAME"
```

The template provisions the VPC, public subnet, Internet Gateway, route table/default route, security group, EC2 role and instance profile, Ubuntu 24.04 EC2 instance, User Data bootstrap, Nginx, Docker/Compose, CodeDeploy agent, and an Elastic IP. The instance is tagged for CodeDeploy deployment targeting.

### Read CloudFormation outputs

```bash
aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --query 'Stacks[0].Outputs[*].[OutputKey,OutputValue]' \
  --output table \
  --region "$AWS_REGION"
```

Record the `InstanceId`, `ElasticIp`, `WebsiteUrl`, `SshCommand`, VPC ID, subnet ID, security-group ID, and EC2 role output. The precise output keys are shown by the command.

### Verify Task 3 and Task 5

1. Open `WebsiteUrl` in a browser. The customized Nginx landing page should appear.
2. SSH from laptop PowerShell:

```powershell
ssh -i "C:\path\to\task-manager-key.pem" ubuntu@YOUR_ELASTIC_IP
```

3. On EC2 Ubuntu:

```bash
sudo cloud-init status --long
sudo nginx -t
systemctl is-active nginx
curl --fail --silent --show-error http://127.0.0.1/
docker --version
docker compose version
systemctl is-active codedeploy-agent
```

4. In the AWS Console, verify the VPC, public subnet, route to the Internet Gateway, security-group inbound rules, running EC2 instance, attached IAM role, and Elastic IP association.
5. Confirm the security group allows only SSH from your IP `/32` and public HTTP port 80. It must not expose ports 3306 or 8080.

**Evidence to save:** CloudFormation stack status/resources/outputs, VPC/subnet/route, security-group rules, EC2 details, Elastic IP, SSH session, `cloud-init`/Nginx checks, and customized HTTP landing page.

---

## G. Phase 5 — Task 2: configure the application runtime and run Docker on EC2

Your laptop does not need to run Docker. The EC2 instance created above is the Docker host.

### 1. Transfer the project to EC2

From laptop PowerShell, in the directory containing the ZIP and key:

```powershell
scp -i "C:\path\to\task-manager-key.pem" `
  .\task-manager-final-prep.zip `
  ubuntu@YOUR_ELASTIC_IP:/home/ubuntu/
```

Then, inside the EC2 Ubuntu SSH session:

```bash
sudo apt-get update
sudo apt-get install -y unzip
unzip task-manager-final-prep.zip -d ~
cd ~/task-manager
```

### 2. Create the runtime `.env` on EC2

Run these commands in the **EC2 Ubuntu terminal**:

```bash
sudo install -d -o root -g root -m 0750 /opt/task-manager/shared
sudo nano /opt/task-manager/shared/.env
```

Enter the values below, replacing both password placeholders with different random values. Generate each with `openssl rand -hex 32` on EC2; do not send them to ChatGPT or commit them.

```dotenv
DB_NAME=task_manager
DB_USER=task_manager_app
DB_PASSWORD=REPLACE_WITH_FIRST_RANDOM_PASSWORD
DB_ROOT_PASSWORD=REPLACE_WITH_DIFFERENT_RANDOM_PASSWORD
APP_PORT=8080
```

Save the file, then secure it:

```bash
sudo chown root:root /opt/task-manager/shared/.env
sudo chmod 600 /opt/task-manager/shared/.env
```

The CodeDeploy hooks run as root, so the root-owned `0600` file is readable by the deployment process. For manual Compose tests below, use `sudo docker compose` so Compose can read this protected file.

### 3. Build and run the containers

From `~/task-manager` on EC2:

```bash
sudo docker compose \
  --env-file /opt/task-manager/shared/.env \
  -f compose.yaml config --quiet

sudo docker compose \
  --env-file /opt/task-manager/shared/.env \
  -f compose.yaml up --build -d

sudo docker compose \
  --env-file /opt/task-manager/shared/.env \
  -f compose.yaml ps

curl --fail --silent --show-error http://127.0.0.1:8080/health.php
```

Expected health response when PHP can connect to MySQL:

```json
{"status":"ok","application":"task-manager","database":"connected"}
```

Also inspect logs if needed:

```bash
sudo docker logs task-manager-app --tail 50
sudo docker logs task-manager-db --tail 50
```

### 4. Stop this manual test before the first CodeDeploy rollout

The Compose file uses fixed container names. Stop/remove the manually tested containers before CodeDeploy tries to start the same named containers:

```bash
sudo docker compose \
  --env-file /opt/task-manager/shared/.env \
  -f compose.yaml down
```

Do **not** add `--volumes`; that would delete the database volume. This manual run proves Task 2. The later CodeDeploy rollout will start the final application from `/opt/task-manager/current`. Because Compose can derive a project/volume name from the working directory, treat this manual test database as disposable; do not rely on test records carrying over into the CodeDeploy deployment. The persistent volume used by the deployed `/opt/task-manager/current` Compose project is the one to retain for subsequent pipeline deployments.

**Evidence to save:** Docker build output, `docker compose ps`, PHP/MySQL container logs if relevant, and the successful health response. Do not capture or share the `.env` contents.

---

## H. Phase 6 — Task 4, upload and retrieve the S3 sample from EC2

### Where

EC2 Ubuntu terminal, from `~/task-manager`.

### 1. Confirm the EC2 instance role is active

```bash
aws --version
aws sts get-caller-identity --region eu-west-1
```

The identity should be an assumed role for the EC2 instance, not a personal access key. The EC2 User Data template does not install AWS CLI as part of the core bootstrap; verify AWS CLI v2 is present and install it using the official AWS CLI v2 instructions if it is missing or is not version 2.

### 2. Upload, list, download and compare

Set the exact bucket name created in Phase E:

```bash
AWS_REGION="eu-west-1"
BUCKET_NAME="YOUR_EXACT_TASK4_BUCKET_NAME"

chmod +x storage/*.sh
./storage/upload-download-test.sh "$BUCKET_NAME" "$AWS_REGION"
```

The script uploads `storage/sample-upload.txt` to `assessment/`, lists the object, downloads it into `storage/downloaded/`, and compares the original and downloaded bytes and SHA-256 hashes.

### 3. Verify the IAM scope

The Task 5 CloudFormation stack should have been deployed with `S3BucketName` set to the Task 4 bucket name. That conditionally attaches only the intended `assessment/` list/get/put permissions to the EC2 role. If you accidentally left the parameter blank, update the stack with the bucket name before running the test; do not work around the failure by granting `s3:*`.

**Evidence to save:** successful `aws sts get-caller-identity`, upload output, S3 listing, download output, matching SHA-256 hashes, and bucket security settings.

---

## I. Phase 7 — Task 6: create the GitHub connection and CI/CD pipeline

### Prerequisites

- [ ] GitHub repository exists and contains the project at its root.
- [ ] The EC2/CloudFormation stack from Phase F is deployed in `eu-west-1`.
- [ ] The EC2 instance has the `DeploymentTarget=task-manager-ec2` tag, Docker, Compose and CodeDeploy agent active.
- [ ] `/opt/task-manager/shared/.env` exists on EC2 and is root-owned with mode `0600`.
- [ ] The manual Task 2 containers have been stopped so fixed container names are available to CodeDeploy.

### 1. Create the GitHub connection

In the AWS Console, switch to `eu-west-1` and open Developer Tools → Settings → Connections (or create the GitHub source action through CodePipeline). Create a GitHub connection, authorize/install the AWS GitHub App for the correct repository, and wait until its status is **Available**. Copy the connection ARN. Creating the connection requires an interactive GitHub authorization; CloudFormation cannot complete that authorization by itself.

### 2. Deploy the pipeline stack

Use AWS CloudShell. Upload/extract the latest project ZIP there if it is not already present, then change to `~/task-manager`.

```bash
export AWS_REGION="eu-west-1"
CONNECTION_ARN="YOUR_AVAILABLE_GITHUB_CONNECTION_ARN"
GITHUB_REPOSITORY="YOUR_GITHUB_OWNER/task-manager"
GITHUB_BRANCH="main"

chmod +x infrastructure/cloudformation/deploy-pipeline-stack.sh

./infrastructure/cloudformation/deploy-pipeline-stack.sh \
  task-manager-cicd \
  "$CONNECTION_ARN" \
  "$GITHUB_REPOSITORY" \
  "$GITHUB_BRANCH"
```

This stack creates the CodePipeline artifact bucket (separate from the Task 4 bucket), CodeBuild project, CodeDeploy application/deployment group, service roles, and pipeline.

### 3. Run and verify the pipeline

- [ ] Open CodePipeline in `eu-west-1`.
- [ ] Confirm the Source stage retrieved the `main` branch.
- [ ] Confirm CodeBuild passed PHP lint, Docker build, in-image PHP checks, Apache config validation, and deployment bundle packaging.
- [ ] Confirm CodeDeploy succeeded on the EC2 instance tagged `DeploymentTarget=task-manager-ec2`.
- [ ] Confirm the public website now shows the Task Manager application through Nginx, not only the temporary Task 3 landing page.
- [ ] Confirm the live application health endpoint succeeds:

```bash
curl --fail --silent --show-error http://127.0.0.1/health.php
```

- [ ] Make a small, harmless README or UI change, commit and push it to `main`, and verify that a new pipeline execution is triggered.
- [ ] Check CodeDeploy logs if any lifecycle hook fails. A common intentional failure is a missing runtime `.env` file.

**Evidence to save:** GitHub commit, CodePipeline execution with Source/Build/Deploy successful, CodeBuild logs showing checks, CodeDeploy deployment success, and browser view of the application.

---

## J. Phase 8 — Task 7: install CloudWatch monitoring on EC2

### 1. Install monitoring after the first successful CodeDeploy deployment

This order matters because the health checker needs the deployed `/health.php` endpoint and the Docker containers. On EC2 Ubuntu:

```bash
sudo /opt/task-manager/current/monitoring/install-monitoring.sh
```

### 2. Verify the agent, timer, health endpoint and logs

```bash
sudo /opt/task-manager/current/monitoring/verify-monitoring.sh
sudo systemctl status amazon-cloudwatch-agent --no-pager
sudo systemctl status task-manager-healthcheck.timer --no-pager
curl --fail http://127.0.0.1/health.php
sudo tail -n 30 /var/log/task-manager-healthcheck.log
```

Wait for the CloudWatch metrics and log groups to appear before creating alarms. The monitoring stack uses missing-data treatment that can alert when the health metric stops reporting, so confirm telemetry first.

### 3. Deploy alarms, SNS and dashboard

Switch to AWS CloudShell in `eu-west-1`. Use the EC2 `InstanceId` output from the Task 5 stack:

```bash
export AWS_REGION="eu-west-1"
INSTANCE_ID="i-REPLACE_WITH_REAL_INSTANCE_ID"
ALERT_EMAIL="YOUR_EMAIL_ADDRESS"

chmod +x monitoring/deploy-monitoring-stack.sh

./monitoring/deploy-monitoring-stack.sh \
  task-manager-sre \
  "$INSTANCE_ID" \
  "$ALERT_EMAIL"
```

- [ ] Open the SNS confirmation email and confirm the subscription.
- [ ] Open the CloudWatch dashboard URL from the monitoring stack outputs.
- [ ] Confirm CPU, memory, disk, EC2 status-check, and application-health metrics are visible.
- [ ] Confirm the five alarms exist and are evaluating.
- [ ] Confirm Nginx, Docker/app, Docker/DB, deployment and health-check logs appear under the `/task-manager/` log groups.

**Evidence to save:** CloudWatch dashboard, Alarms page, recent log streams, confirmed SNS subscription, EC2 agent/timer status, and successful app health response.

### 4. Write the incident-response procedure yourself

Savannah specifically says not to delegate the Task 7 incident-response procedure to AI. Use `monitoring/incident-response-worksheet.md` as prompts only. Write your own actual steps for detection/acknowledgement, severity and impact, investigation, safe mitigation or rollback, communication, recovery verification and lessons learned. Use commands you understand. Do not include passwords, access keys, tokens or other secrets.

---

## K. Final assessment documentation and evidence checklist

The original assessment asks for brief documentation of your approach and challenges for each task, AI-use declarations per task, AI reflection answers, and the actual time spent. It specifically asks candidates to write their own approach/challenges, Task 7 incident procedures, and AI reflection.

### Evidence by task

| Task | Evidence to keep |
|---|---|
| 1 — Git | GitHub repo URL, `git log --oneline`, pushed `main` branch, clean `git status` |
| 2 — Docker | Docker build result, `docker compose ps`, container logs if useful, HTTP 200 health response |
| 3 — Cloud | EC2 running, SSH success, security-group rules, Elastic IP, Nginx landing page, `cloud-init` status |
| 4 — S3 | Bucket region, Block Public Access, ownership/encryption settings, IAM policy scope, upload/list/download/hash comparison |
| 5 — IaC | CloudFormation stack CREATE_COMPLETE/UPDATE_COMPLETE, stack resources and outputs, VPC/subnet/route/security group/EC2 |
| 6 — CI/CD | GitHub connection Available, pipeline Source/Build/Deploy stages successful, repeat run after a new push, deployed web app |
| 7 — SRE | Agent and timer active, metrics, log streams, five alarms, dashboard, confirmed SNS subscription, your incident procedure |

### Documentation to complete in your own words

- [ ] For each task, describe what you did, the design choices you made, what worked, and the challenges you personally encountered.
- [ ] State where and how AI helped for each task. Be accurate; the assessment explicitly permits AI for scaffolding Dockerfiles, cloud-init scripts, IaC, pipeline YAML, monitoring configuration and documentation tidy-up.
- [ ] Answer all six AI reflection questions yourself. In particular, be honest about any code or configuration you still struggle to defend.
- [ ] Write the Task 7 incident-response procedure yourself.
- [ ] Record the actual time spent on the assessment; do not round it down.
- [ ] Remove any credentials, `.env` contents, private keys, access tokens, or personally identifying data from screenshots and submitted files.
- [ ] Ensure the assessor can access the GitHub repository if it is private.

### Bonus task

The KVM / hypervisor task is optional. Only attempt it after Tasks 1–7 are working and you have captured their evidence. It requires a suitable Linux host with hardware virtualization support; it is separate from the AWS EC2/Docker deployment.

---

## L. Cleanup after evidence is safely captured

AWS resources can continue to incur charges. Do not delete anything until the evidence and source files you need are saved.

Suggested cleanup order:

1. Delete the **Task 7 monitoring CloudFormation stack** (alarms, SNS topic/subscription and dashboard). The CloudWatch Agent and its log groups are not automatically removed by deleting this stack; uninstall/delete those separately only if you are finished with them.
2. Delete the **Task 6 CI/CD CloudFormation stack**. Its pipeline artifact bucket has a Retain deletion policy; empty it and delete it separately if you no longer need the build artifacts.
3. Delete the **Task 3/5 EC2 CloudFormation stack** last. This removes the EC2 instance and associated VPC resources and releases the Elastic IP created by the stack.
4. Empty and delete the **Task 4 assessment bucket** separately if it is no longer needed. Confirm you have preserved the evidence first.
5. Check EC2, Elastic IPs, EBS volumes, S3 buckets, CloudWatch log groups, alarms, dashboards, SNS subscriptions and CloudFormation stacks to ensure no billable assessment resources remain.

Do not delete a shared bucket or resource that contains files you still need. The Task 4 bucket and Task 6 pipeline artifact bucket are separate.

---

## M. Useful official AWS references

- [AWS CodePipeline — GitHub connections and Region availability](https://docs.aws.amazon.com/codepipeline/latest/userguide/connections-github.html)
- [AWS CodeDeploy — supported operating systems for the agent](https://docs.aws.amazon.com/codedeploy/latest/userguide/codedeploy-agent.html)
- [AWS CodeDeploy — configure EC2 instances for deployments](https://docs.aws.amazon.com/codedeploy/latest/userguide/instances-ec2-configure.html)
- [AWS CloudShell User Guide](https://docs.aws.amazon.com/cloudshell/latest/userguide/welcome.html)
- [AWS CLI v2 installation on Linux](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)

---

## N. Final sign-off checklist

- [ ] One GitHub repository contains the full project and meaningful commit history.
- [ ] Docker image was built and containers ran successfully on EC2.
- [ ] Task 3 web server, SSH, firewall and Elastic IP were verified.
- [ ] Task 4 private S3 upload/download and integrity verification succeeded.
- [ ] Task 5 CloudFormation stack completed successfully and provisioned the infrastructure.
- [ ] Task 6 pipeline completed Source → Build → Deploy successfully at least twice (initial run and a run triggered by a later push).
- [ ] Task 7 CloudWatch metrics, logs, alarms, dashboard and SNS email notification were verified.
- [ ] Incident response and AI reflection were written by you.
- [ ] Per-task documentation, evidence and actual time spent are complete.
- [ ] All costs and cleanup actions have been reviewed.
