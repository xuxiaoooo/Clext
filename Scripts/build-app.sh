#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [[ "${1:-}" == "clean" ]]; then
    rm -rf "$ROOT/.build" "$ROOT/dist"
    echo "已清理构建缓存和构建产物"
    exit 0
fi

CONFIGURATION="${1:-release}"
cd "$ROOT"
swift build --build-system native --configuration "$CONFIGURATION"
BIN_PATH="$(swift build --build-system native --configuration "$CONFIGURATION" --show-bin-path)"
APP_PATH="$ROOT/dist/Clext.app"
TEMP_APP_PATH="$ROOT/dist/.Clext.app.tmp"

rm -rf "$TEMP_APP_PATH"
mkdir -p "$TEMP_APP_PATH/Contents/MacOS" "$TEMP_APP_PATH/Contents/Resources"
cp "$BIN_PATH/Clext" "$TEMP_APP_PATH/Contents/MacOS/Clext"
cp "$ROOT/Resources/Info.plist" "$TEMP_APP_PATH/Contents/Info.plist"
chmod +x "$TEMP_APP_PATH/Contents/MacOS/Clext"
SIGNING_IDENTITY="${CLEXT_CODESIGN_IDENTITY:-Clext Local Code Signing}"
IDENTITIES="$(security find-identity -p codesigning)"
if [[ "$SIGNING_IDENTITY" != "-" && "$IDENTITIES" == *"$SIGNING_IDENTITY"* ]]; then
    codesign --force --sign "$SIGNING_IDENTITY" --timestamp=none "$TEMP_APP_PATH"
    echo "签名身份：$SIGNING_IDENTITY"
else
    codesign --force --sign - --timestamp=none "$TEMP_APP_PATH"
    echo "签名身份：ad hoc"
fi

rm -rf "$APP_PATH"
mv "$TEMP_APP_PATH" "$APP_PATH"
echo "$APP_PATH"
