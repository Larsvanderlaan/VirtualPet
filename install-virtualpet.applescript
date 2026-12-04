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

	set runningApp to do shell script "if [ -e " & quoted form of appPath & " ] && /usr/bin/pgrep -u \"$(/usr/bin/id -u)\" -x VirtualPet >/dev/null; then printf yes; fi"
	if runningApp is "yes" then
		display alert "Quit VirtualPet first" message "Click the paw in your menu bar, quit VirtualPet, then return here and click Run again." as warning
		return
	end if

	try
		display alert "Install VirtualPet?" message "The download and build will run in the background and can take several minutes. You can close Script Editor after clicking Install. VirtualPet opens when it’s ready." buttons {"Cancel", "Install"} default button "Install" cancel button "Cancel"
	on error number -128
		return
	end try

	try
		my startInstaller(latestSource, destinationFolder)
	on error failure
		display alert "VirtualPet couldn't start installing" message failure as warning
	end try
end run

on startInstaller(sourceURL, destinationFolder)
	set scratchFolder to do shell script "/usr/bin/mktemp -d /tmp/VirtualPet-install.XXXXXXXX"
	set workerPath to scratchFolder & "/install.scpt"
	try
		set worker to my makeWorker()
		store script worker in (POSIX file workerPath) replacing yes
		do shell script "/usr/bin/nohup /usr/bin/osascript " & quoted form of workerPath & " " & quoted form of sourceURL & " " & quoted form of destinationFolder & " " & quoted form of scratchFolder & " </dev/null >/dev/null 2>&1 &"
	on error failure number code
		do shell script "/bin/rm -rf " & quoted form of scratchFolder
		error failure number code
	end try
end startInstaller

on makeWorker()
	script BackgroundInstaller
		on run arguments
			set sourceURL to item 1 of arguments
			set destinationFolder to item 2 of arguments
			set scratchFolder to item 3 of arguments
			try
				my announce("Downloading the latest source from GitHub.")
				my installFromGitHub(sourceURL, destinationFolder, scratchFolder)
			on error failure
				do shell script "/bin/rm -rf " & quoted form of scratchFolder
				if failure contains "Quit VirtualPet from the paw menu" then
					display alert "Quit VirtualPet first" message "Click the paw in your menu bar, quit VirtualPet, then open this installer and click Run again." as warning
				else
					display alert "VirtualPet couldn't finish installing" message failure as warning
				end if
				return
			end try

			do shell script "/bin/rm -rf " & quoted form of scratchFolder
			try
				do shell script "/usr/bin/open " & quoted form of (destinationFolder & "/VirtualPet.app")
			on error
				display alert "VirtualPet is installed" message "Open Finder, go to your home folder, then open Applications and double-click VirtualPet."
			end try
		end run

		on announce(statusText)
			try
				display notification statusText with title "VirtualPet Installer"
			end try
		end announce

		on installFromGitHub(sourceURL, destinationFolder, scratchFolder)
			set sourceFolder to scratchFolder & "/source"
			set archivePath to scratchFolder & "/VirtualPet.zip"
			try
				with timeout of 210 seconds
					do shell script "/usr/bin/curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 180 --retry 2 --retry-max-time 30 --output " & quoted form of archivePath & " " & quoted form of sourceURL
					do shell script "/usr/bin/ditto -x -k " & quoted form of archivePath & " " & quoted form of sourceFolder
				end timeout
			on error failure
				error "The source download from GitHub couldn’t be opened. Check your internet connection and run the installer again." & return & return & failure
			end try

			my announce("Building VirtualPet on your Mac. It will open when it’s ready.")
			set installCommand to "set -- " & quoted form of sourceFolder & "/VirtualPet-*" & linefeed & ¬
				"if [ \"$#\" -ne 1 ] || [ ! -f \"$1/install-virtualpet.sh\" ]; then " & ¬
				"printf '%s\\n' 'The GitHub download was incomplete. Run the installer again.' >&2; exit 1; fi" & linefeed & ¬
				"/bin/bash \"$1/install-virtualpet.sh\" " & quoted form of destinationFolder
			with timeout of 900 seconds
				do shell script installCommand
			end timeout
		end installFromGitHub
	end script
	return BackgroundInstaller
end makeWorker
