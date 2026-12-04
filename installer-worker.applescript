use framework "AppKit"

property installerApp : missing value
property installerWindow : missing value
property stageLabel : missing value
property stageProgress : missing value

on run arguments
	set sourceURL to item 1 of arguments
	set destinationFolder to item 2 of arguments
	set scratchFolder to item 3 of arguments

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
	if my showSuccess() then my openInstalledApp(destinationFolder)
end run

on installFromGitHub(sourceURL, destinationFolder, scratchFolder)
	set sourceFolder to scratchFolder & "/source"
	set archivePath to scratchFolder & "/VirtualPet.zip"
	set logPath to scratchFolder & "/install.log"

	my showProgress("Downloading VirtualPet…")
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

	my showProgress("Building and installing VirtualPet…")
	set installCommand to "set -- " & quoted form of sourceFolder & "/VirtualPet-*" & linefeed
	set installCommand to installCommand & "if [ \"$#\" -ne 1 ] || [ ! -f \"$1/install-virtualpet.sh\" ]; then "
	set installCommand to installCommand & "printf '%s\\n' 'The GitHub download was incomplete.' >&2; exit 1; fi" & linefeed
	set installCommand to installCommand & "/bin/bash \"$1/install-virtualpet.sh\" " & quoted form of destinationFolder
	try
		my runStage(installCommand, logPath)
	on error failure
		if failure contains "Quit VirtualPet from the paw menu" then
			error "Choose Settings → Quit VirtualPet from the paw menu, then click Try Again."
		else if failure contains "already being installed" then
			error "Another VirtualPet install is still running. Wait for it to finish before trying again."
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
		installerWindow's setTitle:"VirtualPet Installer"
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
	return (my showAlert("VirtualPet couldn’t finish installing", failure, "Try Again", "Close", true)) is (current application's NSAlertFirstButtonReturn as integer)
end retryAfterFailure

on showSuccess()
	return (my showAlert("VirtualPet is ready", "Click the paw in your Mac’s menu bar once VirtualPet opens.", "Open VirtualPet", "Done", false)) is (current application's NSAlertFirstButtonReturn as integer)
end showSuccess

on showAlert(heading, details, firstButton, secondButton, isWarning)
	my prepareApplication()
	set installAlert to current application's NSAlert's alloc()'s init()
	if isWarning then installAlert's setAlertStyle:(current application's NSAlertStyleWarning)
	installAlert's setMessageText:heading
	installAlert's setInformativeText:details
	installAlert's addButtonWithTitle:firstButton
	if secondButton is not "" then installAlert's addButtonWithTitle:secondButton
	installerApp's activateIgnoringOtherApps:true
	return (installAlert's runModal()) as integer
end showAlert

on openInstalledApp(destinationFolder)
	set appURL to current application's NSURL's fileURLWithPath:(destinationFolder & "/VirtualPet.app")
	set workspace to current application's NSWorkspace's sharedWorkspace()
	if not (workspace's openURL:appURL) as boolean then
		my showAlert("VirtualPet is installed", "Open Finder, go to your home folder, then open Applications and double-click VirtualPet.", "Done", "", false)
	end if
end openInstalledApp

on removePath(itemPath)
	current application's NSFileManager's defaultManager()'s removeItemAtPath:itemPath |error|:(missing value)
end removePath
