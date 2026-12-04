import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync, readdirSync} from 'node:fs';
import worker from '../worker/index.js';
import {backupLimit} from '../worker/backups.js';

function fixture() {
    const sqlite = new DatabaseSync(':memory:');
    sqlite.exec('PRAGMA foreign_keys = ON');
    for (const file of readdirSync(new URL('../drizzle/', import.meta.url)).filter(x => x.endsWith('.sql')).sort()) {
        sqlite.exec(readFileSync(new URL('../drizzle/' + file, import.meta.url), 'utf8'));
    }
    function wrap(statement, values = []) {
        return {bind: (...args) => wrap(statement, args), first: async () => statement.get(...values) ?? null,
            all: async () => ({results: statement.all(...values)}), run: async () => statement.run(...values)};
    }
    const env = {DB: {prepare: sql => wrap(sqlite.prepare(sql)), batch: async commands => {
        sqlite.exec('BEGIN');
        try { const results = []; for (const c of commands) results.push(await c.run()); sqlite.exec('COMMIT'); return results; }
        catch (error) { sqlite.exec('ROLLBACK'); throw error; }
    }}, BACKUP_ADMIN_TOKEN: 'f'.repeat(64)};
    const call = async (path, token, body, method) => worker.fetch(new Request('https://relay.test' + path, {
        method: method ?? (body === undefined ? 'GET' : 'POST'),
        headers: {'Authorization': token ? 'Bearer ' + token : '', 'Content-Type': 'application/json'},
        body: body === undefined ? undefined : JSON.stringify(body)
    }), env);
    const profile = async name => (await call('/v1/profiles', null, {name})).json();
    return {sqlite, env, call, profile};
}
function backup(name = 'Nori') {
    return {version: 2, savedAt: 800000000, pet: {name, lastMeal: 800000000, traits: {social: 0.5, curious: 0.4, playful: 0.6}, coat: 1,
        experience: 19, practice: {come: 3}, processed: ['a-finished-visit'], quiet: false, perch: 0.7, chosenBreed: 'yorkie', dogGender: 'girl'},
    roster: {activeID: '00000000-0000-0000-0000-000000000001', otherDogs: [{id: '00000000-0000-0000-0000-000000000002',
        pet: {name: 'Maple', lastMeal: 800000000, traits: {social: 0.8, curious: 0.3, playful: 0.5}, coat: 0, experience: 3,
            practice: {}, processed: [], quiet: false, perch: 0.3, chosenBreed: 'boxer'}}], visitDogs: {}}};
}

test('private roster round-trip, immutable daily uploads, and manual snapshots', async () => {
    const f = fixture(), a = await f.profile('Nori'), b = await f.profile('Other');
    assert.equal((await f.call('/v1/backups')).status, 401);
    const uploaded = await f.call('/v1/backups', a.token, {backup: backup(), manual: false});
    assert.equal(uploaded.status, 200);
    const first = await uploaded.json();
    assert.equal(first.dogCount, 2);
    assert.deepEqual((await (await f.call('/v1/backups/' + first.id, a.token)).json()).backup, backup());
    assert.equal((await f.call('/v1/backups/' + first.id, b.token)).status, 404);
    assert.deepEqual((await (await f.call('/v1/backups', b.token)).json()).snapshots, []);
    const repeated = await (await f.call('/v1/backups', a.token, {backup: backup('Stale client'), manual: false})).json();
    assert.equal(repeated.id, first.id);
    assert.equal((await (await f.call('/v1/backups/' + first.id, a.token)).json()).backup.pet.name, 'Nori');
    const manual = await (await f.call('/v1/backups', a.token, {backup: backup('New name'), manual: true})).json();
    assert.notEqual(manual.id, first.id);
    assert.equal((await (await f.call('/v1/backups', a.token)).json()).snapshots.length, 2);
    assert.equal((await f.call('/v1/inbox', a.token)).status, 200);
    f.sqlite.close();
});

test('operator access needs its own key and exports contain no login tokens', async () => {
    const f = fixture(), a = await f.profile('Nori'), b = await f.profile('No backups');
    await f.call('/v1/backups', a.token, {backup: backup(), manual: false});
    assert.equal((await f.call('/admin/backups', a.token)).status, 401);
    assert.equal((await f.call('/admin/backups')).status, 401);
    const ledger = await (await f.call('/admin/backups', f.env.BACKUP_ADMIN_TOKEN)).json();
    assert.equal(ledger.profiles.length, 2);
    assert.equal(ledger.profiles.find(p => p.accountID === a.id).latest.dogCount, 2);
    assert.equal(ledger.profiles.find(p => p.accountID === b.id).latest, null);
    const exported = await (await f.call('/admin/backups/export', f.env.BACKUP_ADMIN_TOKEN)).json();
    assert.equal(exported.snapshots.length, 1);
    assert.deepEqual(exported.snapshots[0].backup, backup());
    assert.ok(!JSON.stringify(exported).includes(a.token));
    assert.ok(!JSON.stringify(exported).includes(a.code));
    assert.equal((await f.call('/admin/backups?after=bad', f.env.BACKUP_ADMIN_TOKEN)).status, 400);
    delete f.env.BACKUP_ADMIN_TOKEN;
    assert.equal((await f.call('/admin/backups', a.token)).status, 404);
    f.sqlite.close();
});

test('reject credentials, corrupt states, duplicate IDs, and oversized bodies', async () => {
    const f = fixture(), a = await f.profile('Nori');
    for (const mutate of [
        b => b.social = {accounts: {secret: 'never upload'}},
        b => b.pet.token = 'secret',
        b => b.pet.experience = -1,
        b => b.roster.otherDogs[0].id = b.roster.activeID,
        b => b.roster.visitDogs.bad = '00000000-0000-0000-0000-000000000099',
        b => b.pet.traits.social = 2,
        b => b.version = 999
    ]) {
        const data = backup(); mutate(data);
        assert.equal((await f.call('/v1/backups', a.token, {backup: data, manual: false})).status, 400);
    }
    assert.equal((await f.call('/v1/backups', a.token, {backup: backup(), manual: false, padding: 'x'.repeat(backupLimit)})).status, 413);
    assert.equal((await (await f.call('/v1/backups', a.token)).json()).snapshots.length, 0);
    f.sqlite.close();
});

test('retention, export pagination, and deletion stay scoped to each account', async () => {
    const f = fixture(), a = await f.profile('Nori'), b = await f.profile('Other');
    for (let n = 0; n < 35; n++) assert.equal((await f.call('/v1/backups', a.token, {backup: backup('Dog ' + n), manual: true})).status, 200);
    await f.call('/v1/backups', b.token, {backup: backup('Other'), manual: false});
    assert.equal((await (await f.call('/v1/backups', a.token)).json()).snapshots.length, 30);
    const ids = new Set(); let after = '';
    do {
        const page = await (await f.call('/admin/backups/export?after=' + after, f.env.BACKUP_ADMIN_TOKEN)).json();
        for (const s of page.snapshots) { assert.ok(!ids.has(s.id)); ids.add(s.id); }
        after = page.next;
    } while (after);
    assert.equal(ids.size, 31);
    assert.equal((await f.call('/v1/backups/delete', a.token, {})).status, 200);
    assert.equal((await (await f.call('/v1/backups', a.token)).json()).snapshots.length, 0);
    assert.equal((await (await f.call('/v1/backups', b.token)).json()).snapshots.length, 1);
    f.sqlite.close();
});
