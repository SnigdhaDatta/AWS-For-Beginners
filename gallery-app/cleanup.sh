#!/bin/bash
# Remove the gallery app and its service from this EC2 instance.
#
# Usage:
#   ./cleanup.sh                 stop and remove the app (asks first)
#   ./cleanup.sh --yes           do it without asking
#   ./cleanup.sh --swap          also remove the 2 GB /swapfile from setup.sh
#   ./cleanup.sh --node          also uninstall Node.js (nodejs22)
#   ./cleanup.sh --dir PATH      remove a different app folder
#
# What it removes:
#   - the systemd service "gallery"
#   - the running next-server process
#   - the app folder (default: the folder this script is in)
#
# What it does NOT remove (do these in the AWS console):
#   - the S3 bucket
#   - the IAM role
#   - the EC2 instance, security group, or key pair
set -euo pipefail

SERVICE_NAME="gallery"
APP_DIR="$(cd "$(dirname "$0")" && pwd)"
ASSUME_YES=0
REMOVE_SWAP=0
REMOVE_NODE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --yes|-y) ASSUME_YES=1 ;;
    --swap) REMOVE_SWAP=1 ;;
    --node) REMOVE_NODE=1 ;;
    --dir)
      shift
      [ -n "${1:-}" ] || { echo "--dir needs a path"; exit 1; }
      APP_DIR="$(cd "$1" 2>/dev/null && pwd)" || { echo "Folder not found: $1"; exit 1; }
      ;;
    --help|-h)
      sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      echo "Try: ./cleanup.sh --help"
      exit 1
      ;;
  esac
  shift
done

case "$APP_DIR" in
  ""|"/"|"/home"|"/home/ec2-user")
    echo "Refusing to delete unsafe folder: $APP_DIR"
    exit 1
    ;;
esac

echo "This will remove:"
echo "  service : $SERVICE_NAME"
echo "  folder  : $APP_DIR"
[ "$REMOVE_SWAP" = 1 ] && echo "  swap    : /swapfile"
[ "$REMOVE_NODE" = 1 ] && echo "  Node.js : nodejs22"
echo
echo "The S3 bucket, IAM role, and EC2 instance will NOT be touched."
echo

if [ "$ASSUME_YES" != 1 ]; then
  read -r -p "Continue? Type yes to delete: " answer
  case "$answer" in
    yes|YES|y|Y) ;;
    *) echo "Stopped. Nothing was deleted."; exit 0 ;;
  esac
fi

echo
echo "1. Stopping and removing the service..."
sudo systemctl stop "$SERVICE_NAME" 2>/dev/null || true
sudo systemctl disable "$SERVICE_NAME" 2>/dev/null || true
sudo rm -f "/etc/systemd/system/${SERVICE_NAME}.service"
sudo systemctl daemon-reload
sudo systemctl reset-failed "$SERVICE_NAME" 2>/dev/null || true

echo "2. Stopping any leftover app process..."
sudo pkill -f "next/dist/bin/next" 2>/dev/null || true
sudo pkill -f "next-server" 2>/dev/null || true
sudo pkill -f "${APP_DIR}/node_modules/next" 2>/dev/null || true

echo "3. Deleting the app folder..."
cd /
sudo rm -rf "$APP_DIR"

if [ "$REMOVE_SWAP" = 1 ] && [ -f /swapfile ]; then
  echo "4. Removing swap space..."
  sudo swapoff /swapfile 2>/dev/null || true
  sudo rm -f /swapfile
  sudo sed -i '\#^/swapfile[[:space:]]#d' /etc/fstab 2>/dev/null || true
fi

if [ "$REMOVE_NODE" = 1 ]; then
  echo "5. Uninstalling Node.js..."
  sudo dnf remove -y nodejs22 nodejs22-npm 2>/dev/null || true
  sudo alternatives --remove node /usr/bin/node-22 2>/dev/null || true
fi

echo
echo "Done. The gallery app is removed from this instance."
echo
echo "Still in AWS (remove in the console when you are finished):"
echo "  - S3 bucket"
echo "  - IAM role"
echo "  - EC2 instance, security group, and key pair"
echo
echo "To check that the service is gone:"
echo "  systemctl status ${SERVICE_NAME}"
