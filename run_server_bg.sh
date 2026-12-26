#!/data/data/com.termux/files/usr/bin/bash
set -e

DIR="/storage/emulated/0/Works/belt_game/build"
SCRIPT="$DIR/serve_web.py"
LOG="$DIR/serve_web.log"
PORT="${1:-8765}"

termux-wake-lock 2>/dev/null || true
pkill -f "serve_web.py" 2>/dev/null || true
sleep 0.3

nohup setsid python3 "$SCRIPT" "$PORT" > "$LOG" 2>&1 < /dev/null &
BG_PID=$!
sleep 0.8

if kill -0 "$BG_PID" 2>/dev/null; then
  LAN_IP=$(ip -4 addr show wlan0 2>/dev/null | awk '/inet / {split($2,a,"/"); print a[1]}' | head -n 1)
  if [ -z "$LAN_IP" ]; then
    LAN_IP=$(python3 -c 'import socket; s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.connect(("8.8.8.8",80)); print(s.getsockname()[0]); s.close()' 2>/dev/null || true)
  fi
  echo "Background server running (PID: $BG_PID)"
  echo "Local URL: http://127.0.0.1:$PORT/"
  if [ -n "$LAN_IP" ]; then
    echo "Network URL (same Wi-Fi/LAN): http://$LAN_IP:$PORT/"
  fi
  echo "Log file:  $LOG"
else
  echo "Failed to start server. Check $LOG:"
  cat "$LOG" || true
  exit 1
fi
