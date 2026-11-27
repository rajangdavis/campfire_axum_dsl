-- Additive composite indexes matching once-campfire-rust/crates/db/src/schema.rs (ADDITIONS):
-- avoids sorting a room's entire message history on last_page, messages_before, messages_after, and messages_updated_since.
CREATE INDEX IF NOT EXISTS "index_messages_on_room_id_and_created_at" ON "messages" ("room_id", "created_at");
CREATE INDEX IF NOT EXISTS "index_messages_on_room_id_and_updated_at" ON "messages" ("room_id", "updated_at");
