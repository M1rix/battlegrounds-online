#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$PWD/.tools/godot}"
mkdir -p artifacts /tmp/battlegrounds-smoke
ln -sfn "$PWD/build/web" /tmp/battlegrounds-smoke/web
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost \
  -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
  -keyout /tmp/battlegrounds-smoke/key.pem -out /tmp/battlegrounds-smoke/cert.pem >/dev/null 2>&1
"$GODOT" --headless --path . -- --server >artifacts/server-web.log 2>&1 &
server=$!
nginx -c "$PWD/deploy/nginx-smoke.conf" -g 'daemon off;' >artifacts/nginx.log 2>&1 &
proxy=$!
trap 'kill "$server" "$proxy" 2>/dev/null || true; wait "$server" "$proxy" 2>/dev/null || true' EXIT
for i in $(seq 1 100); do
  if grep -q M00_SERVER_READY artifacts/server-web.log && curl -kfsS https://127.0.0.1:8443/ >/dev/null 2>&1; then break; fi
  kill -0 "$server" "$proxy"
  sleep .1
done
grep -q M00_SERVER_READY artifacts/server-web.log
curl -kfsS https://127.0.0.1:8443/ >/dev/null
python tests/web_smoke.py | tee artifacts/web-result.log
grep -q M00_WEB_WSS_PASS artifacts/web-result.log
grep -q M00_SERVER_PROBE_ACCEPTED artifacts/server-web.log
