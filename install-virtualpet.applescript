use scripting additions

property latestSource : "https://github.com/Larsvanderlaan/VirtualPet/archive/refs/heads/main.zip"

on run
	set destinationFolder to (POSIX path of (path to home folder)) & "Applications"
	set appPath to destinationFolder & "/VirtualPet.app"

	set macVersion to do shell script "/usr/bin/sw_vers -productVersion | /usr/bin/cut -d. -f1"
	if (macVersion as integer) is less than 13 then
		display alert "VirtualPet needs macOS 13 or later." as warning
		return
	end if

	try
		do shell script "/usr/bin/xcode-select -p"
	on error
		display alert "Install Apple's Command Line Tools" message "VirtualPet needs these free Apple tools the first time you install it. After Apple finishes, return here and click Run again." buttons {"Cancel", "Install Apple Tools"} default button "Install Apple Tools" cancel button "Cancel"
		try
			do shell script "/usr/bin/xcode-select --install"
		on error
			display alert "Check the Apple installer" message "If the Apple installer is already open, let it finish and then click Run again." as warning
		end try
		return
	end try

	try
		my installFromGitHub(latestSource, destinationFolder)
	on error failure number code
		if code is -128 then return
		if failure contains "Quit VirtualPet from the paw menu" then
			display alert "Quit VirtualPet first" message "Click the paw in your menu bar, quit VirtualPet, then return here and click Run again." as warning
		else
			display alert "VirtualPet couldn't finish installing" message failure as warning
		end if
		return
	end try

	try
		do shell script "/usr/bin/open " & quoted form of appPath
	on error
		display alert "VirtualPet is installed" message "Open Finder, go to your home folder, then open Applications and double-click VirtualPet."
	end try
end run

on installFromGitHub(sourceURL, destinationFolder)
	set scratchFolder to do shell script "/usr/bin/mktemp -d /tmp/VirtualPet-install.XXXXXXXX"
	set sourceFolder to scratchFolder & "/source"
	set archivePath to scratchFolder & "/VirtualPet.zip"
	try
		set progress total steps to 2
		set progress completed steps to 0
		set progress description to "Installing VirtualPet"
		set progress additional description to "Downloading the latest source from GitHub"
		with timeout of 200 seconds
			do shell script "/usr/bin/curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 180 --output " & quoted form of archivePath & " " & quoted form of sourceURL
			do shell script "/usr/bin/ditto -x -k " & quoted form of archivePath & " " & quoted form of sourceFolder
		end timeout

		set progress completed steps to 1
		set progress additional description to "Building the app on your Mac"
		set installCommand to "set -- " & quoted form of sourceFolder & "/VirtualPet-*" & linefeed & ¬
			"if [ \"$#\" -ne 1 ] || [ ! -f \"$1/install-virtualpet.sh\" ]; then " & ¬
			"printf '%s\\n' 'The GitHub download was incomplete. Click Run to try again.' >&2; exit 1; fi" & linefeed & ¬
			"/bin/bash \"$1/install-virtualpet.sh\" " & quoted form of destinationFolder
		with timeout of 900 seconds
			do shell script installCommand
		end timeout
		set progress completed steps to 2
	on error failure number code
		my finishInstall(scratchFolder)
		error failure number code
	end try
	my finishInstall(scratchFolder)
end installFromGitHub

on finishInstall(scratchFolder)
	do shell script "/bin/rm -rf " & quoted form of scratchFolder
	set progress total steps to 0
	set progress completed steps to 0
	set progress description to ""
	set progress additional description to ""
end finishInstall
