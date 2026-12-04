# Leash walk verification

Verified the walk implementation at commit `c201a09313f15d2f578cffc62f24146a029d59ff` on macOS with the Apple Command Line Tools.

## Build

- The universal app build passed for Apple silicon and Intel (`arm64` and `x86_64`).
- The resulting app passed strict, deep code-signature verification.

## Behavior

Run `bash scripts/check-leash-walk.sh` from the source directory to repeat the checks and generate the previews under `build/walk-audit`.

The checks cover every dog breed at all three growth stages. They verify bounded acceleration, desktop limits, direction changes, pausing when the pointer leaves the display, and finishing a grass action before ending a walk. Additional checks cover negative display coordinates, reduced-motion digging, cleanup, and comparable movement at 30, 60, and 120 updates per second.

In 250 seeded three-minute dachshund walks held at the grass, there were 16 bathroom walks and 301 digs among 2,837 grass stops. The first stop was always a sniff. Bathroom eligibility is rolled once per walk, and digging has a separate cooldown.

## Artwork

The audit generates a sheet for each growth stage with all dog breeds walking, sniffing, digging, and crouching. Review the sheets for paw placement, head lowering, and the collar and leash attachment.

`leash-walk-motion.gif` shows the grass actions and their transitions for a Yorkie, Italian Greyhound, Dachshund, and Great Dane, facing both directions. The saved frames include opposite phases of the digging stroke.

`guided-walk.gif` uses the actual `LeashWalk` state machine to show those four breeds accelerating toward the grass, stopping to sniff, reversing direction, and ending the walk. The matching `guided-*.png` frames make individual poses and leash alignment easier to inspect.

These previews use the production artwork renderer. They supplement the state checks; they do not automate clicking controls in a live desktop session.
