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


## Behavior timing

`ActivityPacing` starts an ambient quiet interval after the entire current activity finishes. Travel, arrival poses, panting, settling into bed, waking, and stepping off the cushion all count as part of the activity. An expired decision timer cannot interrupt these phases. Explicit play commands remain responsive while the dog is awake.

The base timings below are randomized. Ordinary quiet intervals scale modestly with the dog's saved temperament and breed activity rate, with a ten-second minimum. These are internal behavior timers; they do not add countdowns to the care panel.

| Event | Duration or pause |
| --- | --- |
| Ordinary walk | Complete the walk and arrival pose, then pause 12–26 seconds |
| Spontaneous habit, attention, or surprise | Finish the animation, then pause 15–28 seconds |
| Game or chase | Finish play and recovery poses, then pause 18–32 seconds |
| Drinking or a deliberate interaction | Finish the activity, then pause 12–24 seconds |
| Short nap | Sleep 35–100 seconds, excluding approach, settling, and waking |
| After a nap | Pause 22–40 seconds; wait another 180–300 seconds, scaled by activity, before another nap is eligible |
| Spontaneous habits | Wait 60–105 seconds, scaled by activity with a 45-second minimum, after the last habit finishes |
| Drinking | Wait 430–780 seconds after drinking finishes |
| Sneeze or tail chase | Wait 300–620 seconds after the last surprise finishes |
| Automatic cursor chase | At least 150–270 seconds between opportunities; requires a nearby cursor and a receptive dog |

Explicit bedtime continues until the owner wakes the dog. Fetch, cursor chase, tug, bones, tricks, hover petting, and routine scheduling cannot interrupt a nap or its exit animation. Feeding wakes the dog gradually and serves the meal after the exit finishes. Shared naps also finish their wake-up sequence before play resumes.

Run `bash scripts/test-bedtime.sh` on macOS to check timing, protected play commands, and all 195 combinations of 13 dog breeds, three growth stages, and five bed styles. Pass an output directory to render wake-up contact sheets for visual review.

In environments without access to WindowServer, use `VIRTUALPET_HEADLESS_TESTS=1 bash scripts/test-bedtime.sh` to run the timing tests and all 234 breed/stage/sleep-pose motion checks without creating native windows. The default test also exercises window transitions and game entry points.
