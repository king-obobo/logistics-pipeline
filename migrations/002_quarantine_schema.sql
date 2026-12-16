CREATE SCHEMA IF NOT EXISTS logistics_quarantine;

CREATE TABLE IF NOT EXISTS logistics_quarantine.ingestion_batches (
    batch_id         UUID PRIMARY KEY,
    started_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    completed_at     TIMESTAMPTZ,
    source_files     JSONB NOT NULL CHECK (jsonb_typeof(source_files) = 'object'),
    rows_seen        BIGINT NOT NULL DEFAULT 0 CHECK (rows_seen >= 0),
    rows_accepted    BIGINT NOT NULL DEFAULT 0 CHECK (rows_accepted >= 0),
    rows_quarantined BIGINT NOT NULL DEFAULT 0 CHECK (rows_quarantined >= 0)
);

CREATE TABLE IF NOT EXISTS logistics_quarantine.quarantined_rows (
    quarantine_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    batch_id          UUID NOT NULL REFERENCES logistics_quarantine.ingestion_batches (batch_id),
    source_file       TEXT NOT NULL,
    source_row_number INTEGER NOT NULL CHECK (source_row_number >= 2),
    source_key        TEXT,
    errors            JSONB NOT NULL CHECK (jsonb_typeof(errors) = 'array'),
    redacted_payload  JSONB NOT NULL CHECK (jsonb_typeof(redacted_payload) = 'object'),
    quarantined_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (batch_id, source_file, source_row_number)
);
