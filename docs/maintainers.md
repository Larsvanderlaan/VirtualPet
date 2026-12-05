# Hosting, building, and releasing Pawalong

For everyday use, see the [Pawalong quick start](../README.md).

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
VIRTUALPET_HOME="$(mktemp -d)" ./Pawalong.app/Contents/MacOS/VirtualPet
```

Copy an invite from one pet and paste it in the other pet's Friends panel. **Settings → Friends Settings → Refresh Friends** checks immediately for an invitation or an open playdate.

## Give the relay its own HTTPS address

Apply `Relay/drizzle/0007_social_history.sql` before deploying a Worker that supports dog-specific visits and delivery status. The desktop app can continue using older Workers. Updated Workers preserve the sender and host recorded at the time of the visit, and retain local playdate memories in relay backups.

The relay can also run as a Cloudflare Worker with a D1 database. Use the source checkout for this setup. In the Relay folder, run `npx wrangler d1 create virtualpet-relay`. Copy `wrangler.example.jsonc` to `wrangler.jsonc` and replace the database ID with the one Wrangler prints. Then run:

```sh
npx wrangler d1 migrations apply DB --remote
npx wrangler deploy
```

Enter the HTTPS address from the deployment output under **Settings → Friends Settings → Relay Address…** and copy your invite. Your friends can connect by opening that invite.

## Build from source

With the Apple Command Line Tools installed, run `./build.sh` from the repository root. The app appears at `build/Pawalong.app`. Pass a destination path followed by `--universal` to build for both Apple silicon and Intel.

App data lives under `~/Library/Application Support/VirtualPet`. Feeding, training, and habits stay on the Mac unless the user enables daily dog backups. Those snapshots contain the complete dog roster and progress, without relay credentials or letters. The relay stores pet names, optional owner names, friend requests, friendship history, visits, live tosses, and deliveries. The app shows recent letters only to their recipient. The relay stores letter text, so its operator can read it. Owner names appear only to direct friends. Window perches use window geometry on the Mac.

## Verify a source download

The [Verified source download workflow](https://github.com/Larsvanderlaan/VirtualPet/actions/workflows/verified-source.yml) archives the checked-out commit and builds the archive on a GitHub-hosted Mac. For runs on `main`, the workflow attests the exact ZIP after the Mac build passes. See [Verify your source download](../README.md#verify-your-source-download) for the verification command. The attestation uses GitHub-hosted runners for this public repository and requires no Apple signing credentials.

## Update the graphical installer

On macOS, run `python3 scripts/compile-graphical-installer.py Install-VirtualPet.scpt` whenever you change `install-virtualpet.applescript` or `installer-worker.applescript`. Commit the regenerated script with the source changes so the download works as a single file.

## Publish free Mac builds with in-app updates

The **macOS app download** workflow can ship an ad hoc signed build that checks for updates from **Paw menu → Settings → Check for Updates…**. Sparkle verifies both the feed and the download with the release public key. The first download still follows the usual macOS steps for opening a non-notarized app.

Generate a dedicated key once with `bin/generate_keys --account com.virtualpet.desktop` from the [full Sparkle release archive](https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1). Keep the original key in your Mac’s Keychain and back it up privately. In the GitHub repository’s **Settings → Secrets and variables → Actions**, add `PAWALONG_UPDATE_PUBLIC_KEY` as a repository variable with the printed public key. Use `bin/generate_keys --account com.virtualpet.desktop -x PRIVATE_KEY_FILE` to export the signing key into a private directory and set the repository secret `PAWALONG_UPDATE_SIGNING_KEY` from that file. Remove the export after securing a backup. Keep the key pair stable across releases.

Increase both version fields in `Info.plist` for a new release. Run **macOS app download** on `main` to publish a signed release after setting up the keys, or let a version bump trigger it. The workflow attaches the verified ZIP and feed to the stable GitHub release. Pawalong fetches `releases/latest/download/appcast.xml`, so keep the latest stable release a Pawalong Mac release with that asset. Builds published before key setup use the existing preview channel.

For a release smoke test, use a Mac with a writable **Applications** folder and a test dog. Open the preceding updater-enabled build, choose **Check for Updates…**, then install the available update. Confirm the app reopens with the new version and the same dog. Check again to confirm that Pawalong reports it is up to date. Repeat on macOS 13 and a current macOS before relying on the updater for distribution.

## Package a notarized release

Install a **Developer ID Application** certificate and its private key in the release Mac’s keychain. Store the notary credentials in a [`notarytool` keychain profile](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow). Set `VIRTUALPET_DEVELOPER_ID` to the certificate’s full identity and `VIRTUALPET_NOTARY_PROFILE` to the profile name.

Run `bash scripts/package-notarized.sh` for a standalone ZIP. The script signs the universal app, submits it to Apple, staples the accepted ticket to the app, and verifies the extracted copy before saving the ZIP in `build/releases`.

### Include Sparkle updates

Use [Sparkle's full release archive](https://github.com/sparkle-project/Sparkle/releases/tag/2.10.1). Set `VIRTUALPET_SPARKLE_DIR` to the extracted folder. Generate the release signing key once on the release Mac with `"$VIRTUALPET_SPARKLE_DIR/bin/generate_keys" --account com.virtualpet.desktop`. Keep the private key in the login Keychain, with a backup somewhere private.

Increase both version fields in `Info.plist`. Run `scripts/package-release.sh Larsvanderlaan/VirtualPet`, then attach the ZIP and `appcast.xml` from `build/releases` to the GitHub release matching that version. The ZIP and appcast must be reachable while signed out of GitHub for automatic updates on friends' Macs.

Set `VIRTUALPET_RELAY_URL` to a working relay HTTPS origin before packaging to connect new installs automatically when they open **Friends**.

## Private daily dog backups and operator ledger

Deploy migration `Relay/drizzle/0006_dog_backups.sql` before deploying the updated Worker (`npx wrangler d1 migrations apply DB --remote`, then `npx wrangler deploy`). The local runner applies it on startup. The app asks each account whether to enable backups. Older apps and people who decline remain usable; the ledger marks accounts without snapshots. This covers anyone on the relay, including friends of friends.

Snapshots are limited to 256 KiB and 100 inactive dogs per account. The server retains at most 30 snapshots per account. Automatic uploads are immutable within their UTC day; manual backups add a snapshot. Local app snapshots retain up to 30 files and preserve all dogs and relay accounts before a new build/day changes an existing save. Files have owner-only permissions. The installer continues to replace only the app bundle. Restoration always uses confirmation and Undo Last Restore.

Dog backups include names, breeds, gender, traits, progress, training, visit identifiers, and appearance preferences. They omit SocialSettings, relay tokens, invite codes, owner names, and letters. Only the authenticated account can manage its snapshots. The operator API uses a separate secret and is disabled until configured. Transport uses HTTPS; the operator and hosting provider can read the stored states. These backups are not end-to-end encrypted.

Generate a separate 64-character hexadecimal operator secret (for example, `openssl rand -hex 32`). In the Relay folder, store it using `npx wrangler secret put BACKUP_ADMIN_TOKEN`. For a local relay, supply `VIRTUALPET_BACKUP_ADMIN_TOKEN`. Never include this key, a GitHub token, or a D1 token in the app or public repository.

Use `Authorization: Bearer <operator secret>` with these read-only routes:

| Route | Result |
| --- | --- |
| `GET /admin/backups` | All registered accounts and their latest complete dog state, or `latest: null` if none exists. |
| `GET /admin/backups/export` | All retained snapshots. |

Both return up to 10 records and a `next` cursor; pass it as `?after=...`. Metadata timestamps use server UTC Unix seconds. `backup.savedAt` uses the Swift archive epoch; assess freshness using the metadata. Closed or offline apps cannot upload new changes; their previous backup remains available. Losing the relay account requires its original credentials to fetch backups; local backup files preserve those credentials.

### Optional daily archive in a separate private GitHub repository

Create a **separate private repository**. Copy `scripts/export-relay-backups.py` and `docs/private-backup-workflow.yml` into it, putting the workflow at `.github/workflows/dog-backups.yml`. Set the repository variable `VIRTUALPET_RELAY_URL` to the relay HTTPS origin and the secret `VIRTUALPET_BACKUP_ADMIN_TOKEN` to the operator key. The workflow uses that private repository's `github.token` with contents-write permission. Run **Run workflow** once to verify setup; it then runs daily. GitHub scheduled jobs can be delayed.

The exporter verifies that the destination is private before reading dog states and before each write, and never follows redirects with tokens. It writes the latest state of each backed-up account under `snapshots/YYYY-MM-DD/ACCOUNT_ID.json`, a dated ledger, and `ledger/latest.json`. Accounts without backups have `lastBackupAt: null`. It archives the latest uploaded state; it cannot query people's Macs.

For a trusted server scheduler, configure `VIRTUALPET_RELAY_URL`, `VIRTUALPET_BACKUP_ADMIN_TOKEN`, `VIRTUALPET_BACKUP_REPOSITORY=owner/private-repo`, and `GH_TOKEN`, then run `python3 scripts/export-relay-backups.py` daily. The GitHub token needs contents read/write permission only on the private archive repository. The exporter rejects a public destination.

Relay retention and opt-out deletion do not erase exported files or Git history. Private archives persist until the operator removes them and, where needed, their history. Keep this separate retention policy in mind before enabling exports.

### Backup checks

Run `node --test Relay/tests/backups.test.mjs` with Node 22.13+, and `python3 -m unittest discover -s tests -p 'test_*.py'`. On macOS, run `bash scripts/test-backups.sh` to check legacy migration, roster preservation, pre-update snapshots, private encoding, retention, and corrupt-save recovery. Tests use temporary saves and an in-memory database.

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

Explicit bedtime continues until the owner wakes the dog. Fetch, cursor chase, tug, bones, toys, leash walks, tricks, hover petting, and routine scheduling cannot interrupt a nap or its exit animation. Feeding wakes the dog gradually and serves the meal after the exit finishes. Shared naps also finish their wake-up sequence before play resumes.

Run `bash scripts/test-bedtime.sh` on macOS to check timing, protected play commands, and all 195 combinations of 13 dog breeds, three growth stages, and five bed styles. Pass an output directory to render wake-up contact sheets for visual review.

In environments without access to WindowServer, use `VIRTUALPET_HEADLESS_TESTS=1 bash scripts/test-bedtime.sh` to run the timing tests and all 234 breed/stage/sleep-pose motion checks without creating native windows. The default test also exercises window transitions and game entry points.
