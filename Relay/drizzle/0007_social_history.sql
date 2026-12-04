ALTER TABLE dogs ADD COLUMN active_dog_id TEXT;
ALTER TABLE visits ADD COLUMN sender_name TEXT;
ALTER TABLE visits ADD COLUMN recipient_name TEXT;
ALTER TABLE visits ADD COLUMN sender_dog_id TEXT;
ALTER TABLE visits ADD COLUMN recipient_dog_id TEXT;
ALTER TABLE visits ADD COLUMN host_breed TEXT;
ALTER TABLE visits ADD COLUMN scene TEXT;
ALTER TABLE deliveries ADD COLUMN sender_name TEXT;
ALTER TABLE deliveries ADD COLUMN recipient_name TEXT;
ALTER TABLE deliveries ADD COLUMN sender_dog_id TEXT;
ALTER TABLE deliveries ADD COLUMN recipient_dog_id TEXT;
ALTER TABLE deliveries ADD COLUMN claim_token TEXT;
ALTER TABLE deliveries ADD COLUMN claim_until INTEGER;

UPDATE visits SET sender_name = (SELECT name FROM dogs WHERE id = sender),
                  recipient_name = (SELECT name FROM dogs WHERE id = recipient);
UPDATE deliveries SET sender_name = (SELECT name FROM dogs WHERE id = sender),
                      recipient_name = (SELECT name FROM dogs WHERE id = recipient);
CREATE INDEX delivery_outbox ON deliveries (sender, created DESC);
