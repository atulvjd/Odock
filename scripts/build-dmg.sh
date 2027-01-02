#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${1:-}" == "--production" ]]; then
    : "${ODOCK_SIGN_IDENTITY:?Set a Developer ID Application identity}"
    : "${ODOCK_NOTARY_PROFILE:?Set a notarytool keychain profile}"
elif [[ -n "${1:-}" && "$1" != "--skip-build" ]]; then
    echo "Expected --production or --skip-build" >&2
    exit 1
fi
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
mkdir "$STAGING_DIR/volume"
IMAGE="$STAGING_DIR/Odock.dmg"
if [[ "${1:-}" == "--production" ]]; then
    ditto -c -k --keepParent "$APP" "$STAGING_DIR/Odock.zip"
    xcrun notarytool submit "$STAGING_DIR/Odock.zip" --keychain-profile "$ODOCK_NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
    spctl --assess --type execute "$APP"
fi
ditto "$APP" "$STAGING_DIR/volume/Odock.app"
ln -s /Applications "$STAGING_DIR/volume/Applications"
hdiutil create -volname "Odock" -srcfolder "$STAGING_DIR/volume" -format UDZO "$IMAGE"
if [[ "${1:-}" == "--production" ]]; then
    codesign --timestamp --sign "$ODOCK_SIGN_IDENTITY" "$IMAGE"
    xcrun notarytool submit "$IMAGE" --keychain-profile "$ODOCK_NOTARY_PROFILE" --wait
    xcrun stapler staple "$IMAGE"
    xcrun stapler validate "$IMAGE"
fi
hdiutil verify "$IMAGE"
mv -f "$IMAGE" dist/Odock.dmg
(cd dist && shasum -a 256 Odock.dmg > Odock.dmg.sha256 && shasum -a 256 -c Odock.dmg.sha256)
echo "Built dist/Odock.dmg"
