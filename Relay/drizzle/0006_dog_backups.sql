CREATE TABLE IF NOT EXISTS dog_backups (
    id TEXT PRIMARY KEY,
    dog_id TEXT NOT NULL REFERENCES dogs(id) ON DELETE CASCADE,
    day TEXT NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('daily', 'manual')),
    created INTEGER NOT NULL,
    dog_count INTEGER NOT NULL,
    payload TEXT NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS dog_backups_daily ON dog_backups(dog_id, day) WHERE kind = 'daily';
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS dog_backups_owner ON dog_backups(dog_id, created DESC);
