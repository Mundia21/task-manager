# Task 2 — Containerization with Docker

## Application layout

The supplied project is a native PHP/MySQL application (not a Laravel project). The container uses the existing `app/` directory as the Apache document root. No application source changes are required for container networking because `app/db.php` already reads its database connection settings from environment variables.

## Design

- `Dockerfile`: builds the PHP 8.3 + Apache application image and installs `pdo_mysql`.
- `compose.yaml`: runs the web application and MySQL 8.4 as separate services.
- `mysql_data`: named volume that persists database files when containers are recreated.
- `database/init.sql`: mounted into the MySQL initialization directory and run when the data volume is first initialized.
- MySQL is not published on a host port. The PHP container connects to it through the private Compose network using `DB_HOST=db`.
- The application is published only on the host loopback interface at the configurable port (`APP_PORT`, default `8080`). On EC2, host Nginx can proxy public HTTP traffic to this local port.
- Container health checks use the existing `/health.php` endpoint, which checks the database connection.

## Build and run

Run these commands from the project root (the directory containing `Dockerfile` and `compose.yaml`):

```bash
cp .env.example .env
# Edit .env and set two different, strong random passwords.
# You can generate each password with: openssl rand -hex 32

docker compose config
docker compose up --build -d
docker compose ps
```

Open `http://localhost:8080` by default. To check the application/database health:

```bash
curl --fail http://localhost:8080/health.php
```

Expected response when the database is ready:

```json
{"status":"ok","application":"task-manager","database":"connected"}
```

View logs and stop the services:

```bash
docker compose logs --follow app db
docker compose down
```

`docker compose down` preserves the named MySQL volume. **Do not use `docker compose down --volumes` unless you intentionally want to delete the database data.**

## Running on an EC2 instance

1. Install Docker Engine and the Docker Compose plugin on the Linux instance.
2. Copy or clone this project to the instance.
3. Create `.env` from `.env.example`, replace both passwords with strong unique values, and set `APP_PORT=80`.
4. Keep `APP_PORT=8080` and start it with `sudo docker compose up --build -d` (unless you have deliberately configured the `ubuntu` user with Docker-group access). The Compose port is bound to `127.0.0.1` on the EC2 host, not to every network interface.
5. Keep public inbound TCP/80 on the EC2 security group for host Nginx and restrict TCP/22 to the administrator's public IP. Do not add an inbound rule for TCP/3306 or TCP/8080.
6. After replacing the Task 3 placeholder Nginx site with the reverse-proxy example in `infrastructure/ec2/nginx/task-manager-proxy.conf`, test `http://<EC2-public-or-elastic-IP>/` and `http://<EC2-public-or-elastic-IP>/health.php`.

For the assessment, a static public address can be associated with the EC2 instance separately in Task 3. Do not expose MySQL directly to the internet.

## Operational checks

```bash
docker compose ps
docker compose logs --tail=100 app
docker compose logs --tail=100 db
docker compose exec app php -m | grep -E 'PDO|pdo_mysql'
```

The application service should become healthy after Apache can serve `/health.php` and that endpoint can connect to MySQL. The host-only port binding keeps the application port off the public interface; Nginx is the public HTTP entry point. The database service should become `healthy` when MySQL responds to its local ping check.

## Notes and limitations

- The SQL initialization script runs only when MySQL initializes an empty data directory. Editing `database/init.sql` later does not automatically rerun it against an existing volume; use a deliberate migration or an empty disposable volume for a clean reinitialization.
- The passwords in `.env` are deployment secrets. Keep `.env` out of Git and restrict access to it on EC2.
- This setup is suitable for the assessment/demo. For a larger production deployment, move MySQL to a managed/private database service, add HTTPS through a load balancer or reverse proxy, and manage secrets with a secrets service.
- Docker image build and live container/database behavior must still be verified on an environment with Docker Engine. The source PHP syntax can be checked independently with `php -l`.

## AI-use declaration prompt for the candidate

The assessment asks the candidate to declare AI use per task. Record accurately what assistance was used to draft/review the Dockerfile, Compose configuration, PHP/Apache settings and runbook. Review and understand each setting before submission; do not claim tests or deployments that were not actually performed.
