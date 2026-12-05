#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p data/raw/world
tag=TDB335.21081
file=TDB_full_world_335.21081_2021_08_15
url="https://github.com/TrinityCore/TrinityCore/releases/download/$tag/$file.7z"
curl --fail --location --retry 2 --connect-timeout 20 --max-time 240 "$url" -o "data/raw/world/$file.7z"
printf "%s  %s\n" "8301352dcf57d1ac37a2c55fb5e0084874657163674ac5c2bb4d3fc1c72f867b" "data/raw/world/$file.7z" | sha256sum -c -
7z x -so "data/raw/world/$file.7z" "$file.sql" > "data/raw/world/$file.sql"
test -s "data/raw/world/$file.sql"
printf "%s  %s\n" "a87542ab88196c778e0e9ebf88909be2d6d252c4c4466dc9be68db5e683858ef" "data/raw/world/$file.sql" | sha256sum -c -
python -m tools.import_data.world_rows --sql "data/raw/world/$file.sql" --out data/raw/world/selected.json
