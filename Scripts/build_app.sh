#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${BUILD_DIR}/Luster.app"
ICONSET_DIR="${BUILD_DIR}/AppIcon.iconset"

cd "$ROOT_DIR"

echo "▸ Building Luster (Release)…"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/Luster"
if [ ! -f "$BIN_PATH" ]; then
    echo "Error: Luster binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "▸ Generating Retina AppIcon.icns…"
mkdir -p "$BUILD_DIR"
rm -rf "$ICONSET_DIR"
swift "${SCRIPT_DIR}/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "${BUILD_DIR}/AppIcon.icns"

echo "▸ Assembling ${APP_BUNDLE}…"
rm -rf "$APP_BUNDLE"
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources"
cp "$BIN_PATH" "${APP_BUNDLE}/Contents/MacOS/Luster"
cp "${BUILD_DIR}/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
chmod +x "${APP_BUNDLE}/Contents/MacOS/Luster"

cat > "${APP_BUNDLE}/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Luster</string>
    <key>CFBundleExecutable</key>
    <string>Luster</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.atelierastra.luster</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Luster</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>NSHumanReadableCopyright</key>
    <string>© 2026 Atelier Astra. Calm things, carefully made.</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "▸ Signing Luster.app (ad-hoc)…"
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"
plutil -lint "${APP_BUNDLE}/Contents/Info.plist"

if [ "${1:-}" = "install" ]; then
    echo "▸ Installing to /Applications/Luster.app…"
    rm -rf "/Applications/Luster.app"
    cp -R "$APP_BUNDLE" "/Applications/Luster.app"
    codesign --verify --deep --strict "/Applications/Luster.app"
    echo "✓ Installed /Applications/Luster.app"
else
    echo "✓ Built ${APP_BUNDLE}"
fi
