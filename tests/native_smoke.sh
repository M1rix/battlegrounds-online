#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$PWD/.tools/godot}"
mkdir -p artifacts
"$GODOT" --headless --path . -- --server >artifacts/server-native.log 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
for i in $(seq 1 100); do
  if grep -q M00_SERVER_READY artifacts/server-native.log; then break; fi
  kill -0 "$pid" || { cat artifacts/server-native.log; exit 1; }
  sleep .1
done
grep -q M00_SERVER_READY artifacts/server-native.log
timeout 30 "$GODOT" --headless --path . -- --smoke-client 2>&1 | tee artifacts/client-native.log
grep -q M00_PROBE_PASS artifacts/client-native.log
timeout 30 "$GODOT" --headless --path . -- --smoke-reject 2>&1 | tee artifacts/client-reject.log
grep -q M00_PROBE_REJECTED artifacts/client-reject.log
grep -q M00_SERVER_PROBE_ACCEPTED artifacts/server-native.log
grep -q M00_SERVER_PROBE_REJECTED artifacts/server-native.log
if grep -E 'ERROR:|SCRIPT ERROR|Parse Error|M00_PROBE_ERROR' artifacts/{server-native,client-native,client-reject}.log; then exit 1; fi
