use framework "AppKit"

property installerApp : missing value
property installerWindow : missing value
property stageLabel : missing value
property stageProgress : missing value

on run arguments
	set releaseURL to item 1 of arguments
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
			my installRelease(releaseURL, destinationFolder, scratchFolder)
			my closeProgress()
			exit repeat
		on error failure
			my closeProgress()
			my removePath(scratchFolder & "/unpacked")
			if not my showAlert("Pawalong couldn’t finish installing", failure, "Try Again", "Close", true) then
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

	if my existingAppIsRunning(destinationFolder) then
		my showAlert("Quit Pawalong first", "Quit the app from the paw menu, then return here and click Run again.", "Close", "", true)
		return false
	end if
	return true
end checkRequirements

on existingAppIsRunning(destinationFolder)
	set fileManager to current application's NSFileManager's defaultManager()
	set appPath to destinationFolder & "/Pawalong.app"
	set legacyPath to destinationFolder & "/VirtualPet.app"
	if not ((fileManager's fileExistsAtPath:appPath) as boolean) and not ((fileManager's fileExistsAtPath:legacyPath) as boolean) then return false
	set runningApps to current application's NSRunningApplication's runningApplicationsWithBundleIdentifier:"com.virtualpet.desktop"
	return ((runningApps's |count|()) as integer) > 0
end existingAppIsRunning

on installRelease(releaseURL, destinationFolder, scratchFolder)
	set unpackedFolder to scratchFolder & "/unpacked"
	set archivePath to scratchFolder & "/Pawalong-macOS.zip"
	set checksumPath to archivePath & ".sha256"
	set logPath to scratchFolder & "/install.log"

	my showProgress("Downloading Pawalong…")
	set curlCommand to "/usr/bin/curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 180 --retry 2 --retry-max-time 30 --output "
	try
		my runStage(curlCommand & quoted form of archivePath & " " & quoted form of releaseURL, logPath)
		my runStage(curlCommand & quoted form of checksumPath & " " & quoted form of (releaseURL & ".sha256"), logPath)
	on error failure
		error "Check your internet connection, then click Try Again." & return & return & failure
	end try

	my showProgress("Verifying the download…")
	set appPath to unpackedFolder & "/Pawalong.app"
	set quotedApp to quoted form of appPath
	set verifyCommand to "set -e" & linefeed & "actual=$(/usr/bin/shasum -a 256 " & quoted form of archivePath & ")" & linefeed
	set verifyCommand to verifyCommand & "expected=$(/usr/bin/awk 'NR == 1 {print $1}' " & quoted form of checksumPath & ")" & linefeed
	set verifyCommand to verifyCommand & "test \"${actual%% *}\" = \"$expected\" || { printf '%s\\n' 'The download checksum did not match.' >&2; exit 1; }" & linefeed
	set verifyCommand to verifyCommand & "/usr/bin/ditto -x -k " & quoted form of archivePath & " " & quoted form of unpackedFolder & linefeed
	set verifyCommand to verifyCommand & "test -d " & quotedApp & linefeed & "test ! -L " & quotedApp & linefeed
	set verifyCommand to verifyCommand & "/usr/bin/codesign --verify --deep --strict -R='identifier \"com.virtualpet.desktop\"' " & quotedApp
	try
		my runStage(verifyCommand, logPath)
	on error failure
		error "Pawalong couldn’t verify the download. Click Try Again to download a fresh copy." & return & return & failure
	end try

	my showProgress("Installing Pawalong…")
	my installApp(appPath, releaseURL, destinationFolder)
end installRelease

on installApp(appPath, releaseURL, destinationFolder)
	set manager to current application's NSFileManager's defaultManager()
	set {ok, failure} to manager's createDirectoryAtPath:destinationFolder withIntermediateDirectories:true attributes:(missing value) |error|:(reference)
	if not (ok as boolean) then error (failure's localizedDescription() as text)
	set destinationURL to current application's NSURL's fileURLWithPath:destinationFolder isDirectory:true
	set targetURL to destinationURL's URLByAppendingPathComponent:"Pawalong.app" isDirectory:true
	-- Stage on the destination volume so an update can replace the old bundle atomically.
	set {stagingURL, failure} to manager's URLForDirectory:(current application's NSItemReplacementDirectory) inDomain:(current application's NSUserDomainMask) appropriateForURL:destinationURL create:true |error|:(reference)
	if stagingURL is missing value then error (failure's localizedDescription() as text)
	try
		set stagedApp to stagingURL's URLByAppendingPathComponent:"Pawalong.app" isDirectory:true
		set incomingURL to current application's NSURL's fileURLWithPath:appPath isDirectory:true
		set {ok, failure} to manager's copyItemAtURL:incomingURL toURL:stagedApp |error|:(reference)
		if not (ok as boolean) then error (failure's localizedDescription() as text)
		-- Keep the normal macOS first-launch assessment for downloads.
		set quarantine to current application's NSDictionary's dictionaryWithObjects:{"Pawalong Installer", "LSQuarantineTypeOtherDownload", (current application's NSURL's URLWithString:releaseURL)} forKeys:{"LSQuarantineAgentName", "LSQuarantineType", "LSQuarantineDataURL"}
		set {ok, failure} to stagedApp's setResourceValue:quarantine forKey:(current application's NSURLQuarantinePropertiesKey) |error|:(reference)
		if not (ok as boolean) then error (failure's localizedDescription() as text)
		if my existingAppIsRunning(destinationFolder) then error "Quit Pawalong from the paw menu, then click Try Again."
		if (manager's fileExistsAtPath:(targetURL's |path|())) as boolean then
			set {ok, failure} to manager's replaceItemAtURL:targetURL withItemAtURL:stagedApp backupItemName:(missing value) options:(current application's NSFileManagerItemReplacementUsingNewMetadataOnly) resultingItemURL:(missing value) |error|:(reference)
		else
			set {ok, failure} to manager's moveItemAtURL:stagedApp toURL:targetURL |error|:(reference)
		end if
		if not (ok as boolean) then error (failure's localizedDescription() as text)
	on error failure number errorNumber
		manager's removeItemAtURL:stagingURL |error|:(missing value)
		error failure number errorNumber
	end try
	manager's removeItemAtURL:stagingURL |error|:(missing value)
end installApp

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
		if my showAlert("Pawalong is installed", "Open Pawalong from Finder. If macOS blocks the first launch, choose Open Anyway in System Settings → Privacy & Security.", "Show in Finder", "Done", false) then
			workspace's activateFileViewerSelectingURLs:{appURL}
		end if
	end if
end openInstalledApp

on removePath(itemPath)
	current application's NSFileManager's defaultManager()'s removeItemAtPath:itemPath |error|:(missing value)
end removePath
