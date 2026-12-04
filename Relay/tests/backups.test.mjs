import test from 'node:test';
import assert from 'node:assert/strict';
import {backupLimit} from '../worker/backups.js';
import {fixture} from './fixture.mjs';

function backup(name = 'Nori') {
    return {version: 2, savedAt: 800000000, pet: {name, lastMeal: 800000000, traits: {social: 0.5, curious: 0.4, playful: 0.6}, coat: 1,
        experience: 19, practice: {come: 3}, processed: ['a-finished-visit'], quiet: false, perch: 0.7, chosenBreed: 'yorkie', dogGender: 'girl'},
    roster: {activeID: '00000000-0000-0000-0000-000000000001', otherDogs: [{id: '00000000-0000-0000-0000-000000000002',
        pet: {name: 'Maple', lastMeal: 800000000, traits: {social: 0.8, curious: 0.3, playful: 0.5}, coat: 0, experience: 3,
            practice: {}, processed: [], quiet: false, perch: 0.3, chosenBreed: 'boxer'}}], visitDogs: {}}};
}

test('local friendships, deleted dog visit IDs, and scrapbook memories round-trip privately', async () => {
    const f = fixture(), owner = await f.profile('Nori');
    const state = backup();
    const {activeID: homeID, otherDogs: [{id: guestID}]} = state.roster;
    const memory = {id: '00000000-0000-0000-0000-000000000003', homeID, guestID, date: 800000000,
        home: {name: 'Nori', social: 0.5, playful: 0.6, coat: 1, stage: 2, breed: 'yorkie', dogLook: 'girl', dogID: homeID},
        guest: {name: 'Maple', social: 0.8, playful: 0.5, coat: 0, stage: 0, breed: 'boxer', dogLook: 'classic'},
        activity: 'nap', receptive: true};
    state.roster.localFriendships = {[homeID + '/' + guestID]: {bond: 2, routine: {visits: {nap: 2}}}};
    state.roster.deletedDogVisitIDs = ['deleted-dog-visit'];
    state.roster.memories = [memory];
    const response = await f.call('/v1/backups', owner.token, {backup: state, manual: true});
    assert.equal(response.status, 200);
    const uploaded = await response.json();
    assert.deepEqual((await (await f.call('/v1/backups/' + uploaded.id, owner.token)).json()).backup, state);

    for (const modify of [
        roster => roster.memories.push(memory),
        roster => { roster.memories[0].home.token = 'unexpected credential'; },
        roster => { roster.memories[0].guestID = homeID; },
        roster => { roster.localFriendships[homeID + '/' + guestID].routine.visits.invalid = 1; },
        roster => { roster.deletedDogVisitIDs = [{id: 'invalid'}]; }
    ]) {
        const invalid = structuredClone(state);
        modify(invalid.roster);
        assert.equal((await f.call('/v1/backups', owner.token, {backup: invalid, manual: true})).status, 400);
    }
    f.sqlite.close();
});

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
