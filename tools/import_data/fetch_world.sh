#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p data/raw/world
tag=TDB335.21081
file=TDB_full_world_335.21081_2021_08_15
url="https://github.com/TrinityCore/TrinityCore/releases/download/$tag/$file.7z"
curl --fail --location --retry 2 --connect-timeout 20 --max-time 240 "$url" -o "data/raw/world/$file.7z"
sha256sum "data/raw/world/$file.7z"
7z x -so "data/raw/world/$file.7z" "$file.sql" > "data/raw/world/$file.sql"
test -s "data/raw/world/$file.sql"
python -m tools.import_data.world_rows --sql "data/raw/world/$file.sql" --out data/raw/world/selected.json
