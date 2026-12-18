#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
./Scripts/build-app.sh release
VERSION="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
WORK="$(mktemp -d "$ROOT/.build/release-assets.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
mkdir "$WORK/volume"
ditto --norsrc --noextattr dist/Clext.app "$WORK/volume/Clext.app"
ln -s /Applications "$WORK/volume/Applications"
hdiutil create -quiet -fs HFS+ -format UDZO -volname "Clext $VERSION" \
    -srcfolder "$WORK/volume" "$WORK/Clext.dmg"
hdiutil verify -quiet "$WORK/Clext.dmg"
ditto -c -k --norsrc --noextattr --keepParent dist/Clext.app "$WORK/Clext.zip"
(
    cd "$WORK"
    for artifact in Clext.dmg Clext.zip; do
        shasum -a 256 "$artifact" > "$artifact.sha256"
        shasum -a 256 -c "$artifact.sha256"
        mv "$artifact" "$artifact.sha256" "$ROOT/dist/"
    done
)
echo "Clext $VERSION"
du -h dist/Clext.dmg dist/Clext.zip
