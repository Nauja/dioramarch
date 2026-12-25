#!/usr/bin/env bash
set -euo pipefail

DIORAMARCH_PORT="${DIORAMARCH_PORT:-5174}"
DIORAMARCH_SERVER_PID=""
for DIORAMARCH_CANDIDATE in $(seq "$DIORAMARCH_PORT" "$((DIORAMARCH_PORT + 20))"); do
  npm run dev -- --host 127.0.0.1 --port "$DIORAMARCH_CANDIDATE" --strictPort &
  DIORAMARCH_SERVER_PID=$!
  for _ in $(seq 1 80); do
    if curl --silent --fail "http://127.0.0.1:$DIORAMARCH_CANDIDATE/" | grep -q '<title>Dioramarch</title>'; then
      DIORAMARCH_PORT="$DIORAMARCH_CANDIDATE"
      break 2
    fi
    if ! kill -0 "$DIORAMARCH_SERVER_PID" 2>/dev/null; then
      if wait "$DIORAMARCH_SERVER_PID"; then :; fi
      DIORAMARCH_SERVER_PID=""
      break
    fi
    sleep 0.25
  done
  if [[ -n "$DIORAMARCH_SERVER_PID" ]]; then
    kill "$DIORAMARCH_SERVER_PID" 2>/dev/null || true
    if wait "$DIORAMARCH_SERVER_PID"; then :; fi
    DIORAMARCH_SERVER_PID=""
  fi
done
if [[ -z "$DIORAMARCH_SERVER_PID" ]]; then
  echo "Could not start Dioramarch on ports $DIORAMARCH_PORT-$((DIORAMARCH_PORT + 20))" >&2
  exit 1
fi
cleanup() { kill "$DIORAMARCH_SERVER_PID" 2>/dev/null || true; }
trap cleanup EXIT INT TERM

__NV_PRIME_RENDER_OFFLOAD=1 \
__GLX_VENDOR_LIBRARY_NAME=nvidia \
__EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/10_nvidia.json \
google-chrome --ozone-platform=x11 --use-angle=gl-egl --ignore-gpu-blocklist \
  --user-data-dir="${DIORAMARCH_CHROME_PROFILE:-$HOME/.cache/dioramarch-chrome}" \
  "$@" "http://127.0.0.1:$DIORAMARCH_PORT/#saga"
