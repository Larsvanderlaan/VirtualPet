#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")" && pwd)"
if [[ $# -gt 1 ]]; then
    printf '%s\n' "Usage: bash install-virtualpet.sh [Applications folder]" >&2
    exit 1
fi

default_destination() {
    local shared="$1" personal="$2"
    if [[ -w "$shared" && -e "$shared/Pawalong.app" ]]; then
        printf '%s\n' "$shared"
    elif [[ -e "$personal/Pawalong.app" || -e "$personal/VirtualPet.app" ]]; then
        printf '%s\n' "$personal"
    elif [[ -w "$shared" ]]; then
        printf '%s\n' "$shared"
    else
        printf '%s\n' "$personal"
    fi
}

destination="${1:-$(default_destination /Applications "$HOME/Applications")}"

if [[ "$(uname -s)" != Darwin ]] || [[ "$(sw_vers -productVersion | cut -d. -f1)" -lt 13 ]]; then
    printf '%s\n' "Pawalong requires macOS 13 or later." >&2
    exit 1
fi

if ! /usr/bin/xcode-select -p >/dev/null 2>&1; then
    printf '%s\n' "Install Apple's free Command Line Tools, then run this command again."
    /usr/bin/xcode-select --install
    exit 1
fi

app="$destination/Pawalong.app"
if [[ -e "$app" || -e "$destination/VirtualPet.app" ]] && /usr/bin/pgrep -u "$UID" -x VirtualPet >/dev/null; then
    printf '%s\n' "Quit the app from the paw menu, then run this command again." >&2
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
app = destination / "Pawalong.app"
old_app = destination / "VirtualPet.app"
lock = os.open(destination / ".virtualpet-install.lock", os.O_CREAT | os.O_RDONLY | os.O_NOFOLLOW, 0o644)
with os.fdopen(lock, "rb") as handle:
    try:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("Pawalong is already being installed. Try again when that install finishes.")

    # Recover a bundle left by a previous version of the installer.
    legacy = destination / ".virtualpet-install"
    previous = legacy / "Previous.app"
    if (not os.path.lexists(app) and not os.path.lexists(old_app)
            and not legacy.is_symlink() and os.path.lexists(previous)):
        os.replace(previous, old_app)
    installed = old_app if not os.path.lexists(app) and os.path.lexists(old_app) else app

    staging = destination / ".virtualpet-install-staging"
    if staging.is_symlink():
        sys.exit(f"Choose an Applications folder without a symbolic link at {staging}.")
    if staging.exists():
        shutil.rmtree(staging)
    staging.mkdir(mode=0o700)
    new_app = staging / app.name
    try:
        print("Building Pawalong for this Mac…", flush=True)
        build = subprocess.run(["/bin/bash", str(project / "build.sh"), str(new_app)], pass_fds=(lock,))
        if build.returncode:
            sys.exit(build.returncode)
        if os.path.lexists(installed):
            if subprocess.run(["/usr/bin/pgrep", "-u", str(os.getuid()), "-x", "VirtualPet"],
                              stdout=subprocess.DEVNULL).returncode == 0:
                sys.exit("Quit the app from the paw menu, then run this command again.")
            rename = ctypes.CDLL(None, use_errno=True).renamex_np
            rename.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
            rename.restype = ctypes.c_int
            rename_swap, rename_excl = 0x00000002, 0x00000004
            app_path, old_path = os.fsencode(app), os.fsencode(old_app)
            renamed = installed == old_app
            if renamed and rename(old_path, app_path, rename_excl):
                raise OSError(os.strerror(ctypes.get_errno()))
            # Both bundles are on one volume, so the old app goes into staging atomically.
            if rename(os.fsencode(new_app), app_path, rename_swap):
                error = ctypes.get_errno()
                if renamed:
                    rename(app_path, old_path, rename_excl)
                raise OSError(error, os.strerror(error))
        else:
            os.replace(new_app, app)
    finally:
        shutil.rmtree(staging)
PY
printf 'Installed %s\nOpen Pawalong.app to see the paw in your menu bar.\n' "$app"
/usr/bin/open -R "$app" 2>/dev/null || true
