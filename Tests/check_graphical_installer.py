from pathlib import Path
import re, runpy, subprocess, sys, time, zipfile

root = Path(sys.argv[1])
compile_installer = runpy.run_path("scripts/compile-graphical-installer.py")["compile_installer"]
launcher = Path("install-virtualpet.applescript").read_text()
assert 'use framework "AppKit"' not in launcher, "Script Editor's launcher must not open AppKit dialogs"
launcher, count = re.subn(
    r"(?ms)^on run\n.*?^end run$",
    "on run arguments\n\tmy startInstaller(item 1 of arguments, item 2 of arguments)\nend run",
    launcher, count=1,
)
assert count == 1, "Could not supply the fixture download and destination"
chooser = root / "destination-check.applescript"
chooser.write_text(launcher.replace(
    "my startInstaller(item 1 of arguments, item 2 of arguments)",
    "return my preferredApplicationsFolder(item 1 of arguments, item 2 of arguments)",
    1,
), encoding="utf-8")
shell = Path("install-virtualpet.sh").read_text()
shell_chooser = re.search(r"(?ms)^default_destination\(\) \{\n.*?^\}\n", shell)
assert shell_chooser, "Could not find the command-line installer destination selector"

shared, personal = root / "Shared Applications", root / "Personal Applications"
shared.mkdir()

def check_destination(expected):
    commands = [
        ["/usr/bin/osascript", str(chooser), str(shared), str(personal)],
        ["/bin/bash", "-c", shell_chooser.group() + '\ndefault_destination "$1" "$2"',
         "destination-check", str(shared), str(personal)],
    ]
    for command in commands:
        result = subprocess.check_output(command, text=True, timeout=5).strip()
        assert result == str(expected), f"Selected {result}, expected {expected}"

check_destination(shared)
legacy_app = personal / "VirtualPet.app"
legacy_app.mkdir(parents=True)
check_destination(personal)
shared_app = shared / "Pawalong.app"
shared_app.mkdir()
check_destination(shared)
shared_app.rmdir()
legacy_app.rmdir()
personal.rmdir()
shared.chmod(0o555)
try:
    check_destination(personal)
finally:
    shared.chmod(0o755)

launcher = launcher.replace(
    ' </dev/null >/dev/null 2>&1 &"',
    ' </dev/null >" & quoted form of (destinationFolder & "/worker.log") & " 2>&1 &"',
)
worker = Path("installer-worker.applescript").read_text()
worker = worker.replace("--proto '=https' --proto-redir '=https'", "--proto '=file'")
worker = worker.replace(
    "on run arguments\n",
    'property recordedTrace : ""\nproperty tracePath : missing value\nproperty didRetry : false\n\non run arguments\n'
    '\tset tracePath to (item 2 of arguments) & "/trace"\n',
)
worker = worker.replace(
    "on commandStatus(programPath, programArguments)\n",
    """on commandStatus(programPath, programArguments)
	set destination to (current application's NSString's stringWithString:tracePath)'s stringByDeletingLastPathComponent() as text
	if programPath is "/usr/bin/xcode-select" and (current application's NSFileManager's defaultManager()'s fileExistsAtPath:(destination & "/missing-tools")) as boolean then
		return 1
	end if
""",
    1,
)
replacement_handlers = {
    "showAlert": """on showAlert(heading, details, firstButton, secondButton, isWarning)
	if not (current application's NSThread's isMainThread() as boolean) then error "Worker alert is off the main thread"
	my recordTrace(heading)
	if heading is "Pawalong found older Apple developer tools" then
		my recordTrace(firstButton)
		return firstButton is "Download Pawalong"
	end if
	if heading is "Pawalong couldn’t finish installing" then
		my recordTrace(details)
		if details contains "test build failed" and not didRetry then
			set didRetry to true
			return true
		end if
		my recordTrace("stopped")
	end if
	return false
end showAlert""",
    "showProgress": 'on showProgress(stageText)\n\tmy recordTrace(stageText)\nend showProgress',
    "openInstalledApp": 'on openInstalledApp(destinationFolder)\n\tmy recordTrace("opened")\nend openInstalledApp',
    "openPrebuiltDownload": 'on openPrebuiltDownload()\n\tmy recordTrace("opened prebuilt download")\nend openPrebuiltDownload',
}
for handler, replacement in replacement_handlers.items():
    worker, count = re.subn(
        rf"(?ms)^on {handler}\(.*?^end {handler}$",
        lambda _: replacement, worker, count=1,
    )
    assert count == 1, f"Could not replace installer UI handler {handler}"
worker += """
on recordTrace(traceEntry)
	set recordedTrace to recordedTrace & traceEntry & linefeed
	set traceText to current application's NSString's stringWithString:recordedTrace
	traceText's writeToFile:tracePath atomically:true encoding:(current application's NSUTF8StringEncoding) |error|:(missing value)
end recordTrace
"""
compiled = root / "background-check.scpt"
compile_installer(compiled, launcher, worker)

def wait_until_reported(destination, terminal_state):
    trace = destination / "trace"
    for _ in range(100):
        if trace.exists():
            contents = trace.read_text()
            if terminal_state in contents.splitlines():
                return contents
        time.sleep(0.2)
    log = (destination / "worker.log").read_text()
    raise AssertionError(f"Installer did not reach {terminal_state!r}. Worker output: {log}")

def launch(archive, name, *, missing_tools=False):
    destination = root / name
    destination.mkdir()
    if missing_tools:
        (destination / "missing-tools").touch()
    subprocess.run(["/usr/bin/osascript", compiled, archive.as_uri(), destination], check=True, timeout=4)
    return destination

fixture = root / "Fixture source.zip"
with zipfile.ZipFile(fixture, "w") as archive:
    archive.writestr("VirtualPet-fixture/install-virtualpet.sh", """set -eu
sleep 5
mkdir -p "$1/Pawalong.app"
printf installed > "$1/Pawalong.app/marker"
""")
destination = launch(fixture, "Test Applications' folder")
assert not (destination / "Pawalong.app").exists(), "Launcher waited for the build"
trace = wait_until_reported(destination, "opened")
assert trace.splitlines() == [
    "Downloading Pawalong…", "Preparing the download…", "Building and installing Pawalong…",
    "opened",
]
assert (destination / "Pawalong.app/marker").read_text() == "installed"

missing_tools = launch(fixture, "Missing compiler tools", missing_tools=True)
tools_prompt = "Install Apple’s Command Line Tools"
assert wait_until_reported(missing_tools, tools_prompt).splitlines() == [tools_prompt]
assert not (missing_tools / "Pawalong.app").exists()

old_sdk_fixture = root / "Old SDK source.zip"
with zipfile.ZipFile(old_sdk_fixture, "w") as archive:
    archive.write("build.sh", "VirtualPet-fixture/build.sh")
    archive.writestr("VirtualPet-fixture/xcrun", """#!/bin/bash
test "$*" = '--sdk macosx --show-sdk-version' || exit 1
printf '10.15.6\\n'
""")
    archive.writestr("VirtualPet-fixture/install-virtualpet.sh", """set -eu
source_dir="$(dirname "$0")"
chmod +x "$source_dir/xcrun"
PATH="$source_dir:$PATH" /bin/bash "$source_dir/build.sh" "$1/Pawalong.app"
""")
old_sdk = launch(old_sdk_fixture, "Older compiler tools")
old_sdk_trace = wait_until_reported(old_sdk, "opened prebuilt download")
assert old_sdk_trace.splitlines()[-3:] == [
    "Pawalong found older Apple developer tools", "Download Pawalong", "opened prebuilt download",
]
assert old_sdk_trace.count("Downloading Pawalong…") == 1
assert not (old_sdk / "Pawalong.app").exists()

failed = launch(root / "missing.zip", "Expected failure")
failure_trace = wait_until_reported(failed, "stopped")
assert "Check your internet connection" in failure_trace
assert "opened" not in failure_trace.splitlines()

retry_fixture = root / "Retry source.zip"
with zipfile.ZipFile(retry_fixture, "w") as archive:
    archive.writestr("VirtualPet-fixture/install-virtualpet.sh", """set -eu
if [ ! -f "$1/first-attempt" ]; then
    touch "$1/first-attempt"
    printf 'test build failed' >&2
    exit 1
fi
mkdir -p "$1/Pawalong.app"
""")
retried = launch(retry_fixture, "Successful retry")
retry_trace = wait_until_reported(retried, "opened")
assert retry_trace.count("Downloading Pawalong…") == 2
assert "test build failed" in retry_trace
assert (retried / "Pawalong.app").is_dir()
print("The detached installer opened Pawalong, offered the prebuilt ZIP for an old SDK, and handled missing tools and retry.")
