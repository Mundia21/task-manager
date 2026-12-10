#!/bin/bash
# EC2 user-data bootstrap for Task 3.
# Target: Ubuntu Server 24.04 LTS.
# Runs as root once on the instance's first boot.
set -Eeuo pipefail

LOG_FILE="/var/log/task-manager-ec2-bootstrap.log"
exec > >(tee -a "${LOG_FILE}") 2>&1

trap 'status=$?; echo "ERROR: bootstrap failed on line ${LINENO} (exit ${status})."; exit "${status}"' ERR

echo "Starting Task Manager EC2 bootstrap: $(date --utc --iso-8601=seconds)"

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install --yes nginx curl docker.io docker-compose-v2 wget

# Create a small custom landing page to prove that the instance web server works.
install -d -o root -g root -m 0755 /var/www/task-manager
cat > /var/www/task-manager/index.html <<'HTML'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="description" content="Task Manager EC2 web server bootstrap status">
  <title>Task Manager | EC2 Deployment</title>
  <style>
    :root { color-scheme: light; font-family: system-ui, -apple-system, sans-serif; }
    body { margin: 0; min-height: 100vh; display: grid; place-items: center; background: #f3f6fb; color: #172033; }
    main { width: min(680px, calc(100% - 40px)); box-sizing: border-box; padding: 40px; background: white; border: 1px solid #dce3ed; border-radius: 18px; box-shadow: 0 14px 40px rgba(25, 45, 75, .08); }
    .status { display: inline-block; padding: 6px 12px; border-radius: 999px; background: #e7f7ed; color: #176b37; font-size: .85rem; font-weight: 700; }
    h1 { margin: 22px 0 12px; font-size: clamp(1.8rem, 5vw, 2.5rem); }
    p { line-height: 1.65; color: #536176; }
    .details { margin-top: 28px; padding: 16px 18px; background: #f6f8fb; border-radius: 12px; }
    .details p { margin: 6px 0; font-size: .95rem; }
    code { color: #172033; }
  </style>
</head>
<body>
  <main>
    <span class="status">Web server online</span>
    <h1>Task Manager deployment host</h1>
    <p>Nginx has been installed and started successfully on this Ubuntu EC2 instance using EC2 user data.</p>
    <div class="details">
      <p><strong>Assessment:</strong> DevOps Engineer Take-Home — Task 3</p>
      <p><strong>Web server:</strong> Nginx</p>
      <p><strong>Next step:</strong> Deploy the Task Manager application behind Nginx.</p>
    </div>
  </main>
</body>
</html>
HTML

chown -R root:root /var/www/task-manager
find /var/www/task-manager -type d -exec chmod 0755 {} \;
find /var/www/task-manager -type f -exec chmod 0644 {} \;

# Replace the default Nginx site with the custom Task Manager landing page.
cat > /etc/nginx/sites-available/task-manager <<'NGINX'
server {
    listen 80 default_server;
    listen [::]:80 default_server;

    server_name _;
    root /var/www/task-manager;
    index index.html;

    server_tokens off;

    add_header X-Content-Type-Options "nosniff" always;
    add_header X-Frame-Options "DENY" always;
    add_header Referrer-Policy "no-referrer" always;

    location / {
        try_files $uri $uri/ =404;
    }

    location ~ /\. {
        deny all;
    }
}
NGINX

rm -f /etc/nginx/sites-enabled/default
ln -sfn /etc/nginx/sites-available/task-manager /etc/nginx/sites-enabled/task-manager

nginx -t
systemctl enable nginx
systemctl restart nginx

# Prepare the EC2 host for Docker Compose deployments.
systemctl enable --now docker
usermod -aG docker ubuntu || true
docker compose version

# Install the current CodeDeploy agent (v2) for EC2 in-place deployments.
IMDS_TOKEN="$(curl --fail --silent --show-error --request PUT \
  --header 'X-aws-ec2-metadata-token-ttl-seconds: 21600' \
  http://169.254.169.254/latest/api/token)"
AWS_REGION="$(curl --fail --silent --show-error \
  --header "X-aws-ec2-metadata-token: ${IMDS_TOKEN}" \
  http://169.254.169.254/latest/meta-data/placement/region)"
wget --quiet --output-document=/tmp/codedeploy-install \
  "https://aws-codedeploy-${AWS_REGION}.s3.${AWS_REGION}.amazonaws.com/latestv2/install"
chmod +x /tmp/codedeploy-install
/tmp/codedeploy-install auto
systemctl enable codedeploy-agent
systemctl restart codedeploy-agent
systemctl is-active --quiet codedeploy-agent

# Confirm that Nginx responds locally before cloud-init finishes.
curl --fail --silent --show-error http://127.0.0.1/ >/dev/null

echo "Task Manager EC2 bootstrap completed successfully: $(date --utc --iso-8601=seconds)"
