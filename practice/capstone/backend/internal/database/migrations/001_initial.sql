CREATE TABLE IF NOT EXISTS work_orders (
    account_scope_id TEXT NOT NULL,
    id TEXT NOT NULL,
    title TEXT NOT NULL,
    site TEXT NOT NULL,
    status TEXT NOT NULL CHECK (status IN ('assigned', 'inProgress', 'submitted')),
    position INTEGER NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (account_scope_id, id)
);

CREATE INDEX IF NOT EXISTS work_orders_account_position_idx
    ON work_orders (account_scope_id, position, id);

CREATE TABLE IF NOT EXISTS checklist_items (
    account_scope_id TEXT NOT NULL,
    work_order_id TEXT NOT NULL,
    id TEXT NOT NULL,
    label TEXT NOT NULL,
    position INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (account_scope_id, work_order_id, id),
    FOREIGN KEY (account_scope_id, work_order_id)
        REFERENCES work_orders (account_scope_id, id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS work_order_notes (
    account_scope_id TEXT NOT NULL,
    work_order_id TEXT NOT NULL,
    note TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (account_scope_id, work_order_id),
    FOREIGN KEY (account_scope_id, work_order_id)
        REFERENCES work_orders (account_scope_id, id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS checklist_answers (
    account_scope_id TEXT NOT NULL,
    work_order_id TEXT NOT NULL,
    checklist_item_id TEXT NOT NULL,
    is_complete BOOLEAN NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (account_scope_id, work_order_id, checklist_item_id),
    FOREIGN KEY (account_scope_id, work_order_id, checklist_item_id)
        REFERENCES checklist_items (account_scope_id, work_order_id, id)
        ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS idempotency_records (
    account_scope_id TEXT NOT NULL,
    idempotency_key TEXT NOT NULL,
    request_hash BYTEA NOT NULL,
    response JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (account_scope_id, idempotency_key)
);

CREATE INDEX IF NOT EXISTS idempotency_records_created_at_idx
    ON idempotency_records (created_at);
