#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
swift build -c release
binary_dir="$(swift build -c release --show-bin-path)"
app="$PWD/dist/KeyMap.app"
mkdir -p "$app/Contents/MacOS"
install -m 755 "$binary_dir/KeyMap" "$app/Contents/MacOS/KeyMap"
install -m 644 Packaging/Info.plist "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf 'Built %s\n' "$app"
