# Pawalong on iPhone

The iPhone build is an installable Safari web app with a companion Scriptable widget. The Mac app uses the same account to sync dog profiles and care. The app and widget can be distributed without an Apple Developer Program membership. A small group can run them on Cloudflare’s free tier.

## Host the app and sync service

Use Node.js 22.13 or newer and the Apple Command Line Tools on the build Mac. In the repository root, prepare the website with artwork from `Resources/PetSprites`.

```sh
bash scripts/prepare-iphone.sh
cd Sync
npx wrangler@4 d1 create virtualpet-sync
cp wrangler.example.jsonc wrangler.jsonc
```

Put the D1 database ID printed by Wrangler in `wrangler.jsonc`. Keep the `virtualpet-sync` database separate from the optional friends relay. Then run these commands in `Sync`.

```sh
npx wrangler@4 d1 migrations apply DB --remote
npx wrangler@4 deploy
```

Use the deployed HTTPS `workers.dev` address on both devices. The site, widget instructions, and account API share that origin. To develop locally, apply the migration with `--local` and run `npx wrangler@4 dev`. The Mac client accepts loopback HTTP only when launched with `VIRTUALPET_SYNC_ALLOW_HTTP_LOOPBACK=1`. Use the HTTPS deployment for the first iPhone test so the secure session cookie and Home Screen app can work together.

## What sync stores

Dog UUIDs, breeds, adoption dates, appearance, progress, training, and locally saved playdate history travel with the account. Each device controls its active dog and screen settings. The existing friends relay handles invitations, letters, and live visits on Mac. Its credentials and messages stay out of the sync service.

The first iPhone version renders breed, growth stage, coat, and resting poses. Synced outfit choices remain in the shared save. Outfit rendering, tug-of-war, and live friends visits are later additions to the iPhone app.

The account’s recovery code is displayed at setup. Store it in a password manager. Device link codes expire after ten minutes and can be used once. Browser sign-in uses a secure session cookie. Widget setup codes grant read-only access to one dog’s public-facing portrait data and can be revoked in the iPhone app.

Sync uses HTTPS. The hosting operator can read dog data in the database. Local play remains available without an account. Deleting a dog in a synced household removes it from linked devices after they reconnect. Keep a Mac backup before making a major change to a shared roster.

## Verify before sharing the link

Run the automated round trip from the repository root. It sends the actual Swift sync client’s requests to the Worker with SQLite, applies changes through the mobile model, and verifies the updated state on Mac and via the widget API.

```sh
bash scripts/prepare-iphone.sh
bash scripts/test-iphone.sh
(cd Sync && npm test)
(cd Mobile && npm test)
node --test Widgets/VirtualPetTests.mjs
```

Use a separate Mac save for the first test. From the repository root, build and launch a copy with its own save location.

```sh
pawalong_test_dir="$(mktemp -d)"
bash build.sh "$pawalong_test_dir/PawalongTest.app"
VIRTUALPET_HOME="$pawalong_test_dir/save" \
  "$pawalong_test_dir/PawalongTest.app/Contents/MacOS/VirtualPet"
```

On iPhone, add Pawalong to the Home Screen from Safari, then **open the new icon before linking**. Link the Mac test save and load its dogs once while online. Turn on Airplane Mode and feed one of them. Train a trick or change an outfit for that dog on the Mac. Reconnect the iPhone and check that the same dog keeps both changes and each reward counts once.

Install Scriptable and follow the widget guide in the web app. For a Lock Screen–only setup, add a rectangular Lock Screen widget and skip the Home Screen widget. Check that it shows the same dog, verify where a tap opens the hosted page, and allow time for the pose to refresh after bedtime. Use the Pawalong Home Screen app icon to return to the linked game. Also check a narrow iPhone display, VoiceOver, Reduce Motion, and relaunch after closing the web app.
