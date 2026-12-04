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
cp -R "$project/Resources/PetSprites" "$app/Contents/Resources/"
cp -R "$project/Resources/Beds" "$app/Contents/Resources/"
cp -R "$project/Resources/Sounds" "$app/Contents/Resources/"
plist="$app/Contents/Info.plist"
updater=()
sparkle="${VIRTUALPET_SPARKLE_DIR:-}"
feed="${VIRTUALPET_UPDATE_FEED:-}"
key="${VIRTUALPET_UPDATE_PUBLIC_KEY:-}"
relay="${VIRTUALPET_RELAY_URL:-}"
developer_id="${VIRTUALPET_DEVELOPER_ID:-}"

if [[ -n "$developer_id" ]] && [[ "$developer_id" != "Developer ID Application: "* ]]; then
    printf '%s\n' "Set VIRTUALPET_DEVELOPER_ID to your Developer ID Application identity." >&2
    exit 1
fi
if [[ -n "$developer_id" ]] && ! /usr/bin/security find-identity -v -p codesigning | /usr/bin/grep -F "\"$developer_id\"" >/dev/null; then
    printf '%s\n' "The Developer ID Application certificate and private key must be available in the Mac's keychain." >&2
    exit 1
fi

if [[ -n "$sparkle$feed$key" ]]; then
    if [[ ! -d "$sparkle/Sparkle.framework" || -z "$feed" || -z "$key" ]]; then
        printf '%s\n' "Set VIRTUALPET_SPARKLE_DIR, VIRTUALPET_UPDATE_FEED, and VIRTUALPET_UPDATE_PUBLIC_KEY together." >&2
        exit 1
    fi
    /usr/bin/python3 - "$feed" "$key" <<'PY'
import base64
import binascii
import sys
from urllib.parse import urlsplit

feed = urlsplit(sys.argv[1])
if feed.scheme != "https" or not feed.hostname or feed.username or feed.password or feed.fragment:
    raise SystemExit("The update feed needs an HTTPS URL.")
try:
    public_key = base64.b64decode(sys.argv[2], validate=True)
except binascii.Error:
    raise SystemExit("The update public key needs valid base64.")
if len(public_key) != 32:
    raise SystemExit("The update public key needs 32 bytes.")
PY
    /usr/bin/plutil -insert SUFeedURL -string "$feed" "$plist"
    /usr/bin/plutil -insert SUPublicEDKey -string "$key" "$plist"
    /usr/bin/plutil -insert SUEnableAutomaticChecks -bool YES "$plist"
    /usr/bin/plutil -insert SUAutomaticallyUpdate -bool NO "$plist"
    /usr/bin/plutil -insert SUVerifyUpdateBeforeExtraction -bool YES "$plist"
    /usr/bin/plutil -insert SURequireSignedFeed -bool YES "$plist"
    /usr/bin/plutil -insert SUSignedFeedFailureExpirationInterval -integer 0 "$plist"
    mkdir -p "$app/Contents/Frameworks"
    /usr/bin/ditto "$sparkle/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
    if [[ -f "$sparkle/LICENSE" ]]; then
        cp "$sparkle/LICENSE" "$app/Contents/Resources/Sparkle-License.txt"
    fi
    updater=(-D VIRTUALPET_SPARKLE -F "$app/Contents/Frameworks" -framework Sparkle
             -Xlinker -rpath -Xlinker @executable_path/../Frameworks)
fi

if [[ -n "$relay" ]]; then
    /usr/bin/python3 - "$relay" <<'PY'
import sys
from urllib.parse import urlsplit

relay = urlsplit(sys.argv[1])
if (relay.scheme != "https" or not relay.hostname or relay.username or relay.password
        or relay.path not in ("", "/") or relay.query or relay.fragment):
    raise SystemExit("The shared relay needs an HTTPS origin.")
PY
    /usr/bin/plutil -insert VirtualPetRelayURL -string "$relay" "$plist"
fi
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
    xcrun swiftc -O -j 2 ${overlay[@]+"${overlay[@]}"} ${updater[@]+"${updater[@]}"} -swift-version 5 -target "$target-apple-macos13.0" \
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
if [[ -n "$developer_id" ]]; then
    signing=(--force --sign "$developer_id" --timestamp --options runtime)
    if [[ -n "$sparkle" ]]; then
        framework="$app/Contents/Frameworks/Sparkle.framework"
        version="$framework/Versions/Current"
        /usr/bin/codesign "${signing[@]}" "$version/XPCServices/Installer.xpc"
        /usr/bin/codesign "${signing[@]}" --preserve-metadata=entitlements "$version/XPCServices/Downloader.xpc"
        /usr/bin/codesign "${signing[@]}" "$version/Autoupdate"
        /usr/bin/codesign "${signing[@]}" "$version/Updater.app"
        /usr/bin/codesign "${signing[@]}" "$framework"
    fi
    /usr/bin/codesign "${signing[@]}" "$app"
else
    /usr/bin/codesign --force --sign - "$app"
fi
/usr/bin/codesign --verify --deep --strict "$app"
mkdir -p "$(dirname "$destination")"
/usr/bin/ditto "$app" "$destination"
printf '%s\n' "$destination"

# Run the temporary offscreen water check on the macOS pull request build.
if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
    audit="$build/DrinkAudit.app"
    mkdir -p "$audit/Contents/MacOS"
    cp "$project/Info.plist" "$audit/Contents/Info.plist"
    ln -s "$app/Contents/Resources" "$audit/Contents/Resources"
    sed 's/^private final class DishCanvas/final class DishCanvas/' \
        "$project/Sources/DiningBowl.swift" > "$build/DiningBowl.swift"
    audit_sources=()
    for source in "$project"/Sources/*.swift; do
        case "$source" in
            */App.swift|*/DiningBowl.swift) ;;
            *) audit_sources+=("$source") ;;
        esac
    done
    xcrun swiftc -O -j 2 ${overlay[@]+"${overlay[@]}"} -swift-version 5 \
        -target "$architecture-apple-macos13.0" -module-cache-path "$build/modules-$architecture" \
        "${audit_sources[@]}" "$build/DiningBowl.swift" "$project/scripts/check-drinking.swift" \
        -o "$audit/Contents/MacOS/DrinkAudit"
    "$audit/Contents/MacOS/DrinkAudit" "$build/drink.jpg"
    /usr/bin/python3 - "$build/drink.jpg" <<'AUDIT_IMAGE'
import base64
import pathlib
import sys
image = base64.b64encode(pathlib.Path(sys.argv[1]).read_bytes()).decode()
for i in range(0, len(image), 3000):
    print("DRINK_PREVIEW " + image[i:i+3000])
AUDIT_IMAGE
fi
