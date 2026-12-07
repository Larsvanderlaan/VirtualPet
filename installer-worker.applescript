use framework "AppKit"

property installerApp : missing value
property installerWindow : missing value
property stageLabel : missing value
property stageProgress : missing value

on run arguments
	set sourceURL to item 1 of arguments
	set destinationFolder to item 2 of arguments
	set scratchFolder to item 3 of arguments

	try
		set shouldInstall to my checkRequirements(destinationFolder)
	on error failure
		my removePath(scratchFolder)
		my showAlert("Pawalong couldn’t start installing", failure, "Close", "", true)
		return
	end try
	if not shouldInstall then
		my removePath(scratchFolder)
		return
	end if

	repeat
		try
			my installFromGitHub(sourceURL, destinationFolder, scratchFolder)
			my closeProgress()
			exit repeat
		on error failure
			my closeProgress()
			my removePath(scratchFolder & "/source")
			my removePath(scratchFolder & "/VirtualPet.zip")
			if not my retryAfterFailure(failure) then
				my removePath(scratchFolder)
				return
			end if
		end try
	end repeat

	my removePath(scratchFolder)
	my openInstalledApp(destinationFolder)
end run

on checkRequirements(destinationFolder)
	set minimumSystem to {majorVersion:13, minorVersion:0, patchVersion:0}
	set supportsSystem to (current application's NSProcessInfo's processInfo()'s isOperatingSystemAtLeastVersion:minimumSystem) as boolean
	if not supportsSystem then
		my showAlert("Pawalong needs macOS 13 or later.", "", "Close", "", true)
		return false
	end if

	if my commandStatus("/usr/bin/xcode-select", {"-p"}) is not 0 then
		if my showAlert("Install Apple’s Command Line Tools", "Pawalong needs these free Apple tools for setup. After Apple finishes, return here and click Run again.", "Install Apple Tools", "Cancel", false) then
			if my commandStatus("/usr/bin/xcode-select", {"--install"}) is not 0 then
				my showAlert("Check the Apple installer", "If the Apple installer is already open, let it finish and then click Run again.", "Close", "", true)
			end if
		end if
		return false
	end if

	set fileManager to current application's NSFileManager's defaultManager()
	set appPath to destinationFolder & "/Pawalong.app"
	set legacyPath to destinationFolder & "/VirtualPet.app"
	if ((fileManager's fileExistsAtPath:appPath) as boolean) or ((fileManager's fileExistsAtPath:legacyPath) as boolean) then
		set checkCommand to "/usr/bin/pgrep -u \"$(/usr/bin/id -u)\" -x VirtualPet"
		if my commandStatus("/bin/sh", {"-c", checkCommand}) is 0 then
			my showAlert("Quit VirtualPet first", "Quit the app from the paw menu, then return here and click Run again.", "Close", "", true)
			return false
		end if
	end if

	return true
end checkRequirements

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

on installFromGitHub(sourceURL, destinationFolder, scratchFolder)
	set sourceFolder to scratchFolder & "/source"
	set archivePath to scratchFolder & "/VirtualPet.zip"
	set logPath to scratchFolder & "/install.log"

	my showProgress("Downloading Pawalong…")
	set downloadCommand to "/usr/bin/curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 180 --retry 2 --retry-max-time 30 --output " & quoted form of archivePath & " " & quoted form of sourceURL
	try
		my runStage(downloadCommand, logPath)
	on error failure
		error "Check your internet connection, then click Try Again." & return & return & failure
	end try

	my showProgress("Preparing the download…")
	try
		my runStage("/usr/bin/ditto -x -k " & quoted form of archivePath & " " & quoted form of sourceFolder, logPath)
	on error failure
		error "The download could not be opened. Click Try Again to download a fresh copy." & return & return & failure
	end try

	my showProgress("Building and installing Pawalong…")
	set installCommand to "set -- " & quoted form of sourceFolder & "/VirtualPet-*" & linefeed
	set installCommand to installCommand & "if [ \"$#\" -ne 1 ] || [ ! -f \"$1/install-virtualpet.sh\" ]; then "
	set installCommand to installCommand & "printf '%s\\n' 'The GitHub download was incomplete.' >&2; exit 1; fi" & linefeed
	set installCommand to installCommand & "/bin/bash \"$1/install-virtualpet.sh\" " & quoted form of destinationFolder
	try
		my runStage(installCommand, logPath)
	on error failure
		if failure contains "Quit the app from the paw menu" or failure contains "Quit VirtualPet from the paw menu" then
			error "Quit the app from the paw menu, then click Try Again."
		else if failure contains "already being installed" then
			error "Another Pawalong install is still running. Wait for it to finish before trying again."
		end if
		error "Check that Apple’s Command Line Tools are installed and this Mac has free disk space. Then click Try Again." & return & return & failure
	end try
end installFromGitHub

on runStage(toolCommand, logPath)
	set stageCommand to "exec >" & quoted form of logPath & " 2>&1" & linefeed & toolCommand
	set processTask to current application's NSTask's alloc()'s init()
	processTask's setLaunchPath:"/bin/sh"
	processTask's setArguments:{"-c", stageCommand}
	processTask's |launch|()
	repeat while (processTask's isRunning()) as boolean
		my pumpEvents()
	end repeat
	if (processTask's terminationStatus() as integer) is 0 then return

	set diagnostics to current application's NSString's stringWithContentsOfFile:logPath encoding:(current application's NSUTF8StringEncoding) |error|:(missing value)
	if diagnostics is missing value then error "An installation command failed."
	set details to diagnostics as text
	if (count details) > 900 then set details to text -900 thru -1 of details
	error details
end runStage

on showProgress(stageText)
	if installerWindow is missing value then
		my prepareApplication()
		set windowFrame to current application's NSMakeRect(0, 0, 392, 122)
		set installerWindow to current application's NSWindow's alloc()'s initWithContentRect:windowFrame styleMask:(current application's NSWindowStyleMaskTitled) backing:(current application's NSBackingStoreBuffered) defer:false
		installerWindow's setTitle:"Pawalong Installer"
		installerWindow's setReleasedWhenClosed:false
		installerWindow's |center|()
		set contentView to installerWindow's contentView()
		set stageLabel to current application's NSTextField's labelWithString:stageText
		stageLabel's setFrame:(current application's NSMakeRect(24, 78, 344, 20))
		stageLabel's setFont:(current application's NSFont's boldSystemFontOfSize:14)
		contentView's addSubview:stageLabel

		set stageProgress to current application's NSProgressIndicator's alloc()'s initWithFrame:(current application's NSMakeRect(24, 51, 344, 16))
		stageProgress's setIndeterminate:true
		stageProgress's setStyle:(current application's NSProgressIndicatorStyleBar)
		stageProgress's setAccessibilityLabel:"Install progress"
		contentView's addSubview:stageProgress
		stageProgress's startAnimation:(missing value)

		set hintView to current application's NSTextField's labelWithString:"You can close Script Editor while the installer works."
		hintView's setFrame:(current application's NSMakeRect(24, 21, 344, 20))
		hintView's setTextColor:(current application's NSColor's secondaryLabelColor())
		contentView's addSubview:hintView
		installerApp's activateIgnoringOtherApps:true
		installerWindow's makeKeyAndOrderFront:(missing value)
	else
		stageLabel's setStringValue:stageText
	end if
end showProgress

on pumpEvents()
	set pumpDate to current application's NSDate's dateWithTimeIntervalSinceNow:0.1
	if installerApp is missing value then
		current application's NSThread's sleepForTimeInterval:0.1
		return
	end if
	set deferredEvent to installerApp's nextEventMatchingMask:(current application's NSEventMaskAny) untilDate:pumpDate inMode:(current application's NSDefaultRunLoopMode) dequeue:true
	if deferredEvent is not missing value then installerApp's sendEvent:deferredEvent
	installerApp's updateWindows()
end pumpEvents

on closeProgress()
	if installerWindow is missing value then return
	stageProgress's stopAnimation:(missing value)
	installerWindow's |close|()
	set installerWindow to missing value
	set stageProgress to missing value
	set stageLabel to missing value
end closeProgress

on prepareApplication()
	if installerApp is not missing value then return
	set installerApp to current application's NSApplication's sharedApplication()
	installerApp's setActivationPolicy:(current application's NSApplicationActivationPolicyAccessory)
	installerApp's finishLaunching()
end prepareApplication

on retryAfterFailure(failure)
	if failure contains "Pawalong needs newer Apple developer tools to build from source." then
		if my showAlert("Pawalong found older Apple developer tools", "Download the prebuilt ZIP, unzip it, and move Pawalong to Applications. It runs on Intel and Apple silicon Macs with macOS 13 or later.", "Download Pawalong", "Close", true) then
			my openPrebuiltDownload()
		end if
		return false
	end if
	return my showAlert("Pawalong couldn’t finish installing", failure, "Try Again", "Close", true)
end retryAfterFailure

on openPrebuiltDownload()
	set downloadURL to current application's NSURL's URLWithString:"https://github.com/Larsvanderlaan/VirtualPet/releases/latest/download/Pawalong-macOS.zip"
	current application's NSWorkspace's sharedWorkspace()'s openURL:downloadURL
end openPrebuiltDownload


on showAlert(heading, details, firstButton, secondButton, isWarning)
	my prepareApplication()
	set installAlert to current application's NSAlert's alloc()'s init()
	if isWarning then installAlert's setAlertStyle:(current application's NSAlertStyleWarning)
	installAlert's setMessageText:heading
	installAlert's setInformativeText:details
	installAlert's addButtonWithTitle:firstButton
	if secondButton is not "" then installAlert's addButtonWithTitle:secondButton
	installerApp's activateIgnoringOtherApps:true
	return ((installAlert's runModal()) as integer) is (current application's NSAlertFirstButtonReturn as integer)
end showAlert

on openInstalledApp(destinationFolder)
	set appURL to current application's NSURL's fileURLWithPath:(destinationFolder & "/Pawalong.app")
	set workspace to current application's NSWorkspace's sharedWorkspace()
	if not (workspace's openURL:appURL) as boolean then
		my showAlert("Pawalong is installed", "In Finder, choose Go → Go to Folder and enter " & destinationFolder & ". Then open Pawalong.", "Done", "", false)
	end if
end openInstalledApp

on removePath(itemPath)
	current application's NSFileManager's defaultManager()'s removeItemAtPath:itemPath |error|:(missing value)
end removePath
