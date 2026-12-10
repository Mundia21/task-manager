# Task 7 — Site Reliability Engineering and Monitoring

## Assessment objective

Task 7 asks for monitoring of the deployed web application, alerts for critical metrics, and basic incident-response procedures. This implementation uses AWS-native Amazon CloudWatch for metrics, logs, dashboards, and alarms, with Amazon SNS for email notifications. Prometheus and Grafana are examples in the assessment, not mandatory tools.

**Important assessment requirement:** Write the incident-response procedures yourself. The worksheet in `monitoring/incident-response-worksheet.md` is only a set of prompts; it is deliberately not a completed procedure. Also write your AI reflection answers yourself.

## 1. Monitoring design

| Signal | Source | What it tells us |
|---|---|---|
| EC2 CPU utilization | EC2 basic CloudWatch metrics | Whether the host is CPU constrained |
| EC2 status checks | EC2 basic CloudWatch metrics | Whether the instance or its underlying host is failing health checks |
| Memory utilization | CloudWatch Agent (`CWAgent`) | Whether the host is running short of memory |
| Root filesystem usage | CloudWatch Agent (`CWAgent`) | Whether the host disk is approaching capacity |
| Application + database health | `app/health.php`, published every minute as `TaskManager/Application:HealthStatus` | Whether PHP can answer the health request and execute a MySQL query |
| Host/application logs | CloudWatch Agent → CloudWatch Logs | Nginx, system, Docker, bootstrap, deployment, health-check and agent diagnostics |

The health endpoint already returns HTTP 200 with `status=ok` only when its database query succeeds. The scheduled health-check service publishes `HealthStatus=1` when healthy and `HealthStatus=0` when unhealthy.

## 2. Files added

- `monitoring/amazon-cloudwatch-agent.json` — collects memory and root disk metrics every 60 seconds and forwards selected log files to CloudWatch Logs. Log groups use 14-day retention.
- `monitoring/install-monitoring.sh` — installs the CloudWatch Agent on Ubuntu, installs the health-check systemd service/timer, and starts the agent.
- `monitoring/task-manager-healthcheck.sh` — checks `http://127.0.0.1/health.php` and publishes the custom application-health metric using EC2 instance-role credentials.
- `monitoring/task-manager-healthcheck.service` and `.timer` — run the health check periodically through systemd.
- `monitoring/task-manager-app-logs.service` and `task-manager-db-logs.service` — forward the named Docker container logs into the systemd journal so the CloudWatch Agent can collect them separately.
- `monitoring/verify-monitoring.sh` — checks the local agent, timer, health endpoint and logs on EC2.
- `monitoring/task-manager-monitoring-stack.yaml` — creates CloudWatch alarms, an SNS topic/subscription, and a dashboard.
- `monitoring/deploy-monitoring-stack.sh` — validates and creates/updates the monitoring CloudFormation stack.
- `monitoring/incident-response-worksheet.md` — blank prompts for you to write your own incident procedure.

The updated Task 5 CloudFormation template also grants the EC2 role permission to publish only the `CWAgent` and `TaskManager/Application` metric namespaces, and to create/write log groups under `/task-manager/`. It also permits the CloudWatch Agent's read-only `logs:DescribeLogGroups` call across the account because that API action does not support resource-level restriction. This is otherwise a custom scoped policy rather than attaching broad account-wide write permissions to the instance.

## 3. Alarm policy

| Alarm | Trigger | Evaluation | Why it matters |
|---|---|---|---|
| CPU high | CPU utilization ≥ 80% | 2 of 3 five-minute periods | Sustained compute pressure |
| EC2 status check failed | `StatusCheckFailed` > 0 | 2 consecutive one-minute periods | Instance or AWS host health issue |
| Memory high | Memory used ≥ 85% | 3 of 5 one-minute periods | Risk of swapping or out-of-memory failure |
| Disk high | Root filesystem used ≥ 85% | 3 of 5 one-minute periods | Risk of writes failing or Docker/MySQL becoming unhealthy |
| Application health failed | `HealthStatus` < 1 | 2 consecutive one-minute periods | PHP app or MySQL health endpoint failed; missing telemetry is also treated as a problem |

Thresholds are starting values for this small assessment workload. They should be reviewed against observed behaviour, not treated as universal production thresholds. Alarms notify the SNS topic on ALARM and OK transitions.

## 4. Deployment order

Use the same AWS Region as the EC2, S3 and CodePipeline resources. The previous Task 6 setup selected `eu-west-1` because the GitHub CodeConnections source action was unavailable in `af-south-1` at the time it was checked. Keep every regional resource in that same Region.

### Step A — Apply the updated EC2 IAM policy

The updated `infrastructure/cloudformation/task-manager-stack.yaml` adds the CloudWatch Agent and application-health permissions to the EC2 role. If you have not launched the Task 5 stack yet, use this updated template when creating it.

If the Task 5 stack already exists, update it using the deployment helper in the project root. Run this in AWS CloudShell after uploading/unzipping the project or cloning the repository:

```bash
export AWS_REGION="eu-west-1"
SSH_CIDR="YOUR_PUBLIC_IP/32"
KEY_PAIR_NAME="YOUR_EXISTING_EC2_KEY_PAIR"
S3_BUCKET_NAME="YOUR_TASK4_BUCKET_NAME"  # Optional; omit the fourth argument if not using it.

./infrastructure/cloudformation/deploy-stack.sh \
  task-manager-assessment "$SSH_CIDR" "$KEY_PAIR_NAME" "$S3_BUCKET_NAME"
```

The helper validates the template and creates the stack if it does not exist, or updates the existing stack. For an existing stack, supply the same key pair and SSH CIDR values used previously. Keep the EC2 role scoped to the Task Manager metric namespaces and `/task-manager/` log groups.

### Step B — Deploy the latest Task 6 application revision

Commit and push the updated project to GitHub, then allow CodePipeline to run. The updated `buildspec.yml` now includes the `monitoring/` directory in the CodeDeploy revision bundle. Wait for CodeDeploy to report a successful deployment before installing the monitoring health check, because the health check endpoint will not be ready before the app is deployed.

### Step C — Install the agent on EC2

Connect to EC2 over SSH. Run these commands in the **EC2 Ubuntu terminal**, not CloudShell:

```bash
sudo /opt/task-manager/current/monitoring/install-monitoring.sh
```

The installer chooses the correct Ubuntu package for `amd64` or `arm64`, installs the CloudWatch Agent, writes its JSON configuration, installs the systemd timer, and starts both services. It uses the EC2 instance role; do not create or paste access keys on the server.

Check the result:

```bash
sudo /opt/task-manager/current/monitoring/verify-monitoring.sh
```

Wait until `CWAgent` metrics, `TaskManager/Application:HealthStatus`, and the `/task-manager/` log groups appear in CloudWatch. The monitoring stack's missing-data alarm settings assume the metrics have started publishing, so do not create the alarms before verifying telemetry.

### Step D — Create CloudWatch alarms, SNS and dashboard

Use AWS CloudShell (or another authenticated AWS CLI terminal) in the same Region. Upload/unzip the project there or clone the GitHub repository first so the template and script are available. Get the EC2 instance ID from the Task 5 CloudFormation stack Outputs tab.

```bash
export AWS_REGION="eu-west-1"
INSTANCE_ID="i-0123456789abcdef0"
ALERT_EMAIL="you@example.com"

./monitoring/deploy-monitoring-stack.sh \
  task-manager-sre "$INSTANCE_ID" "$ALERT_EMAIL"
```

Replace the example instance ID and email. The email parameter is optional, but without an email subscription you will not receive email notifications. If you supply an email address, open the SNS subscription confirmation message and confirm it. Until confirmation, SNS will not deliver alerts to that address.

## 5. Verification commands

### On EC2 (Ubuntu terminal)

```bash
sudo systemctl status amazon-cloudwatch-agent --no-pager
sudo systemctl status task-manager-healthcheck.timer --no-pager
curl --fail http://127.0.0.1/health.php
sudo tail -n 30 /var/log/task-manager-healthcheck.log
```

Expected health endpoint response when healthy:

```json
{"status":"ok","application":"task-manager","database":"connected"}
```

### In AWS CloudShell

```bash
aws cloudwatch list-metrics \
  --namespace TaskManager/Application \
  --metric-name HealthStatus \
  --region "$AWS_REGION"

aws cloudwatch list-metrics \
  --namespace CWAgent \
  --region "$AWS_REGION"

aws cloudwatch describe-alarms \
  --alarm-name-prefix task-manager-sre \
  --region "$AWS_REGION"

aws logs describe-log-groups \
  --log-group-name-prefix /task-manager/ \
  --region "$AWS_REGION"
```

You can follow a log group from CloudShell, for example:

```bash
aws logs tail /task-manager/nginx/error --follow --region "$AWS_REGION"
```

In the AWS Console, open CloudWatch in the same Region and review **Dashboards**, **Alarms**, **Metrics**, and **Logs**. The CloudFormation outputs include the dashboard name and URL.

## 6. Incident-response procedure — you must write this yourself

Savannah explicitly asks candidates to write their own incident-response procedures. Use `monitoring/incident-response-worksheet.md` to organise your thinking, but fill in the actual steps, owners, commands, escalation contacts and decision criteria in your own words. Do not submit the blank worksheet as a completed procedure.

At minimum, your procedure should explain how you would:

1. Identify and acknowledge an alert, including how you determine its severity and customer impact.
2. Investigate the relevant alarm, dashboard, CloudWatch log groups and application/database health endpoint.
3. Decide on a safe mitigation or rollback, and who has authority to perform it.
4. Communicate status and keep a timestamped incident record.
5. Verify recovery and document follow-up actions to reduce recurrence.

Use the actual commands and architecture you understand. Do not include credentials, passwords or secret values in the procedure.

## 7. Evidence to capture for the assessment

- CloudWatch dashboard showing CPU, memory, root disk, status-check and application-health metrics.
- CloudWatch Alarms page showing all five alarms and their current states.
- CloudWatch Logs showing recent Nginx, Docker, deployment and health-check entries.
- SNS subscription marked confirmed (hide the email address in screenshots if preferred).
- EC2 terminal output showing the agent and health-check timer active, plus HTTP 200 from `/health.php`.
- Your own incident-response procedure, written and reviewed by you.

## 8. Cost and operational notes

CloudWatch custom metrics, log ingestion, log storage, dashboards and alarm usage can incur charges. This project uses 60-second collection for memory and disk and 14-day log retention as a bounded assessment configuration. Check current pricing for the selected Region and delete the assessment monitoring stack and other resources when no longer needed. Deleting the monitoring stack does not automatically uninstall the agent from EC2 or remove log groups created by the agent; clean those up deliberately if you are finished.

## 9. What is and is not verified yet

The files can be checked locally for JSON syntax, shell syntax and YAML structure. The actual CloudWatch Agent installation, metric publishing, log ingestion, alarm state changes, SNS email delivery and dashboard rendering can only be verified after deployment in your AWS account.
