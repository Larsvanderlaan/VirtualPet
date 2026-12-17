use framework "Foundation"

property latestRelease : "https://github.com/Larsvanderlaan/VirtualPet/releases/latest/download/Pawalong-macOS.zip"
property workerSource : "__VIRTUALPET_INSTALLER_WORKER__"

on run
	set personalFolder to (current application's NSString's stringWithString:"~/Applications")'s stringByExpandingTildeInPath() as text
	my startInstaller(latestRelease, my preferredApplicationsFolder("/Applications", personalFolder))
end run

on preferredApplicationsFolder(sharedFolder, personalFolder)
	set fileManager to current application's NSFileManager's defaultManager()
	set sharedWritable to (fileManager's isWritableFileAtPath:sharedFolder) as boolean
	if sharedWritable and ((fileManager's fileExistsAtPath:(sharedFolder & "/Pawalong.app")) as boolean) then return sharedFolder
	if ((fileManager's fileExistsAtPath:(personalFolder & "/Pawalong.app")) as boolean) or ((fileManager's fileExistsAtPath:(personalFolder & "/VirtualPet.app")) as boolean) then return personalFolder
	if sharedWritable then return sharedFolder
	return personalFolder
end preferredApplicationsFolder

on startInstaller(releaseURL, destinationFolder)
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
		set detachCommand to "/usr/bin/nohup /usr/bin/osascript " & quoted form of workerPath & " " & quoted form of releaseURL & " " & quoted form of destinationFolder & " " & quoted form of scratchFolder & " </dev/null >/dev/null 2>&1 &"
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
