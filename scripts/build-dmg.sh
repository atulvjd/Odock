#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${1:-}" != "--skip-build" ]]; then
    bash scripts/build-app.sh
fi

APP="dist/Odock.app"
if [[ ! -d "$APP" ]]; then
    echo "Missing $APP. Run bash scripts/build-app.sh first." >&2
    exit 1
fi
codesign --verify --deep --strict "$APP"

STAGING_DIR="$(mktemp -d "$PWD/dist/.dmg-stage.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
ditto "$APP" "$STAGING_DIR/Odock.app"
ln -s /Applications "$STAGING_DIR/Applications"

hdiutil create -volname "Odock" -srcfolder "$STAGING_DIR" -format UDZO -ov "dist/Odock.dmg"
hdiutil verify "dist/Odock.dmg"
echo "Built dist/Odock.dmg"
