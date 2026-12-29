#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MacWall"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
INFO_PLIST="$ROOT_DIR/Resources/Info.plist"

SKIP_BUILD=false

for arg in "$@"; do
    case "$arg" in
        --skip-build)
            SKIP_BUILD=true
            ;;
        -h|--help)
            echo "Usage: $0 [--skip-build]"
            echo ""
            echo "Options:"
            echo "  --skip-build  Skip running scripts/build_app.sh and package existing dist/MacWall.app"
            exit 0
            ;;
        *)
            echo "Error: Unknown argument: $arg" >&2
            echo "Usage: $0 [--skip-build]" >&2
            exit 1
            ;;
    esac
done

if [[ ! -f "$INFO_PLIST" ]]; then
    echo "Error: Info.plist not found at $INFO_PLIST" >&2
    exit 1
fi

VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$INFO_PLIST")"
if [[ -z "$VERSION" ]]; then
    echo "Error: Could not read CFBundleShortVersionString from $INFO_PLIST" >&2
    exit 1
fi

if [[ "$SKIP_BUILD" == "false" ]]; then
    echo "==> Building $APP_NAME.app..."
    "$ROOT_DIR/scripts/build_app.sh"
fi

if [[ ! -d "$APP_BUNDLE" ]]; then
    echo "Error: App bundle not found at $APP_BUNDLE" >&2
    echo "Run ./scripts/build_app.sh first or omit --skip-build." >&2
    exit 1
fi

mkdir -p "$DIST_DIR"
DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION.dmg"
BASE_TMP="${TMPDIR:-/tmp}"
STAGING_DIR="$(mktemp -d "${BASE_TMP%/}/macwall-dmg.XXXXXX")"

cleanup() {
    rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

echo "==> Staging DMG contents in $STAGING_DIR..."
cp -R "$APP_BUNDLE" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

echo "==> Creating $DMG_PATH..."
hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"

echo ""
echo "DMG created: $DMG_PATH"
echo "SHA-256:     $SHA256"
