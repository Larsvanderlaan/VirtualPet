import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import {
  activate, append, breedOf, breeds, canRecoverAutomatically, confirmSync, disconnectAccount, growthInterval,
  initialState, mergeAccount, newPet, project, stageOf,
} from "../public/model.js";

const id = "10000000-0001-4000-9000-000000000001";
const second = "10000000-0001-4000-9000-000000000002";
const created = {
  id: "create",
  dogID: id,
  kind: "create",
  pet: newPet("Mabel", "border-collie", "girl", 500),
};
const feed = { id: "feed", dogID: id, kind: "feed", at: 1000 };

test("adoption creates data readable by the Mac and preserves breed, birthday and selection", () => {
  const before = initialState();
  const after = append(before, created);
  assert.equal(before.dogs.length, 0);
  assert.equal(after.outbox.length, 0);
  assert.equal(after.active, id);
  const { pet } = after.dogs[0];
  assert.equal(breedOf(pet), "border-collie");
  assert.equal(pet.adoptedAt, 500);
  assert.equal(stageOf(pet), 0);
  assert.equal(stageOf({ ...pet, experience: 8 }), 1);
  assert.equal(stageOf({ ...pet, experience: 12 }), 2);
  assert.equal(breedOf({ chosenBreed: "constructor" }), "yorkie");
});

test("an offline meal updates the dog immediately and observes the three-hour growth interval", () => {
  const offline = append({ ...append(initialState(), created), linked: true }, feed);
  const next = append(offline, { ...feed, id: "near-meal", at: feed.at + growthInterval - 1 });
  const later = append(next, { ...feed, id: "growth-meal", at: feed.at + growthInterval });
  assert.equal(offline.dogs[0].pet.experience, 1);
  assert.equal(next.dogs[0].pet.experience, 1);
  assert.equal(later.dogs[0].pet.experience, 2);
  assert.equal(later.dogs[0].pet.lastMeal, feed.at + growthInterval);
  assert.deepEqual(later.outbox.map((op) => op.id), ["feed", "near-meal", "growth-meal"]);
});

test("linking loads the Mac dogs and preserves any locally adopted dog", () => {
  const mac = {
    dogs: [{ id: second, pet: newPet("Juniper", "borzoi", "boy", 50) }],
    profile: { ownerName: "Sam", memories: [{ id: "visit" }] },
  };
  const linked = mergeAccount(append(initialState(), created), mac, () => "local-upload");
  assert.equal(linked.active, second);
  assert.deepEqual(linked.dogs.map((dog) => dog.pet.name), ["Juniper", "Mabel"]);
  assert.deepEqual(linked.outbox, [{ ...created, id: "local-upload" }]);
  assert.deepEqual(linked.profile, mac.profile);
  assert.equal(activate(linked, id).active, id);
});

test("a server reply retains changes added during an in-flight request and respects concurrent edits", () => {
  const linked = { ...append(initialState(), created), linked: true };
  const submitted = append(linked, feed);
  const quiet = { id: "bedtime", dogID: id, kind: "change", set: { quiet: true } };
  const waiting = append(submitted, quiet);
  const server = project(linked, [feed,
    { id: "mac", dogID: id, kind: "change", set: { chosenBed: "cloud", wearsSweater: true } },
  ]);
  const settled = confirmSync(waiting, server, submitted.outbox);
  assert.deepEqual(settled.outbox, [quiet]);
  assert.equal(settled.dogs[0].pet.quiet, true);
  assert.equal(settled.dogs[0].pet.chosenBed, "cloud");
  assert.equal(settled.dogs[0].pet.wearsSweater, true);
  assert.equal(settled.dogs[0].pet.experience, 1);
});

test("an older snapshot cannot erase changes another window already saved", () => {
  const linked = { ...append(initialState(), created), linked: true };
  const quiet = { id: "bedtime", dogID: id, kind: "change", set: { quiet: true } };
  const latest = confirmSync(linked, { ...project(linked, [quiet]), revision: 3 }, []);
  const waiting = append(latest, feed);
  const stale = confirmSync(waiting, { ...project(linked, [feed]), revision: 2 }, [feed]);
  assert.equal(stale.revision, 3);
  assert.equal(stale.dogs[0].pet.quiet, true);
  assert.deepEqual(stale.outbox, [feed]);
  const retry = confirmSync(stale, { ...project(linked, [quiet, feed]), revision: 4 }, [feed]);
  assert.equal(retry.dogs[0].pet.experience, 1);
  assert.deepEqual(retry.outbox, []);
});

test("keeping dogs local preserves pending care and history without recovering a stale cookie", () => {
  const linked = {
    ...append(initialState(), created), linked: true, accountID: "old-account", revision: 3,
    profile: { memories: [{ id: "visit" }] },
  };
  const waiting = append(linked, feed);
  const saved = structuredClone(disconnectAccount(waiting));
  assert.equal(saved.linked, false);
  assert.equal(saved.accountID, undefined);
  assert.equal(saved.revision, undefined);
  assert.equal(saved.dogs[0].pet.experience, 1);
  assert.deepEqual(saved.profile, linked.profile);
  assert.deepEqual(saved.outbox, []);
  assert.equal(canRecoverAutomatically(saved), false);
  assert.equal(canRecoverAutomatically(initialState()), true);
  const explicitlyLinked = mergeAccount(saved, { dogs: [], profile: {}, revision: 0 }, () => "upload");
  assert.equal(explicitlyLinked.linked, true);
  assert.equal(explicitlyLinked.outbox[0].pet.experience, 1);
  assert.deepEqual(explicitlyLinked.profile.memories, linked.profile.memories);
  assert.deepEqual(explicitlyLinked.outbox[1].union.memories, linked.profile.memories);
});

test("a detached device refuses original-account relinks that would replace or remove local dogs", () => {
  const localDog = {
    ...created, pet: { ...created.pet, processed: ["second", "first"], collectedTricks: ["paw", "sit"] },
  };
  const linked = { ...append(initialState(), localDog), linked: true, accountID: "original-account", revision: 3 };
  const detached = disconnectAccount(linked);
  const profile = {};
  const identical = {
    accountID: linked.accountID, revision: 4, profile,
    dogs: [{ id, pet: { ...localDog.pet, processed: ["first", "second"], collectedTricks: ["sit", "paw"] } }],
  };
  assert.equal(mergeAccount(detached, identical).linked, true);
  assert.throws(() => mergeAccount(detached, { ...identical, dogs: [] }), /local copies are safe/);
  const edited = append(detached, feed);
  assert.throws(() => mergeAccount(edited, identical), /local copies are safe/);
  const other = mergeAccount(edited, { accountID: "new", dogs: [], profile, revision: 0 }, () => "upload");
  assert.equal(other.dogs[0].pet.experience, 1);
});

test("a remote deletion discards projected changes without recreating the dog", () => {
  const linked = { ...append(initialState(), created), linked: true };
  const queued = append(linked, feed);
  const state = confirmSync(queued, { dogs: [], profile: {} }, []);
  assert.deepEqual(state.dogs, []);
  assert.equal(state.active, null);
  assert.deepEqual(state.outbox, [feed]);
});

test("the mobile shell is installable and source can be served without a JS bundler", async () => {
  const publicDir = new URL("../public/", import.meta.url);
  const html = await readFile(new URL("index.html", publicDir), "utf8");
  const manifest = JSON.parse(await readFile(new URL("manifest.webmanifest", publicDir), "utf8"));
  const worker = await readFile(new URL("sw.js", publicDir), "utf8");
  const headers = await readFile(new URL("_headers", publicDir), "utf8");
  for (const action of ["pet", "feed", "fetch", "sleep", "link-form", "widget-create", "dog-picker", "keep-local"]) {
    assert.match(html, new RegExp('id="' + action + '"'));
  }
  assert.equal(manifest.display, "standalone");
  assert.equal(manifest.start_url, "/");
  assert.match(worker, /url\.pathname\.startsWith\("\/api\/"\)\) return/);
  assert.match(headers, /frame-ancestors 'none'/);
  assert.ok(Object.hasOwn(breeds, "border-collie") && Object.hasOwn(breeds, "borzoi"));
});

test("growth and selected coat palettes retain markings and bright toy colors", async () => {
  const { coatColors, shadeCoat } = await import("../public/coat.js");
  assert.equal(coatColors("yorkie", 2, "classic"), null);
  const cells = new Uint8ClampedArray([105, 104, 101, 255, 252, 250, 249, 255, 134, 181, 55, 255]);
  shadeCoat(cells, coatColors("yorkie", 0, "boy"));
  assert.ok(cells[0] < 90, "Yorkie puppy saddle darkens");
  assert.deepEqual([...cells.slice(4)], [252, 250, 249, 255, 134, 181, 55, 255]);
});
