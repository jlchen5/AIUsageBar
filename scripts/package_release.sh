#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="AIUsageBar"
DEFAULT_VERSION="v$(cat "$ROOT_DIR/VERSION" 2>/dev/null | tr -d '[:space:]' || echo "1.0.0")"
VERSION="${1:-$DEFAULT_VERSION}"
shift || true

ARCH="$(uname -m)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
ZIP_NAME="${APP_NAME}-${VERSION}-macos-${ARCH}.zip"
DMG_NAME="${APP_NAME}-${VERSION}-macos-${ARCH}.dmg"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"
DMG_PATH="$DIST_DIR/$DMG_NAME"
SUMS_PATH="$DIST_DIR/SHA256SUMS.txt"

APP_VERSION="${VERSION#v}" "$ROOT_DIR/scripts/build_app.sh" "$@"

echo "🗜️ Creating ZIP archive ($ZIP_NAME)..."
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

echo "💿 Creating DMG image ($DMG_NAME)..."
rm -f "$DMG_PATH"
DMG_STAGE="$(mktemp -d /tmp/aiusagebar_dmg.XXXXXX)"
cp -R "$APP_BUNDLE" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
DMG_CREATED=false
if hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$DMG_STAGE" \
    -ov \
    -format UDZO \
    "$DMG_PATH" >/dev/null; then
    DMG_CREATED=true
else
    if [ "${CI:-false}" = "true" ]; then
        rm -rf "$DMG_STAGE"
        exit 1
    fi
    echo "⚠️ Skipping DMG in restricted environment (ZIP archive created successfully)."
fi
rm -rf "$DMG_STAGE"

echo "🔐 Generating SHA256 checksums..."
cd "$DIST_DIR"
if [ "$DMG_CREATED" = "true" ]; then
    shasum -a 256 "$ZIP_NAME" "$DMG_NAME" > "$SUMS_PATH"
    echo "✅ Release artifacts ready:"
    ls -lh "$ZIP_PATH" "$DMG_PATH" "$SUMS_PATH"
else
    shasum -a 256 "$ZIP_NAME" > "$SUMS_PATH"
    echo "✅ Release artifacts ready:"
    ls -lh "$ZIP_PATH" "$SUMS_PATH"
fi
cat "$SUMS_PATH"
