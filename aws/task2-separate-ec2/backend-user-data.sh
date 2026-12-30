#!/bin/bash
# Task 2 (EC2 #1): Flask Backend User Data Script (Ubuntu 24.04 LTS)
set -euo pipefail

APP_USER="ubuntu"
APP_DIR="/home/${APP_USER}/aws-fullstack-app"
REPO_URL="https://github.com/GajjalaShivaniReddy/docker-fullstack-assignment.git"

apt-get update -y
apt-get install -y git python3 python3-pip python3-venv

rm -rf "${APP_DIR}"
git clone "${REPO_URL}" "${APP_DIR}"
chown -R "${APP_USER}:${APP_USER}" "${APP_DIR}"

python3 -m venv "${APP_DIR}/backend/venv"
"${APP_DIR}/backend/venv/bin/pip" install --upgrade pip
"${APP_DIR}/backend/venv/bin/pip" install -r "${APP_DIR}/backend/requirements.txt"
mkdir -p "${APP_DIR}/backend/data"
chown -R "${APP_USER}:${APP_USER}" "${APP_DIR}/backend"

cat <<EOF >/etc/systemd/system/flask-backend.service
[Unit]
Description=Flask Backend Service (Dedicated EC2)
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

systemctl daemon-reload
systemctl enable --now flask-backend
