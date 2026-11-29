#!/bin/bash
# Copy the gallery app from this computer to an EC2 instance, then deploy it.
#
# Run this from the repository root on your own computer (Linux, macOS, or WSL).
#
# Usage:
#   ./send-to-ec2.sh HOST KEY_FILE BUCKET_NAME AWS_REGION
#
# Example:
#   ./send-to-ec2.sh ec2-user@13.232.10.20 ~/gallery-key.pem yourname-gallery-123 ap-south-1
#
# HOST is usually ec2-user@YOUR-PUBLIC-IP. KEY_FILE is the .pem you downloaded on Day 6.
set -e
cd "$(dirname "$0")"

HOST="$1"
KEY_FILE="$2"
BUCKET_NAME="$3"
AWS_REGION="$4"

if [ -z "$HOST" ] || [ -z "$KEY_FILE" ] || [ -z "$BUCKET_NAME" ] || [ -z "$AWS_REGION" ]; then
  echo "Usage: ./send-to-ec2.sh HOST KEY_FILE BUCKET_NAME AWS_REGION"
  echo "Example: ./send-to-ec2.sh ec2-user@13.232.10.20 ~/gallery-key.pem yourname-gallery-123 ap-south-1"
  exit 1
fi

if [ ! -d gallery-app ]; then
  echo "Run this from the repository root. The gallery-app folder was not found."
  exit 1
fi

if [ ! -f "$KEY_FILE" ]; then
  echo "Key file not found: $KEY_FILE"
  exit 1
fi

# The key must not be readable by other users, or SSH refuses to use it.
chmod 400 "$KEY_FILE"

ARCHIVE="/tmp/gallery-app.tar.gz"
echo "Packing gallery-app (without node_modules or .next)..."
tar -czf "$ARCHIVE" \
  --exclude "gallery-app/node_modules" \
  --exclude "gallery-app/.next" \
  --exclude "gallery-app/app.log" \
  --exclude "gallery-app/gallery.pid" \
  gallery-app

SSH_OPTS=(-i "$KEY_FILE" -o StrictHostKeyChecking=accept-new)

echo "Copying to ${HOST} ..."
scp "${SSH_OPTS[@]}" "$ARCHIVE" "${HOST}:/tmp/gallery-app.tar.gz"

echo "Unpacking and deploying on the instance..."
ssh "${SSH_OPTS[@]}" "$HOST" bash -s -- "$BUCKET_NAME" "$AWS_REGION" <<'REMOTE'
set -e
BUCKET_NAME="$1"
AWS_REGION="$2"
mkdir -p "$HOME/gallery-app"
tar -xzf /tmp/gallery-app.tar.gz -C "$HOME"
cd "$HOME/gallery-app"
chmod +x setup.sh start.sh stop.sh deploy.sh
./deploy.sh "$BUCKET_NAME" "$AWS_REGION"
REMOTE
