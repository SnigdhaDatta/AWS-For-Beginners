#!/bin/bash
# One-command deploy for the gallery app on Amazon Linux 2023.
#
# Usage:   ./deploy.sh YOUR-BUCKET-NAME YOUR-REGION [PORT]
# Example: ./deploy.sh yourname-gallery-123 ap-south-1
#
# It installs and builds the app if needed, creates a systemd service so the
# gallery keeps running after you log out or reboot, then starts it.
set -e
cd "$(dirname "$0")"

BUCKET_NAME="$1"
AWS_REGION="$2"
PORT="${3:-80}"
SERVICE_NAME="gallery"
APP_DIR="$(pwd)"

if [ -z "$BUCKET_NAME" ] || [ -z "$AWS_REGION" ]; then
  echo "Usage:   ./deploy.sh YOUR-BUCKET-NAME YOUR-REGION [PORT]"
  echo "Example: ./deploy.sh yourname-gallery-123 ap-south-1"
  exit 1
fi

# 1. Install Node.js and dependencies the first time. Always rebuild so code
#    changes (UI, styles, routes) actually reach the running app.
if [ ! -d node_modules ]; then
  ./setup.sh
else
  # A previous run with sudo can leave files inside .next owned by root.
  # Remove the whole folder so the rebuild always starts clean.
  if [ -d .next ]; then
    echo "Cleaning the old build folder..."
    sudo rm -rf .next
  fi
  echo "Dependencies found. Rebuilding the app..."
  npm run build
fi

NODE_BIN="$(command -v node)"
if [ -z "$NODE_BIN" ]; then
  echo "Node.js was not found. Run ./setup.sh first."
  exit 1
fi

# 2. Create a systemd service so the app starts on boot and restarts on crash.
echo "Writing /etc/systemd/system/${SERVICE_NAME}.service ..."
sudo tee "/etc/systemd/system/${SERVICE_NAME}.service" > /dev/null <<EOF
[Unit]
Description=PixelVault image gallery
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${APP_DIR}
Environment=NODE_ENV=production
Environment=NEXT_TELEMETRY_DISABLED=1
Environment=BUCKET_NAME=${BUCKET_NAME}
Environment=AWS_REGION=${AWS_REGION}
Environment=PORT=${PORT}
ExecStart=${NODE_BIN} node_modules/next/dist/bin/next start -p ${PORT}
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable "${SERVICE_NAME}" > /dev/null
sudo systemctl restart "${SERVICE_NAME}"

# 3. Wait up to 30 seconds for the app to answer, then print the address.
echo "Waiting for the gallery to start..."
for _ in $(seq 1 30); do
  if curl -s -o /dev/null "http://localhost:${PORT}"; then
    TOKEN=$(curl -s -m 2 -X PUT "http://169.254.169.254/latest/api/token" \
      -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
    IP=$(curl -s -m 2 -H "X-aws-ec2-metadata-token: $TOKEN" \
      http://169.254.169.254/latest/meta-data/public-ipv4)
    echo
    echo "The gallery is running with systemd (service: ${SERVICE_NAME})."
    if echo "$IP" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
      echo "Open this in your browser (use http, not https):"
      echo "  http://${IP}"
    else
      echo "Open http://localhost:${PORT}"
    fi
    echo
    echo "Useful commands:"
    echo "  sudo systemctl status ${SERVICE_NAME}"
    echo "  sudo systemctl restart ${SERVICE_NAME}"
    echo "  sudo journalctl -u ${SERVICE_NAME} -f"
    exit 0
  fi
  sleep 1
done

echo "The app did not start. Recent logs:"
sudo journalctl -u "${SERVICE_NAME}" -n 30 --no-pager
exit 1
