#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")" && pwd)"
destination="${1:-$project/build/VirtualPet.app}"
architecture="$(uname -m)"
if [[ "${2:-}" == "--universal" ]]; then
    architectures=(arm64 x86_64)
else
    architectures=("$architecture")
fi

build="$(mktemp -d "${TMPDIR:-/tmp}/virtualpet-build.XXXXXXXX")"
trap 'rm -rf "$build"' EXIT
app="$build/VirtualPet.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$project/Info.plist" "$app/Contents/Info.plist"
# Some Command Line Tools upgrades leave two definitions of SwiftBridging.
# Hide the redundant map for this build without editing the installed toolchain.
swift_include="$(dirname "$(dirname "$(xcrun --find swiftc)")")/include/swift"
overlay=()
if [[ -f "$swift_include/module.modulemap" && -f "$swift_include/bridging.modulemap" ]] &&
   [[ "$(grep -E '^module ' "$swift_include/module.modulemap")" == 'module SwiftBridging {' ]] &&
   [[ "$(grep -E '^module ' "$swift_include/bridging.modulemap")" == 'module SwiftBridging {' ]]; then
    /usr/bin/python3 - "$swift_include/module.modulemap" "$build" <<'OVERLAY'
import json
import sys
from pathlib import Path

directory = Path(sys.argv[2])
empty = directory / "empty.modulemap"
empty.touch()
(directory / "toolchain.json").write_text(json.dumps({
    "version": 0,
    "roots": [{"type": "file", "name": sys.argv[1], "external-contents": str(empty)}],
}))
OVERLAY
    overlay=(-vfsoverlay "$build/toolchain.json" -Xcc -ivfsoverlay -Xcc "$build/toolchain.json")
fi

executables=()
for target in "${architectures[@]}"; do
    binary="$build/VirtualPet-$target"
    xcrun swiftc -O -j 2 "${overlay[@]}" -swift-version 5 -target "$target-apple-macos13.0" \
        -module-cache-path "$build/modules-$target" "$project"/Sources/*.swift -o "$binary" &
    if [[ ${#executables[@]} == 0 ]]; then
        first_pid=$!
    else
        second_pid=$!
    fi
    executables+=("$binary")
done
wait "$first_pid"
if [[ ${#executables[@]} == 2 ]]; then
    wait "$second_pid"
    xcrun lipo -create "${executables[@]}" -output "$app/Contents/MacOS/VirtualPet"
else
    cp "${executables[0]}" "$app/Contents/MacOS/VirtualPet"
fi

"$app/Contents/MacOS/VirtualPet" --art "$build/Puppy.png"
/usr/bin/sips -s format icns "$build/Puppy.png" \
    --out "$app/Contents/Resources/Puppy.icns" >/dev/null
/usr/bin/codesign --force --sign - "$app"
mkdir -p "$(dirname "$destination")"
/usr/bin/ditto "$app" "$destination"
printf '%s\n' "$destination"
