import assert from "node:assert/strict";
import { test } from "node:test";
import worker from "../worker.js";
import { applyOps, readOps, swiftDateOffset } from "../protocol.js";
import { createTestDB } from "./d1.js";

const referenceNow = () => Date.now() / 1000 - swiftDateOffset;
const dog = (fields = {}) => ({
    name: "Sprig", adoptedAt: referenceNow() - 10 * 86400, lastMeal: referenceNow() - 4 * 3600,
    traits: { social: 0.5, curious: 0.65, playful: 0.72 }, coat: 2,
    experience: 5, practice: { come: 1 }, processed: [], quiet: false,
    chosenBreed: "border-collie", chosenDogLook: "girl", dogGender: "girl", ...fields
});

function fixture(context, options = {}) {
    const DB = createTestDB();
    context.after(() => DB.close());
    async function request(path, { token, body, headers } = {}) {
        const initialHeaders = new Headers(headers);
        if (token) initialHeaders.set("Authorization", `Bearer ${token}`);
        if (body) initialHeaders.set("Content-Type", "application/json");
        const input = new Request(`https://virtualpet.test${path}`, {
            method: body ? "POST" : "GET", headers: initialHeaders,
            body: body ? JSON.stringify(body) : undefined
        });
        const response = await worker.fetch(input, { DB, ...options });
        return { status: response.status, headers: response.headers, body: await response.json() };
    }
    const account = async () => {
        const result = await request("/api/account", { body: {} });
        assert.equal(result.status, 201);
        return result.body;
    };
    const sync = (token, ops = []) => request("/api/sync", { token, body: { ops } });
    return { request, account, sync };
}

function op(kind, dogID, fields = {}) {
    return { id: crypto.randomUUID(), kind, dogID, ...fields };
}

test("An account can link two devices once, revoke a device, and recover the same household", async context => {
    const { request, account, sync } = fixture(context);
    const created = await account();
    const id = crypto.randomUUID();
    const first = await sync(created.token, [op("create", id, { pet: dog() })]);
    assert.equal(first.status, 200);
    assert.equal(first.body.revision, 1);
    assert.equal(first.body.accountID, created.accountID);
    const link = await request("/api/link", { token: created.token, body: {} });
    assert.equal(link.status, 200);
    assert.match(link.body.code, /^vpl_[0-9a-f]{32}$/);
    assert.ok(link.body.expiresAt > Date.now());

    const redemptions = await Promise.all([1, 2].map(() => request("/api/link/redeem", { body: { code: link.body.code } })));
    assert.deepEqual(redemptions.map(result => result.status).sort(), [200, 401]);
    const linked = redemptions.find(result => result.status === 200).body;
    assert.equal(linked.accountID, created.accountID);
    const second = linked.token;
    assert.notEqual(second, created.token);
    assert.deepEqual((await sync(second)).body, first.body);

    const revoked = await request("/api/session/revoke", { token: second, body: {} });
    assert.equal(revoked.status, 200);
    assert.equal((await sync(second)).status, 401);
    assert.equal((await sync(created.token)).status, 200);
    const recovered = await request("/api/recover", { body: { recoveryCode: created.recoveryCode } });
    assert.equal(recovered.status, 200);
    assert.equal(recovered.body.accountID, created.accountID);
    assert.deepEqual((await sync(recovered.body.token)).body, first.body);
});

test("Browser sign-in uses a private first-party cookie", async context => {
    const { request } = fixture(context);
    const browser = { Origin: "https://virtualpet.test", "X-VirtualPet-Web": "1" };
    const response = await request("/api/account", { headers: browser, body: {} });
    assert.equal(response.status, 201);
    assert.equal(response.body.token, undefined);
    assert.ok(response.body.recoveryCode);
    const settings = response.headers.get("Set-Cookie");
    assert.match(settings, /^__Host-virtualpet=vps_[0-9a-f]{64}; Path=\//);
    assert.match(settings, /; Secure; HttpOnly; SameSite=Strict$/);
    const Cookie = settings.split(";")[0];
    const headers = { ...browser, Cookie };
    assert.equal((await request("/api/sync", { headers, body: { ops: [] } })).status, 200);
    const wrongAccount = await request("/api/sync", { headers, body: {
        accountID: crypto.randomUUID(), ops: [op("create", crypto.randomUUID(), { pet: dog() })]
    } });
    assert.equal(wrongAccount.status, 409);
    assert.deepEqual((await request("/api/sync", { headers, body: { ops: [] } })).body.dogs, []);
    assert.equal((await request("/api/sync", { headers: { Cookie }, body: { ops: [] } })).status, 401);
    assert.equal((await request("/api/session/revoke", {
        headers: { ...headers, Origin: "https://elsewhere.test" }, body: {}
    })).status, 403);
    const logout = await request("/api/session/revoke", { headers, body: {} });
    assert.match(logout.headers.get("Set-Cookie"), /Max-Age=0/);
    assert.equal((await request("/api/sync", { headers, body: { ops: [] } })).status, 401);
});

test("A stale browser account cannot consume a link code or change another session or widget", async context => {
    const { request, account, sync } = fixture(context);
    const first = await account();
    const second = await account();
    const browser = { Origin: "https://virtualpet.test", "X-VirtualPet-Web": "1" };
    const login = await request("/api/recover", { headers: browser, body: {
        recoveryCode: second.recoveryCode, accountID: second.accountID
    } });
    assert.equal(login.status, 200);
    const headers = { ...browser, Cookie: login.headers.get("Set-Cookie").split(";")[0] };
    const link = await request("/api/link", { token: first.token, body: { accountID: first.accountID } });
    assert.equal(link.status, 200);
    const ownLink = await request("/api/link", { headers, body: { accountID: second.accountID } });
    assert.equal(ownLink.status, 200);

    const dogID = crypto.randomUUID();
    assert.equal((await sync(second.token, [op("create", dogID, { pet: dog() })])).status, 200);
    const widget = await request("/api/widget", { headers, body: { dogID, accountID: second.accountID } });
    assert.equal(widget.status, 201);
    for (const [path, body] of [
        ["/api/link", { accountID: first.accountID }],
        ["/api/link/redeem", { code: link.body.code, accountID: second.accountID }],
        ["/api/recover", { recoveryCode: first.recoveryCode, accountID: second.accountID }],
        ["/api/session/revoke", { accountID: first.accountID }],
        ["/api/widget", { dogID, accountID: first.accountID }],
        ["/api/widget/revoke", { dogID, accountID: first.accountID }],
        ["/api/widget/revoke", { token: widget.body.token, accountID: first.accountID }]
    ]) {
        const response = await request(path, { headers, body });
        assert.equal(response.status, 409, path);
        assert.equal(response.headers.get("Set-Cookie"), null, path);
    }

    const existingSession = await request("/api/sync", { headers, body: { accountID: second.accountID, ops: [] } });
    assert.equal(existingSession.status, 200);
    for (const [code, accountID] of [[link.body.code, first.accountID], [ownLink.body.code, second.accountID]]) {
        const redemption = await request("/api/link/redeem", { body: { code, accountID } });
        assert.equal(redemption.status, 200);
        assert.equal(redemption.body.accountID, accountID);
    }
    assert.equal((await request("/api/widget", { token: widget.body.token })).status, 200);
    assert.equal((await request("/api/widget/revoke", {
        headers, body: { token: widget.body.token, accountID: second.accountID }
    })).status, 200);
    assert.equal((await request("/api/widget", { token: widget.body.token })).status, 401);
    const logout = await request("/api/session/revoke", { headers, body: { accountID: second.accountID } });
    assert.equal(logout.status, 200);
    assert.match(logout.headers.get("Set-Cookie"), /Max-Age=0/);
});

test("Concurrent feeds and clothing edits converge without double growth or duplicate retries", async context => {
    const { account, sync, request } = fixture(context);
    const { token, recoveryCode } = await account();
    const second = (await request("/api/recover", { body: { recoveryCode } })).body.token;
    const id = crypto.randomUUID();
    const firstPet = dog({ futureField: { valid: true }, lastGrowthMeal: referenceNow() - 4 * 3600 });
    await sync(token, [op("create", id, { pet: firstPet })]);
    const at = referenceNow();
    const firstMeal = op("feed", id, { at });
    const secondMeal = op("feed", id, { at: at + 1 });
    const clothing = op("change", id, { set: { wearsSweater: true, chosenOutfitColor: "lilac" } });
    const all = await Promise.all([
        sync(token, [firstMeal]), sync(second, [secondMeal, clothing]), sync(second, [firstMeal])
    ]);
    assert.ok(all.every(result => result.status === 200));
    const current = await sync(token);
    const final = current.body.dogs[0].pet;
    assert.equal(final.experience, firstPet.experience + 1);
    assert.equal(final.lastMeal, at + 1);
    assert.equal(final.trustByKind.dog, 0.5);
    assert.equal(final.traits.social, 0.5 + 0.045 * (0.67 - 0.5));
    assert.equal(final.wearsSweater, true);
    assert.equal(final.chosenOutfitColor, "lilac");
    assert.deepEqual(final.futureField, { valid: true });
    assert.deepEqual((await sync(second, [firstMeal, secondMeal, clothing])).body, current.body);
});

test("Training deltas preserve both devices' progress alongside feeding", async context => {
    const { account, sync, request } = fixture(context);
    const { token, recoveryCode } = await account();
    const second = (await request("/api/recover", { body: { recoveryCode } })).body.token;
    const id = crypto.randomUUID();
    const initial = dog({ habits: { ball: 11 }, lastGrowthMeal: referenceNow() - 4 * 3600 });
    assert.equal((await sync(token, [op("create", id, { pet: initial })])).status, 200);
    const meal = op("feed", id, { at: referenceNow() });
    const practice = op("change", id, { inc: { experience: 1 }, mapInc: {
        practice: { come: 3 }, traits: { playful: -0.9 }, trustByKind: { dog: 0.06, cat: 0.1 }
    } });
    const habits = op("change", id, { inc: { experience: 1 }, mapInc: {
        practice: { spin: 1 }, traits: { curious: 0.8 }, habits: { ball: 2, stretch: 1 }
    } });
    const results = await Promise.all([sync(token, [meal, habits]), sync(second, [practice]), sync(second, [practice])]);
    assert.ok(results.every(result => result.status === 200));
    const current = await sync(token);
    const final = current.body.dogs[0].pet;
    assert.equal(final.experience, initial.experience + 3);
    assert.deepEqual(final.practice, { come: 3, spin: 1 });
    assert.deepEqual(final.habits, { ball: 12, stretch: 1 });
    assert.equal(final.traits.social, 0.5 + 0.045 * (0.67 - 0.5));
    assert.equal(final.traits.curious, 1);
    assert.equal(final.traits.playful, 0);
    assert.ok(Math.abs(final.trustByKind.dog - 0.56) < 1e-12);
    assert.ok(Math.abs(final.trustByKind.cat - 0.28) < 1e-12);
    for (const mapInc of [{ traits: { loud: 0.1 } }, { trustByKind: { dog: 1.1 } },
        { practice: { come: 0.3 } }, { habits: { ball: -1 } }, { unknown: { ball: 1 } }]) {
        assert.equal((await sync(token, [op("change", id, { mapInc })])).status, 400);
    }
    assert.deepEqual((await sync(token)).body, current.body);
});

test("Replaying a lost compare-and-swap starts from the unmodified operations", () => {
    const id = crypto.randomUUID();
    const original = dog();
    const operations = readOps({ ops: [op("create", id, { pet: original }),
        op("change", id, { inc: { experience: 2 } }), op("feed", id, { at: referenceNow() })] });
    const candidate = { dogs: {}, deleted: {}, profile: {} };
    const retry = { dogs: {}, deleted: {}, profile: {} };
    const now = Date.now();
    applyOps(candidate, operations, now);
    applyOps(retry, operations, now);
    assert.deepEqual(candidate, retry);
    assert.equal(retry.dogs[id].pet.experience, 8);
    assert.equal(original.experience, 5);
    assert.equal(original.traits.social, 0.5);
});

test("Merging histories preserves different memories and deletion removes history references", async context => {
    const { account, sync } = fixture(context);
    const { token } = await account();
    const home = crypto.randomUUID();
    const guest = crypto.randomUUID();
    const newer = { id: crypto.randomUUID(), homeID: home.toUpperCase(), guestID: guest, date: 2 };
    const older = { id: crypto.randomUUID(), homeID: home, guestID: guest, date: 1 };
    const pair = `${guest.toUpperCase()}/${home}`;
    await sync(token, [op("create", home, { pet: dog() }), op("create", guest, { pet: dog({ name: "Moss" }) })]);
    await Promise.all([
        sync(token, [op("profile", undefined, { set: { ownerName: "Lars" }, union: { memories: [newer] } })]),
        sync(token, [op("profile", undefined, {
            set: { localFriendships: { [pair]: { bond: 1 } } }, union: { memories: [older] }
        })])
    ]);
    assert.deepEqual((await sync(token)).body.profile.memories, [newer, older]);
    const removed = await sync(token, [op("delete", home)]);
    assert.deepEqual(removed.body.profile, { ownerName: "Lars", localFriendships: {}, memories: [] });
    assert.deepEqual(removed.body.deletedDogIDs, [home]);
    const other = await account();
    assert.equal((await sync(other.token)).body.deletedDogIDs, undefined);
    const stale = await sync(token, [op("create", home, { pet: dog() }), op("change", home, { set: { name: "Old" } }),
        op("profile", undefined, { union: { memories: [older] } })]);
    assert.deepEqual(stale.body.dogs.map(saved => saved.id), [guest]);
    assert.deepEqual(stale.body.profile.memories, []);
    assert.deepEqual(stale.body.deletedDogIDs, [home]);
});

test("Widget credentials show one dog, cannot write and can be revoked or deleted", async context => {
    const { request, account, sync } = fixture(context);
    const { token } = await account();
    const stranger = await account();
    const id = crypto.randomUUID();
    const created = await sync(token, [op("create", id, { pet: dog({ quiet: true, wearsHat: true, chosenOutfitColor: "rose" }) })]);
    assert.equal(created.status, 200);
    assert.deepEqual((await sync(stranger.token)).body.dogs, []);
    assert.equal((await request("/api/widget", { token: stranger.token, body: { dogID: id } })).status, 404);
    const first = await request("/api/widget", { token, body: { dogID: id.toUpperCase() } });
    const second = await request("/api/widget", { token, body: { dogID: id } });
    assert.equal(first.status, 201);
    const widgetToken = first.body.token;
    assert.equal((await sync(widgetToken)).status, 401);
    await request("/api/widget/revoke", { token: stranger.token, body: { token: widgetToken } });
    const card = await request("/api/widget", { token: widgetToken });
    assert.equal(card.headers.get("Cache-Control"), "no-store");
    assert.equal(card.body.id, id);
    assert.equal(card.body.name, "Sprig");
    assert.equal(card.body.stage, 1);
    assert.equal(card.body.mood, "sleeping");
    assert.equal(card.body.updatedAt > 1_000_000_000_000, true);
    assert.deepEqual(card.body.outfit, { sweater: false, hat: true, color: "rose" });
    assert.equal(card.body.traits, undefined);
    assert.equal(card.body.profile, undefined);
    await request("/api/widget/revoke", { token, body: { dogID: id } });
    assert.equal((await request("/api/widget", { token: widgetToken })).status, 401);
    assert.equal((await request("/api/widget", { token: second.body.token })).status, 401);
    const third = await request("/api/widget", { token, body: { dogID: id } });
    await sync(token, [op("delete", id)]);
    assert.equal((await request("/api/widget", { token: third.body.token })).status, 404);
});

test("Rate limits, input checks and account deletion protect stored data", async context => {
    const denied = new Set();
    const limiter = { limit: async ({ key }) => ({ success: !denied.has(key) }) };
    const { request, account, sync } = fixture(context, { SIGN_IN_RATE_LIMIT: limiter });
    denied.add("192.0.2.20");
    const limited = await request("/api/account", { headers: { "CF-Connecting-IP": "192.0.2.20" }, body: {} });
    assert.equal(limited.status, 429);
    const { token, recoveryCode } = await account();
    const id = crypto.randomUUID();
    const pollution = JSON.parse('{"__proto__":{"leaked":true}}');
    assert.equal((await sync(token, [op("create", id, { pet: dog({ futureField: pollution }) })])).status, 400);
    assert.equal({}.leaked, undefined);
    assert.equal((await sync(token, [op("create", id, { pet: dog({ name: "" }) })])).status, 400);
    assert.equal((await sync(token, [op("create", id, { pet: dog() })])).status, 200);
    assert.equal((await request("/api/account/delete", { token, body: {} })).status, 400);
    assert.equal((await request("/api/account/delete", { token, body: { confirm: true, accountID: crypto.randomUUID() } })).status, 409);
    const { accountID } = (await sync(token)).body;
    assert.equal((await request("/api/account/delete", { token, body: { confirm: true, accountID } })).status, 200);
    assert.equal((await sync(token)).status, 401);
    assert.equal((await request("/api/recover", { body: { recoveryCode } })).status, 401);
});
