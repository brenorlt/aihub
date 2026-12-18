#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="${ORBIT_OUTPUT:-$PWD/AIHub.app}"
mkdir -p "$APP/Contents/"{Resources,MacOS} .build/AIHub.iconset
swift Tools/PixAssets.swift Pix.txt "$APP/Contents/Resources/Pix.json"
if [[ ! -f Resources/AIHub.icns || Tools/icon.swift -nt Resources/AIHub.icns ]]; then
  swift Tools/icon.swift .build/AIHub.png
  for n in 16 32 128 256 512; do
    sips -z "$n" "$n" .build/AIHub.png --out ".build/AIHub.iconset/icon_${n}x${n}.png" >/dev/null
    sips -z "$((n*2))" "$((n*2))" .build/AIHub.png --out ".build/AIHub.iconset/icon_${n}x${n}@2x.png" >/dev/null
  done
  iconutil -c icns .build/AIHub.iconset -o Resources/AIHub.icns
fi
cp Resources/* "$APP/Contents/Resources/"
cp Info.plist "$APP/Contents/"
bash Tools/zstd.sh
swiftc -j 6 "$@" -I .build/zstd-1.5.7/lib .build/zstd-1.5.7/lib/libzstd.a -target arm64-apple-macos14.0 -parse-as-library Sources/*.swift -o "$APP/Contents/MacOS/AIHub"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
"$APP/Contents/MacOS/AIHub" --self-test
