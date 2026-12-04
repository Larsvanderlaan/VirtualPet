CREATE TABLE sync_accounts (
    id TEXT PRIMARY KEY,
    recovery_hash TEXT NOT NULL UNIQUE,
    revision INTEGER NOT NULL DEFAULT 0,
    snapshot TEXT NOT NULL DEFAULT '{"dogs":{},"deleted":{},"profile":{}}',
    write_id TEXT
);

CREATE TABLE sync_sessions (
    token_hash TEXT PRIMARY KEY,
    account_id TEXT NOT NULL REFERENCES sync_accounts(id) ON DELETE CASCADE,
    expires_at INTEGER NOT NULL
);

CREATE INDEX sync_sessions_by_account ON sync_sessions(account_id);

CREATE TABLE sync_links (
    account_id TEXT PRIMARY KEY REFERENCES sync_accounts(id) ON DELETE CASCADE,
    code_hash TEXT NOT NULL UNIQUE,
    expires_at INTEGER NOT NULL
);

CREATE TABLE sync_widgets (
    token_hash TEXT PRIMARY KEY,
    account_id TEXT NOT NULL REFERENCES sync_accounts(id) ON DELETE CASCADE,
    dog_id TEXT NOT NULL
);

CREATE INDEX sync_widgets_by_account ON sync_widgets(account_id);

CREATE TABLE sync_operations (
    account_id TEXT NOT NULL REFERENCES sync_accounts(id) ON DELETE CASCADE,
    op_id TEXT NOT NULL,
    PRIMARY KEY (account_id, op_id)
) WITHOUT ROWID;
