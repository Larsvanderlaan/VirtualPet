import {BackupProblem, accountBackups, adminBackups} from "./backups.js";

const codePattern = /^[a-f0-9]{32}$/;
const dogIDPattern = /^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const liveFor = 12;
const pendingFor = 7 * 86400;
const deliveryWindow = 15 * 60;
const deliveryLease = 60;
const pokeCooldown = 120;
const breeds = ["mixed", "yorkie", "golden-retriever", "italian-greyhound", "borzoi", "lab", "australian-shepherd", "border-collie", "blue-heeler-mix", "sheepdog", "corgi", "pug", "boxer", "dachshund", "mastiff", "great-dane", "cat"];
const starterTricks = ["come", "spin"];
const specialtyTricks = ["bow", "high-five", "roll-over"];
const temperamentLabels = new Set(["Shy", "Outgoing", "Gentle", "Curious", "Observant", "Playful", "Easygoing"]);

class Problem extends Error {
    constructor(status, message) { super(message); this.status = status; }
}

function randomCode(bytes) {
    return Array.from(crypto.getRandomValues(new Uint8Array(bytes)), byte => byte.toString(16).padStart(2, "0")).join("");
}
async function digest(token) {
    const bytes = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(token)));
    return Array.from(bytes, byte => byte.toString(16).padStart(2, "0")).join("");
}
function petName(input) {
    const name = typeof input === "string" ? input.trim() : "";
    if (!name || [...name].length > 28 || /\p{Cc}|\p{Zl}|\p{Zp}/u.test(name)) {
        throw new Problem(400, "Choose a name with 1–28 printable characters.");
    }
    return name;
}
function activeDogID(value) {
    if (value == null) return null;
    if (typeof value !== "string" || !dogIDPattern.test(value)) throw new Problem(400, "Invalid dog ID.");
    return value.toLowerCase();
}
function dogIdentity(body, profile) {
    return {
        name: body.dogName == null ? profile.name : petName(body.dogName),
        id: activeDogID(body.dogID) ?? (body.dogName == null ? profile.active_dog_id : null)
    };
}
function ownerName(input) {
    if (input == null || input === "") return null;
    const name = typeof input === "string" ? input.trim() : "";
    if (!name || [...name].length > 40 || /\p{Cc}|\p{Zl}|\p{Zp}/u.test(name)) {
        throw new Problem(400, "Choose an owner name with up to 40 printable characters.");
    }
    return name;
}
function deliveryNote(input) {
    if (input == null) return null;
    const note = typeof input === "string" ? input.replace(/\r\n?/g, "\n").trim() : "";
    if (!note || [...note].length > 240 || note.split("\n").length > 10
        || /\p{Cc}|\p{Zl}|\p{Zp}/u.test(note.replaceAll("\n", ""))) {
        throw new Problem(400, "Write a note with 1–240 printable characters and up to 10 lines.");
    }
    return note;
}

function choice(body, key, values) {
    const value = body[key] ?? null;
    if (!values.includes(value)) throw new Problem(400, "Invalid " + key + ".");
    return value;
}
function score(body, key) {
    const value = body[key];
    if (typeof value !== "number" || value < 0 || value > 1 || !Number.isFinite(value)) {
        throw new Problem(400, "Invalid temperament.");
    }
    return value;
}
function appearance(body) {
    return [score(body, "social"), score(body, "playful"),
        choice(body, "coat", [0, 1, 2, 3]), choice(body, "stage", [0, 1, 2]),
        choice(body, "breed", [null, ...breeds]), choice(body, "dogLook", [null, "boy", "girl"])];
}
function dogDetails(value) {
    if (value == null) return null;
    const {breed, stage, temperament, tricks} = value;
    if (!breeds.includes(breed) || ![0, 1, 2].includes(stage) ||
        !Array.isArray(temperament) || temperament.length !== 3 || !temperament.every(label => temperamentLabels.has(label)) ||
        !Array.isArray(tricks) || tricks.length > 5 || !tricks.every(trick => [...starterTricks, ...specialtyTricks].includes(trick))) {
        throw new Problem(400, "Invalid dog profile.");
    }
    const gender = choice(value, "gender", [null, "boy", "girl"]);
    return JSON.stringify({breed, stage, temperament, tricks: [...new Set(tricks)], gender});
}
function sql(db, query, ...parameters) { return db.prepare(query).bind(...parameters); }
async function rows(db, query, ...parameters) { return (await sql(db, query, ...parameters).all()).results; }
async function friendProfile(db, identity, friend) {
    return sql(db, "SELECT id, name, active_dog_id FROM dogs WHERE id = ? "
        + "AND EXISTS (SELECT 1 FROM friendship WHERE low = ? AND high = ?)",
        friend, ...[identity, friend].sort()).first();
}
function reply(body, status = 200) {
    return Response.json(body, {status, headers: {"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff"}});
}

async function expirePending(db, identity, now) {
    await sql(db, "UPDATE visits SET status = 'expired' WHERE status = 'pending' AND created <= ? "
        + "AND (sender = ? OR recipient = ?)", now - pendingFor, identity, identity).run();
}

async function inbox(db, identity, now, addedFriend = null) {
    await expirePending(db, identity, now);
    const [friends, visits, history, requests, deliveries, sentDeliveries] = await Promise.all([
        rows(db, "SELECT d.id, d.name, d.owner_name AS ownerName, d.details, f.bond FROM friendship f JOIN dogs d "
            + "ON d.id = CASE WHEN f.low = ? THEN f.high ELSE f.low END "
            + "WHERE f.low = ? OR f.high = ? ORDER BY d.name COLLATE NOCASE", identity, identity, identity),
        rows(db, "SELECT v.*, COALESCE(v.sender_name, s.name) AS senderName, COALESCE(v.recipient_name, r.name) AS recipientName, "
            + "rooms.visit_id IS NOT NULL AS room, COALESCE(v.host_breed, rooms.host_breed) AS hostBreed "
            + "FROM visits v JOIN dogs s ON s.id = v.sender JOIN dogs r ON r.id = v.recipient "
            + "LEFT JOIN rooms ON rooms.visit_id = v.id "
            + "WHERE (v.sender = ? OR v.recipient = ?) AND (v.status IN ('pending','accepted') OR v.updated >= ?) "
            + "ORDER BY v.updated DESC, v.rowid DESC", identity, identity, now - 90 * 86400),
        rows(db, "SELECT CASE WHEN sender = ? THEN recipient ELSE sender END AS friend, activity, COUNT(*) AS count, "
            + "MAX(updated) AS latest FROM visits WHERE (sender = ? OR recipient = ?) AND status = 'completed' "
            + "GROUP BY friend, activity ORDER BY count DESC, latest DESC, activity", identity, identity, identity),
        rows(db, "SELECT d.id, d.name, f.recipient = ? AS incoming "
            + "FROM friend_requests f JOIN dogs d ON d.id = CASE WHEN f.recipient = ? THEN f.sender ELSE f.recipient END "
            + "WHERE f.sender = ? OR f.recipient = ? ORDER BY f.created DESC, d.name COLLATE NOCASE",
            identity, identity, identity, identity),
        rows(db, "SELECT d.*, COALESCE(d.sender_name, s.name) AS senderName FROM deliveries d JOIN dogs s ON s.id = d.sender "
            + "WHERE d.recipient = ? AND (d.note IS NOT NULL OR (d.opened IS NULL AND d.created > ?)) "
            + "ORDER BY d.created DESC, d.rowid DESC LIMIT 60", identity, now - deliveryWindow),
        rows(db, "SELECT d.*, COALESCE(d.sender_name, s.name) AS senderName, COALESCE(d.recipient_name, r.name) AS recipientName "
            + "FROM deliveries d JOIN dogs s ON s.id = d.sender JOIN dogs r ON r.id = d.recipient "
            + "WHERE d.sender = ? ORDER BY d.created DESC, d.rowid DESC LIMIT 60", identity)
    ]);
    const memories = new Map();
    for (const event of history) {
        if (!memories.has(event.friend)) memories.set(event.friend, {visits: 0, favorite: event.activity});
        memories.get(event.friend).visits += event.count;
    }
    return {
        liveSupported: true, collectibleTricks: true, catsSupported: true, visitCancellation: true,
        expandedBreedsSupported: true, boxerSupported: true, dachshundSupported: true, largeDogsSupported: true, blueHeelerMixSupported: true, borzoiSupported: true, borderCollieSupported: true, friendRequestsSupported: true, deliveriesSupported: true, backupsSupported: true, socialHistorySupported: true, addedFriend,
        deliveries: deliveries.map(d => ({
            id: d.id, note: d.note, opened: d.opened != null, recipientDogID: d.recipient_dog_id,
            recipientName: d.recipient_name,
            createdAt: d.created, arrivedAt: d.arrived ?? d.opened,
            canArrive: d.arrived == null && d.opened == null && (d.claim_until ?? 0) <= now
                && (d.note != null || d.created > now - deliveryWindow),
            dog: {name: d.senderName, dogID: d.sender_dog_id, social: d.social, playful: d.playful, coat: d.coat,
                stage: d.stage, breed: d.breed, dogLook: d.dog_look}
        })),
        deliveryOutbox: sentDeliveries.map(d => {
            const arrivedAt = d.arrived ?? d.opened;
            const expiresAt = d.note == null ? d.created + deliveryWindow : null;
            return {id: d.id, recipientID: d.recipient, senderName: d.senderName, recipientName: d.recipientName,
                senderDogID: d.sender_dog_id, recipientDogID: d.recipient_dog_id, isNote: d.note != null,
                status: arrivedAt != null ? "arrived" : expiresAt != null && expiresAt <= now ? "expired" : "queued",
                createdAt: d.created, arrivedAt, expiresAt};
        }),
        friendRequests: requests.map(request => ({...request, incoming: request.incoming === 1})),
        friends: friends.map(({id, name, ownerName, bond, details}) => ({
            id, name, ownerName, bond, details: details == null ? null : JSON.parse(details), memory: memories.get(id) ?? null
        })),
        visits: visits.map(v => ({
            id: v.id, senderID: v.sender, recipientID: v.recipient,
            senderName: v.senderName, recipientName: v.recipientName, social: v.social, playful: v.playful,
            senderDogID: v.sender_dog_id, recipientDogID: v.recipient_dog_id, createdAt: v.created, updatedAt: v.updated, scene: v.scene,
            coat: v.coat, stage: v.stage, breed: v.breed, hostBreed: v.hostBreed, dogLook: v.dog_look, status: v.status,
            trick: starterTricks.includes(v.trick) ? v.trick : null,
            collectibleTrick: specialtyTricks.includes(v.trick) ? v.trick : null,
            activity: v.activity === "fetch" ? "play" : v.activity, playedFetch: v.activity === "fetch", sticker: v.sticker,
            receptive: v.receptive == null ? null : v.receptive === 1,
            hasRoom: v.room === 1
        }))
    };
}

async function sendDelivery(db, profile, body, now) {
    const {friend, id} = body;
    const sender = profile.id;
    if (typeof friend !== "string" || !codePattern.test(friend) || friend === sender
        || typeof id !== "string" || !codePattern.test(id)) throw new Problem(400, "Choose a friend for your delivery.");
    const recipient = await friendProfile(db, sender, friend);
    if (!recipient) throw new Problem(403, "Add that dog as a friend first.");
    const note = deliveryNote(body.note);
    const dog = dogIdentity(body, profile);
    await sql(db, "INSERT INTO deliveries (id,sender,recipient,note,social,playful,coat,stage,breed,dog_look,created,"
        + "sender_name,recipient_name,sender_dog_id,recipient_dog_id) "
        + "SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ? WHERE (? IS NOT NULL OR NOT EXISTS ("
        + "SELECT 1 FROM deliveries WHERE sender = ? AND recipient = ? AND note IS NULL AND created > ?)) "
        + "ON CONFLICT(id) DO NOTHING", id, sender, friend, note, ...appearance(body), now,
        dog.name, recipient.name, dog.id, recipient.active_dog_id, note, sender, friend, now - pokeCooldown).run();
    const saved = await sql(db, "SELECT 1 FROM deliveries WHERE id = ? AND sender = ? AND recipient = ? AND note IS ?",
        id, sender, friend, note).first();
    if (!saved) throw new Problem(409, note == null ? "Give your friend a couple of minutes before poking again."
        : "That note has changed. Start a new note to send it.");
}

async function receiveDelivery(db, recipient, id, action, body, now) {
    if (action === "arrive") {
        const available = "WHERE id = ? AND recipient = ? AND arrived IS NULL AND opened IS NULL "
            + "AND COALESCE(claim_until, 0) <= ? AND (note IS NOT NULL OR created > ?) RETURNING id";
        if (body.reserve === true) {
            const claimToken = randomCode(16);
            const claimed = await sql(db, "UPDATE deliveries SET claim_token = ?, claim_until = ? " + available,
                claimToken, now + deliveryLease, id, recipient, now, now - deliveryWindow).first();
            return reply(claimed ? {claimed: true, claimToken} : {claimed: false});
        }
        const changed = await sql(db, "UPDATE deliveries SET arrived = ?, claim_token = NULL, claim_until = NULL " + available,
            now, id, recipient, now, now - deliveryWindow).first();
        return reply({claimed: changed != null});
    }
    if (action === "delivered") {
        if (typeof body.claimToken !== "string" || !codePattern.test(body.claimToken)) {
            throw new Problem(400, "Invalid delivery claim.");
        }
        const changed = await sql(db, "UPDATE deliveries SET arrived = COALESCE(arrived, ?), claim_token = NULL, claim_until = NULL "
            + "WHERE id = ? AND recipient = ? AND (claim_token = ? OR arrived IS NOT NULL OR opened IS NOT NULL) RETURNING id",
            now, id, recipient, body.claimToken).first();
        if (!changed) throw new Problem(409, "This courier claim is no longer active.");
        return reply(await inbox(db, recipient, now));
    }
    const changed = await sql(db, "UPDATE deliveries SET opened = COALESCE(opened, ?), arrived = COALESCE(arrived, ?), "
        + "claim_token = NULL, claim_until = NULL WHERE id = ? AND recipient = ? "
        + "AND (note IS NOT NULL OR created > ? OR arrived IS NOT NULL OR opened IS NOT NULL) RETURNING id",
        now, now, id, recipient, now - deliveryWindow).first();
    if (!changed) throw new Problem(404, "Delivery not found.");
    return reply(await inbox(db, recipient, now));
}

async function connections(db, identity, friend) {
    const [low, high] = [identity, friend].sort();
    const direct = await sql(db, "SELECT 1 FROM friendship WHERE low = ? AND high = ?", low, high).first();
    if (!direct) throw new Problem(404, "Choose one of your friends.");
    return rows(db, "SELECT d.id, d.name FROM friendship f "
        + "JOIN dogs d ON d.id = CASE WHEN f.low = ? THEN f.high ELSE f.low END "
        + "WHERE (f.low = ? OR f.high = ?) AND d.id <> ? "
        + "AND COALESCE(json_extract(d.details, '$.breed'), '') <> 'cat' ORDER BY d.name COLLATE NOCASE, d.id",
        friend, friend, friend, identity);
}

async function requestFriend(db, identity, other, action, now) {
    if (identity === other) throw new Problem(400, "Choose another pet.");
    const [low, high] = [identity, other].sort();
    if (action === "send") {
        // Only a mutual friend can introduce two pets. An existing or crossed request is idempotent.
        const eligible = await sql(db, "WITH nearby AS (SELECT CASE WHEN low = ? THEN high ELSE low END AS id "
            + "FROM friendship WHERE low = ? OR high = ?) "
            + "SELECT 1 FROM nearby n JOIN friendship f ON (f.low = n.id AND f.high = ?) OR (f.high = n.id AND f.low = ?) LIMIT 1",
            identity, identity, identity, other, other).first();
        if (!eligible) throw new Problem(404, "Choose a friend of one of your friends.");
        await sql(db, "INSERT INTO friend_requests (sender, recipient, created) SELECT ?, ?, ? "
            + "WHERE NOT EXISTS (SELECT 1 FROM friendship WHERE low = ? AND high = ?) ON CONFLICT DO NOTHING",
            identity, other, now, low, high).run();
    } else if (action === "accept") {
        await db.batch([
            sql(db, "INSERT OR IGNORE INTO friendship (low, high) SELECT ?, ? FROM friend_requests "
                + "WHERE sender = ? AND recipient = ?", low, high, other, identity),
            sql(db, "DELETE FROM friend_requests WHERE sender = ? AND recipient = ?", other, identity)
        ]);
        if (!await sql(db, "SELECT 1 FROM friendship WHERE low = ? AND high = ?", low, high).first()) {
            throw new Problem(404, "That friend request is no longer pending.");
        }
        return other;
    } else {
        const [sender, recipient] = action === "cancel" ? [identity, other] : [other, identity];
        await sql(db, "DELETE FROM friend_requests WHERE sender = ? AND recipient = ?", sender, recipient).run();
    }
    return null;
}

async function joinedRoom(db, visit, me, action, body, now) {
    const host = me === visit.recipient;
    const participant = host ? "host_seen" : "guest_seen";
    const other = host ? "guest_seen" : "host_seen";
    const live = visit.status === "accepted";
    if (action === "join" && !live) throw new Problem(409, "Welcome the visit before starting a live playdate.");
    let room = await sql(db, "SELECT * FROM rooms WHERE visit_id = ?", visit.id).first();

    if (action === "join" && live) {
        const joinedDogID = activeDogID(body.dogID);
        const visitDogID = host ? visit.recipient_dog_id : visit.sender_dog_id;
        if (joinedDogID && visitDogID && joinedDogID !== visitDogID) {
            throw new Problem(409, "Switch to the dog that started this visit before joining live.");
        }
        if (host) {
            const snapshot = appearance(body);
            await sql(db, "INSERT INTO rooms (visit_id, host_seen, host_social, host_playful, host_coat, host_stage, host_breed, host_dog_look, turn) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT(visit_id) DO UPDATE SET "
                + "host_seen=excluded.host_seen, host_social=excluded.host_social, host_playful=excluded.host_playful, "
                + "host_coat=excluded.host_coat, host_stage=excluded.host_stage, host_breed=excluded.host_breed, "
                + "host_dog_look=excluded.host_dog_look",
                visit.id, now, ...snapshot, visit.recipient).run();
        } else {
            if (!room) throw new Problem(409, "The host hasn't opened the live playdate yet.");
            await sql(db, "UPDATE rooms SET guest_seen = ? WHERE visit_id = ?", now, visit.id).run();
        }
    } else if (!room) {
        throw new Problem(404, "This visit has no live playdate.");
    } else if (action === "leave") {
        await sql(db, "UPDATE rooms SET " + participant + " = 0 WHERE visit_id = ?", visit.id).run();
    } else if (live && action === "poll") {
        await sql(db, "UPDATE rooms SET " + participant + " = ? WHERE visit_id = ?", now, visit.id).run();
    } else if (live && action === "toss") {
        if (typeof body.nonce !== "string" || !codePattern.test(body.nonce)) throw new Problem(400, "Invalid toss.");
        await sql(db, "INSERT INTO throws (visit_id, nonce, who, sequence) "
            + "SELECT r.visit_id, ?, ?, r.sequence + 1 FROM rooms r JOIN visits v ON v.id = r.visit_id "
            + "WHERE r.visit_id = ? AND v.status = 'accepted' AND r.turn = ? "
            + "AND r.host_seen >= ? AND r.guest_seen >= ? ON CONFLICT(visit_id, nonce) DO NOTHING",
            body.nonce, me, visit.id, me, now - liveFor, now - liveFor).run();
        const saved = await sql(db, "SELECT who FROM throws WHERE visit_id = ? AND nonce = ?", visit.id, body.nonce).first();
        if (saved?.who !== me) throw new Problem(409, "Wait for both dogs to be present and for your turn.");
    }

    room = await sql(db, "WITH recent AS (SELECT sequence, who FROM throws WHERE visit_id = ? ORDER BY sequence DESC LIMIT 12) "
        + "SELECT r.*, v.status, COALESCE(v.sender_name, s.name) AS senderName, "
        + "COALESCE(v.recipient_name, d.name) AS recipientName, "
        + "(SELECT json_group_array(json_object('sequence', sequence, 'who', who)) FROM recent) AS events "
        + "FROM rooms r JOIN visits v ON v.id = r.visit_id JOIN dogs s ON s.id = v.sender "
        + "JOIN dogs d ON d.id = v.recipient WHERE r.visit_id = ?", visit.id, visit.id).first();
    if (!room) throw new Problem(409, "The live playdate hasn't opened yet.");
    return {
        status: room.status, turnID: room.turn, otherOnline: room[other] >= now - liveFor && room[other] > 0,
        sequence: room.sequence, events: JSON.parse(room.events).sort((a, b) => a.sequence - b.sequence),
        partner: host ? {name: room.senderName, dogID: visit.sender_dog_id, social: visit.social, playful: visit.playful, coat: visit.coat,
            stage: visit.stage, breed: visit.breed, dogLook: visit.dog_look} :
            {name: room.recipientName, dogID: visit.recipient_dog_id, social: room.host_social, playful: room.host_playful, coat: room.host_coat,
                stage: room.host_stage, breed: room.host_breed, dogLook: room.host_dog_look}
    };
}

async function finish(db, visit, body, now) {
    const chosen = choice(body, "activity", ["space", "sniff", "play", "fetch"]);
    const scene = choice(body, "scene", [null, "space", "sniff", "play", "tug", "nap", "fetch"]);
    const activity = scene === "tug" ? "play" : scene === "nap" ? "space" : scene ?? chosen;
    const sticker = choice(body, "sticker", ["paw", "ball", "heart", "star"]);
    const social = score(body, "social");
    const playful = score(body, "playful");
    const [low, high] = [visit.sender, visit.recipient].sort();
    const friend = await sql(db, "SELECT bond FROM friendship WHERE low = ? AND high = ?", low, high).first();
    const confidence = Math.min(social, visit.social) + Math.min(0.30, 0.045 * friend.bond);
    const receptive = confidence >= 0.38 && Math.min(playful, visit.playful) >= 0.38;
    // Read the final toss count in the same write that closes the visit.
    const playedFetch = "EXISTS (SELECT 1 FROM rooms WHERE visit_id = visits.id AND sequence > 0)";
    await db.batch([
        sql(db, "UPDATE visits SET status = 'completed', activity = CASE WHEN " + playedFetch + " THEN 'fetch' ELSE ? END, "
            + "scene = CASE WHEN " + playedFetch + " THEN 'fetch' ELSE ? END, "
            + "sticker = ?, receptive = (? OR " + playedFetch + "), updated = ? WHERE id = ? AND status = 'accepted'",
            activity, scene ?? chosen, sticker, receptive ? 1 : 0, now, visit.id),
        sql(db, "INSERT INTO visit_completions (visit_id, points) SELECT id, CASE "
            + "WHEN activity = 'space' THEN ? WHEN activity = 'sniff' THEN 2 WHEN receptive THEN 3 ELSE 1 END "
            + "FROM visits WHERE id = ? AND status = 'completed' ON CONFLICT DO NOTHING",
            confidence < 0.43 ? 2 : 1, visit.id)
    ]);
    const current = await sql(db, "SELECT status FROM visits WHERE id = ?", visit.id).first();
    if (current?.status !== "completed") throw new Problem(409, "That visit already changed. Refresh your inbox.");
}

function landing(url, code) {
    const invite = code ? "<a href=\"virtualpet://add?relay=" + encodeURIComponent(url.origin) + "&amp;code=" + code + "\">Open VirtualPet</a>" : "";
    const title = code ? "A friend invited your pet" : "VirtualPet";
    return new Response("<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport "
        + "content=\"width=device-width, initial-scale=1\"><title>" + title + "</title>"
        + "<style>body{background:#fbf6e9;color:#263c33;font:16px system-ui;display:grid;min-height:100vh;place-items:center;margin:0}"
        + "main{max-width:28rem;padding:2.5rem;text-align:center}h1{font:2.1rem Georgia}a{display:inline-block;padding:.7rem 1rem;"
        + "border-radius:.6rem;background:#265647;color:white;text-decoration:none}p{line-height:1.55}</style>"
        + "<main><div aria-hidden=true>🐾</div><h1>" + title + "</h1>"
        + (code ? "<p>Open the Mac app to add your friend and get ready for a visit.</p>" + invite
            : "<p>Friend invitations and playdates for the VirtualPet Mac app.</p>")
        + "</main></html>",
    {headers: {"Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store",
        "Referrer-Policy": "no-referrer", "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'"}});
}

async function route(request, db, env) {
    const url = new URL(request.url);
    const path = url.pathname;
    const method = request.method;
    const now = Math.floor(Date.now() / 1000);
    if (path.startsWith("/admin/backups")) return adminBackups(request, env, now);
    if (method === "GET" && path === "/health") {
        if (!db) return reply({ok: false}, 503);
        await sql(db, "SELECT owner_name, active_dog_id FROM dogs LIMIT 1").first();
        await sql(db, "SELECT sender FROM friend_requests LIMIT 1").first();
        await sql(db, "SELECT id FROM deliveries LIMIT 1").first();
        await sql(db, "SELECT id FROM dog_backups LIMIT 1").first();
        return reply({ok: true});
    }
    if (method === "GET" && path === "/") return landing(url, null);
    const link = path.match(/^\/invite\/([a-f0-9]{32})$/);
    if (method === "GET" && link) return landing(url, link[1]);
    if (!path.startsWith("/v1/")) throw new Problem(404, "Page not found.");
    if (!db) throw new Problem(503, "The relay database is unavailable.");
    let body = {};
    if (method === "POST" && !path.startsWith("/v1/backups")) {
        const text = await request.text();
        if (text.length > 4096) throw new Problem(413, "Request is too large.");
        try { body = JSON.parse(text); } catch { throw new Problem(400, "Expected a JSON request."); }
        if (!body || typeof body !== "object" || Array.isArray(body)) throw new Problem(400, "Expected a JSON object.");
    }
    if (method === "POST" && path === "/v1/profiles") {
        const id = randomCode(16), code = randomCode(16), token = randomCode(32);
        await sql(db, "INSERT INTO dogs (id, token_hash, code, name, active_dog_id) VALUES (?, ?, ?, ?, ?)",
            id, await digest(token), code, petName(body.name), activeDogID(body.dogID)).run();
        return reply({id, token, code}, 201);
    }
    const bearer = request.headers.get("Authorization")?.match(/^Bearer ([a-f0-9]{64})$/);
    if (!bearer) throw new Problem(401, "Connect to the relay first.");
    const dog = await sql(db, "SELECT id, name, active_dog_id FROM dogs WHERE token_hash = ?", await digest(bearer[1])).first();
    if (!dog) throw new Problem(401, "This relay does not recognize your pet.");
    const identity = dog.id;
    if (path.startsWith("/v1/backups")) return accountBackups(request, db, identity, path, now);
    if (method === "GET" && path === "/v1/inbox") return reply(await inbox(db, identity, now));
    const connectionsRoute = path.match(/^\/v1\/friends\/([a-f0-9]{32})\/connections$/);
    if (method === "GET" && connectionsRoute) return reply(await connections(db, identity, connectionsRoute[1]));
    if (method !== "POST") throw new Problem(404, "Unknown route.");

    let addedFriend = null;
    const friendRequest = path.match(/^\/v1\/friend-requests\/([a-f0-9]{32})\/(send|accept|decline|cancel)$/);
    const delivery = path.match(/^\/v1\/deliveries\/([a-f0-9]{32})\/(arrive|delivered|open)$/);
    if (path === "/v1/profile") {
        const setsOwner = Object.hasOwn(body, "ownerName");
        await sql(db, "UPDATE dogs SET name = ?, details = COALESCE(?, details), active_dog_id = ?, "
            + "owner_name = CASE WHEN ? THEN ? ELSE owner_name END WHERE id = ?",
            petName(body.name), dogDetails(body.details), activeDogID(body.dogID), setsOwner ? 1 : 0, ownerName(body.ownerName), identity).run();
    } else if (friendRequest) {
        addedFriend = await requestFriend(db, identity, friendRequest[1], friendRequest[2], now);
    } else if (path === "/v1/deliveries") {
        await sendDelivery(db, dog, body, now);
    } else if (delivery) {
        return receiveDelivery(db, identity, delivery[1], delivery[2], body, now);
    } else if (path === "/v1/friends") {
        if (typeof body.code !== "string" || !codePattern.test(body.code)) throw new Problem(400, "That invite is incomplete.");
        const friend = await sql(db, "SELECT id FROM dogs WHERE code = ?", body.code).first();
        if (!friend || friend.id === identity) throw new Problem(404, "Choose an invite from another pet.");
        await db.batch([
            sql(db, "INSERT OR IGNORE INTO friendship (low, high) VALUES (?, ?)", ...[identity, friend.id].sort()),
            sql(db, "DELETE FROM friend_requests WHERE (sender = ? AND recipient = ?) OR (sender = ? AND recipient = ?)",
                identity, friend.id, friend.id, identity)
        ]);
        addedFriend = friend.id;
    } else if (path === "/v1/visits") {
        const friend = body.friend;
        if (typeof friend !== "string" || friend === identity) throw new Problem(400, "Choose a friend.");
        const recipient = await friendProfile(db, identity, friend);
        if (!recipient) throw new Problem(403, "Add that dog as a friend first.");
        await expirePending(db, identity, now);
        const sender = dogIdentity(body, dog);
        await sql(db, "INSERT INTO visits (id,sender,recipient,social,playful,coat,stage,breed,dog_look,trick,created,updated,"
            + "sender_name,recipient_name,sender_dog_id,recipient_dog_id) "
            + "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) "
            + "ON CONFLICT(sender,recipient) WHERE status IN ('pending','accepted') DO NOTHING",
            randomCode(16), identity, friend, ...appearance(body),
            choice(body, "trick", [null, ...starterTricks, ...specialtyTricks]), now, now,
            sender.name, recipient.name, sender.id, recipient.active_dog_id).run();
    } else {
        const visitRoute = path.match(/^\/v1\/visits\/([a-f0-9]{32})\/(accept|decline|cancel|finish|live\/(?:join|poll|leave|toss))$/);
        if (!visitRoute) throw new Problem(404, "Unknown route.");
        const [, id, action] = visitRoute;
        if (["accept", "decline", "cancel"].includes(action)) await expirePending(db, identity, now);
        const visit = await sql(db, "SELECT * FROM visits WHERE id = ? AND (recipient = ? OR sender = ?)", id, identity, identity).first();
        if (!visit) throw new Problem(404, "Visit not found.");
        if (action.startsWith("live/")) return reply(await joinedRoom(db, visit, identity, action.slice(5), body, now));
        if ((action === "cancel" ? visit.sender : visit.recipient) !== identity) throw new Problem(404, "Visit not found.");
        const status = {accept: "accepted", decline: "declined", cancel: "cancelled", finish: "completed"}[action];
        if (visit.status !== status) {
            if (action === "finish" && visit.status === "accepted") {
                await finish(db, visit, body, now);
            } else if (action !== "finish" && (visit.status === "pending" || (action === "cancel" && visit.status === "accepted"))) {
                let changed;
                if (action === "accept") {
                    const host = dogIdentity(body, dog);
                    const hostBreed = choice(body, "breed", [null, ...breeds]);
                    changed = await sql(db, "UPDATE visits SET status = ?, updated = ?, recipient_name = ?, recipient_dog_id = ?, "
                        + "host_breed = ? WHERE id = ? AND status = ? RETURNING status",
                        status, now, host.name, host.id, hostBreed, id, visit.status).first();
                } else {
                    changed = await sql(db, "UPDATE visits SET status = ?, updated = ? WHERE id = ? AND status = ? RETURNING status",
                        status, now, id, visit.status).first();
                }
                if (!changed) {
                    const current = await sql(db, "SELECT status FROM visits WHERE id = ?", id).first();
                    if (current?.status !== status) throw new Problem(409, "That visit already changed. Refresh your inbox.");
                }
            } else {
                throw new Problem(409, "That visit already changed. Refresh your inbox.");
            }
        }
    }
    return reply(await inbox(db, identity, now, addedFriend));
}
export default {
    async fetch(request, env) {
        try { return await route(request, env.DB, env); }
        catch (error) {
            if (error instanceof Problem || error instanceof BackupProblem) return reply({error: error.message}, error.status);
            console.error("VirtualPet relay request failed:", error.message);
            return reply({error: "The relay could not save the change. Try again."}, 503);
        }
    }
};
