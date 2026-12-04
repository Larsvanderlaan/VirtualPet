import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import test from "node:test";
import { append, confirmSync, initialState, mergeAccount, now } from "../Mobile/public/model.js";
import worker from "../Sync/worker.js";
import { createTestDB } from "../Sync/test/d1.js";

function makeClient(db, web = false) {
  let cookie;
  return async ({ path, token, body, method = "POST" }) => {
    const headers = { Accept: "application/json" };
    if (token) headers.Authorization = token.startsWith("Bearer ") ? token : `Bearer ${token}`;
    if (web) {
      headers["X-VirtualPet-Web"] = "1";
      headers.Origin = "https://virtualpet.example";
      if (cookie) headers.Cookie = cookie;
    }
    if (method === "POST") headers["Content-Type"] = "application/json";
    const response = await worker.fetch(new Request(`https://virtualpet.example${path}`, {
      method,
      headers,
      body: method === "POST" ? JSON.stringify(body ?? {}) : undefined,
    }), { DB: db });
    const issued = response.headers.get("Set-Cookie");
    if (issued) {
      assert.match(issued, /; Secure; HttpOnly; SameSite=Strict$/);
      cookie = issued.split(";", 1)[0];
    }
    return { status: response.status, body: await response.json() };
  };
}

function makeMac(request, input) {
  const child = spawn(process.env.VIRTUALPET_ROUND_TRIP, { stdio: ["pipe", "pipe", "pipe"] });
  let errors = "";
  child.stderr.setEncoding("utf8");
  child.stderr.on("data", (chunk) => { errors += chunk; });
  const exited = new Promise((resolve) => child.once("close", resolve));
  const lines = createInterface({ input: child.stdout });
  child.stdin.write(`${JSON.stringify(input)}\n`);
  return (async () => {
    let result;
    for await (const line of lines) {
      const entry = JSON.parse(line);
      if (entry.request) child.stdin.write(`${JSON.stringify(await request(entry.request))}\n`);
      if (entry.result) {
        result = entry.result;
        child.stdin.end();
      }
    }
    assert.equal(await exited, 0, errors);
    assert.ok(result, "The Mac client returned its result");
    return result;
  })().finally(() => child.kill());
}

async function expectSuccess(request, path, body, token, method) {
  const response = await request({ path, body, token, method });
  assert.ok(response.status >= 200 && response.status < 300, `${path}: ${JSON.stringify(response)}`);
  return response.body;
}

test("an existing Mac roster links to the phone, merges offline care, and appears in the widget", {
  skip: !process.env.VIRTUALPET_ROUND_TRIP && "Use scripts/test-iphone.sh to compile the Mac client",
  timeout: 30_000,
}, async (t) => {
  const db = createTestDB();
  t.after(() => db.close());
  const request = makeClient(db);
  const browser = makeClient(db, true);
  const { token: mac, code } = await makeMac(request, { command: "seed" });
  const session = await expectSuccess(browser, "/api/link/redeem", { code });
  assert.equal(session.token, undefined, "The browser session is inaccessible to JavaScript");
  const secondRedemption = await request({ path: "/api/link/redeem", body: { code } });
  assert.ok(secondRedemption.status >= 400, "A pairing code can be used once");

  const sync = (ops, token) => expectSuccess(token ? request : browser, "/api/sync", { ops }, token);
  const imported = await sync([]);
  const dog = imported.dogs.find(({ pet }) => pet.name === "Juniper");
  assert.equal(imported.dogs.length, 2);
  assert.equal(imported.profile.memories.length, 1);
  assert.equal(dog.pet.chosenBreed, "border-collie");
  assert.equal(dog.pet.experience, 7);
  assert.equal(dog.pet.perch, undefined, "Mac screen position stays local");

  let phone = mergeAccount(initialState(), imported);
  phone = append(phone, { id: crypto.randomUUID(), kind: "feed", dogID: dog.id, at: now() });
  assert.equal(phone.dogs.find(({ id }) => id === dog.id).pet.experience, 8);
  assert.equal(phone.outbox.length, 1);
  // The Mac trains from its saved baseline, before it knows about the meal on iPhone.
  await sync(phone.outbox);
  await makeMac(request, { command: "train", token: mac });
  const retried = await sync(phone.outbox);
  phone = confirmSync(phone, retried, phone.outbox);
  assert.equal(phone.outbox.length, 0);
  const final = phone.dogs.find(({ id }) => id === dog.id).pet;
  assert.equal(final.experience, 9);
  assert.equal(final.wearsSweater, true);
  assert.equal(final.practice.come, 1);
  assert.ok(Math.abs(final.trustByKind.dog - 0.56) < 1e-9, "Feeding and training both build trust");
  await makeMac(request, { command: "verify", token: mac });

  const { token: widget } = await expectSuccess(browser, "/api/widget", { dogID: dog.id });
  const snapshot = await expectSuccess(request, "/api/widget", undefined, widget, "GET");
  assert.equal(snapshot.name, "Juniper");
  assert.equal(snapshot.breed, "border-collie");
  assert.equal(snapshot.stage, 1);
  assert.equal(snapshot.profile, undefined);
  phone = append(phone, { id: crypto.randomUUID(), kind: "change", dogID: dog.id, set: { quiet: true } });
  await sync(phone.outbox);
  const atBedtime = await expectSuccess(request, "/api/widget", undefined, widget, "GET");
  assert.equal(atBedtime.mood, "sleeping");
  const rejected = await request({ path: "/api/sync", token: widget, body: { ops: [] } });
  assert.ok(rejected.status >= 400, "The widget cannot read the account or write changes");
  await expectSuccess(request, "/api/widget/revoke", { token: widget }, mac);
  const revoked = await request({ path: "/api/widget", token: widget, method: "GET" });
  assert.ok(revoked.status >= 400, "Revoking the widget removes its access");
});
