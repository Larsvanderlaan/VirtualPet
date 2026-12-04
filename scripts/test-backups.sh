#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
build="$(mktemp -d "${TMPDIR:-/tmp}/virtualpet-backup-tests.XXXXXXXX")"
trap 'rm -rf "$build"' EXIT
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

xcrun swiftc -j 2 -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
    ${overlay[@]+"${overlay[@]}"} -module-cache-path "$build/modules" \
    "$project/Sources/Pet.swift" "$project/Sources/DogTemperament.swift" \
    "$project/Sources/Backup.swift" "$project/Sources/AutomaticBackups.swift" \
    "$project/Sources/Social.swift" "$project/Sources/PetDecor.swift" \
    "$project/Sources/VisitActivity.swift" "$project/Sources/PuppySetup.swift" \
    "$project/tests/AutomaticBackupsTests.swift" -o "$build/check-backups"
"$build/check-backups"
