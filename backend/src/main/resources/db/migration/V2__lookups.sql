CREATE TABLE phrase (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    normalized_text TEXT NOT NULL UNIQUE CHECK (normalized_text <> ''),
    phrase_text TEXT NOT NULL,
    original_language VARCHAR(2) NOT NULL CHECK (original_language IN ('en', 'de', 'ru', 'la')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE lookup (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    phrase_id UUID NOT NULL REFERENCES phrase (id),
    base_language VARCHAR(2) NOT NULL REFERENCES language_code (code),
    state VARCHAR(20) NOT NULL CHECK (state IN ('queued', 'writing', 'checking', 'done', 'refused', 'failed')),
    card JSONB,
    format_version INTEGER NOT NULL DEFAULT 1 CHECK (format_version = 1),
    failure_code VARCHAR(64),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (phrase_id, base_language)
);

CREATE TABLE run (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lookup_id UUID NOT NULL REFERENCES lookup (id),
    tokens BIGINT CHECK (tokens IS NULL OR tokens >= 0),
    duration_ms BIGINT NOT NULL CHECK (duration_ms >= 0),
    outcome VARCHAR(20) NOT NULL CHECK (outcome IN ('done', 'refused', 'failed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX lookup_queue_idx ON lookup (state, created_at, id);
CREATE INDEX run_lookup_idx ON run (lookup_id, created_at, id);
