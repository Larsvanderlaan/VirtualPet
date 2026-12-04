import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";

const migration = readFileSync(new URL("../migrations/0001_sync.sql", import.meta.url), "utf8");

// Exercises the same SQL and transaction boundaries as D1, without a Cloudflare account.
export function createTestDB() {
    const db = new DatabaseSync(":memory:");
    db.exec("PRAGMA foreign_keys = ON");
    db.exec(migration);
    return {
        prepare(query) {
            const statement = db.prepare(query);
            return {
                bind(...params) {
                    const execute = () => {
                        if (/^\s*SELECT\b/i.test(query)) {
                            return { success: true, results: statement.all(...params), meta: { changes: 0 } };
                        }
                        return { success: true, results: [], meta: { changes: Number(statement.run(...params).changes) } };
                    };
                    return {
                        first: async () => statement.get(...params) ?? null,
                        run: async () => execute(),
                        execute
                    };
                }
            };
        },
        async batch(statements) {
            db.exec("BEGIN IMMEDIATE");
            try {
                const results = statements.map(statement => statement.execute());
                db.exec("COMMIT");
                return results;
            } catch (error) {
                db.exec("ROLLBACK");
                throw error;
            }
        },
        close() { db.close(); }
    };
}
