#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
repository="${1:?Usage: scripts/package-release.sh OWNER/REPO [destination-directory]}"
destination="${2:-$project/build/releases}"
sparkle="${VIRTUALPET_SPARKLE_DIR:?Set VIRTUALPET_SPARKLE_DIR to the extracted Sparkle distribution.}"
account="${VIRTUALPET_SPARKLE_ACCOUNT:-com.virtualpet.desktop}"
: "${VIRTUALPET_DEVELOPER_ID:?Set VIRTUALPET_DEVELOPER_ID to your Developer ID Application identity.}"
: "${VIRTUALPET_NOTARY_PROFILE:?Set VIRTUALPET_NOTARY_PROFILE to your notarytool keychain profile.}"

if [[ ! "$repository" =~ ^[a-zA-Z0-9-]+/[a-zA-Z0-9._-]+$ ]]; then
    printf '%s\n' "Use the GitHub repository name in OWNER/REPO form." >&2
    exit 1
fi
if [[ ! -x "$sparkle/bin/generate_keys" || ! -x "$sparkle/bin/generate_appcast" ]]; then
    printf '%s\n' "Use the full Sparkle release archive, which includes the signing tools." >&2
    exit 1
fi

version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$project/Info.plist")"
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf '%s\n' "Set CFBundleShortVersionString to a numeric version like 0.3.0." >&2
    exit 1
fi

staging="$(mktemp -d "${TMPDIR:-/tmp}/virtualpet-release.XXXXXXXX")"
trap 'rm -rf "$staging"' EXIT
origin="https://github.com/$repository/releases"
tag="v$version"
archive="VirtualPet-$version.zip"

export VIRTUALPET_UPDATE_PUBLIC_KEY="$("$sparkle/bin/generate_keys" --account "$account" -p)"
export VIRTUALPET_UPDATE_FEED="$origin/latest/download/appcast.xml"

/bin/bash "$project/scripts/package-notarized.sh" "$staging/assets"
"$sparkle/bin/generate_appcast" --account "$account" --maximum-deltas 0 \
    --download-url-prefix "$origin/download/$tag/" "$staging/assets"

# Confirm the appcast describes the exact archive that will be uploaded.
# The signing tool exits successfully even if it cannot find a valid update.
/usr/bin/python3 - "$staging/assets/appcast.xml" "$staging/assets/$archive" "$origin/download/$tag/$archive" <<'PY'
import base64
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

feed, archive, url = sys.argv[1:]
data = Path(feed).read_bytes()
root = ET.fromstring(data)
enclosure = root.find("./channel/item/enclosure")
if enclosure is None or enclosure.get("url") != url:
    raise SystemExit("Appcast URL does not match the release archive.")
signature = enclosure.get("{http://www.andymatuschak.org/xml-namespaces/sparkle}edSignature", "")
if len(base64.b64decode(signature, validate=True)) != 64:
    raise SystemExit("The release archive has no valid signature field.")
if enclosure.get("length") != str(Path(archive).stat().st_size):
    raise SystemExit("Appcast length does not match the release archive.")
block = re.search(rb"<!-- sparkle-signatures:\nedSignature: ([A-Za-z0-9+/]{86}==)\nlength: ([0-9]+)\n-->\n?\Z", data)
if block is None or int(block[2]) != block.start():
    raise SystemExit("The appcast has no signed-feed signature.")
PY

mkdir -p "$destination"
cp "$staging/assets/$archive" "$staging/assets/appcast.xml" "$destination/"
printf '%s\n' "$destination/$archive" "$destination/appcast.xml"
