#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> 0. Checking that OSAX_VERSION changed with the scripting addition..."
./scripts/check-osax-version.sh

echo "==> 1. Building, signing and archiving the release binary (make archive)..."
make archive

VERSION=$(./bin/yabai-plus --version)
echo "==> Version: $VERSION"

ARCHIVE="bin/${VERSION}.tar.gz"
if [[ -f "$ARCHIVE" ]]; then
    SHA=$(shasum -a 256 "$ARCHIVE" | awk '{print $1}')
    echo "$SHA  $(basename "$ARCHIVE")" > "${ARCHIVE}.sha256"
    echo "==> Archive created: $ARCHIVE"
    echo "==> SHA-256: $SHA"
fi

echo "==> 2. Checking Apple Notary Service status..."
xcrun notarytool history --keychain-profile "yabai-profile" 2>/dev/null || true

echo "==> Done! Ready for release distribution."
