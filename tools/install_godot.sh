#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(cat .godot-version)"
[[ "$VERSION" == "4.3-stable" ]]
mkdir -p .tools
base="https://github.com/godotengine/godot-builds/releases/download/$VERSION"
curl --fail --location --retry 3 "$base/Godot_v${VERSION}_linux.x86_64.zip" -o .tools/editor.zip
curl --fail --location --retry 3 "$base/Godot_v${VERSION}_export_templates.tpz" -o .tools/templates.tpz
unzip -oq .tools/editor.zip -d .tools
mv -f ".tools/Godot_v${VERSION}_linux.x86_64" .tools/godot
chmod +x .tools/godot
unzip -oq .tools/templates.tpz -d .tools
dest="$HOME/.local/share/godot/export_templates/4.3.stable"
mkdir -p "$dest"
cp -a .tools/templates/. "$dest/"
.tools/godot --version | tee .tools/version.txt
grep -q '^4\.3\.stable\.official' .tools/version.txt
