#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/virtualpet-bedtime-tests.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
cache="${VIRTUALPET_TEST_MODULE_CACHE:-$work/modules}"
# Match build.sh's workaround for duplicate SwiftBridging maps in some CLT installs.
include="$(dirname "$(dirname "$(xcrun --find swiftc)")")/include/swift"
overlay=()
if [[ -f "$include/module.modulemap" && -f "$include/bridging.modulemap" ]] &&
   [[ "$(grep -E '^module ' "$include/module.modulemap")" == 'module SwiftBridging {' ]] &&
   [[ "$(grep -E '^module ' "$include/bridging.modulemap")" == 'module SwiftBridging {' ]]; then
    /usr/bin/python3 - "$include/module.modulemap" "$work" <<'PY'
import json, sys
from pathlib import Path
work = Path(sys.argv[2])
empty = work / 'empty.modulemap'
empty.touch()
(work / 'overlay.json').write_text(json.dumps({'version': 0, 'roots': [
    {'type': 'file', 'name': sys.argv[1], 'external-contents': str(empty)}]}))
PY
    overlay=(-vfsoverlay "$work/overlay.json" -Xcc -ivfsoverlay -Xcc "$work/overlay.json")
fi
xcrun swiftc -swift-version 5 -module-cache-path "$cache" ${overlay[@]+"${overlay[@]}"} \
    "$project/Sources/ActivityPacing.swift" "$project/Sources/CursorAmbush.swift" "$project/Sources/HiddenTreat.swift" \
    "$project/Tests/ActivityPacingTests.swift" -o "$work/pacing-tests"
"$work/pacing-tests"
app="$work/BedtimeTests.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -R "$project/Resources/." "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>BedtimeTests</string>
<key>CFBundleIdentifier</key><string>dev.virtualpet.bedtime-tests</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
sources=()
for path in "$project"/Sources/*.swift; do
    case "${path##*/}" in App.swift|Controller.swift|Panel.swift) continue;; esac
    sources+=("$path")
done
xcrun swiftc -j 2 -swift-version 5 -module-cache-path "$cache" ${overlay[@]+"${overlay[@]}"} \
    "${sources[@]}" "$project/Tests/BedtimeTests.swift" -o "$app/Contents/MacOS/BedtimeTests"
if [[ "${VIRTUALPET_HEADLESS_TESTS:-0}" == 1 ]]; then
    "$app/Contents/MacOS/BedtimeTests" --headless ${1:+"$1"}
else
    "$app/Contents/MacOS/BedtimeTests" ${1:+"$1"}
fi
