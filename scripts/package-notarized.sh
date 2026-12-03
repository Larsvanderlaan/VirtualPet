#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
destination="${1:-$project/build/releases}"
: "${VIRTUALPET_DEVELOPER_ID:?Set VIRTUALPET_DEVELOPER_ID to your Developer ID Application identity.}"
profile="${VIRTUALPET_NOTARY_PROFILE:?Set VIRTUALPET_NOTARY_PROFILE to your notarytool keychain profile.}"

staging="$(mktemp -d "${TMPDIR:-/tmp}/virtualpet-notary.XXXXXXXX")"
trap 'rm -rf "$staging"' EXIT
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$project/Info.plist")"
archive="VirtualPet-$version.zip"
app="$staging/VirtualPet.app"

"$project/build.sh" "$app" --universal
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$staging/submission.zip"
xcrun notarytool submit "$staging/submission.zip" --keychain-profile "$profile" \
    --wait --timeout 20m --output-format json > "$staging/result.json"
/usr/bin/python3 - "$staging/result.json" <<'PY'
import json
import sys
from pathlib import Path

result = json.loads(Path(sys.argv[1]).read_text())
if result.get("status") != "Accepted":
    raise SystemExit(f"Apple notarization status: {result.get('status')}. Submission: {result.get('id')}")
PY
xcrun stapler staple "$app"
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$app" "$staging/$archive"

# Assess the copy recipients will actually extract from the release ZIP.
/usr/bin/ditto -x -k "$staging/$archive" "$staging/verify"
verified="$staging/verify/VirtualPet.app"
xcrun stapler validate "$verified"
/usr/bin/codesign --verify --deep --strict "$verified"
if [[ -x /usr/bin/syspolicy_check ]]; then
    /usr/bin/syspolicy_check distribution "$verified"
else
    /usr/sbin/spctl --assess --type execute "$verified"
fi

mkdir -p "$destination"
cp "$staging/$archive" "$destination/"
printf '%s\n' "$destination/$archive"
