import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash, randomBytes, randomUUID} from 'node:crypto';
import {fixture, migrate} from './fixture.mjs';

const yorkie = {social: 0.75, playful: 0.8, breed: 'yorkie', coat: 1, stage: 0, dogLook: 'girl'};
const greatDane = {social: 0.8, playful: 0.66, breed: 'great-dane', coat: 0, stage: 2};
const id = () => randomBytes(16).toString('hex');

async function request(f, path, account, body, status = 200) {
    const response = await f.call('/v1/' + path, account?.token, body);
    const data = await response.json();
    assert.equal(response.status, status, JSON.stringify(data));
    return data;
}

async function friends(f) {
    const guestDogID = randomUUID(), hostDogID = randomUUID();
    const guest = await f.profile('Pip', guestDogID);
    const host = await f.profile('Clover', hostDogID);
    const inbox = await request(f, 'friends', host, {code: guest.code});
    assert.equal(inbox.socialHistorySupported, true);
    return {guest, host, guestDogID, hostDogID};
}

test('letters, visits, and live play keep the participating dogs after the profiles switch', async t => {
    const f = fixture();
    t.after(() => f.sqlite.close());
    const {guest, host, guestDogID, hostDogID} = await friends(f);
    const mailID = id();
    const sent = await request(f, 'deliveries', guest, {friend: host.id, id: mailID, note: 'Hi from Pip!',
        dogName: 'Pip', dogID: guestDogID.toUpperCase(), ...yorkie});
    assert.equal(sent.deliveryOutbox[0].senderDogID, guestDogID);
    const visits = await request(f, 'visits', guest, {friend: host.id, dogName: 'Pip', dogID: guestDogID, ...yorkie});
    const visit = visits.visits[0];
    assert.equal(visit.recipientDogID, hostDogID);
    assert.equal(visit.createdAt, visit.updatedAt);

    await request(f, 'profile', guest, {name: 'Moose', dogID: randomUUID()});
    const welcomeDogID = randomUUID();
    await request(f, 'profile', host, {name: 'Bean', dogID: welcomeDogID});
    const inbox = await request(f, 'inbox', host);
    assert.equal(inbox.friends[0].name, 'Moose');
    assert.equal(inbox.visits[0].senderName, 'Pip');
    assert.deepEqual(inbox.deliveries[0].dog, {name: 'Pip', dogID: guestDogID, ...yorkie});
    assert.equal(inbox.deliveries[0].recipientName, 'Clover');
    const accepted = await request(f, `visits/${visit.id}/accept`, host, {dogID: welcomeDogID, dogName: 'Bean', ...greatDane});
    assert.equal(accepted.visits[0].recipientName, 'Bean');
    assert.equal(accepted.visits[0].recipientDogID, welcomeDogID);
    assert.equal(accepted.visits[0].hostBreed, 'great-dane');

    const live = `visits/${visit.id}/live/join`;
    const room = await request(f, live, host, {dogID: welcomeDogID, ...greatDane});
    assert.equal(room.partner.name, 'Pip');
    assert.equal(room.partner.dogID, guestDogID);
    await request(f, live, guest, {dogID: randomUUID(), ...yorkie}, 409);
    const otherRoom = await request(f, live, guest, {dogID: guestDogID, ...yorkie});
    assert.equal(otherRoom.partner.name, 'Bean');
    assert.equal(otherRoom.partner.dogID, welcomeDogID);

    await request(f, 'profile', host, {name: 'Milo', dogID: randomUUID()});
    const past = await request(f, 'inbox', guest);
    assert.equal(past.visits[0].recipientName, 'Bean');
    assert.equal(past.deliveryOutbox[0].recipientName, 'Clover');
    assert.equal(past.deliveryOutbox[0].recipientDogID, hostDogID);
});

test('host-side fetch and exact nap scenes are recorded without a live toss', async t => {
    const f = fixture();
    t.after(() => f.sqlite.close());
    const {guest, host} = await friends(f);
    for (const [activity, scene, fallback] of [['fetch', undefined, 'play'], ['space', 'nap', 'space']]) {
        const visits = await request(f, 'visits', guest, {friend: host.id, ...yorkie});
        const visit = visits.visits.find(item => item.status === 'pending');
        const path = `visits/${visit.id}`;
        await request(f, path + '/accept', host, {});
        const finish = {activity, scene, sticker: 'paw', social: greatDane.social, playful: greatDane.playful};
        const completed = await request(f, path + '/finish', host, finish);
        const postcard = completed.visits.find(item => item.id === visit.id);
        assert.equal(postcard.activity, fallback);
        assert.equal(postcard.scene, scene ?? activity);
        assert.equal(postcard.playedFetch, activity === 'fetch');
        assert.equal(postcard.sticker, 'paw');
        const retried = await request(f, path + '/finish', host, finish);
        assert.equal(retried.friends[0].bond, completed.friends[0].bond);
    }
    const postcards = await request(f, 'inbox', guest);
    assert.equal(postcards.visits.filter(visit => visit.playedFetch).length, 1);
});

test('send status distinguishes a queued courier, actual arrival, and an expired poke', async t => {
    const f = fixture();
    t.after(() => f.sqlite.close());
    let now = 1_800_000_000_000;
    t.mock.method(Date, 'now', () => now);
    const {host, guest} = await friends(f);
    const noteID = id(), pokeID = id();
    await request(f, 'deliveries', guest, {friend: host.id, id: noteID, note: 'Hello', ...yorkie});
    const sent = await request(f, 'deliveries', guest, {friend: host.id, id: pokeID, ...yorkie});
    assert.equal(sent.deliveryOutbox.find(item => item.id === pokeID).expiresAt, now / 1000 + 900);
    assert.ok(sent.deliveryOutbox.every(item => item.status === 'queued'));
    const path = `deliveries/${noteID}`;
    const first = await request(f, path + '/arrive', host, {reserve: true});
    assert.equal(first.claimed, true);
    assert.deepEqual(await request(f, path + '/arrive', host, {reserve: true}), {claimed: false});
    const inFlight = await request(f, 'inbox', guest);
    assert.equal(inFlight.deliveryOutbox.find(item => item.id === noteID).status, 'queued');

    now += 901_000;
    const delayed = await request(f, 'inbox', host);
    assert.equal(delayed.deliveries.length, 1);
    assert.equal(delayed.deliveries[0].id, noteID);
    assert.equal(delayed.deliveries[0].canArrive, true);
    const retry = await request(f, path + '/arrive', host, {reserve: true});
    assert.equal(retry.claimed, true);
    assert.notEqual(retry.claimToken, first.claimToken);
    await request(f, path + '/delivered', host, {claimToken: first.claimToken}, 409);
    await request(f, path + '/delivered', host, {claimToken: retry.claimToken});
    await request(f, path + '/delivered', host, {claimToken: retry.claimToken});
    await request(f, `deliveries/${pokeID}/open`, host, {}, 404);
    const settled = await request(f, 'inbox', guest);
    assert.equal(settled.deliveryOutbox.find(item => item.id === pokeID).status, 'expired');
    const arrived = settled.deliveryOutbox.find(item => item.id === noteID);
    assert.equal(arrived.status, 'arrived');
    assert.equal(arrived.arrivedAt, now / 1000);
    assert.equal(arrived.expiresAt, null);

    const legacyID = id();
    await request(f, 'deliveries', guest, {friend: host.id, id: legacyID, ...yorkie});
    assert.deepEqual(await request(f, `deliveries/${legacyID}/arrive`, host, {}), {claimed: true});
    const legacy = await request(f, 'inbox', guest);
    assert.equal(legacy.deliveryOutbox.find(item => item.id === legacyID).status, 'arrived');
});

test('migration freezes the last known names in preexisting visits and deliveries', async t => {
    const file = '0007_social_history.sql';
    const f = fixture({beforeMigration: file});
    t.after(() => f.sqlite.close());
    const guest = {id: id(), token: id() + id()}, host = {id: id(), token: id() + id()};
    const insert = f.sqlite.prepare('INSERT INTO dogs (id, token_hash, code, name) VALUES (?, ?, ?, ?)');
    for (const [profile, name] of [[guest, 'Pip'], [host, 'Clover']]) {
        insert.run(profile.id, createHash('sha256').update(profile.token).digest('hex'), id(), name);
    }
    const now = Math.floor(Date.now() / 1000);
    f.sqlite.prepare('INSERT INTO visits (id, sender, recipient, social, playful, coat, stage, created, updated) '
        + 'VALUES (?, ?, ?, 0.7, 0.8, 0, 0, ?, ?)').run(id(), guest.id, host.id, now, now);
    f.sqlite.prepare('INSERT INTO deliveries (id, sender, recipient, note, social, playful, coat, stage, created) '
        + 'VALUES (?, ?, ?, ?, 0.7, 0.8, 0, 0, ?)').run(id(), guest.id, host.id, 'Hello', now);
    migrate(f.sqlite, file);
    await request(f, 'profile', guest, {name: 'Moose'});
    await request(f, 'profile', host, {name: 'Milo'});
    const inbox = await request(f, 'inbox', host);
    assert.equal(inbox.visits[0].senderName, 'Pip');
    assert.equal(inbox.visits[0].recipientName, 'Clover');
    assert.equal(inbox.visits[0].senderDogID, null);
    assert.equal(inbox.deliveries[0].dog.name, 'Pip');
});
