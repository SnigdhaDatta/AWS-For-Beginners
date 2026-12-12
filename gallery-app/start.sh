#!/bin/bash
# Starts the gallery in the background, so it keeps running when you close the terminal.
# Usage:   ./start.sh YOUR-BUCKET-NAME YOUR-REGION
# Example: ./start.sh yourname-gallery-123 ap-south-1
cd "$(dirname "$0")"

BUCKET_NAME="$1"
AWS_REGION="$2"
PORT="${PORT:-80}"

if [ -z "$BUCKET_NAME" ] || [ -z "$AWS_REGION" ]; then
  echo "Please give your bucket name and your Region."
  echo "Example: ./start.sh yourname-gallery-123 ap-south-1"
  exit 1
fi

if [ ! -d .next ]; then
  echo "The app is not built yet. Run ./setup.sh first."
  exit 1
fi

# Stop an older copy first, if there is one.
./stop.sh > /dev/null 2>&1

export BUCKET_NAME AWS_REGION NEXT_TELEMETRY_DISABLED=1
nohup node node_modules/next/dist/bin/next start -p "$PORT" > app.log 2>&1 &
echo $! > gallery.pid

# Wait up to 30 seconds for the app to answer.
for i in $(seq 1 30); do
  if curl -s -o /dev/null "http://localhost:$PORT"; then
    TOKEN=$(curl -s -m 2 -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
    IP=$(curl -s -m 2 -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)
    echo "The gallery is running."
    if echo "$IP" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
      echo "Open this in your browser (use http, not https):"
      echo "  http://$IP"
    else
      echo "Open http://localhost:$PORT"
    fi
    exit 0
  fi
  sleep 1
done

echo "The app did not start. Here is what it said:"
cat app.log
exit 1
