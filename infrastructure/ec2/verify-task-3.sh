#!/usr/bin/env bash
# Run on the Ubuntu EC2 instance after user-data has completed.
set -Eeuo pipefail

printf '\n== Cloud-init ==\n'
sudo cloud-init status --long

printf '\n== Nginx configuration ==\n'
sudo nginx -t

printf '\n== Nginx service ==\n'
sudo systemctl is-active --quiet nginx && echo 'Nginx is active'

printf '\n== Local HTTP response ==\n'
curl --fail --silent --show-error --head http://127.0.0.1/

printf '\n== Landing page content ==\n'
curl --fail --silent --show-error http://127.0.0.1/ | grep -F 'Task Manager deployment host'

echo '\nTask 3 local instance checks passed.'
