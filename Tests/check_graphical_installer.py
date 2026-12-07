from pathlib import Path
import hashlib, os, plistlib, re, runpy, shutil, subprocess, sys, time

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
    'property recordedTrace : ""\nproperty tracePath : missing value\nproperty fixtureURL : missing value\n\non run arguments\n'
    '\tset fixtureURL to item 1 of arguments\n'
    '\tset tracePath to (item 2 of arguments) & "/trace"\n',
)
replacement_handlers = {
    "showAlert": """on showAlert(heading, details, firstButton, secondButton, isWarning)
	if not (current application's NSThread's isMainThread() as boolean) then error "Worker alert is off the main thread"
	my recordTrace(heading)
	if heading is "Pawalong couldn’t finish installing" then
		my recordTrace(details)
		if details contains "checksum did not match" then
			set manager to current application's NSFileManager's defaultManager()
			set replacement to current application's NSURL's URLWithString:(fixtureURL & ".correct.sha256")
			set checksum to current application's NSURL's URLWithString:(fixtureURL & ".sha256")
			if (manager's fileExistsAtPath:(replacement's |path|())) as boolean then
				manager's removeItemAtURL:checksum |error|:(missing value)
				return (manager's moveItemAtURL:replacement toURL:checksum |error|:(missing value)) as boolean
			end if
		end if
		my recordTrace("stopped")
	end if
	return false
end showAlert""",
    "showProgress": ('on showProgress(stageText)\n\tmy recordTrace(stageText)\n'
                     '\tif stageText is "Downloading Pawalong…" then delay 2\nend showProgress'),
    "openInstalledApp": 'on openInstalledApp(destinationFolder)\n\tmy recordTrace("opened")\nend openInstalledApp',
    "existingAppIsRunning": 'on existingAppIsRunning(destinationFolder)\n\treturn false\nend existingAppIsRunning',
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

def launch(archive, name, *, updating=False):
    destination = root / name
    destination.mkdir()
    if updating:
        (destination / "Pawalong.app").mkdir()
        (destination / "Pawalong.app" / "old").touch()
    env = dict(os.environ, DEVELOPER_DIR=str(root / "no-developer-tools"))
    subprocess.run(["/usr/bin/osascript", compiled, archive.as_uri(), destination],
                   check=True, timeout=4, env=env)
    return destination

fixture_app = root / "Fixture" / "Pawalong.app"
executable = fixture_app / "Contents" / "MacOS" / "VirtualPet"
executable.parent.mkdir(parents=True)
with (fixture_app / "Contents" / "Info.plist").open("wb") as plist:
    plistlib.dump({"CFBundleIdentifier": "com.virtualpet.desktop", "CFBundleExecutable": "VirtualPet",
                   "CFBundlePackageType": "APPL"}, plist)
subprocess.run(["/usr/bin/clang", "-x", "c", "-", "-o", executable],
               input=b"int main(void) { return 0; }", check=True)
subprocess.run(["/usr/bin/codesign", "--force", "--sign", "-", fixture_app], check=True)
fixture = root / "Fixture release.zip"
subprocess.run(["/usr/bin/ditto", "-c", "-k", "--keepParent", fixture_app, fixture], check=True)
digest = hashlib.sha256(fixture.read_bytes()).hexdigest()
fixture.with_suffix(".zip.sha256").write_text(f"{digest}  Pawalong-macOS.zip\n")

def check_install(destination):
    app = destination / "Pawalong.app"
    subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", app], check=True)
    subprocess.run(["/usr/bin/xattr", "-p", "com.apple.quarantine", app], check=True, capture_output=True)

destination = launch(fixture, "Test Applications' folder")
assert not (destination / "Pawalong.app").exists(), "Launcher waited for the install"
trace = wait_until_reported(destination, "opened")
assert trace.splitlines() == [
    "Downloading Pawalong…", "Verifying the download…", "Installing Pawalong…",
    "opened",
]
check_install(destination)

updated = launch(fixture, "Existing Pawalong", updating=True)
wait_until_reported(updated, "opened")
check_install(updated)
assert not (updated / "Pawalong.app/old").exists()

old_tools = root / "Older compiler tools"
old_tools.mkdir()
xcrun = old_tools / "xcrun"
xcrun.write_text("#!/bin/bash\ntest \"$*\" = '--sdk macosx --show-sdk-version' || exit 1\nprintf '10.15.6\\n'\n")
xcrun.chmod(0o755)
source_build = subprocess.run(["/bin/bash", "build.sh", old_tools / "Pawalong.app"], capture_output=True,
                              text=True, env=dict(os.environ, PATH=f"{old_tools}:{os.environ['PATH']}"))
assert source_build.returncode == 1
assert "Pawalong needs newer Apple developer tools" in source_build.stderr

failed = launch(root / "missing.zip", "Expected failure")
failure_trace = wait_until_reported(failed, "stopped")
assert "Check your internet connection" in failure_trace
assert "opened" not in failure_trace.splitlines()

bad_fixture = root / "Invalid release.zip"
shutil.copyfile(fixture, bad_fixture)
bad_fixture.with_suffix(".zip.sha256").write_text(f"{'0' * 64}  Pawalong-macOS.zip\n")
bad_update = launch(bad_fixture, "Invalid update", updating=True)
assert "checksum did not match" in wait_until_reported(bad_update, "stopped")
assert (bad_update / "Pawalong.app/old").is_file()

retry_fixture = root / "Retry release.zip"
shutil.copyfile(bad_fixture, retry_fixture)
shutil.copyfile(bad_fixture.with_suffix(".zip.sha256"), retry_fixture.with_suffix(".zip.sha256"))
shutil.copyfile(fixture.with_suffix(".zip.sha256"), retry_fixture.with_suffix(".zip.correct.sha256"))
retried = launch(retry_fixture, "Successful retry")
retry_trace = wait_until_reported(retried, "opened")
assert retry_trace.count("Downloading Pawalong…") == 2
assert "checksum did not match" in retry_trace
check_install(retried)

if len(sys.argv) == 3:
    live = launch(Path(sys.argv[2]).resolve(), "Official Pawalong release")
    wait_until_reported(live, "opened")
    check_install(live)

print("The detached installer verified and installed the release without developer tools, handled updates and retry, and kept macOS quarantine.")
