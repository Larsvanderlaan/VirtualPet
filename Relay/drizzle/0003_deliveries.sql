CREATE TABLE deliveries (
    id TEXT PRIMARY KEY,
    sender TEXT NOT NULL REFERENCES dogs(id),
    recipient TEXT NOT NULL REFERENCES dogs(id),
    note TEXT,
    social REAL NOT NULL,
    playful REAL NOT NULL,
    coat INTEGER NOT NULL,
    stage INTEGER NOT NULL,
    breed TEXT,
    created INTEGER NOT NULL,
    arrived INTEGER,
    opened INTEGER,
    CHECK (sender <> recipient)
);

CREATE INDEX delivery_inbox ON deliveries (recipient, created DESC);
CREATE INDEX delivery_sender ON deliveries (sender, recipient, created DESC);
