#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# The standalone command line tools put Swift Testing outside the SDK search path.
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
args=()
if [[ -d "$frameworks/Testing.framework" ]]; then
    args=(-Xswiftc -F -Xswiftc "$frameworks" -Xlinker -rpath -Xlinker "$frameworks")
fi
swift test --build-system native -c release --disable-xctest "${args[@]}" "$@"
