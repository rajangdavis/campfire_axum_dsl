-- Additive composite index for sidebar_direct_placeholders: walks active users by created_at ASC without a temp B-tree sort.
CREATE INDEX IF NOT EXISTS "index_users_on_status_and_created_at" ON "users" ("status", "created_at");
