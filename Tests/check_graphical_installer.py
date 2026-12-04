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
replacement_handlers = {
    "showAlert": """on showAlert(heading, details, firstButton, secondButton, isWarning)
	if not (current application's NSThread's isMainThread() as boolean) then error "Worker alert is off the main thread"
	my recordTrace(heading)
	if heading is not "Install VirtualPet?" then return false
	set cancelPath to (current application's NSString's stringWithString:tracePath)'s stringByDeletingLastPathComponent() as text
	if (current application's NSFileManager's defaultManager()'s fileExistsAtPath:(cancelPath & "/cancel")) as boolean then
		my recordTrace("cancelled")
		return false
	end if
	return true
end showAlert""",
    "showProgress": 'on showProgress(stageText)\n\tmy recordTrace(stageText)\nend showProgress',
    "showSuccess": 'on showSuccess()\n\tmy recordTrace("success")\n\treturn true\nend showSuccess',
    "openInstalledApp": 'on openInstalledApp(destinationFolder)\n\tmy recordTrace("opened")\nend openInstalledApp',
    "retryAfterFailure": """on retryAfterFailure(failure)
	my recordTrace(failure)
	if failure contains "test build failed" and not didRetry then
		set didRetry to true
		return true
	end if
	my recordTrace("stopped")
	return false
end retryAfterFailure""",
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

def launch(archive, name, *, cancel=False):
    destination = root / name
    destination.mkdir()
    if cancel:
        (destination / "cancel").touch()
    subprocess.run(["/usr/bin/osascript", compiled, archive.as_uri(), destination], check=True, timeout=4)
    return destination

fixture = root / "Fixture source.zip"
with zipfile.ZipFile(fixture, "w") as archive:
    archive.writestr("VirtualPet-fixture/install-virtualpet.sh", """set -eu
sleep 5
mkdir -p "$1/VirtualPet.app"
printf installed > "$1/VirtualPet.app/marker"
""")
destination = launch(fixture, "Test Applications' folder")
assert not (destination / "VirtualPet.app").exists(), "Launcher waited for the build"
trace = wait_until_reported(destination, "opened")
assert trace.splitlines() == [
    "Install VirtualPet?",
    "Downloading VirtualPet…", "Preparing the download…", "Building and installing VirtualPet…",
    "success", "opened",
]
assert (destination / "VirtualPet.app/marker").read_text() == "installed"

cancelled = launch(fixture, "Cancelled installation", cancel=True)
assert wait_until_reported(cancelled, "cancelled").splitlines() == ["Install VirtualPet?", "cancelled"]
assert not (cancelled / "VirtualPet.app").exists()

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
mkdir -p "$1/VirtualPet.app"
""")
retried = launch(retry_fixture, "Successful retry")
retry_trace = wait_until_reported(retried, "opened")
assert retry_trace.count("Downloading VirtualPet…") == 2
assert "test build failed" in retry_trace
assert (retried / "VirtualPet.app").is_dir()
print("The detached installer confirmed on its main thread, handled cancellation, and tested installation and retry.")
