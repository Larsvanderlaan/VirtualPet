#!/bin/bash
set -euo pipefail

widget_dir="$(cd "$(dirname "$0")" && pwd)"
project_dir="$(dirname "$widget_dir")"
destination="${1:-$project_dir/Mobile/public}"
temporary="$(mktemp -d "${TMPDIR:-/tmp}/virtualpet-widget.XXXXXXXX")"
trap 'rm -rf "$temporary"' EXIT

source "$project_dir/scripts/swift-module-overlay.sh"
virtualpet_swift_overlay "$temporary"
xcrun swiftc -module-cache-path "$temporary/modules" ${overlay[@]+"${overlay[@]}"} \
  "$widget_dir/MakePortraits.swift" -o "$temporary/MakePortraits"
"$temporary/MakePortraits" "$project_dir/Resources/PetSprites" "$temporary/art"
mkdir -p "$destination/widget/art"
cp "$widget_dir/VirtualPet.js" "$destination/virtualpet-widget.js"
cp "$widget_dir/index.html" "$widget_dir/setup.js" "$widget_dir/widget.css" "$destination/widget/"
cp "$temporary/art/"*.png "$destination/widget/art/"
