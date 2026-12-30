#!/bin/bash
# Task 2 (EC2 #2): Express Frontend User Data Script (Ubuntu 24.04 LTS)
# Replace __BACKEND_PRIVATE_IP__ with the Private IP of EC2 #1 (Flask backend).
set -euo pipefail

APP_USER="ubuntu"
APP_DIR="/home/${APP_USER}/aws-fullstack-app"
REPO_URL="https://github.com/GajjalaShivaniReddy/docker-fullstack-assignment.git"
BACKEND_HOST="__BACKEND_PRIVATE_IP__"

apt-get update -y
apt-get install -y git curl nginx

curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
apt-get install -y nodejs

rm -rf "${APP_DIR}"
git clone "${REPO_URL}" "${APP_DIR}"
chown -R "${APP_USER}:${APP_USER}" "${APP_DIR}"

cd "${APP_DIR}/frontend"
sudo -u "${APP_USER}" npm ci --omit=dev

cat <<EOF >/etc/systemd/system/express-frontend.service
[Unit]
Description=Express Frontend Service (Dedicated EC2)
After=network.target

[Service]
User=${APP_USER}
WorkingDirectory=${APP_DIR}/frontend
Environment="PORT=3000"
Environment="BACKEND_URL=http://${BACKEND_HOST}:5000"
Environment="NODE_ENV=production"
ExecStart=/usr/bin/node server.js
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

cat <<'EOF' >/etc/nginx/sites-available/aws-frontend
server {
    listen 80;
    server_name _;

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_cache_bypass $http_upgrade;
    }
}
EOF
ln -sf /etc/nginx/sites-available/aws-frontend /etc/nginx/sites-enabled/aws-frontend
rm -f /etc/nginx/sites-enabled/default

systemctl daemon-reload
systemctl enable --now express-frontend
systemctl restart nginx
