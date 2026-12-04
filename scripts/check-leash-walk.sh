#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
output="${1:-$project/build/walk-audit}"
app="$output/WalkAudit.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -R "$project/Resources/PetSprites" "$app/Contents/Resources/"
build="$(mktemp -d "${TMPDIR:-/tmp}/virtualpet-walk-check.XXXXXXXX")"
trap 'rm -rf "$build"' EXIT
swift_include="$(dirname "$(dirname "$(xcrun --find swiftc)")")/include/swift"
overlay=()
if [[ -f "$swift_include/module.modulemap" && -f "$swift_include/bridging.modulemap" ]] &&
   [[ "$(grep -E '^module ' "$swift_include/module.modulemap")" == 'module SwiftBridging {' ]] &&
   [[ "$(grep -E '^module ' "$swift_include/bridging.modulemap")" == 'module SwiftBridging {' ]]; then
    /usr/bin/python3 - "$swift_include/module.modulemap" "$build" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[2])
(p / 'empty.modulemap').touch()
(p / 'toolchain.json').write_text(json.dumps({'version': 0, 'roots': [
    {'type': 'file', 'name': sys.argv[1], 'external-contents': str(p / 'empty.modulemap')}]}))
PY
    overlay=(-vfsoverlay "$build/toolchain.json" -Xcc -ivfsoverlay -Xcc "$build/toolchain.json")
fi
sources=()
for source in "$project"/Sources/*.swift; do
    [[ "$(basename "$source")" == App.swift ]] || sources+=("$source")
done
xcrun swiftc -Onone -whole-module-optimization -j 2 ${overlay[@]+"${overlay[@]}"} -swift-version 5 \
    -module-cache-path "$build/modules" "${sources[@]}" "$project/Tests/WalkAudit.swift" \
    -o "$app/Contents/MacOS/WalkAudit"
"$app/Contents/MacOS/WalkAudit" "$output"
