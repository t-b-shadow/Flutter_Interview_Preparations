CREATE TABLE IF NOT EXISTS users (
    id BIGSERIAL PRIMARY KEY,
    username TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    account_scope_id TEXT NOT NULL UNIQUE,
    display_name TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS auth_sessions (
    token_hash BYTEA PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS auth_sessions_expiry_idx ON auth_sessions (expires_at);

CREATE TABLE IF NOT EXISTS uploads (
    upload_id TEXT PRIMARY KEY,
    account_scope_id TEXT NOT NULL,
    attachment_id TEXT NOT NULL,
    work_order_id TEXT NOT NULL,
    content_type TEXT NOT NULL,
    size_bytes BIGINT NOT NULL CHECK (size_bytes > 0 AND size_bytes <= 10485760),
    offset_bytes BIGINT NOT NULL DEFAULT 0 CHECK (offset_bytes >= 0),
    completed_at TIMESTAMPTZ,
    content_sha256 BYTEA,
    remote_attachment_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (account_scope_id, attachment_id),
    FOREIGN KEY (account_scope_id, work_order_id)
        REFERENCES work_orders (account_scope_id, id) ON DELETE CASCADE,
    CHECK (offset_bytes <= size_bytes),
    CHECK ((completed_at IS NULL AND content_sha256 IS NULL AND remote_attachment_id IS NULL)
        OR (completed_at IS NOT NULL AND content_sha256 IS NOT NULL AND remote_attachment_id IS NOT NULL))
);

CREATE INDEX IF NOT EXISTS uploads_account_work_order_idx
    ON uploads (account_scope_id, work_order_id);
