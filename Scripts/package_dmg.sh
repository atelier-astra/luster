#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${BUILD_DIR}/Luster.app"
STAGE_DIR="${BUILD_DIR}/dmg-stage"
SIGN_IDENTITY="${CODESIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

EXTRA_ARGS=()
for arg in "$@"; do
    case "$arg" in
        --universal) EXTRA_ARGS+=("--universal") ;;
        *)
            echo "Usage: $0 [--universal]" >&2
            exit 1
            ;;
    esac
done

echo "▸ Building Luster.app before packaging DMG…"
bash "${SCRIPT_DIR}/build_app.sh" ${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "${APP_BUNDLE}/Contents/Info.plist")"
DMG_PATH="${BUILD_DIR}/Luster-${VERSION}.dmg"

echo "▸ Staging DMG contents (${VERSION})…"
rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR"
ditto "$APP_BUNDLE" "${STAGE_DIR}/Luster.app"
ln -s /Applications "${STAGE_DIR}/Applications"

echo "▸ Creating compressed UDZO disk image…"
hdiutil create \
    -volname "Luster ${VERSION}" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH"

rm -rf "$STAGE_DIR"

if [ -n "$SIGN_IDENTITY" ] && [ "$SIGN_IDENTITY" != "-" ]; then
    echo "▸ Signing DMG with identity: ${SIGN_IDENTITY}…"
    codesign --force --sign "$SIGN_IDENTITY" "$DMG_PATH"
fi

if [ -n "$NOTARY_PROFILE" ]; then
    echo "▸ Submitting DMG for Apple notarization (profile: ${NOTARY_PROFILE})…"
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG_PATH"
    echo "✓ Notarized and stapled ${DMG_PATH}"
else
    echo "✓ Packaged ${DMG_PATH}"
    echo "  Tip: Set CODESIGN_IDENTITY and NOTARY_PROFILE to sign & notarize for public distribution."
fi
