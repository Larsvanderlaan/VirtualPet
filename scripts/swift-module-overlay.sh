# Source this file after creating the scratch directory used for the Swift build.
virtualpet_swift_overlay() {
    local scratch="$1"
    local swift_include
    swift_include="$(dirname "$(dirname "$(xcrun --find swiftc)")")/include/swift"
    overlay=()
    if [[ -f "$swift_include/module.modulemap" && -f "$swift_include/bridging.modulemap" ]] &&
       [[ "$(grep -E '^module ' "$swift_include/module.modulemap")" == 'module SwiftBridging {' ]] &&
       [[ "$(grep -E '^module ' "$swift_include/bridging.modulemap")" == 'module SwiftBridging {' ]]; then
        /usr/bin/python3 - "$swift_include/module.modulemap" "$scratch" <<'OVERLAY'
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
        overlay=(-vfsoverlay "$scratch/toolchain.json" -Xcc -ivfsoverlay -Xcc "$scratch/toolchain.json")
    fi
}
