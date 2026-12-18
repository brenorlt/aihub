#!/bin/bash
# Standalone public beta. No Apple account, upload, or changes to Gatekeeper.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
work=$(mktemp -d "$PWD/.build/beta.XXXXXX")
mounted=""
cleanup() {
  if [[ -n "$mounted" ]]; then hdiutil detach "$mounted" -quiet || return 1; fi
  rm -rf "$work"
}
trap cleanup EXIT
version=$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)
name="AIHub-$version-beta-macOS-arm64.dmg"
dmg="$work/$name"
app="$work/volume/AIHub.app"
ORBIT_OUTPUT="$app" ./build.sh -O
plutil -replace CFBundleIdentifier -string local.orbit.mac.beta "$app/Contents/Info.plist"
plutil -insert AIHubChannel -string beta "$app/Contents/Info.plist"
codesign --force --options runtime --sign - "$app"
codesign --verify --strict "$app"
"$app/Contents/MacOS/AIHub" --self-test
ln -s /Applications "$work/volume/Applications"
hdiutil create -quiet -fs HFS+ -format UDZO -volname "AIHub Beta" -srcfolder "$work/volume" "$dmg"
hdiutil verify -quiet "$dmg"
mkdir "$work/mount"
hdiutil attach -quiet -readonly -nobrowse -noautoopen -mountpoint "$work/mount" "$dmg"
mounted="$work/mount"
test "$(readlink "$mounted/Applications")" = "/Applications"
codesign --verify --strict "$mounted/AIHub.app"
ditto "$mounted/AIHub.app" "$work/installed/AIHub.app"
codesign --verify --strict "$work/installed/AIHub.app"
"$work/installed/AIHub.app/Contents/MacOS/AIHub" --self-test
cmp "$app/Contents/Resources/Pix.json" "$mounted/AIHub.app/Contents/Resources/Pix.json"
hdiutil detach -quiet "$mounted"
mounted=""
assets="$PWD/../landing-page/assets"
mkdir -p "$assets"
cp "$dmg" "$assets/$name"
(cd "$assets" && shasum -a 256 "$name" > "$name.sha256")
{ printf 'window.aihubOffer = '; cat "$app/Contents/Resources/Pix.json"; printf ';\n'; } > "$assets/offer.js"
echo "Beta verificada em $assets/$name"
python3 ../tools/prepare-site.py --beta
