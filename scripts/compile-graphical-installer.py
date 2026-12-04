#!/usr/bin/env python3
"""Package the launcher and its detached worker as one downloadable script."""

import argparse
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory


def compile_installer(output: Path, launcher: str, worker: str) -> None:
    token = "__VIRTUALPET_INSTALLER_WORKER__"
    if launcher.count(token) != 1:
        raise ValueError("Expected one worker placeholder in the installer")
    escaped_worker = worker.replace("\\", "\\\\").replace('"', '\\"')
    with TemporaryDirectory(prefix="virtualpet-installer-") as work:
        source = Path(work) / "Install-VirtualPet.applescript"
        source.write_text(launcher.replace(token, escaped_worker), encoding="utf-8")
        subprocess.run(["/usr/bin/osacompile", "-o", output.resolve(), source], check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="Destination for Install-VirtualPet.scpt")
    project = Path(__file__).resolve().parent.parent
    compile_installer(
        parser.parse_args().output,
        (project / "install-virtualpet.applescript").read_text(encoding="utf-8"),
        (project / "installer-worker.applescript").read_text(encoding="utf-8"),
    )
