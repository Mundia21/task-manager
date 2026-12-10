# Task Manager

A small PHP and MySQL task-management application for the Savannah Informatics DevOps take-home assessment.

## Features

- Create tasks with a title and optional description
- View all tasks and summary counts
- Mark tasks as completed or not completed
- Delete tasks
- Uses PDO prepared statements, HTML output escaping and CSRF tokens
- Includes a database-backed health endpoint at `/health.php`
- Reads database configuration from environment variables

## Requirements

- PHP 8.1 or later
- PHP PDO MySQL extension (`pdo_mysql`)
- MySQL 8.x or a compatible MySQL/MariaDB server

## Run locally with XAMPP

1. Copy the `task-manager` folder into XAMPP's `htdocs` directory.
2. Start Apache and MySQL from the XAMPP Control Panel.
3. Open phpMyAdmin at `http://localhost/phpmyadmin`.
4. Create a database named `task_manager` using `utf8mb4`.
5. Select the `task_manager` database, choose **Import**, and import `database/init.sql`.
6. Open `http://localhost/task-manager/app/` in your browser.

By default, the app uses `127.0.0.1`, port `3306`, database `task_manager`, username `root` and an empty password. These match a typical local XAMPP installation. Change the environment variables or local database configuration if your XAMPP MySQL credentials differ.

## Database environment variables

- `DB_HOST`
- `DB_PORT`
- `DB_NAME`
- `DB_USER`
- `DB_PASSWORD`

The defaults are intended for local development only. Use a dedicated database user and a strong password in shared or deployed environments.

## Health check

Open `/health.php` relative to the app directory. It returns HTTP 200 when the application can connect to MySQL, or HTTP 503 when the database is unavailable.

## Security notes

- Do not commit `.env` files, passwords, SSH private keys or cloud credentials.
- Use a dedicated, least-privilege MySQL account outside a disposable local development environment.
- Keep the database off the public internet.
- Use HTTPS when exposing the application beyond local development.

## Run with Docker Compose

The project includes a Dockerfile and Compose configuration for running the PHP application and MySQL in separate containers.

1. Install Docker Engine and the Docker Compose plugin.
2. From the project root, run `cp .env.example .env`.
3. Edit `.env` and replace `DB_PASSWORD` and `DB_ROOT_PASSWORD` with different strong random passwords. Do not commit `.env`.
4. Run `docker compose config` to validate the Compose configuration.
5. Run `docker compose up --build -d`.
6. Open `http://localhost:8080` and check `http://localhost:8080/health.php`.

The MySQL service is only reachable on the private Compose network. Its data is stored in the `mysql_data` named volume. `docker compose down` stops containers but preserves that data; `docker compose down --volumes` deletes it.

For EC2, keep the application bound to `127.0.0.1:8080` and use host Nginx on public TCP/80 as the reverse proxy. Allow inbound TCP/80 in the instance security group, restrict SSH to your own IP, and do not expose TCP/3306 or TCP/8080. See [`docs/task-2-containerization.md`](docs/task-2-containerization.md) for the full instructions and verification commands.

## Task 3 — EC2 cloud infrastructure preparation

The EC2 bootstrap script and deployment checklist are in:

- `infrastructure/ec2/user-data.sh`
- `infrastructure/ec2/verify-task-3.sh`
- `docs/task-3-ec2-deployment.md`

These prepare the Ubuntu EC2 user-data and verification steps. Actual AWS deployment, security-group setup, Elastic IP association, SSH access, and browser testing still need to be completed in an AWS account.

## Task 4 — S3 cloud storage preparation

The S3 bucket setup script, least-privilege EC2 role policy template, sample object, upload/download verification script, and deployment instructions are in:

- `storage/create-bucket.sh`
- `storage/upload-download-test.sh`
- `storage/sample-upload.txt`
- `storage/iam/ec2-s3-access-policy.template.json`
- `docs/task-4-s3-storage.md`

These prepare the Task 4 workflow. The bucket creation, IAM role attachment, and live transfer verification still require an AWS account and must be completed before claiming Task 4 is deployed and tested.

## Task 5 — Infrastructure as Code

The CloudFormation template provisions the Task 3 EC2 server and supporting VPC, public subnet, internet gateway, routing, security group, Elastic IP, and EC2 instance profile:

- `infrastructure/cloudformation/task-manager-stack.yaml`
- `infrastructure/cloudformation/deploy-stack.sh`
- `docs/task-5-cloudformation.md`

Use this CloudFormation stack as the single source of truth for the Task 3 EC2 environment. Do not separately launch a second EC2 instance for Task 3 if you deploy this stack. Live stack creation and verification still require AWS account access.


## Task 6 — CI/CD with GitHub and AWS

The CI/CD preparation adds a GitHub CodeConnections source, CodePipeline, CodeBuild validation, an S3 artifact bucket, and CodeDeploy EC2 in-place deployment:

- `buildspec.yml` — PHP/Docker/Apache checks and a tested Docker image artifact.
- `appspec.yml` and `scripts/` — CodeDeploy lifecycle hooks for deploy and health validation.
- `nginx/task-manager-proxy.conf` — public Nginx reverse proxy to the app container.
- `infrastructure/cloudformation/task-manager-pipeline.yaml` — pipeline, build, deploy, IAM and artifact-storage resources.
- `infrastructure/cloudformation/deploy-pipeline-stack.sh` — pipeline stack deployment helper.
- `docs/task-6-cicd.md` — setup, deployment, verification and troubleshooting guide.

Use the updated Task 5 CloudFormation template before Task 6: it installs Docker, Compose and the CodeDeploy agent, adds the `DeploymentTarget=task-manager-ec2` tag, and scopes EC2 S3 read access to the CodeDeploy resource-kit and pipeline artifact buckets. Create the first runtime file at `/opt/task-manager/shared/.env` on EC2; it must stay out of GitHub and pipeline artifacts.

**Region note:** AWS currently does not support the GitHub CodeConnections source action in `af-south-1` (Cape Town). Use a supported Region such as `eu-west-1` for the EC2 stack, S3 buckets, GitHub connection and pipeline. Actual GitHub authorization and AWS deployments remain pending until those accounts are available.

## Master execution checklist

For the recommended end-to-end run order, terminal locations, deployment commands, verification steps, evidence list, and cleanup order, see [`docs/master-execution-checklist.md`](docs/master-execution-checklist.md). Use the latest combined project bundle and follow that checklist rather than mixing older task ZIPs.

## Task 7 — SRE monitoring and alerting

The Task 7 preparation adds AWS CloudWatch monitoring for EC2, the PHP application and MySQL health endpoint:

- `monitoring/amazon-cloudwatch-agent.json` — host memory/disk metrics and log collection with 14-day retention.
- `monitoring/install-monitoring.sh` — installs/configures the CloudWatch Agent and scheduled application health publisher on EC2.
- `monitoring/task-manager-healthcheck.sh` plus the systemd service/timer — publishes an application/database health metric every minute.
- `monitoring/task-manager-monitoring-stack.yaml` — creates CloudWatch alarms, SNS email notifications and a CloudWatch dashboard.
- `monitoring/deploy-monitoring-stack.sh` — creates or updates the monitoring stack from CloudShell.
- `monitoring/verify-monitoring.sh` — local EC2 verification.
- `monitoring/incident-response-worksheet.md` — prompts for the candidate to write their own incident-response procedure.
- `docs/task-7-sre-monitoring.md` — full deployment and verification guide.

The updated Task 5 CloudFormation template adds scoped IAM permissions for the `CWAgent` and `TaskManager/Application` metric namespaces and `/task-manager/` CloudWatch Logs groups. The CodeBuild artifact now includes the `monitoring/` directory so CodeDeploy can place it under `/opt/task-manager/current/monitoring/`.

Install the agent only after the first successful application deployment. Verify that metrics and logs are flowing before creating the alarm stack, because its missing-data alarms assume telemetry has started. The candidate must write the incident-response procedures and AI reflection answers themselves, as required by the assessment.
