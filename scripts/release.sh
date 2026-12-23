#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> 0. Checking that OSAX_VERSION changed with the scripting addition..."
./scripts/check-osax-version.sh

echo "==> 1. Building and signing the application (make archive)..."
make archive

APP="bin/yabai+.app"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")"
ARCHIVE="bin/yabai-plus-v${VERSION}.zip"

echo "==> 2. Waiting for Apple to notarize ${VERSION}..."
xcrun notarytool submit "$ARCHIVE" --keychain-profile "yabai-profile" --wait
xcrun stapler staple "$APP"

echo "==> 3. Packing it again, with the ticket in it..."
rm "$ARCHIVE"
ditto -c -k --keepParent "$APP" "$ARCHIVE"
(cd bin && shasum -a 256 "$(basename "$ARCHIVE")" | tee "$(basename "$ARCHIVE").sha256")

echo "==> Done: $ARCHIVE"
