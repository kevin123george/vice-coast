#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${BUILD_DIR}/Vice Coast.app"
ICONSET_DIR="${BUILD_DIR}/AppIcon.iconset"

cd "$ROOT_DIR"

echo "▸ Building Vice Coast (Release)…"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/ViceCoast"
if [ ! -f "$BIN_PATH" ]; then
    echo "Error: ViceCoast binary not found at $BIN_PATH" >&2
    exit 1
fi

echo "▸ Generating Retina AppIcon.icns…"
mkdir -p "$BUILD_DIR"
swift "${SCRIPT_DIR}/generate_icon.swift" "$ICONSET_DIR"
iconutil -c icns "$ICONSET_DIR" -o "${BUILD_DIR}/AppIcon.icns"

echo "▸ Assembling ${APP_BUNDLE}…"
rm -rf "$APP_BUNDLE"
mkdir -p "${APP_BUNDLE}/Contents/MacOS" "${APP_BUNDLE}/Contents/Resources"
cp "$BIN_PATH" "${APP_BUNDLE}/Contents/MacOS/ViceCoast"
cp "${BUILD_DIR}/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
cp "${ROOT_DIR}/Sources/ViceCoast/Resources/bamberg-map-data.json" "${APP_BUNDLE}/Contents/Resources/bamberg-map-data.json"
cp "${ROOT_DIR}/Sources/ViceCoast/Resources/bamberg-terrain.json" "${APP_BUNDLE}/Contents/Resources/bamberg-terrain.json"
# Also copy SwiftPM resource bundle if generated alongside binary
BIN_DIR="$(dirname "$BIN_PATH")"
if [ -d "${BIN_DIR}/ViceCoast_ViceCoast.bundle" ]; then
    cp -R "${BIN_DIR}/ViceCoast_ViceCoast.bundle" "${APP_BUNDLE}/Contents/Resources/"
fi

cat > "${APP_BUNDLE}/Contents/Info.plist" << 'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Vice Coast</string>
    <key>CFBundleExecutable</key>
    <string>ViceCoast</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.atelierastra.vicecoast</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Vice Coast</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>4.0.0</string>
    <key>CFBundleVersion</key>
    <string>5</string>
    <key>NSHumanReadableCopyright</key>
    <string>© 2026 Atelier Astra. Calm things, carefully made.</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "▸ Signing Vice Coast.app (ad-hoc)…"
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

if [ "${1:-}" = "install" ]; then
    echo "▸ Installing to /Applications/Vice Coast.app…"
    rm -rf "/Applications/Vice Coast.app"
    cp -R "$APP_BUNDLE" "/Applications/Vice Coast.app"
    codesign --verify --deep --strict "/Applications/Vice Coast.app"
    echo "✓ Installed /Applications/Vice Coast.app"
else
    echo "✓ Built ${APP_BUNDLE}"
fi
