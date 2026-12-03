CREATE TABLE IF NOT EXISTS dogs (
    id TEXT PRIMARY KEY, token_hash TEXT UNIQUE NOT NULL,
    code TEXT UNIQUE NOT NULL, name TEXT NOT NULL
);
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS friendship (
    low TEXT REFERENCES dogs(id), high TEXT REFERENCES dogs(id),
    bond INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (low, high)
);
--> statement-breakpoint
CREATE TABLE IF NOT EXISTS visits (
    id TEXT PRIMARY KEY, sender TEXT REFERENCES dogs(id), recipient TEXT REFERENCES dogs(id),
    social REAL NOT NULL, playful REAL NOT NULL, coat INTEGER NOT NULL, stage INTEGER NOT NULL,
    trick TEXT, status TEXT NOT NULL DEFAULT 'pending', activity TEXT, sticker TEXT, receptive INTEGER,
    created INTEGER NOT NULL, updated INTEGER NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX IF NOT EXISTS open_visit ON visits(sender, recipient)
    WHERE status IN ('pending', 'accepted');
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS visit_sender ON visits(sender, updated);
--> statement-breakpoint
CREATE INDEX IF NOT EXISTS visit_recipient ON visits(recipient, updated);
--> statement-breakpoint
CREATE TABLE visit_completions (
    visit_id TEXT PRIMARY KEY REFERENCES visits(id), points INTEGER NOT NULL
);
--> statement-breakpoint
CREATE TRIGGER award_visit_bond AFTER INSERT ON visit_completions BEGIN
    UPDATE friendship SET bond = MIN(12, bond + NEW.points)
    WHERE (low, high) = (
        SELECT MIN(sender, recipient), MAX(sender, recipient) FROM visits WHERE id = NEW.visit_id
    );
END;
--> statement-breakpoint
CREATE TABLE rooms (
    visit_id TEXT PRIMARY KEY REFERENCES visits(id),
    guest_seen INTEGER NOT NULL DEFAULT 0, host_seen INTEGER NOT NULL DEFAULT 0,
    host_social REAL, host_playful REAL, host_coat INTEGER, host_stage INTEGER,
    turn TEXT NOT NULL REFERENCES dogs(id), sequence INTEGER NOT NULL DEFAULT 0
);
--> statement-breakpoint
CREATE TABLE throws (
    visit_id TEXT NOT NULL REFERENCES rooms(visit_id), nonce TEXT NOT NULL,
    who TEXT NOT NULL REFERENCES dogs(id), sequence INTEGER NOT NULL,
    PRIMARY KEY (visit_id, nonce), UNIQUE(visit_id, sequence)
);
--> statement-breakpoint
CREATE TRIGGER pass_the_ball AFTER INSERT ON throws BEGIN
    UPDATE rooms SET sequence = NEW.sequence, turn = (
        SELECT CASE WHEN sender = NEW.who THEN recipient ELSE sender END
        FROM visits WHERE id = NEW.visit_id
    ) WHERE visit_id = NEW.visit_id;
END;
