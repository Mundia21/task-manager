# Task 6 — CI/CD pipeline with AWS integration

## Objective

Automate the delivery of the Task Manager PHP/MySQL application from GitHub to the EC2 instance provisioned by the Task 3/5 CloudFormation stack. The pipeline uses AWS CodePipeline, CodeBuild, CodeDeploy, and Amazon S3 for pipeline artifacts.

## Architecture

```text
GitHub (main branch)
       |
       | AWS CodeConnections / GitHub App
       v
AWS CodePipeline — Source stage
       |
       | SourceArtifact
       v
AWS CodeBuild — Build stage
  - PHP 8.3 syntax checks
  - Docker image build
  - PHP checks inside the built image
  - Apache configuration test
  - docker save of the tested image
       |
       | BuildArtifact (deployment revision)
       v
Private S3 pipeline artifact bucket
       |
       v
AWS CodeDeploy — EC2 in-place deployment
  - BeforeInstall: verify host prerequisites and external .env
  - AfterInstall: load tested image, start Compose services, switch Nginx to reverse proxy
  - ValidateService: call /health.php and require database connectivity
       |
       v
EC2 Ubuntu — Docker Compose (PHP app + MySQL) behind Nginx
```

The Task 6 CloudFormation template creates a separate, private S3 bucket for CodePipeline artifacts. This is distinct from the Task 4 S3 exercise bucket, which stores the sample upload/download object.

## Important AWS Region choice

For a GitHub source action using AWS CodeConnections, do **not** use `af-south-1` (Africa/Cape Town): AWS currently lists that Region as unsupported for CodeConnections source actions. Use a supported Region such as `eu-west-1` (Europe/Ireland) for the EC2 stack, S3 buckets, CodePipeline, CodeBuild, CodeDeploy, key pair, and GitHub connection. Keep these resources in the same Region for this assessment. See the AWS CodePipeline GitHub connection documentation:

- https://docs.aws.amazon.com/codepipeline/latest/userguide/connections-github.html
- https://docs.aws.amazon.com/codepipeline/latest/userguide/action-reference-CodestarConnectionSource.html

Because the AWS account is not available yet, choose `eu-west-1` when you eventually deploy the updated Task 5 CloudFormation stack. Do not deploy the earlier `af-south-1` example and then expect the GitHub connection source action to work there.

## Files added for Task 6

- `buildspec.yml` — PHP lint, Docker build, in-image PHP lint, Apache config validation, and preparation of the deployment artifact.
- `appspec.yml` — CodeDeploy EC2/On-Premises revision manifest.
- `scripts/before_install.sh` — verifies Docker/Compose and the separately managed runtime environment file.
- `scripts/deploy.sh` — loads the exact Docker image produced by CodeBuild, runs Compose without rebuilding, and configures Nginx as the reverse proxy.
- `scripts/validate.sh` — checks that the public Nginx route returns a healthy application/database response.
- `nginx/task-manager-proxy.conf` — Nginx reverse proxy to the app on `127.0.0.1:8080`.
- `infrastructure/cloudformation/task-manager-pipeline.yaml` — S3 artifact bucket, IAM roles, CodeBuild project, CodeDeploy application/deployment group, and CodePipeline.
- `infrastructure/cloudformation/deploy-pipeline-stack.sh` — validates and deploys the Task 6 CloudFormation stack.

The Task 5 template is also updated so that its EC2 instance installs Docker Engine, the Docker Compose plugin and the CodeDeploy agent, receives the deployment-target tag, and can read its regional CodeDeploy agent files and pipeline artifacts from S3. Use this updated Task 5 template when you provision the EC2 host.

## Prerequisites

1. A GitHub repository must exist and contain the project root (the directory with `Dockerfile`, `compose.yaml`, `buildspec.yml`, and `appspec.yml`). The intended pipeline branch is `main`.
2. The Task 3/5 EC2 stack must be deployed in the same supported Region using the updated `infrastructure/cloudformation/task-manager-stack.yaml` template. The EC2 instance must have the `DeploymentTarget=task-manager-ec2` tag, Docker, Docker Compose, and the CodeDeploy agent installed.
3. Create an EC2 key pair in that Region and keep its private key securely on your computer. Do not commit it to GitHub.
4. Create the first runtime `.env` file on EC2 as described below. The file is kept outside the CodeDeploy application directory and is never part of the GitHub source or pipeline artifact.
5. The AWS identity deploying the CloudFormation templates needs permissions to create the required IAM, CodePipeline, CodeBuild, CodeDeploy, S3, and EC2 resources.

## One-time GitHub connection setup

A GitHub repository is required before creating the connection. In the AWS Console, in the chosen Region:

1. Open Developer Tools / Settings / Connections (or create a pipeline and choose GitHub via GitHub App as the source provider).
2. Choose **Create connection** and select GitHub.
3. Install/authorize the AWS Connector for GitHub App.
4. Grant access to only the assessment repository where possible.
5. Finish the connection and wait until its status is **Available**.
6. Copy the connection ARN. The pipeline template needs this ARN, repository owner/name, and branch.

The GitHub App connection setup requires an interactive authorization in GitHub. CloudFormation cannot complete that authorization step by itself.

## One-time EC2 runtime environment setup

Before the first pipeline run, SSH to the EC2 instance and create a persistent runtime environment file outside the app directory:

```bash
sudo install -d -o root -g root -m 0750 /opt/task-manager/shared
sudo nano /opt/task-manager/shared/.env
```

Enter values like these, replacing both example passwords with different strong random values:

```dotenv
DB_NAME=task_manager
DB_USER=task_manager_app
DB_PASSWORD=REPLACE_WITH_A_LONG_RANDOM_PASSWORD
DB_ROOT_PASSWORD=REPLACE_WITH_A_DIFFERENT_LONG_RANDOM_PASSWORD
APP_PORT=8080
```

Protect it:

```bash
sudo chown root:root /opt/task-manager/shared/.env
sudo chmod 0600 /opt/task-manager/shared/.env
```

Generate two different passwords with `openssl rand -hex 32`. Do not paste real secrets into AI tools, GitHub, buildspec files, or pipeline parameters. Do not store the `.env` file in the deployment bundle.

The first CodeDeploy hook fails intentionally if this file is missing, so the pipeline does not start the app with placeholder credentials.

## Deploy the Task 6 pipeline stack

Use AWS CloudShell in `eu-west-1`, or another terminal with AWS CLI credentials that can deploy the stack. Upload/clone the project into CloudShell and change to the project root.

Set the Region and supply your actual connection and repository details:

```bash
export AWS_REGION="eu-west-1"

CONNECTION_ARN="arn:aws:codeconnections:eu-west-1:123456789012:connection/REPLACE_WITH_CONNECTION_ID"
GITHUB_REPOSITORY="YOUR_GITHUB_OWNER/task-manager"
GITHUB_BRANCH="main"
```

The connection ARN above is only an example shape. Copy the real ARN from the Connections console. The repository value must match the actual owner/repository, including case.

Deploy:

```bash
chmod +x infrastructure/cloudformation/deploy-pipeline-stack.sh

./infrastructure/cloudformation/deploy-pipeline-stack.sh \
  task-manager-cicd \
  "$CONNECTION_ARN" \
  "$GITHUB_REPOSITORY" \
  "$GITHUB_BRANCH"
```

The helper checks the active AWS identity, validates the template and uses CloudFormation to create/update the S3 artifact bucket, CodeBuild project, CodeDeploy resources and CodePipeline. It prints stack outputs when complete.

The pipeline source action uses the `CodeStarSourceConnection` provider backed by CodeConnections. The CodeBuild project uses the managed Amazon Linux 2023 standard 5.0 image with PHP 8.3 selected in `buildspec.yml`. Docker privileged mode is enabled because the build stage builds a Docker image.

## What each stage does

### Source — GitHub

A commit pushed to the configured branch is detected through the GitHub App connection and supplied as `SourceArtifact`.

### Build — CodeBuild

`buildspec.yml`:

- selects PHP 8.3;
- runs `php -l` against the PHP source files;
- fails if a `.env` file is present in the repository;
- builds `task-manager:assessment` from the Dockerfile;
- runs PHP syntax checks inside the resulting image;
- validates Apache configuration with `apache2ctl configtest`;
- saves the already-tested image to `task-manager-image.tar`;
- packages the image, app source, database initialization script, Compose file, AppSpec file, deployment hooks, and Nginx proxy config as `BuildArtifact`.

This keeps the tested image immutable across the build/deploy handoff: CodeDeploy loads the image saved by CodeBuild instead of rebuilding a possibly different image on EC2.

### Deploy — CodeDeploy

The deployment group targets the EC2 instance tagged `DeploymentTarget=task-manager-ec2`. The AppSpec file runs these hooks:

- `BeforeInstall`: checks Docker, Compose, and the external runtime `.env` file.
- `AfterInstall`: loads the image built by CodeBuild, validates Compose configuration, starts/updates the app and MySQL containers, then changes Nginx from the Task 3 placeholder page to the application reverse proxy.
- `ValidateService`: requests `http://127.0.0.1/health.php` through Nginx and requires the JSON response to report database connectivity.

Automatic rollback is enabled for a failed CodeDeploy deployment. The MySQL named volume `mysql_data` is retained by Compose; the deploy script deliberately does not run `docker compose down --volumes`.

## Verification after the first successful run

In the CodePipeline console, confirm the Source, Build, and Deploy stages succeeded. Open the CodeBuild logs and inspect PHP/Docker/Apache checks. Open CodeDeploy and confirm the deployment status is **Succeeded**.

On EC2:

```bash
sudo systemctl status codedeploy-agent --no-pager
sudo docker compose --env-file /opt/task-manager/shared/.env \
  -f /opt/task-manager/current/compose.yaml ps
curl --fail http://127.0.0.1/health.php
```

From your browser, visit the Task 5 CloudFormation `WebsiteUrl` / Elastic IP output. The task manager should load instead of the placeholder page. Make a small harmless code change, commit and push it to the configured GitHub branch, then show that a new pipeline execution occurs.

## Troubleshooting

- **Source action cannot use connection:** confirm the connection is `Available`, the repository was granted to the GitHub App, and the pipeline is in a supported Region such as `eu-west-1`.
- **Build fails at Docker commands:** confirm CodeBuild `PrivilegedMode` remains enabled and inspect the CloudWatch log group created by the stack.
- **Deployment has no matching instance:** confirm the EC2 instance has tag `DeploymentTarget=task-manager-ec2` and the deployment group uses the same exact key/value.
- **CodeDeploy agent is offline:** check `sudo systemctl status codedeploy-agent`, `/var/log/aws/codedeploy-agent/codedeploy-agent.log`, the instance profile's S3 read permissions, and outbound HTTPS access.
- **BeforeInstall reports missing `.env`:** create `/opt/task-manager/shared/.env` on EC2 and ensure it contains the five required variables.
- **Health validation fails:** inspect `docker compose ... ps`, app/db container logs, `/var/log/task-manager-deploy.log`, `/var/log/nginx/error.log`, and `/var/log/aws/codedeploy-agent/`.

## Cleanup and cost notes

CodePipeline, CodeBuild runs, CodeDeploy, the S3 artifact bucket, EC2, EBS and the Elastic IP can incur charges. Stop using the pipeline when the assessment is complete. Delete the Task 6 CloudFormation stack only after you no longer need the pipeline and deployment resources. The artifact bucket has a `Retain` deletion policy to avoid automatic deletion of stored artifacts; empty its object versions and remove it separately if you want to remove all storage charges. Keep the Task 5 EC2 stack while later tasks (especially Task 7) still depend on it.

## Evidence checklist

- [ ] GitHub repository URL and configured branch.
- [ ] GitHub connection status is Available.
- [ ] CodePipeline execution shows Source, Build, and Deploy as Succeeded.
- [ ] CodeBuild logs show PHP lint, Docker image build, in-image lint, and Apache config test passing.
- [ ] CodeDeploy deployment shows Succeeded for the EC2 deployment group.
- [ ] EC2 has the deployment-target tag and CodeDeploy agent running.
- [ ] Browser shows the deployed Task Manager at the EC2 Elastic IP.
- [ ] `/health.php` returns `status=ok` and `database=connected`.
- [ ] A second GitHub push triggers another successful execution.

## AI-use declaration prompt for the candidate

Record accurately that AI assistance was used to draft/review the CodeBuild buildspec, CodeDeploy AppSpec and hook scripts, CloudFormation pipeline resources, IAM policies, and deployment runbook. Explain the source/build/deploy stages, why the EC2 role reads only the required artifacts, why `.env` is outside Git, how the persistent MySQL volume behaves, and what the rollback setting does. Write your own account of the decisions and challenges you actually encountered.

## Status before AWS access

The pipeline template, buildspec, AppSpec, deployment hooks, and instructions are prepared and locally inspected. No GitHub repository, GitHub connection, CodePipeline, CodeBuild execution, CodeDeploy deployment, or AWS resource has been created or run yet. Those live steps require your GitHub and AWS accounts.
