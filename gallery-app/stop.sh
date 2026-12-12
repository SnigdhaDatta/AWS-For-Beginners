#!/bin/bash
# Stops the gallery.
cd "$(dirname "$0")"
if [ -f gallery.pid ]; then
  kill "$(cat gallery.pid)" 2> /dev/null
  rm -f gallery.pid
fi
pkill -f "[n]ext-server" 2> /dev/null
echo "The gallery has stopped."
exit 0
