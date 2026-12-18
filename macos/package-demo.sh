#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
assets="$PWD/../landing-page/assets"
mkdir -p "$assets" .build
work=$(mktemp -d "$PWD/.build/release.XXXXXX")
trap 'rm -rf "$work"' EXIT
# Capture only synthetic sessions and keep the preview binary out of the ZIP.
ORBIT_OUTPUT="$work/Preview.app" ./build.sh -D PREVIEW_CAPTURE -D FIXTURE_VIEW
# Let Launch Services create a new window without restoring the user's AIHub session.
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier local.orbit.mac.capture' "$work/Preview.app/Contents/Info.plist"
codesign --force --sign - "$work/Preview.app"
for mode in light dark; do
  open -n -W --env "ORBIT_CAPTURE_MODE=$mode" "$work/Preview.app" --args -ApplePersistenceIgnoreState YES --capture "$work/aihub-$mode.png"
  test -s "$work/aihub-$mode.png"
  open -n -W --env "ORBIT_CAPTURE_MODE=$mode" --env ORBIT_CAPTURE_PAGE=summary "$work/Preview.app" --args -ApplePersistenceIgnoreState YES --capture "$work/summary-$mode.png"
  test -s "$work/summary-$mode.png"
done
ORBIT_OUTPUT="$work/AIHub.app" ./build.sh
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
ditto -c -k --keepParent "$work/AIHub.app" "$work/AIHub-macOS-arm64.zip"
cp "$work/AIHub-macOS-arm64.zip" "AIHub-${version%.0}-macOS-arm64.zip"
cp "$work/aihub-light.png" Inicio-exemplo.png
cp "$work/summary-light.png" Resumo-exemplo.png
cp "$work/summary-dark.png" Resumo-escuro.png
cp "$work/"*.png "$assets/"
ditto "$work/AIHub.app" "$PWD/AIHub.app"
codesign --verify --strict "$PWD/AIHub.app"
