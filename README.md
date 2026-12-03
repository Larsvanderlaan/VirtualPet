# VirtualPet

[Build and install VirtualPet for free](#install-on-your-mac).

Open **VirtualPet.app** on macOS 13 or later. Your pet appears along the bottom of the screen and a paw appears in the menu bar. Click the paw or right-click your pet to open its controls. When upgrading, replace the old app bundle to keep one copy registered for invite links. Your existing pet and progress stay on your Mac.

Earlier preview ZIPs use ad-hoc signing and macOS Gatekeeper may block them. Distributable builds use a Developer ID signature and Apple notarization.

## Install on your Mac

Use the VirtualPet source ZIP on macOS 13 or later. Get it from the repository’s **Code → Download ZIP**, or use the source ZIP a friend sent you.

1. Unzip the source ZIP and open **Terminal**.
2. Type `bash ` with a space after it. Drag **install-virtualpet.sh** from the extracted folder into Terminal. Press **Return**.
3. If macOS offers to install Apple’s free Command Line Tools, let it finish and repeat step 2. When the build finishes, open **VirtualPet.app** in Finder.

The script builds on your Mac and installs in your personal Applications folder (`~/Applications`). It uses your existing pet and progress. When updating, quit VirtualPet and run the script from the new source ZIP.

- **Care and growth.** Pick **Dog** or **Cat** in **Care**. Choose from nine dog breeds, including the mixed breed, Pembroke Welsh Corgi, and Pug. Dogs grow from puppy to young dog to adult dog. Cats grow from kitten to young cat to adult cat. Their looks change at each stage, and switching between dogs and cats keeps each stage and bond with you.
- **Beds and outfits.** Open **Care → Customize** to choose a bed and its colors. Dogs can wear a knit sweater, a pom-pom hat, or both. The previews update as you make changes.
- **Play and petting.** In **Care → Play**, choose **Throw ball** and use the slider to place the landing marker before you throw. **Chase cursor** and **Tug-of-war** use your pointer. Move the pointer back and forth over a standing dog to pet them. They may roll over for a belly rub.
- **Meals and water.** Choose **Feed** to put out a bowl. Your pet trots over, eats, looks up briefly, and finishes the meal. An awake dog occasionally takes a water break.
- **Cats.** A kitten builds trust more slowly, seeks higher perches, bats at toys, and loafs. **Allow solo outings** in the footer menu lets your cat wander offscreen briefly. They return on their own, or you can choose **Come home**. When you send a cat to a friend, they head offscreen and your friend can welcome the visit.
- **Trick book.** Every dog can practice Come here and Spin, plus one specialty. When a visitor shows a new specialty trick, your dog adds it to their trick book. Three rewarded practices teach a trick.
- **Habits.** A puppy may bring a ball to its favorite spot, stretch, or come over to check in. Open **Care** and give a treat while the behavior is offered. Rewarding it makes the habit more likely to recur.
- **Window perches and bedtime.** Your pet occasionally hops onto the top of a suitable open window. The footer menu lets you turn window perches off or choose a favorite nap spot. **Bedtime** tucks your pet into their bed. Use **Hide pet and bed at bedtime** in the footer menu if you want a clear screen.
- **Friends and memories.** Choose **Friends → Copy invite**. Your friend can open the link or paste it in the app. Choose **Visit** to send your pet over. Each friend's card shows their friendship, breed or pet type, and age. Expand **Pet stats** for the friendship score, temperament, mastered tricks, and shared memories.
- **Queued and live visits.** Welcome a visit, choose an activity, and send the pet home with a sticker. For live play, the host chooses **Start live playdate** and the sender chooses **Join live**. Take turns with **Toss ball**. The sender can cancel an open visit. Unanswered visits expire after a week.

## Run a shared relay

One person hosts the relay. Friends use the link you send them, which already carries the relay address. The upgraded relay uses Node.js 22.13 or later and can open the SQLite database from the previous Python relay. Stop the older relay before pointing this version at the same database.

From the folder containing this guide, run:

```sh
node Relay/local.mjs --bind 127.0.0.1 --port 8765 --database ./data/virtual-pet.sqlite3
```

For friends on different computers, run the relay on a shared host behind an HTTPS reverse proxy. For example, with Caddy and a DNS record for your own domain:

```caddy
pets.example.com {
    reverse_proxy 127.0.0.1:8765
}
```

The host opens **More → Friends Settings → Relay Address…**, enters that HTTPS address once, then chooses **Friends → Copy invite**. Friends can use the link to connect and add your pet. Keep the database in a persistent location to preserve friendships, memories, and postcards across restarts.

Use the current relay for breeds on playdates, friends' dog stats, and collectible tricks. The local runner upgrades the existing database when it starts. For Cloudflare, apply the new migration before deploying the Worker.

For a same-Mac test, connect to `http://127.0.0.1:8765`. Open a second instance with its own save directory from the folder containing the app:

```sh
VIRTUALPET_HOME="$(mktemp -d)" ./VirtualPet.app/Contents/MacOS/VirtualPet
```

Copy an invite from one pet and paste it in the other pet's Friends panel. **More → Friends Settings → Refresh Friends** checks immediately for an invitation or an open playdate.

## Give the relay its own HTTPS address

The relay can also run as a Cloudflare Worker with a D1 database. Use the source checkout for this setup. In the Relay folder, run `npx wrangler d1 create virtualpet-relay`. Copy `wrangler.example.jsonc` to `wrangler.jsonc` and replace the database ID with the one Wrangler prints. Then run:

```sh
npx wrangler d1 migrations apply DB --remote
npx wrangler deploy
```

Enter the HTTPS address from the deployment output under **More → Friends Settings → Relay Address…** and copy your invite. Your friends can connect by opening that invite.

## Build from source

With the Apple Command Line Tools installed, run `./build.sh` from this folder. The app appears at `build/VirtualPet.app`. Pass a destination path followed by `--universal` to build for both Apple silicon and Intel.

App data lives under `~/Library/Application Support/VirtualPet`. Feeding, training, and habits stay on the Mac. The relay stores display names, friendship history, visits, and live tosses. Window perches use window geometry on the Mac.

## In-app updates

Install an update-enabled release once and move VirtualPet.app to Applications. In the paw menu, open the footer menu and choose **Check for Updates…**. VirtualPet can also check in the background and lets you choose when to install. Your puppy and local progress live separately from the app bundle.

## Back up your pet

Open the footer menu and choose **Backup → Save Backup File…** for a private file with your pet, progress, and relay accounts. You can double-click that file or choose **Restore from File…** on another Mac. Your friends and visit history are available again when the saved relay is reachable.

Choose **Copy Restore Link** for a compressed copy of your pet's progress that works offline and keeps relay credentials out of the link. Open that link in VirtualPet or paste it under **Backup → Restore from Link…**. Both restore methods ask before replacing the current pet and save a copy under **Undo Last Restore…**.

If VirtualPet can’t read an existing save, it opens recovery. Restore a backup file or link, or choose **Start Fresh…**. VirtualPet keeps the old save in the data folder.

## Package a notarized release

Install a **Developer ID Application** certificate and its private key in the release Mac’s keychain. Store the notary credentials in a [`notarytool` keychain profile](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). Set `VIRTUALPET_DEVELOPER_ID` to the certificate’s full identity and `VIRTUALPET_NOTARY_PROFILE` to the profile name.

Run `bash scripts/package-notarized.sh` for a standalone ZIP. The script signs the universal app, submits it to Apple, staples the accepted ticket to the app, and verifies the extracted copy before saving the ZIP in `build/releases`.

### Include Sparkle updates

Use [Sparkle's full release archive](https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1). Set `VIRTUALPET_SPARKLE_DIR` to the extracted folder. Generate the release signing key once on the release Mac with `"$VIRTUALPET_SPARKLE_DIR/bin/generate_keys" --account com.virtualpet.desktop`. Keep the private key in the login Keychain, with a backup somewhere private.

Increase both version fields in `Info.plist`. Run `scripts/package-release.sh Larsvanderlaan/VirtualPet`, then attach the ZIP and `appcast.xml` from `build/releases` to the GitHub release matching that version. The ZIP and appcast must be reachable while signed out of GitHub for automatic updates on friends' Macs.

Set `VIRTUALPET_RELAY_URL` to a working relay HTTPS origin before packaging to connect new installs automatically when they open **Friends**.
