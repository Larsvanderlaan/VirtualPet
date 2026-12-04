import {DatabaseSync} from 'node:sqlite';
import {readFileSync, readdirSync} from 'node:fs';
import worker from '../worker/index.js';

const migrations = new URL('../drizzle/', import.meta.url);

export function migrate(sqlite, file) {
    sqlite.exec(readFileSync(new URL(file, migrations), 'utf8'));
}

export function fixture({beforeMigration} = {}) {
    const sqlite = new DatabaseSync(':memory:');
    sqlite.exec('PRAGMA foreign_keys = ON');
    for (const file of readdirSync(migrations).filter(x => x.endsWith('.sql')).sort()) {
        if (file === beforeMigration) break;
        migrate(sqlite, file);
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
    const profile = async (name, dogID) => (await call('/v1/profiles', null, {name, dogID})).json();
    return {sqlite, env, call, profile};
}
