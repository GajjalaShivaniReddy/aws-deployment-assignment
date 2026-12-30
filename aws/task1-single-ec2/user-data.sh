#!/bin/bash
# Task 1: Single Amazon EC2 Instance User Data Script (Ubuntu 22.04 / 24.04 LTS)
# Deploys BOTH Flask backend (:5000) and Express frontend (:3000) on one EC2 instance
# with systemd services and an optional Nginx reverse proxy on port 80.
set -euo pipefail

APP_USER="ubuntu"
APP_DIR="/home/${APP_USER}/aws-fullstack-app"
REPO_URL="https://github.com/GajjalaShivaniReddy/docker-fullstack-assignment.git"

apt-get update -y
apt-get install -y git python3 python3-pip python3-venv curl nginx

# Install Node.js 20 LTS
curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
apt-get install -y nodejs

# Clone application repository
rm -rf "${APP_DIR}"
git clone "${REPO_URL}" "${APP_DIR}"
chown -R "${APP_USER}:${APP_USER}" "${APP_DIR}"

# 1. Setup Flask backend virtual environment
python3 -m venv "${APP_DIR}/backend/venv"
"${APP_DIR}/backend/venv/bin/pip" install --upgrade pip
"${APP_DIR}/backend/venv/bin/pip" install -r "${APP_DIR}/backend/requirements.txt"
mkdir -p "${APP_DIR}/backend/data"
chown -R "${APP_USER}:${APP_USER}" "${APP_DIR}/backend"

# 2. Setup Express frontend dependencies
cd "${APP_DIR}/frontend"
sudo -u "${APP_USER}" npm ci --omit=dev

# 3. Create systemd unit for Flask backend
cat <<EOF >/etc/systemd/system/flask-backend.service
[Unit]
Description=Flask Backend Service (Single EC2)
After=network.target

[Service]
User=${APP_USER}
WorkingDirectory=${APP_DIR}/backend
Environment="PORT=5000"
Environment="PYTHONUNBUFFERED=1"
ExecStart=${APP_DIR}/backend/venv/bin/python app.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

# 4. Create systemd unit for Express frontend
cat <<EOF >/etc/systemd/system/express-frontend.service
[Unit]
Description=Express Frontend Service (Single EC2)
After=network.target flask-backend.service

[Service]
User=${APP_USER}
WorkingDirectory=${APP_DIR}/frontend
Environment="PORT=3000"
Environment="BACKEND_URL=http://127.0.0.1:5000"
Environment="NODE_ENV=production"
ExecStart=/usr/bin/node server.js
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

# 5. Configure Nginx on port 80 -> Express frontend (:3000)
cat <<'EOF' >/etc/nginx/sites-available/aws-fullstack
server {
    listen 80;
    server_name _;

    location / {
        proxy_pass http://127.0.0.1:3000;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection 'upgrade';
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_cache_bypass $http_upgrade;
    }
}
EOF
ln -sf /etc/nginx/sites-available/aws-fullstack /etc/nginx/sites-enabled/aws-fullstack
rm -f /etc/nginx/sites-enabled/default
nginx -t

systemctl daemon-reload
systemctl enable --now flask-backend
systemctl enable --now express-frontend
systemctl restart nginx
