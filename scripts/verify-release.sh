#!/bin/bash
# Inspect the actual installer without opening the app or modifying user profiles.
set -euo pipefail
cd "$(dirname "$0")/.."
expected="${1:?Pass the expected version, for example 1.41.0}"
(cd dist && shasum -a 256 -c Odock.dmg.sha256)
hdiutil verify dist/Odock.dmg >/dev/null
mount="$(mktemp -d "$PWD/dist/.verify.XXXXXX")"
mounted=0
cleanup() {
    if [[ "$mounted" == 1 ]]; then hdiutil detach "$mount" >/dev/null; fi
    rmdir "$mount"
}
trap cleanup EXIT
hdiutil attach dist/Odock.dmg -readonly -nobrowse -noautoopen -mountpoint "$mount" >/dev/null
mounted=1
app="$mount/Odock.app"
info="$app/Contents/Info.plist"
plutil -lint "$info"
[[ "$(readlink "$mount/Applications")" == "/Applications" ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$info")" == "com.odock.app" ]]
[[ "$(plutil -extract CFBundleShortVersionString raw "$info")" == "$expected" ]]
[[ -s "$app/Contents/Resources/Odock.icns" && -x "$app/Contents/MacOS/Odock" ]]
codesign --verify --deep --strict "$app"
cmp "$info" dist/Odock.app/Contents/Info.plist
cmp "$app/Contents/MacOS/Odock" dist/Odock.app/Contents/MacOS/Odock
cmp "$app/Contents/Resources/Odock.icns" dist/Odock.app/Contents/Resources/Odock.icns
if [[ "${2:-}" == "--production" ]]; then
    codesign --verify --strict dist/Odock.dmg
    xcrun stapler validate dist/Odock.dmg
    xcrun stapler validate "$app"
    spctl --assess --type execute --verbose "$app"
fi
echo "Verified Odock $expected, build $(plutil -extract CFBundleVersion raw "$info"), $(lipo -archs "$app/Contents/MacOS/Odock")"
