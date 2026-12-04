use framework "AppKit"

property latestSource : "https://github.com/Larsvanderlaan/VirtualPet/archive/refs/heads/main.zip"
property workerSource : "__VIRTUALPET_INSTALLER_WORKER__"

on run
	set destinationFolder to (current application's NSString's stringWithString:"~/Applications")'s stringByExpandingTildeInPath() as text
	set minimumSystem to {majorVersion:13, minorVersion:0, patchVersion:0}
	set supportsSystem to (current application's NSProcessInfo's processInfo()'s isOperatingSystemAtLeastVersion:minimumSystem) as boolean
	if not supportsSystem then
		my showAlert("VirtualPet needs macOS 13 or later.", "", "Close", "", true)
		return
	end if

	if my commandStatus("/usr/bin/xcode-select", {"-p"}) is not 0 then
		if my showAlert("Install Apple’s Command Line Tools", "VirtualPet needs these free Apple tools for setup. After Apple finishes, return here and click Run again.", "Install Apple Tools", "Cancel", false) then
			if my commandStatus("/usr/bin/xcode-select", {"--install"}) is not 0 then
				my showAlert("Check the Apple installer", "If the Apple installer is already open, let it finish and then click Run again.", "Close", "", true)
			end if
		end if
		return
	end if

	set fileManager to current application's NSFileManager's defaultManager()
	set appPath to destinationFolder & "/VirtualPet.app"
	if (fileManager's fileExistsAtPath:appPath) as boolean then
		set checkCommand to "/usr/bin/pgrep -u \"$(/usr/bin/id -u)\" -x VirtualPet"
		if my commandStatus("/bin/sh", {"-c", checkCommand}) is 0 then
			my showAlert("Quit VirtualPet first", "Choose Settings → Quit VirtualPet from the paw menu, then return here and click Run again.", "Close", "", true)
			return
		end if
	end if

	if my showAlert("Install VirtualPet?", "The installer window shows the download and build. You can close Script Editor while it works.", "Install", "Cancel", false) then
		try
			my startInstaller(latestSource, destinationFolder)
		on error failure
			my showAlert("VirtualPet couldn’t start installing", failure, "Close", "", true)
		end try
	end if
end run

on startInstaller(sourceURL, destinationFolder)
	set fileManager to current application's NSFileManager's defaultManager()
	set scratchFolder to (current application's NSTemporaryDirectory() as text) & "VirtualPet-install." & (current application's NSUUID's UUID()'s UUIDString() as text)
	set privateAttributes to current application's NSDictionary's dictionaryWithObject:448 forKey:(current application's NSFilePosixPermissions)
	set madeFolder to fileManager's createDirectoryAtPath:scratchFolder withIntermediateDirectories:false attributes:privateAttributes |error|:(missing value)
	if not (madeFolder as boolean) then error "The installer couldn’t make a temporary folder. Check the available disk space and try again."

	try
		set workerPath to scratchFolder & "/installer-worker.applescript"
		set scriptText to current application's NSString's stringWithString:workerSource
		set wroteScript to scriptText's writeToFile:workerPath atomically:true encoding:(current application's NSUTF8StringEncoding) |error|:(missing value)
		if not (wroteScript as boolean) then error "The installer couldn’t prepare its worker. Try running the installer again."
		set detachCommand to "/usr/bin/nohup /usr/bin/osascript " & quoted form of workerPath & " " & quoted form of sourceURL & " " & quoted form of destinationFolder & " " & quoted form of scratchFolder & " </dev/null >/dev/null 2>&1 &"
		if my commandStatus("/bin/sh", {"-c", detachCommand}) is not 0 then error "The installation worker couldn’t start. Try running the installer again."
	on error failure number code
		fileManager's removeItemAtPath:scratchFolder |error|:(missing value)
		error failure number code
	end try
end startInstaller

on commandStatus(programPath, programArguments)
	set processTask to current application's NSTask's alloc()'s init()
	set discardOutput to current application's NSFileHandle's fileHandleWithNullDevice()
	processTask's setLaunchPath:programPath
	processTask's setArguments:programArguments
	processTask's setStandardOutput:discardOutput
	processTask's setStandardError:discardOutput
	processTask's |launch|()
	processTask's waitUntilExit()
	return (processTask's terminationStatus()) as integer
end commandStatus

on showAlert(heading, details, firstButton, secondButton, isWarning)
	set installAlert to current application's NSAlert's alloc()'s init()
	if isWarning then installAlert's setAlertStyle:(current application's NSAlertStyleWarning)
	installAlert's setMessageText:heading
	installAlert's setInformativeText:details
	installAlert's addButtonWithTitle:firstButton
	if secondButton is not "" then installAlert's addButtonWithTitle:secondButton
	return ((installAlert's runModal()) as integer) is (current application's NSAlertFirstButtonReturn as integer)
end showAlert
