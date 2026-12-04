// Dog snapshots are private to their relay account and the relay operator.
export const backupLimit = 256 * 1024;
const idPattern = /^[a-f0-9]{32}$/;
const uuidPattern = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
const petKeys = new Set(('name adoptedAt lastMeal lastGrowthMeal traits startingTraits coat experience experienceBeforeReset practice processed quiet perch display habits windowPerches chosenBreed needsBreedChoice dogGender chosenDogLook hideBedtimePet specialtyTrick collectedTricks selectedKind catExperience catLastMeal catLastGrowthMeal trustByKind allowCatOutings chosenBed chosenBedColor wearsSweater wearsHat chosenOutfitColor barkSounds spontaneousCursorChase').split(' '));
const boolKeys = 'quiet windowPerches needsBreedChoice hideBedtimePet allowCatOutings wearsSweater wearsHat barkSounds spontaneousCursorChase'.split(' ');
const stringKeys = 'chosenBreed chosenDogLook specialtyTrick chosenBed chosenBedColor chosenOutfitColor'.split(' ');
const visitActivities = new Set(['space', 'sniff', 'play', 'tug', 'nap', 'fetch']);
const rosterKeys = new Set(['activeID', 'otherDogs', 'visitDogs', 'localFriendships', 'deletedDogVisitIDs', 'memories']);
const memoryKeys = new Set(['id', 'homeID', 'guestID', 'date', 'home', 'guest', 'activity', 'receptive']);
const playmateKeys = new Set(['name', 'social', 'playful', 'coat', 'stage', 'breed', 'dogLook', 'dogID']);

export class BackupProblem extends Error {
    constructor(status, message) { super(message); this.status = status; }
}
function check(ok, message = 'This dog backup is incomplete or unreadable.') {
    if (!ok) throw new BackupProblem(400, message);
}
function object(value) { return value !== null && typeof value === 'object' && !Array.isArray(value); }
function keys(value, allowed) { return object(value) && Object.keys(value).every(key => allowed.has(key)); }
function number(value, min = -Infinity, max = Infinity) { return Number.isFinite(value) && value >= min && value <= max; }
function integer(value, max = Number.MAX_SAFE_INTEGER) { return Number.isSafeInteger(value) && value >= 0 && value <= max; }
function scores(value) {
    return keys(value, new Set(['social', 'curious', 'playful'])) && ['social', 'curious', 'playful'].every(k => number(value[k], 0, 1));
}
function dictionary(value, predicate) { return object(value) && Object.values(value).every(predicate); }
function dogName(value) {
    return typeof value === 'string' && value.trim().length > 0 && [...value].length <= 28 && !/\p{Cc}|\p{Zl}|\p{Zp}/u.test(value);
}
function visitID(value) { return typeof value === 'string' && value.length > 0 && value.length <= 128; }
function rosterDog(value, ids) { return typeof value === 'string' && ids.has(value.toLowerCase()); }
function validatePet(pet) {
    check(keys(pet, petKeys));
    check(dogName(pet.name));
    check(number(pet.lastMeal) && scores(pet.traits) && integer(pet.coat, 3) && integer(pet.experience));
    check(typeof pet.quiet === 'boolean' && number(pet.perch, 0, 1));
    check(dictionary(pet.practice, value => integer(value, 3)));
    check(Array.isArray(pet.processed) && pet.processed.every(value => typeof value === 'string' && value.length <= 128));
    if (pet.startingTraits != null) check(scores(pet.startingTraits));
    for (const key of ['adoptedAt', 'lastGrowthMeal', 'catLastMeal', 'catLastGrowthMeal']) if (pet[key] != null) check(number(pet[key]));
    for (const key of ['experienceBeforeReset', 'catExperience']) if (pet[key] != null) check(integer(pet[key]));
    if (pet.display != null) check(integer(pet.display, 0xffffffff));
    for (const key of boolKeys) if (pet[key] != null) check(typeof pet[key] === 'boolean');
    for (const key of stringKeys) if (pet[key] != null) check(typeof pet[key] === 'string' && pet[key].length <= 128);
    if (pet.dogGender != null) check(['boy', 'girl'].includes(pet.dogGender));
    if (pet.selectedKind != null) check(['dog', 'cat'].includes(pet.selectedKind));
    if (pet.habits != null) check(dictionary(pet.habits, value => integer(value, 12)));
    if (pet.trustByKind != null) check(dictionary(pet.trustByKind, value => number(value, 0, 1)));
    if (pet.collectedTricks != null) check(Array.isArray(pet.collectedTricks) && pet.collectedTricks.every(value => typeof value === 'string' && value.length <= 128));
}
function validatePlaymate(pet, dogID) {
    check(keys(pet, playmateKeys) && dogName(pet.name));
    check(number(pet.social, 0, 1) && number(pet.playful, 0, 1) && integer(pet.coat, 3) && integer(pet.stage, 2));
    if (pet.breed != null) check(typeof pet.breed === 'string' && /^[a-z-]{1,64}$/.test(pet.breed));
    if (pet.dogLook != null) check(['classic', 'boy', 'girl'].includes(pet.dogLook));
    if (pet.dogID != null) check(typeof pet.dogID === 'string' && pet.dogID.toLowerCase() === dogID.toLowerCase());
}
function validateRosterHistory(roster, ids) {
    if (roster.localFriendships != null) {
        check(object(roster.localFriendships));
        for (const [key, friendship] of Object.entries(roster.localFriendships)) {
            const pair = key.toLowerCase().split('/');
            check(pair.length === 2 && pair[0] !== pair[1] && pair.every(id => ids.has(id)));
            check(keys(friendship, new Set(['bond', 'routine'])) && integer(friendship.bond, 12));
            check(keys(friendship.routine, new Set(['visits'])) && keys(friendship.routine.visits, visitActivities));
            check(Object.values(friendship.routine.visits).every(count => integer(count, 12)));
        }
    }
    if (roster.deletedDogVisitIDs != null) {
        check(Array.isArray(roster.deletedDogVisitIDs) && roster.deletedDogVisitIDs.every(visitID));
    }
    if (roster.memories != null) {
        check(Array.isArray(roster.memories) && roster.memories.length <= 100);
        const memoryIDs = new Set();
        for (const memory of roster.memories) {
            check(keys(memory, memoryKeys) && typeof memory.id === 'string' && uuidPattern.test(memory.id));
            const id = memory.id.toLowerCase();
            check(!memoryIDs.has(id));
            memoryIDs.add(id);
            check(rosterDog(memory.homeID, ids) && rosterDog(memory.guestID, ids)
                && memory.homeID.toLowerCase() !== memory.guestID.toLowerCase());
            check(number(memory.date) && visitActivities.has(memory.activity) && typeof memory.receptive === 'boolean');
            validatePlaymate(memory.home, memory.homeID);
            validatePlaymate(memory.guest, memory.guestID);
        }
    }
}
export function validateBackup(backup) {
    check(keys(backup, new Set(['version', 'savedAt', 'pet', 'roster'])));
    check([1, 2].includes(backup.version) && number(backup.savedAt));
    validatePet(backup.pet);
    if (backup.version === 1) { check(backup.roster == null); return 1; }
    const roster = backup.roster;
    check(keys(roster, rosterKeys) && typeof roster.activeID === 'string' && uuidPattern.test(roster.activeID));
    check(Array.isArray(roster.otherDogs) && roster.otherDogs.length <= 100);
    const ids = new Set([roster.activeID.toLowerCase()]);
    for (const dog of roster.otherDogs) {
        check(keys(dog, new Set(['id', 'pet'])) && typeof dog.id === 'string' && uuidPattern.test(dog.id) && !ids.has(dog.id.toLowerCase()));
        ids.add(dog.id.toLowerCase());
        validatePet(dog.pet);
    }
    check(dictionary(roster.visitDogs, value => rosterDog(value, ids)));
    validateRosterHistory(roster, ids);
    return ids.size;
}
export async function readBackupBody(request) {
    if (Number(request.headers.get('Content-Length')) > backupLimit) throw new BackupProblem(413, 'Dog backups can be at most 256 KiB.');
    const reader = request.body?.getReader();
    if (!reader) throw new BackupProblem(400, 'Expected a dog backup.');
    const chunks = [];
    let size = 0;
    while (true) {
        const {done, value} = await reader.read();
        if (done) break;
        size += value.byteLength;
        if (size > backupLimit) { await reader.cancel(); throw new BackupProblem(413, 'Dog backups can be at most 256 KiB.'); }
        chunks.push(value);
    }
    const bytes = new Uint8Array(size);
    let offset = 0;
    for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
    try { return JSON.parse(new TextDecoder('utf-8', {fatal: true}).decode(bytes)); }
    catch { throw new BackupProblem(400, 'Expected a JSON dog backup.'); }
}
function reply(value, status = 200) {
    return Response.json(value, {status, headers: {'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff'}});
}
function query(db, sql, ...values) { return db.prepare(sql).bind(...values); }
function metadata(row) { return {id: row.id, savedAt: row.created, dogCount: row.dog_count}; }
export async function accountBackups(request, db, identity, path, now) {
    if (path === '/v1/backups' && request.method === 'GET') {
        const {results} = await query(db, 'SELECT id, created, dog_count FROM dog_backups WHERE dog_id = ? ORDER BY created DESC, rowid DESC', identity).all();
        return reply({snapshots: results.map(metadata)});
    }
    if (path === '/v1/backups/delete' && request.method === 'POST') {
        await query(db, 'DELETE FROM dog_backups WHERE dog_id = ?', identity).run();
        return reply({deleted: true});
    }
    if (path === '/v1/backups' && request.method === 'POST') {
        const body = await readBackupBody(request);
        check(keys(body, new Set(['backup', 'manual'])) && typeof body.manual === 'boolean');
        const count = validateBackup(body.backup);
        const payload = JSON.stringify(body.backup);
        const id = crypto.randomUUID().replaceAll('-', '');
        const day = new Date(now * 1000).toISOString().slice(0, 10);
        // A repeated automatic upload cannot overwrite today's snapshot, even from a stale client.
        await db.batch([
            query(db, 'INSERT OR IGNORE INTO dog_backups (id, dog_id, day, kind, created, dog_count, payload) VALUES (?, ?, ?, ?, ?, ?, ?)',
                id, identity, day, body.manual ? 'manual' : 'daily', now, count, payload),
            query(db, "DELETE FROM dog_backups WHERE dog_id = ? AND id NOT IN (SELECT id FROM dog_backups WHERE dog_id = ? ORDER BY day DESC, (kind = 'daily') DESC, created DESC, rowid DESC LIMIT 30)", identity, identity)
        ]);
        const row = body.manual
            ? await query(db, 'SELECT id, created, dog_count FROM dog_backups WHERE dog_id = ? AND id = ?', identity, id).first()
            : await query(db, "SELECT id, created, dog_count FROM dog_backups WHERE dog_id = ? AND day = ? AND kind = 'daily'", identity, day).first();
        return reply(metadata(row));
    }
    const match = path.match(/^\/v1\/backups\/([a-f0-9]{32})$/);
    if (match && request.method === 'GET') {
        const row = await query(db, 'SELECT payload FROM dog_backups WHERE dog_id = ? AND id = ?', identity, match[1]).first();
        if (!row) throw new BackupProblem(404, 'That dog backup was not found.');
        return reply({backup: JSON.parse(row.payload)});
    }
    throw new BackupProblem(404, 'Unknown backup route.');
}
export async function adminBackups(request, env, now) {
    if (!/^[a-f0-9]{64}$/.test(env.BACKUP_ADMIN_TOKEN ?? '')) throw new BackupProblem(404, 'Page not found.');
    const supplied = request.headers.get('Authorization')?.match(/^Bearer ([a-f0-9]{64})$/)?.[1] ?? '';
    const hash = async value => new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)));
    const [expected, actual] = await Promise.all([hash(env.BACKUP_ADMIN_TOKEN), hash(supplied)]);
    let difference = 0;
    for (let i = 0; i < expected.length; i++) difference |= expected[i] ^ actual[i];
    if (difference !== 0) throw new BackupProblem(401, 'Operator authentication required.');
    const url = new URL(request.url);
    if (request.method !== 'GET' || !['/admin/backups', '/admin/backups/export'].includes(url.pathname)) throw new BackupProblem(404, 'Page not found.');
    const after = url.searchParams.get('after') ?? '';
    check(after === '' || idPattern.test(after), 'Invalid page cursor.');
    if (url.pathname.endsWith('/export')) {
        const {results} = await query(env.DB, 'SELECT id, dog_id, created, dog_count, payload FROM dog_backups WHERE id > ? ORDER BY id LIMIT 10', after).all();
        return reply({version: 1, exportedAt: now, snapshots: results.map(row => ({...metadata(row), accountID: row.dog_id, backup: JSON.parse(row.payload)})),
            next: results.length === 10 ? results.at(-1).id : null});
    }
    const {results} = await query(env.DB, 'SELECT d.id AS accountID, d.name, b.id, b.created, b.dog_count, b.payload FROM dogs d LEFT JOIN dog_backups b ON b.id = (SELECT id FROM dog_backups WHERE dog_id = d.id ORDER BY created DESC, rowid DESC LIMIT 1) WHERE d.id > ? ORDER BY d.id LIMIT 10', after).all();
    return reply({profiles: results.map(row => ({accountID: row.accountID, name: row.name,
        latest: row.id == null ? null : {...metadata(row), backup: JSON.parse(row.payload)}})), next: results.length === 10 ? results.at(-1).accountID : null});
}
