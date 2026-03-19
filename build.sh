#!/bin/bash
# build.sh — Build VersionShelf.app without Xcode
set -e

BINARY_NAME="VersionShelf"
APP_NAME="VersionShelf.app"
BUILD_CONFIG="${1:-debug}"  # pass "release" as first arg for optimised build

if [ "$BUILD_CONFIG" = "release" ]; then
    swift build -c release
    BINARY_PATH=".build/release/$BINARY_NAME"
else
    swift build
    BINARY_PATH=".build/debug/$BINARY_NAME"
fi

# ── Assemble .app bundle ──────────────────────────────────────────────────────
APP_DIR="build/$APP_NAME"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RESOURCES_DIR="$APP_DIR/Contents/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# Copy binary
cp "$BINARY_PATH" "$MACOS_DIR/$BINARY_NAME"

# Copy Info.plist
cp "VersionShelf/Info.plist" "$APP_DIR/Contents/Info.plist"

# Copy asset catalog resources (if any compiled assets exist)
if [ -d ".build/release/VersionShelf.resources" ]; then
    cp -r ".build/release/VersionShelf.resources/." "$RESOURCES_DIR/"
elif [ -d ".build/debug/VersionShelf.resources" ]; then
    cp -r ".build/debug/VersionShelf.resources/." "$RESOURCES_DIR/"
fi

# ── Code sign (ad-hoc, no Developer ID needed for local use) ─────────────────
codesign --force --sign - --entitlements "VersionShelf/VersionShelf.entitlements" "$APP_DIR"

echo ""
echo "✅  Built: build/$APP_NAME"
echo ""
echo "To run:  open build/$APP_NAME"
echo "         (look for the icon in your menu bar)"
