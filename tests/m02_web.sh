#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p artifacts /tmp/battlegrounds-smoke
ln -sfn "$PWD/build/web" /tmp/battlegrounds-smoke/web
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost \
  -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
  -keyout /tmp/battlegrounds-smoke/key.pem -out /tmp/battlegrounds-smoke/cert.pem >/dev/null 2>&1
python tests/m02_browser.py | tee artifacts/m02-result.log
grep -q M02_WEB_E2E_PASS artifacts/m02-result.log
