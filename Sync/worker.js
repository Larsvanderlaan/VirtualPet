import { applyOps, maxBytes, normalizeID, readOps, SyncError, widgetSnapshot } from "./protocol.js";

const sessionName = "__Host-virtualpet";
const sessionSeconds = 365 * 24 * 3600;
const linkMilliseconds = 10 * 60 * 1000;
const encoder = new TextEncoder();
const tokenPattern = {
    session: /^vps_[a-f0-9]{64}$/,
    recovery: /^vpr_[a-f0-9]{64}$/,
    link: /^vpl_[a-f0-9]{32}$/,
    widget: /^vpw_[a-f0-9]{64}$/
};

function hex(bytes) {
    return Array.from(bytes, value => value.toString(16).padStart(2, "0")).join("");
}

function secret(prefix, bytes = 32) {
    return prefix + hex(crypto.getRandomValues(new Uint8Array(bytes)));
}

async function digest(value) {
    return hex(new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(value))));
}

function reply(data, status = 200, extra = {}) {
    return Response.json(data, {
        status,
        headers: {
            "Cache-Control": "no-store", "Referrer-Policy": "no-referrer",
            "X-Content-Type-Options": "nosniff", ...extra
        }
    });
}

function isWeb(request) {
    return request.headers.get("X-VirtualPet-Web") === "1";
}

function sessionCookie(token, age) {
    return `${sessionName}=${token}; Path=/; Max-Age=${age}; Secure; HttpOnly; SameSite=Strict`;
}

function loginReply(request, token, fields = {}, status = 200) {
    if (!isWeb(request)) return reply({ ...fields, token }, status);
    return reply(fields, status, { "Set-Cookie": sessionCookie(token, sessionSeconds) });
}

function logoutReply(request) {
    const headers = isWeb(request) ? { "Set-Cookie": sessionCookie("", 0) } : {};
    return reply({}, 200, headers);
}

function bearer(request) {
    return request.headers.get("Authorization")?.match(/^Bearer ([a-z0-9_]+)$/)?.[1];
}

async function sessionHash(request) {
    const cookie = isWeb(request) && !request.headers.has("Authorization")
        ? request.headers.get("Cookie")?.split(";").map(value => value.trim())
            .find(value => value.startsWith(`${sessionName}=`))?.slice(sessionName.length + 1)
        : undefined;
    const token = bearer(request) ?? cookie;
    if (!tokenPattern.session.test(token)) throw new SyncError(401, "Connect your Pawalong account first.");
    return digest(token);
}

async function readBody(request) {
    const length = Number(request.headers.get("Content-Length"));
    if (length > maxBytes) throw new SyncError(413, "This request is too large. Send fewer changes at once.");
    if (!request.body) return {};
    if (request.headers.get("Content-Type")?.split(";")[0].trim() !== "application/json") {
        throw new SyncError(415, "Send this request as JSON.");
    }
    const reader = request.body.getReader();
    const decoder = new TextDecoder("utf-8", { fatal: true });
    let received = 0;
    let source = "";
    try {
        for (;;) {
            const { value, done } = await reader.read();
            if (done) break;
            received += value.byteLength;
            if (received > maxBytes) {
                await reader.cancel();
                throw new SyncError(413, "This request is too large. Send fewer changes at once.");
            }
            source += decoder.decode(value, { stream: true });
        }
        source += decoder.decode();
        const value = JSON.parse(source);
        if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("Expected an object.");
        return value;
    } catch (error) {
        if (error instanceof SyncError) throw error;
        throw new SyncError(400, "This request contains invalid JSON.");
    }
}

async function checkSignInLimit(request, env) {
    if (!env.SIGN_IN_RATE_LIMIT) return;
    const originIP = request.headers.get("CF-Connecting-IP");
    if (!originIP) return;
    const result = await env.SIGN_IN_RATE_LIMIT.limit({ key: originIP });
    if (!result.success) throw new SyncError(429, "Too many attempts. Try again in a minute.");
}

function sql(db, query, ...values) {
    return db.prepare(query).bind(...values);
}

function requestedAccount(body) {
    return body.accountID == null ? null : normalizeID(body.accountID);
}

function differentAccount() {
    return new SyncError(409, "A different Pawalong account is signed in. Reconnect before trying again.");
}

function requireSessionAccount(accountID, expected) {
    if (!accountID) throw new SyncError(401, "Your Pawalong session has expired.");
    if (expected !== null && accountID !== expected) throw differentAccount();
}

function findSession(db, tokenHash, now) {
    return sql(db, "SELECT account_id FROM sync_sessions WHERE token_hash = ? AND expires_at > ?", tokenHash, now);
}

function sessionCandidate() {
    const token = secret("vps_");
    return { token, hash: digest(token) };
}

async function createAccount(request, db, now) {
    const session = sessionCandidate();
    const recoveryCode = secret("vpr_");
    const id = crypto.randomUUID();
    const [tokenHash, recoveryHash] = await Promise.all([session.hash, digest(recoveryCode)]);
    await db.batch([
        sql(db, "INSERT INTO sync_accounts (id, recovery_hash) VALUES (?, ?)", id, recoveryHash),
        sql(db, "INSERT INTO sync_sessions (token_hash, account_id, expires_at) VALUES (?, ?, ?)",
            tokenHash, id, now + sessionSeconds * 1000)
    ]);
    return loginReply(request, session.token, { accountID: id, recoveryCode }, 201);
}

async function createLink(db, tokenHash, body, now) {
    const expected = requestedAccount(body);
    const code = secret("vpl_", 16);
    const expiresAt = now + linkMilliseconds;
    const saved = await sql(db, `INSERT INTO sync_links (account_id, code_hash, expires_at)
        SELECT account_id, ?, ? FROM sync_sessions WHERE token_hash = ? AND expires_at > ?
        AND (? IS NULL OR account_id = ?)
        ON CONFLICT (account_id) DO UPDATE SET code_hash = excluded.code_hash, expires_at = excluded.expires_at`,
    await digest(code), expiresAt, tokenHash, now, expected, expected).run();
    if (saved.meta.changes !== 1) {
        const session = await findSession(db, tokenHash, now).first();
        requireSessionAccount(session?.account_id, expected);
        throw new SyncError(503, "Could not create a Pawalong link code. Try again shortly.");
    }
    return reply({ code, expiresAt });
}

async function redeemLink(request, db, body, now) {
    const { code } = body;
    if (!tokenPattern.link.test(code)) throw new SyncError(401, "This link code is invalid or expired.");
    const expected = requestedAccount(body);
    const session = sessionCandidate();
    const [tokenHash, codeHash] = await Promise.all([session.hash, digest(code)]);
    const [linkRow, saved] = await db.batch([
        sql(db, "SELECT account_id FROM sync_links WHERE code_hash = ? AND expires_at > ?", codeHash, now),
        sql(db, `INSERT INTO sync_sessions (token_hash, account_id, expires_at)
            SELECT ?, account_id, ? FROM sync_links WHERE code_hash = ? AND expires_at > ?
            AND (? IS NULL OR account_id = ?)`,
        tokenHash, now + sessionSeconds * 1000, codeHash, now, expected, expected),
        sql(db, `DELETE FROM sync_links WHERE code_hash = ? AND EXISTS
            (SELECT 1 FROM sync_sessions WHERE token_hash = ? AND account_id = sync_links.account_id)`, codeHash, tokenHash)
    ]);
    const accountID = linkRow.results[0]?.account_id;
    if (!accountID) throw new SyncError(401, "This link code is invalid or expired.");
    if (saved.meta.changes !== 1) throw differentAccount();
    return loginReply(request, session.token, { accountID });
}

async function recoverAccount(request, db, body, now) {
    const code = body.recoveryCode;
    if (!tokenPattern.recovery.test(code)) throw new SyncError(401, "This recovery code is invalid.");
    const expected = requestedAccount(body);
    const session = sessionCandidate();
    const [tokenHash, recoveryHash] = await Promise.all([session.hash, digest(code)]);
    const [owner, saved] = await db.batch([
        sql(db, "SELECT id FROM sync_accounts WHERE recovery_hash = ?", recoveryHash),
        sql(db, `INSERT INTO sync_sessions (token_hash, account_id, expires_at)
            SELECT ?, id, ? FROM sync_accounts WHERE recovery_hash = ? AND (? IS NULL OR id = ?)`,
        tokenHash, now + sessionSeconds * 1000, recoveryHash, expected, expected)
    ]);
    const accountID = owner.results[0]?.id;
    if (!accountID) throw new SyncError(401, "This recovery code is invalid.");
    if (saved.meta.changes !== 1) throw differentAccount();
    return loginReply(request, session.token, { accountID });
}

function publicState(accountID, revision, state) {
    const dogs = Object.entries(state.dogs).map(([id, dog]) => ({ id, pet: dog.pet }));
    const deletedDogIDs = Object.keys(state.deleted);
    return reply({ accountID, revision, dogs, profile: state.profile,
        ...(deletedDogIDs.length ? { deletedDogIDs } : {}) });
}

async function syncAccount(db, tokenHash, body, now) {
    const ops = readOps(body);
    const expectedAccount = requestedAccount(body);
    const opIDs = JSON.stringify(ops.map(op => op.id));
    for (let retry = 0; retry < 8; retry += 1) {
        const account = await sql(db, `SELECT account.id, account.revision, account.snapshot,
            (SELECT json_group_array(op_id) FROM sync_operations
                WHERE account_id = account.id AND op_id IN (SELECT value FROM json_each(?))) AS seen
            FROM sync_accounts AS account JOIN sync_sessions AS session ON session.account_id = account.id
            WHERE session.token_hash = ? AND session.expires_at > ?`, opIDs, tokenHash, now).first();
        requireSessionAccount(account?.id, expectedAccount);
        const state = JSON.parse(account.snapshot);
        const seen = new Set(JSON.parse(account.seen));
        const fresh = [];
        for (const op of ops) {
            if (seen.has(op.id)) continue;
            seen.add(op.id);
            fresh.push(op);
        }
        if (!fresh.length) return publicState(account.id, account.revision, state);

        applyOps(state, fresh, now);
        const snapshot = JSON.stringify(state);
        if (encoder.encode(snapshot).byteLength > maxBytes) throw new SyncError(413, "This synced household is too large.");
        const revision = account.revision + 1;
        const writeID = crypto.randomUUID();
        // Only the writer whose compare-and-swap succeeded records operation IDs in this transaction.
        const [updated] = await db.batch([
            sql(db, `UPDATE sync_accounts SET snapshot = ?, revision = ?, write_id = ?
                WHERE id = ? AND revision = ? AND EXISTS
                    (SELECT 1 FROM sync_sessions WHERE token_hash = ? AND account_id = ? AND expires_at > ?)`,
            snapshot, revision, writeID, account.id, account.revision, tokenHash, account.id, now),
            sql(db, `INSERT INTO sync_operations (account_id, op_id)
                SELECT ?, value FROM json_each(?)
                WHERE EXISTS (SELECT 1 FROM sync_accounts WHERE id = ? AND write_id = ?)`,
            account.id, JSON.stringify(fresh.map(op => op.id)), account.id, writeID)
        ]);
        if (updated.meta.changes === 1) return publicState(account.id, revision, state);
    }
    throw new SyncError(503, "Another device is updating these dogs. Try syncing again shortly.");
}

async function createWidget(db, tokenHash, body, now) {
    const id = normalizeID(body.dogID);
    const expected = requestedAccount(body);
    const token = secret("vpw_");
    const saved = await sql(db, `INSERT INTO sync_widgets (token_hash, account_id, dog_id)
        SELECT ?, account.id, ? FROM sync_accounts AS account JOIN sync_sessions AS session ON session.account_id = account.id
        WHERE session.token_hash = ? AND session.expires_at > ? AND json_type(account.snapshot, '$.dogs.' || ?) = 'object'
        AND (? IS NULL OR account.id = ?)`,
    await digest(token), id, tokenHash, now, id, expected, expected).run();
    if (saved.meta.changes !== 1) {
        const session = await findSession(db, tokenHash, now).first();
        requireSessionAccount(session?.account_id, expected);
        throw new SyncError(404, "This dog is not in your synced household.");
    }
    return reply({ token }, 201);
}

async function readWidget(request, db, now) {
    const token = bearer(request);
    if (!tokenPattern.widget.test(token)) throw new SyncError(401, "This widget needs a setup code.");
    const row = await sql(db, `SELECT widget.dog_id, json_extract(account.snapshot, '$.dogs.' || widget.dog_id) AS dog
        FROM sync_widgets AS widget JOIN sync_accounts AS account ON account.id = widget.account_id
        WHERE widget.token_hash = ?`, await digest(token)).first();
    if (!row) throw new SyncError(401, "This widget setup code is no longer valid.");
    if (!row.dog) throw new SyncError(404, "This dog is no longer in this household.");
    return reply(widgetSnapshot(row.dog_id, JSON.parse(row.dog), now));
}

async function revokeWidget(db, tokenHash, body, now) {
    const expected = requestedAccount(body);
    const wholeDog = body.dogID != null;
    if (!wholeDog && !tokenPattern.widget.test(body.token)) throw new SyncError(400, "This widget setup code is invalid.");
    const widgetFilter = wholeDog ? "dog_id" : "token_hash";
    const filterValue = wholeDog ? normalizeID(body.dogID) : await digest(body.token);
    const [session] = await db.batch([
        findSession(db, tokenHash, now),
        sql(db, `DELETE FROM sync_widgets WHERE ${widgetFilter} = ? AND account_id =
            (SELECT account_id FROM sync_sessions WHERE token_hash = ? AND expires_at > ?
            AND (? IS NULL OR account_id = ?))`, filterValue, tokenHash, now, expected, expected)
    ]);
    requireSessionAccount(session.results[0]?.account_id, expected);
    return reply({});
}

async function revokeSession(request, db, tokenHash, body, now) {
    const expected = requestedAccount(body);
    if (expected === null) {
        await sql(db, "DELETE FROM sync_sessions WHERE token_hash = ?", tokenHash).run();
    } else {
        const [session] = await db.batch([
            findSession(db, tokenHash, now),
            sql(db, "DELETE FROM sync_sessions WHERE token_hash = ? AND account_id = ? AND expires_at > ?",
                tokenHash, expected, now)
        ]);
        requireSessionAccount(session.results[0]?.account_id, expected);
    }
    return logoutReply(request);
}

async function route(request, env, url) {
    const { pathname } = url;
    const { DB } = env;
    const now = Date.now();
    const origin = request.headers.get("Origin");
    if (origin && origin !== url.origin) throw new SyncError(403, "Open the Pawalong site to connect.");
    if (request.method === "GET" && pathname === "/api/widget") return readWidget(request, DB, now);
    if (request.method !== "POST") throw new SyncError(404, "This Pawalong endpoint does not exist.");

    if (["/api/account", "/api/link/redeem", "/api/recover"].includes(pathname)) {
        await checkSignInLimit(request, env);
        const body = await readBody(request);
        if (pathname === "/api/account") return createAccount(request, DB, now);
        if (pathname === "/api/link/redeem") return redeemLink(request, DB, body, now);
        return recoverAccount(request, DB, body, now);
    }

    const tokenHash = await sessionHash(request);
    const body = await readBody(request);
    if (pathname === "/api/session/revoke") return revokeSession(request, DB, tokenHash, body, now);
    if (pathname === "/api/link") return createLink(DB, tokenHash, body, now);
    if (pathname === "/api/sync") return syncAccount(DB, tokenHash, body, now);
    if (pathname === "/api/widget") return createWidget(DB, tokenHash, body, now);
    if (pathname === "/api/widget/revoke") return revokeWidget(DB, tokenHash, body, now);
    if (pathname === "/api/account/delete") {
        if (body.confirm !== true) throw new SyncError(400, "Confirm deletion of this Pawalong account first.");
        const expectedAccount = requestedAccount(body);
        const result = await sql(DB, `DELETE FROM sync_accounts WHERE id =
            (SELECT account_id FROM sync_sessions WHERE token_hash = ? AND expires_at > ?)
            AND (? IS NULL OR id = ?)`, tokenHash, now, expectedAccount, expectedAccount).run();
        if (result.meta.changes !== 1) {
            if (expectedAccount) throw new SyncError(409, "Reconnect to this Pawalong account before deleting it.");
            throw new SyncError(401, "Your Pawalong session has expired.");
        }
        return logoutReply(request);
    }
    throw new SyncError(404, "This Pawalong endpoint does not exist.");
}

export default {
    async fetch(request, env) {
        const url = new URL(request.url);
        if (!url.pathname.startsWith("/api/")) {
            return env.ASSETS ? env.ASSETS.fetch(request) : new Response("Not found.", { status: 404 });
        }
        try {
            return await route(request, env, url);
        } catch (error) {
            if (error instanceof SyncError) return reply({ error: error.message }, error.status);
            return reply({ error: "Pawalong sync is temporarily unavailable." }, 503);
        }
    }
};
