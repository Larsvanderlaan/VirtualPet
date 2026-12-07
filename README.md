# Pawalong

<img src="Resources/Brand/Pawalong.png" alt="" width="112">

Raise a dog on your Mac desktop. Feed them, play together, pick out a bed, and send them to visit friends.

[Install](#install-on-your-mac) · [Update](#update-pawalong) · [iPhone](#play-on-iphone) · [Add friends](#add-friends)

## Install on your Mac

Pawalong is free and runs on macOS 13 or later on Apple silicon or Intel.

**Install the prebuilt app (includes in-app updates)**

1. [Download Pawalong-macOS.zip](https://github.com/Larsvanderlaan/VirtualPet/releases/latest/download/Pawalong-macOS.zip).
2. Unzip it and drag the app to **Applications**. Open it and click the paw in your menu bar.

The prebuilt app is ad hoc signed. If macOS blocks it, confirm that it came from the official GitHub release, then use **System Settings → Privacy & Security → Open Anyway**.

**Build from source with Script Editor**

1. [Download the Pawalong source installer](https://github.com/Larsvanderlaan/VirtualPet/raw/refs/heads/main/Install-VirtualPet.scpt) and double-click it in Finder.
2. Click **Run ▶** in Script Editor. The installer opens Pawalong after setup. Click the paw in the menu bar to see your pet.

Source builds require Apple’s Command Line Tools with a macOS 13 or newer SDK. Use the prebuilt ZIP if the installer reports older developer tools. The installer window shows the download and build, and you can close Script Editor while it works.

**Build from source with Terminal**

1. [Download the latest source ZIP](https://github.com/Larsvanderlaan/VirtualPet/archive/refs/heads/main.zip) and unzip it.
2. Open **Terminal**. Type `bash` followed by a space, drag **install-virtualpet.sh** from the unzipped folder into Terminal, and press **Return**.
3. If your Mac asks you to install Apple's free Command Line Tools, let the installation finish, then repeat step 2.
4. When Finder reveals **Pawalong.app**, open it and click the paw in the menu bar.

A fresh install uses the main Applications folder (`/Applications`) when you have write access. Otherwise, it uses your personal Applications folder (`~/Applications`). Updates use the location of your existing app when it is accessible.

### Verify your source download

Use the newest successful run on `main` in [Verified source download](https://github.com/Larsvanderlaan/VirtualPet/actions/workflows/verified-source.yml). Sign into GitHub, download the **VirtualPet-source** artifact, and extract its outer ZIP to find `VirtualPet-source.zip`.

Run this with the [GitHub CLI](https://cli.github.com/) from the folder containing `VirtualPet-source.zip`.

```sh
gh attestation verify VirtualPet-source.zip --repo Larsvanderlaan/VirtualPet \
  --signer-workflow Larsvanderlaan/VirtualPet/.github/workflows/verified-source.yml \
  --source-ref refs/heads/main --deny-self-hosted-runners
```

After verification passes, unzip `VirtualPet-source.zip` and run `bash install-virtualpet.sh` from the extracted **VirtualPet** folder. This builds the verified source on your Mac. GitHub's attestation identifies the source commit and checks the ZIP for changes. The app still uses local code signing, and the archive verification does not scan for malware.

## Update Pawalong

- **If your menu has Check for Updates…**, open the paw menu, click the **Settings** gear, and choose **Check for Updates…**. When an update is available, choose **Install Update**. Pawalong downloads the update, replaces the app in Applications, and reopens it.
- **To switch an older installation to in-app updates**, quit Pawalong and install the latest prebuilt version with in-app updates from [Releases](https://github.com/Larsvanderlaan/VirtualPet/releases). In Finder, replace the copy in your Applications folder. If you are upgrading from VirtualPet, remove the old **VirtualPet.app** bundle after installing **Pawalong.app**.
- **If you prefer to keep installing from source with Script Editor**, quit the app from the paw menu, then [download the current installer](https://github.com/Larsvanderlaan/VirtualPet/raw/refs/heads/main/Install-VirtualPet.scpt), open it, and click **Run → Install**.
- **If you prefer to keep installing from source with Terminal**, quit the app from the paw menu, grab a fresh [source ZIP](https://github.com/Larsvanderlaan/VirtualPet/archive/refs/heads/main.zip), and follow the Terminal installation steps again.

The Script Editor and Terminal installers build from source and do not include **Check for Updates…**. Rerunning either one over the prebuilt app replaces its updater. If you want in-app updates, install the prebuilt app once, then update from the paw menu.

Updating keeps all your dogs, progress, and friends. The installer upgrades VirtualPet to Pawalong; your save stays in `~/Library/Application Support/VirtualPet`. The app also keeps a private local snapshot before a new build or day first changes an existing save.

## Play on iPhone

Open the Pawalong link from your host in Safari, then choose **Share → Add to Home Screen**. If you see **Open as Web App**, turn it on. Open the new Home Screen icon before adopting or linking a dog so your save is stored in the installed app.

To bring over your Mac dogs, open **Settings → iPhone Sync → Enable Sync…** in the Mac app and enter the same address. When the first upload finishes, choose **Copy Device Link Code…** and paste it into **Link this iPhone** in the iPhone app’s settings. Save the recovery code somewhere private so you can reconnect if you lose access to both devices. The Mac app backs up your save before syncing starts. Each device can choose which dog to show.

For a widget, choose **Set up widget** in the iPhone app’s settings and follow **Widget instructions**. You can add it just to your Lock Screen, or put a widget on your Home Screen too. The free Scriptable app shows the dog you choose and refreshes its pose on iOS’s schedule.

The iPhone app supports petting, feeding, fetch, and bedtime. In-app play works offline after the app has loaded. Care changes sync when the apps reconnect. [Host the iPhone app and sync service](docs/iphone.md).

## Add friends

**Got an invite?** Open the link, or copy it and use **Paw menu → Friends → Add a friend → Paste → Add**. Pawalong connects to the same relay as your friend.

**Sending an invite?** Open **Paw menu → Friends → Add a friend → Copy invite** and share the link. Anyone who joins can share their own invite from the same menu. Once two dogs are friends on the same relay, they can visit each other.

**Meet more pets.** On a friend's card, choose **See friends**, then **Send request**. They can accept or decline under **Friend requests**.

**Add your name.** Open **Friends → Add a friend** and choose **Set your name**. Your direct friends can see it next to your dog's name. Click your name again to change or remove it.

**Missing See friends or Set your name?** Ask whoever hosts your relay to update it. [Relay setup guide](docs/maintainers.md#run-a-shared-relay)

**Missing Copy invite?** First connect to a relay, the server your pets use to find each other. One person sets it up for the group. If you already have a relay address, use **Settings → Friends Settings → Relay Address… → Paste → Connect**. [Relay setup guide](docs/maintainers.md#run-a-shared-relay)

**Send a quick hello or a note.** Open **Send** on a friend's card and choose **Poke** or **Send note…**. If their dog is free, yours stops by for a few seconds. For a note, click the dog carrying the envelope, or open **Friends → Mail → Read**. Opening it sends the courier home. Close the letter with **×** or **Esc** and read it again in **Mail**. On an updated relay, **Send as** chooses a dog and **Sent mail & pokes** shows whether each delivery is queued, arrived, or expired. Pokes expire after 15 minutes. Unread letters stay in Mail and show the intended dog, even if another dog is active when a courier arrives.

**Ready to visit?** Choose **Just visit** from your friend's menu. Once they click **Welcome**, your dog heads off your screen. Open the paw menu and choose **Call home** to bring them back, or let your friend send them home when the visit ends. The host can set up fetch, tug, or a shared nap. To play fetch from both Macs, have your friend choose **Start live playdate**, then choose **Join live**. Both dogs appear on both Macs during live play.

## Take care of your pet

- Click the paw in your menu bar to open the panel. Click **×** in the top-right corner to hide it.
- When you first launch Pawalong, choose your puppy’s breed, name, gender, and look. Click **Shuffle** for another name or type your own. If you choose **Later**, you can finish setup any time from **Care → Set Up Puppy…**.
- To adopt again, choose **My Dogs → Adopt a Dog…**. Choose a puppy or an adult dog, preview their appearance, and enter a name or shuffle the suggestion. Switch dogs from **My Dogs**. Each dog has their own profile, personality, and progress. One dog appears on your desktop at a time.
- Choose **My Dogs → a dog’s actions → Start playdate together** to invite another dog you’ve adopted. Use **Play** to pick fetch, tug, or a shared nap, then choose **End playdate**. Both dogs remember the playdate and get more familiar over time. This works offline.
- As your dog gains experience, they grow from a puppy to a young dog and then an adult, with a different look at each stage.
- Choose **My Dogs → the active dog’s actions → Start Over as a Puppy…** to reset your active dog's growth and keep their training and bond. **Undo Growth Reset** brings back their previous growth.
- To remove a puppy or adult dog from your current save, choose **My Dogs**, open that dog’s actions, choose **Delete this dog…**, and confirm. Deleting the active dog switches to a remaining dog. Deleting your only dog opens puppy setup.
- Use **Care** to feed your dog or tuck them in. Dogs sometimes dream in bed. Games and petting let them rest; choose **Wake up** to watch them stretch and get out of bed. Feeding also gives them time to get up first.
- Between activities, dogs pause for a little while. Short naps, play, and quiet intervals vary with breed and personality.
- Choose **Settings → Edit Dog…** to change the active dog’s name, breed, gender, or look at any age. They keep their age, training, and bond.
- Open **Care → Customize** to change your dog’s bed or outfit. For a doghouse, expand **Bed** and choose **Doghouse** from the **Style** menu.
- Open **Play** for fetch, cursor chase, tug-of-war, or a bone. Expand **Trick book** to practice tricks, including Tail chase. Playful dogs may also chase their tails on their own.
- In **Play → Toys**, give your dog a tennis ball, knotted rope, or plush squirrel. Each dog has a favorite based on their personality. Wiggle a toy nearby to perk up their ears, drag it low for a short follow, or flick the tennis ball and watch them run as it rolls. Your dog can also pick up, carry, and revisit a toy on their own. Use **Put away** to remove it.
- Choose **Play → Take a walk** to clip on a short leash. Move your cursor left or right to lead your dog. Lead farther ahead for a brisker walk. The handle stops at the leash’s full reach. Pause beside the grass for sniffing, an occasional short dig, or a rare bathroom stop. Click a little mess to clean it up (it also disappears after 18 seconds). Click **End walk** on the grass or in the paw panel to finish the current stop and unclip the leash. Walks last up to three minutes and keep other games from starting.
- Use **Play → Auto-stroll** for a hands-free walk to the grass or **Play → Hide a treat** to pick a hiding spot. **Care → Pet** is available alongside mouse petting.
- Move your cursor near your idle dog and they'll turn to look. Sweep it back and forth a few times beside or above the dog to invite play. They'll watch a high cursor, creep toward a low one, pounce if it pauses within reach, or chase it if you move it away. A single quick flick can occasionally start a spontaneous chase, at least 15 minutes apart. Use **Settings → Behavior → React to nearby cursor** to turn off these reactions, or **Play → Chase cursor** to play on demand.
- Choose **Focus time** in Care or Settings to settle your dog for 30 minutes, an hour, or until you wake them. Choose **Settings → Display** to pick a monitor.
- Open **Scrapbook** from Care or My Dogs to see dated playdates, dog portraits, favorite activities, and postcards. The playdate bar lets you end a visit even while offline. Postcards send when Friends reconnects.
- Your dog may give a little woof when they come over for attention. Use **Settings → Behavior → Bark sounds** if you want to hear it.
## Back up and restore

- **Settings → Backup → Open Automatic Backups…** opens up to 30 local snapshots, including snapshots from before updates. Restore one with **Restore from File…**. They include your relay accounts; keep these files private.
- **Daily relay backups** asks once before uploading all your dogs, traits, training, and progress. When enabled, Pawalong backs up once per UTC day while open and connected, and retries after an offline period. The relay keeps up to 30 snapshots and the menu shows the last successful backup. **Back Up to Relay Now** makes an extra snapshot.
- **Restore from Relay…** lets you choose a dated snapshot and asks before replacing your dogs. Turning daily backups off queues deletion of your relay snapshots. Local saves remain on your Mac. Relay backups exclude account credentials and letters; the relay operator can read dog states. Copies already exported by the operator are separate.
- If the relay backup controls are unavailable, the relay needs an update. Access to relay backups uses your existing relay account. Keep a backup file too, especially before moving to a new Mac.
- **Settings → Backup → Save Backup File…** saves all your dogs and relay accounts. Choose **Restore from File…** and select the `.virtualpet` file to restore that collection and its saved relay accounts.
- **Settings → Backup → Copy Restore Link** saves a portable copy of your active dog. Choose **Restore from Link…**, paste the link, and confirm to replace your active dog.
- Use **Settings → Backup → Undo Last Restore…** to return to your previous save when the option is available.

[Hosting, building, and releasing Pawalong](docs/maintainers.md)
