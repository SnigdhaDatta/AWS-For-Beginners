#!/bin/bash
# Run this once on a new EC2 instance (Amazon Linux 2023).
# It installs Node.js, installs the app, and builds it. This takes a few minutes.
set -e
cd "$(dirname "$0")"
export NEXT_TELEMETRY_DISABLED=1

echo "Step 1 of 4: installing Node.js..."
sudo dnf install -y nodejs22 nodejs22-npm
if ! command -v node > /dev/null; then
  sudo alternatives --install /usr/bin/node node /usr/bin/node-22 100 \
    --slave /usr/bin/npm npm /usr/bin/npm-22 \
    --slave /usr/bin/npx npx /usr/bin/npx-22
fi
echo "Node.js version: $(node -v)"

# Small instances have little memory. Building the app needs more, so add swap space.
echo "Step 2 of 4: checking memory..."
if [ -z "$(swapon --show --noheadings)" ] && [ ! -f /swapfile ]; then
  sudo dd if=/dev/zero of=/swapfile bs=1M count=2048 status=none
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile > /dev/null
  sudo swapon /swapfile
  echo "Added 2 GB of swap space."
fi

echo "Step 3 of 4: installing the app (a few minutes)..."
npm install --no-audit --no-fund

echo "Step 4 of 4: building the app (a few minutes)..."
NODE_OPTIONS="--max-old-space-size=1536" npm run build

# Let Node use port 80 (the normal web port) without running as root.
sudo setcap 'cap_net_bind_service=+ep' "$(readlink -f "$(command -v node)")"

echo
echo "Setup finished. Next, start the app:"
echo "  ./start.sh YOUR-BUCKET-NAME YOUR-REGION"
