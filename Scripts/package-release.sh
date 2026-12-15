#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

./Scripts/build-app.sh release
rm -f dist/Clext.zip dist/Clext.zip.sha256
ditto -c -k --norsrc --noextattr --keepParent dist/Clext.app dist/Clext.zip
(
    cd dist
    shasum -a 256 Clext.zip > Clext.zip.sha256
)

plutil -extract CFBundleShortVersionString raw Resources/Info.plist
du -h dist/Clext.zip
