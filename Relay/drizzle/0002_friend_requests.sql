ALTER TABLE dogs ADD COLUMN owner_name TEXT;

CREATE TABLE friend_requests (
    sender TEXT NOT NULL REFERENCES dogs(id),
    recipient TEXT NOT NULL REFERENCES dogs(id),
    created INTEGER NOT NULL,
    CHECK (sender <> recipient),
    PRIMARY KEY (sender, recipient)
);

CREATE UNIQUE INDEX friend_request_pair ON friend_requests (min(sender, recipient), max(sender, recipient));
CREATE INDEX friend_requests_recipient ON friend_requests (recipient);
