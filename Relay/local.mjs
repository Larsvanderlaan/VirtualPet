import {createServer} from "node:http";
import {DatabaseSync} from "node:sqlite";
import {readFileSync, mkdirSync} from "node:fs";
import {parseArgs} from "node:util";
import {dirname, resolve} from "node:path";
import worker from "./worker/index.js";

const {values} = parseArgs({options: {
    bind: {type: "string", default: "127.0.0.1"},
    port: {type: "string", default: "8765"},
    database: {type: "string", default: "virtual-pet.sqlite3"}
}});
const location = resolve(values.database);
process.umask(0o077);
mkdirSync(dirname(location), {recursive: true});
const sqlite = new DatabaseSync(location);
sqlite.exec("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;");
sqlite.exec("BEGIN IMMEDIATE");
try {
    if (!sqlite.prepare("SELECT 1 FROM sqlite_master WHERE name = 'rooms'").get()) {
        sqlite.exec(readFileSync(new URL("drizzle/0000_relay.sql", import.meta.url), "utf8"));
    }
    if (!sqlite.prepare("SELECT 1 FROM pragma_table_info('dogs') WHERE name = 'details'").get()) {
        sqlite.exec(readFileSync(new URL("drizzle/0001_dog_details.sql", import.meta.url), "utf8"));
    }
    if (!sqlite.prepare("SELECT 1 FROM sqlite_master WHERE name = 'friend_requests'").get()) {
        sqlite.exec(readFileSync(new URL("drizzle/0002_friend_requests.sql", import.meta.url), "utf8"));
    }
    if (!sqlite.prepare("SELECT 1 FROM sqlite_master WHERE name = 'deliveries'").get()) {
        sqlite.exec(readFileSync(new URL("drizzle/0003_deliveries.sql", import.meta.url), "utf8"));
    }
    if (!sqlite.prepare("SELECT 1 FROM pragma_table_info('visits') WHERE name = 'dog_look'").get()) {
        sqlite.exec(readFileSync(new URL("drizzle/0004_dog_looks.sql", import.meta.url), "utf8"));
    }
    if (!sqlite.prepare("SELECT 1 FROM pragma_table_info('deliveries') WHERE name = 'dog_look'").get()) {
        sqlite.exec(readFileSync(new URL("drizzle/0005_delivery_dog_looks.sql", import.meta.url), "utf8"));
    }
    sqlite.exec(readFileSync(new URL("drizzle/0006_dog_backups.sql", import.meta.url), "utf8"));
    if (!sqlite.prepare("SELECT 1 FROM pragma_table_info('deliveries') WHERE name = 'claim_token'").get()) {
        sqlite.exec(readFileSync(new URL("drizzle/0007_social_history.sql", import.meta.url), "utf8"));
    }
    sqlite.exec("COMMIT");
} catch (error) {
    sqlite.exec("ROLLBACK");
    throw error;
}
function wrap(statement, values = []) {
    return {
        bind: (...args) => wrap(statement, args),
        first: async () => statement.get(...values) ?? null,
        all: async () => ({results: statement.all(...values)}),
        run: () => statement.run(...values)
    };
}
const DB = {
    prepare: sql => wrap(sqlite.prepare(sql)),
    batch: async statements => {
        sqlite.exec("BEGIN IMMEDIATE");
        try {
            const results = statements.map(command => command.run());
            sqlite.exec("COMMIT");
            return results;
        } catch (error) {
            sqlite.exec("ROLLBACK");
            throw error;
        }
    }
};
const server = createServer(async (incoming, reply) => {
    try {
        const url = new URL(incoming.url, "http://relay.invalid");
        url.host = incoming.headers.host ?? url.host;
        if (incoming.headers["x-forwarded-proto"] === "https") url.protocol = "https:";
        const method = incoming.method ?? "GET";
        const chunks = [];
        let size = 0;
        for await (const chunk of incoming) {
            size += chunk.length;
            if (size > (url.pathname === "/v1/backups" ? 256 * 1024 : 4096)) {
                reply.writeHead(413, {"Content-Type": "application/json"});
                reply.end(JSON.stringify({error: "Request is too large."}));
                return;
            }
            chunks.push(chunk);
        }
        const result = await worker.fetch(new Request(url, {
            method, headers: incoming.headers, body: method === "GET" || method === "HEAD" ? undefined : Buffer.concat(chunks)
        }), {DB, BACKUP_ADMIN_TOKEN: process.env.VIRTUALPET_BACKUP_ADMIN_TOKEN});
        reply.writeHead(result.status, Object.fromEntries(result.headers));
        reply.end(Buffer.from(await result.arrayBuffer()));
    } catch {
        reply.writeHead(400, {"Content-Type": "application/json"});
        reply.end(JSON.stringify({error: "Invalid request."}));
    }
});
server.requestTimeout = 12_000;
server.listen(Number(values.port), values.bind, () => {
    console.log("VirtualPet relay listening on " + values.bind + ":" + server.address().port);
});
