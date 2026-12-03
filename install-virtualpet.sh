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
/usr/bin/python3 - "$project" "$destination" <<'PY'
import ctypes
import fcntl
import os
from pathlib import Path
import shutil
import subprocess
import sys

project, destination = map(Path, sys.argv[1:])
app = destination / "VirtualPet.app"
lock = os.open(destination / ".virtualpet-install.lock", os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
with os.fdopen(lock, "rb") as handle:
    try:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("VirtualPet is already being installed. Try again when that install finishes.")

    # Recover a bundle left by a previous version of the installer.
    legacy = destination / ".virtualpet-install"
    previous = legacy / "Previous.app"
    if not os.path.lexists(app) and not legacy.is_symlink() and os.path.lexists(previous):
        os.replace(previous, app)

    staging = destination / ".virtualpet-install-staging"
    if staging.is_symlink():
        sys.exit(f"Choose an Applications folder without a symbolic link at {staging}.")
    if staging.exists():
        shutil.rmtree(staging)
    staging.mkdir(mode=0o700)
    new_app = staging / app.name
    try:
        print("Building VirtualPet for this Mac…", flush=True)
        build = subprocess.run(["/bin/bash", str(project / "build.sh"), str(new_app)], pass_fds=(lock,))
        if build.returncode:
            sys.exit(build.returncode)
        if os.path.lexists(app):
            if subprocess.run(["/usr/bin/pgrep", "-u", str(os.getuid()), "-x", "VirtualPet"],
                              stdout=subprocess.DEVNULL).returncode == 0:
                sys.exit("Quit VirtualPet from the paw menu, then run this command again.")
            # Both bundles live on the same volume. The swap puts the old bundle in staging atomically.
            swap = ctypes.CDLL(None, use_errno=True).renamex_np
            swap.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
            swap.restype = ctypes.c_int
            if swap(os.fsencode(new_app), os.fsencode(app), 0x00000002):
                raise OSError(os.strerror(ctypes.get_errno()))
        else:
            os.replace(new_app, app)
    finally:
        shutil.rmtree(staging)
PY
printf 'Installed %s\nOpen VirtualPet.app to see the paw in your menu bar.\n' "$app"
/usr/bin/open -R "$app" 2>/dev/null || true
