#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p build/AppIcon.iconset
qlmanage -t -s 1024 -o build Resources/AppIcon.svg >/dev/null 2>&1
SOURCE="build/AppIcon.svg.png"
test -s "$SOURCE"

for spec in "16 16 icon_16x16" "32 16 icon_16x16@2x" "32 32 icon_32x32" "64 32 icon_32x32@2x" "128 128 icon_128x128" "256 128 icon_128x128@2x" "256 256 icon_256x256" "512 256 icon_256x256@2x" "512 512 icon_512x512" "1024 512 icon_512x512@2x"; do
    read -r pixels logical name <<<"$spec"
    sips -z "$pixels" "$pixels" "$SOURCE" --out "build/AppIcon.iconset/$name.png" >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
printf '%s\n' "Resources/AppIcon.icns"
