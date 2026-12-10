# Task 3 — Cloud infrastructure on AWS EC2

## Objective and design

This task uses an Ubuntu Server 24.04 LTS EC2 instance. The instance is reachable by SSH for administration and serves a customized Task Manager landing page through Nginx over HTTP. An EC2 security group provides the network firewall rules. An Elastic IP address provides a stable public IPv4 address.

The supplied `infrastructure/ec2/user-data.sh` is the EC2 user-data bootstrap script. It updates APT metadata, installs Nginx and curl, writes the customized landing page, configures the Nginx virtual host, enables Nginx at boot, and checks the local HTTP response. EC2 runs Linux user-data scripts as root on first boot, so the script intentionally does not use `sudo`.

The script is for Ubuntu Server 24.04 LTS. It is not an Amazon Linux script.

## 1. Launch configuration

In the AWS Console, open **EC2 → Instances → Launch instances** and use the following choices:

- **Name:** `task-manager-devops-assessment`
- **AMI:** Ubuntu Server 24.04 LTS (64-bit x86)
- **Instance type:** `t3.small` as a practical starting point for a small PHP/MySQL Docker assessment. Check the price in your selected AWS Region before launching; a smaller or larger type may be appropriate depending on your account and usage.
- **Key pair:** Create or select a key pair and download its private `.pem` file. Store it securely; do not commit it to GitHub or upload it to an AI tool.
- **Network:** Select a VPC and a public subnet with a route to an Internet Gateway. Enable public IPv4 assignment for initial access. An Elastic IP will be associated after the instance is running.
- **Storage:** Use an appropriately sized gp3 EBS root volume; 20 GiB is a reasonable starting point for this assessment.
- **Advanced details → User data:** Paste the complete contents of `infrastructure/ec2/user-data.sh`.

The AWS console accepts plain-text user data and handles the required encoding. EC2 user data has a 16 KB raw-data limit. The script is designed to run during the first boot only. Allow a few minutes for package installation and Nginx configuration to finish.

## 2. Security group / firewall rules

Create or select a security group attached to this instance. Configure these **inbound** rules:

| Type | Protocol | Port | Source | Reason |
|---|---|---:|---|---|
| SSH | TCP | 22 | Your current public IPv4 address `/32` | Administrative access from your computer only |
| HTTP | TCP | 80 | `0.0.0.0/0` | Public access to the assessment landing page |

Do not add a public inbound rule for MySQL port `3306`. Do not set SSH source to `0.0.0.0/0`. If you later enable IPv6, add corresponding IPv6 rules intentionally rather than assuming the IPv4 rules cover it.

For initial provisioning, the default outbound allow-all rule can remain so APT can download packages. Review and tighten outbound access only when you understand all required destinations.

The AWS security group is the network firewall for this task; this bootstrap script does not enable UFW. If your public IP changes, update the SSH source CIDR in the security group before reconnecting.

## 3. Associate a static public IP (Elastic IP)

After the instance has launched:

1. Open **EC2 → Network & Security → Elastic IPs**.
2. Choose **Allocate Elastic IP address**.
3. Select the new address, then choose **Actions → Associate Elastic IP address**.
4. Set resource type to **Instance**, select `task-manager-devops-assessment`, and associate it.
5. Record the Elastic IP for testing and evidence.

The Elastic IP must be in the same AWS Region/network border group as the resource. It also requires the instance to have internet connectivity through a public subnet and Internet Gateway. AWS charges for Elastic IP addresses, including allocated addresses that are idle, so release the address when you no longer need it.

## 4. Connect to the instance from Windows

From Windows PowerShell or a terminal with OpenSSH installed, change to the folder containing your private key and run:

```powershell
ssh -i .\task-manager-key.pem ubuntu@YOUR_ELASTIC_IP
```

Replace `task-manager-key.pem` and `YOUR_ELASTIC_IP` with your actual key filename and Elastic IP. The default username for the Ubuntu AMI is `ubuntu`.

If SSH reports that the private key permissions are too open, restrict access to the key file in Windows file properties or use an appropriately secured SSH client. Never share the private key.

## 5. Verify Task 3 on the EC2 instance

Run these commands after connecting:

```bash
sudo cloud-init status --long
sudo systemctl status nginx --no-pager
sudo nginx -t
curl -I http://localhost
curl http://localhost
```

Then open this address in your browser:

```text
http://YOUR_ELASTIC_IP
```

You should see the customized **Task Manager deployment host** landing page.

To inspect user-data output if setup failed:

```bash
sudo tail -n 100 /var/log/cloud-init-output.log
sudo tail -n 100 /var/log/task-manager-ec2-bootstrap.log
```

To inspect Nginx logs:

```bash
sudo tail -n 100 /var/log/nginx/error.log
sudo tail -n 100 /var/log/nginx/access.log
```

## 6. Troubleshooting checklist

- **SSH timeout:** Check that the instance is running, the key pair matches, inbound TCP/22 is allowed from your current public IP `/32`, and the subnet has a route to an Internet Gateway.
- **HTTP timeout:** Check inbound TCP/80 from `0.0.0.0/0`, the Elastic IP association, the public-subnet route, and `sudo systemctl status nginx`.
- **Default Nginx page appears:** Check that `/etc/nginx/sites-enabled/task-manager` points to the custom site and that `/etc/nginx/sites-enabled/default` is absent; then run `sudo nginx -t && sudo systemctl reload nginx`.
- **User data did not complete:** Check `sudo cloud-init status --long` and `/var/log/cloud-init-output.log`. User data scripts normally run only on first boot; changing the script on an already launched/running instance does not make it run again automatically.

## 7. Evidence to capture for the assessment

Capture screenshots (without exposing private keys or secrets) showing:

1. EC2 instance in the `Running` state and its Ubuntu AMI/type.
2. Security group inbound rules showing SSH restricted to your IP and HTTP allowed.
3. Elastic IP allocated and associated with the instance.
4. Successful SSH session and Nginx service status.
5. Customized landing page open at `http://YOUR_ELASTIC_IP`.
6. Successful output from `cloud-init status --long` and `nginx -t`.

Do not mark the assessment task as completed until the instance has actually been deployed and each required check has passed.

## Task 3 status before AWS access

Prepared locally: the EC2 user-data script and launch/verification instructions.

Still requires an AWS account: EC2 launch, security group configuration, key-pair creation, Elastic IP association, SSH access, and live HTTP verification.

## 8. Relationship to Task 2 containerization

For the initial Task 3 demonstration, Nginx serves the customized static landing page from `/var/www/task-manager`. The Task 2 Compose configuration publishes the application on `127.0.0.1:8080` on the EC2 host, so it is not directly exposed to the public network. After the Docker application is running, the optional reverse-proxy configuration at `infrastructure/ec2/nginx/task-manager-proxy.conf` can replace the placeholder site so Nginx forwards HTTP requests to the application. Keep the EC2 security group limited to public TCP/80 and administrator-only TCP/22; do not add public rules for TCP/8080 or TCP/3306.


## Task 6 host preparation

The updated `infrastructure/ec2/user-data.sh` now also installs Docker Engine, the Docker Compose plugin and the current CodeDeploy agent (v2), in addition to the Task 3 Nginx setup. The updated Task 5 CloudFormation template performs the same host preparation and adds the `DeploymentTarget=task-manager-ec2` tag required by the Task 6 deployment group. Use a supported GitHub CodeConnections Region such as `eu-west-1` for the integrated assessment environment.
