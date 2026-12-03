# Hosting, building, and releasing VirtualPet

For everyday use, see the [VirtualPet quick start](../README.md).

## Run a shared relay

One person hosts the relay. Friends use the link you send them, which already carries the relay address. The upgraded relay uses Node.js 22.13 or later and can open the SQLite database from the previous Python relay. Stop the older relay before pointing this version at the same database.

From the repository root, run the local relay.

```sh
node Relay/local.mjs --bind 127.0.0.1 --port 8765 --database ./data/virtual-pet.sqlite3
```

For friends on different computers, run the relay on a shared host behind an HTTPS reverse proxy. This example uses Caddy and a DNS record for your domain.

```caddy
pets.example.com {
    reverse_proxy 127.0.0.1:8765
}
```

The host opens **Settings → Friends Settings → Relay Address…**, enters that HTTPS address once, then chooses **Friends → Add a friend → Copy invite**. Friends can use the link to connect and add your pet. Once connected, they can share their own invites and visit friends who join the same relay. Keep the database in a persistent location to preserve friendships, memories, and postcards across restarts.

Use the current relay for playdates, dog stats, collectible tricks, owner names, friend requests, and deliveries. The local runner upgrades the existing database when it starts. For Cloudflare, apply the migrations before deploying the Worker. Older app versions can keep using invites and visits.

For a same-Mac test, connect to `http://127.0.0.1:8765`. Run this command in the folder containing the app to open a second instance with its own save directory.

```sh
VIRTUALPET_HOME="$(mktemp -d)" ./VirtualPet.app/Contents/MacOS/VirtualPet
```

Copy an invite from one pet and paste it in the other pet's Friends panel. **Settings → Friends Settings → Refresh Friends** checks immediately for an invitation or an open playdate.

## Give the relay its own HTTPS address

The relay can also run as a Cloudflare Worker with a D1 database. Use the source checkout for this setup. In the Relay folder, run `npx wrangler d1 create virtualpet-relay`. Copy `wrangler.example.jsonc` to `wrangler.jsonc` and replace the database ID with the one Wrangler prints. Then run:

```sh
npx wrangler d1 migrations apply DB --remote
npx wrangler deploy
```

Enter the HTTPS address from the deployment output under **Settings → Friends Settings → Relay Address…** and copy your invite. Your friends can connect by opening that invite.

## Build from source

With the Apple Command Line Tools installed, run `./build.sh` from the repository root. The app appears at `build/VirtualPet.app`. Pass a destination path followed by `--universal` to build for both Apple silicon and Intel.

App data lives under `~/Library/Application Support/VirtualPet`. Feeding, training, and habits stay on the Mac. The relay stores pet names, optional owner names, friend requests, friendship history, visits, live tosses, and deliveries. The app shows recent letters only to their recipient. The relay stores letter text, so its operator can read it. Owner names appear only to direct friends. Window perches use window geometry on the Mac.

## Verify a source download

The [Verified source download workflow](https://github.com/Larsvanderlaan/VirtualPet/actions/workflows/verified-source.yml) archives the checked-out commit and builds the archive on a GitHub-hosted Mac. For runs on `main`, the workflow attests the exact ZIP after the Mac build passes. See [Verify your source download](../README.md#verify-your-source-download) for the verification command. The attestation uses GitHub-hosted runners for this public repository and requires no Apple signing credentials.

## Package a notarized release

Install a **Developer ID Application** certificate and its private key in the release Mac’s keychain. Store the notary credentials in a [`notarytool` keychain profile](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). Set `VIRTUALPET_DEVELOPER_ID` to the certificate’s full identity and `VIRTUALPET_NOTARY_PROFILE` to the profile name.

Run `bash scripts/package-notarized.sh` for a standalone ZIP. The script signs the universal app, submits it to Apple, staples the accepted ticket to the app, and verifies the extracted copy before saving the ZIP in `build/releases`.

### Include Sparkle updates

Use [Sparkle's full release archive](https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1). Set `VIRTUALPET_SPARKLE_DIR` to the extracted folder. Generate the release signing key once on the release Mac with `"$VIRTUALPET_SPARKLE_DIR/bin/generate_keys" --account com.virtualpet.desktop`. Keep the private key in the login Keychain, with a backup somewhere private.

Increase both version fields in `Info.plist`. Run `scripts/package-release.sh Larsvanderlaan/VirtualPet`, then attach the ZIP and `appcast.xml` from `build/releases` to the GitHub release matching that version. The ZIP and appcast must be reachable while signed out of GitHub for automatic updates on friends' Macs.

Set `VIRTUALPET_RELAY_URL` to a working relay HTTPS origin before packaging to connect new installs automatically when they open **Friends**.
