#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
node "$project/Mobile/prepare-assets.mjs"
bash "$project/Widgets/prepare.sh" "$project/Mobile/public"

printf 'iPhone app and widget files are ready in %s\n' "$project/Mobile/public"
