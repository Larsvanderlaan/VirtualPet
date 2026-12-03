# VirtualPet

Raise a dog or cat on your Mac desktop. Feed them, play together, pick out a bed, and send them to visit friends.

[Install](#install-on-your-mac) · [Update](#update-virtualpet) · [Add friends](#add-friends)

## Install on your Mac

VirtualPet is free and runs on macOS 13 or later on Apple silicon or Intel.

**Install without Terminal**

1. [Download Install-VirtualPet.scpt](https://github.com/Larsvanderlaan/VirtualPet/raw/refs/heads/main/Install-VirtualPet.scpt) and double-click it in Finder.
2. Click **Run ▶** in Script Editor. If Apple asks to install its free Command Line Tools, let the installation finish, then click **Run** again.
3. Once VirtualPet opens, click the paw in the menu bar to see your pet.

The script downloads the latest source from GitHub and builds VirtualPet on your Mac.

**Install from Terminal**

1. [Download the latest source ZIP](https://github.com/Larsvanderlaan/VirtualPet/archive/refs/heads/main.zip) and unzip it. If GitHub asks for access, ask a friend with access to send you the source ZIP.
2. Open **Terminal**. Type `bash` followed by a space, drag **install-virtualpet.sh** from the unzipped folder into Terminal, and press **Return**.
3. If your Mac asks you to install Apple's free Command Line Tools, let the installation finish, then repeat step 2.
4. When Finder reveals **VirtualPet.app**, open it and click the paw in the menu bar.

The installer puts VirtualPet in your personal Applications folder (`~/Applications`).

## Update VirtualPet

- **If your menu has Check for Updates…**, open the paw menu, click **…** at the bottom, and choose **Check for Updates…**.
- **If you used Script Editor**, choose **… → Quit VirtualPet**, then open your saved **Install-VirtualPet.scpt** and click **Run** again.
- **If you used Terminal**, choose **… → Quit VirtualPet**, grab a fresh [source ZIP](https://github.com/Larsvanderlaan/VirtualPet/archive/refs/heads/main.zip), and follow the Terminal installation steps again.

Updating keeps your pet, progress, and friends.

## Add friends

**Got an invite?** Open the link, or copy it and use **Paw menu → Friends → Paste → Add**. VirtualPet connects to the same relay as your friend.

**Sending an invite?** Open **Paw menu → Friends → Copy invite** and share the link.

**Missing Copy invite?** First connect to a relay, the server your pets use to find each other. One person sets it up for the group. If you already have a relay address, use **… → Friends Settings → Relay Address… → Paste → Connect**. [Relay setup guide](docs/maintainers.md#run-a-shared-relay)

**Ready to visit?** Choose **Visit → Just visit**. Your friend clicks **Welcome**. For a live playdate, they then choose **Start live playdate** and you choose **Join live**.

## Take care of your pet

- Click the paw in your menu bar to open the panel. Click **×** in the top-right corner to hide it.
- Open **Care** to choose a dog or cat, feed them, and practice tricks.
- Choose **Customize** to pick a bed and outfit, or **Play** for fetch, cursor chase, tug-of-war, and **Give bone**.
- Your dog may give a little woof when they come over for attention. Use **… → Bark sounds** if you want to hear it.
- Click **Bedtime** to tuck your pet in. A sleeping dog will sometimes dream. Use **… → Backup** to save or restore a copy of your pet's progress.

[Hosting, building, and releasing VirtualPet](docs/maintainers.md)
