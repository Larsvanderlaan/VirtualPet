#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")" && pwd)"
destination="${1:-$HOME/Applications}"
if [[ $# -gt 1 ]]; then
    printf '%s\n' "Usage: bash install-virtualpet.sh [Applications folder]" >&2
    exit 1
fi

if [[ "$(uname -s)" != Darwin ]] || [[ "$(sw_vers -productVersion | cut -d. -f1)" -lt 13 ]]; then
    printf '%s\n' "VirtualPet requires macOS 13 or later." >&2
    exit 1
fi

if ! /usr/bin/xcode-select -p >/dev/null 2>&1; then
    printf '%s\n' "Install Apple's free Command Line Tools, then run this command again."
    /usr/bin/xcode-select --install
    exit 1
fi

app="$destination/VirtualPet.app"
if [[ -e "$app" ]] && /usr/bin/pgrep -u "$UID" -x VirtualPet >/dev/null; then
    printf '%s\n' "Quit VirtualPet from the paw menu, then run this command again." >&2
    exit 1
fi

mkdir -p "$destination"
staging="$destination/.virtualpet-install"
if ! mkdir "$staging"; then
    printf '%s\n' "Another install may be in progress. Check $staging before retrying." >&2
    exit 1
fi
previous="$staging/Previous.app"
cleanup() {
    if [[ ( -e "$previous" || -L "$previous" ) && ! -e "$app" && ! -L "$app" ]] &&
       ! mv "$previous" "$app"; then
        printf 'Your prior app is at %s\n' "$previous" >&2
        return
    fi
    rm -rf "$staging"
}
trap cleanup EXIT

printf '%s\n' "Building VirtualPet for this Mac…"
/bin/bash "$project/build.sh" "$staging/VirtualPet.app"
if [[ -e "$app" || -L "$app" ]]; then
    mv "$app" "$previous"
fi
mv "$staging/VirtualPet.app" "$app"
printf 'Installed %s\nOpen VirtualPet.app to see the paw in your menu bar.\n' "$app"
/usr/bin/open -R "$app" 2>/dev/null || true
