#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
build="$(mktemp -d "${TMPDIR:-/tmp}/virtualpet-iphone-tests.XXXXXXXX")"
trap 'rm -rf "$build"' EXIT
source "$project/scripts/swift-module-overlay.sh"
virtualpet_swift_overlay "$build"

sources=()
for source in "$project"/Sources/*.swift; do
    [[ "${source##*/}" == App.swift ]] || sources+=("$source")
done

xcrun swiftc -j 2 -swift-version 5 -target "$(uname -m)-apple-macos13.0" \
    ${overlay[@]+"${overlay[@]}"} -module-cache-path "$build/modules" \
    "${sources[@]}" "$project/Tests/CompanionRoundTrip.swift" \
    "$project/Tests/CompanionSyncTests.swift" -o "$build/CompanionRoundTrip"

"$build/CompanionRoundTrip" --unit
VIRTUALPET_ROUND_TRIP="$build/CompanionRoundTrip" \
    node --test "$project/Tests/companion-round-trip.test.mjs"
