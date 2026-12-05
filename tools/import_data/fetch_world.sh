#!/usr/bin/env bash
# Legacy Linux entrypoint; all download/extraction logic lives in Python.
set -euo pipefail
cd "$(dirname "$0")/../.."
python -m tools.import_data.fetch_world "$@"
