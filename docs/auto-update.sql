-- Smart Auto-Update System schema for PostgreSQL / Supabase
-- Safe to run on an existing database (uses IF NOT EXISTS).
-- Back up production before applying.

CREATE TABLE IF NOT EXISTS app_releases (
    id uuid PRIMARY KEY,
    version varchar(32) NOT NULL,
    build_number integer NOT NULL DEFAULT 1,
    patch_number integer NOT NULL DEFAULT 0,
    platform varchar(16) NOT NULL DEFAULT 'android',
    channel varchar(16) NOT NULL DEFAULT 'stable',
    release_type varchar(16) NOT NULL DEFAULT 'patch',
    mandatory boolean NOT NULL DEFAULT false,
    min_supported_version varchar(32) NOT NULL DEFAULT '1.0.0',
    rollout_percent integer NOT NULL DEFAULT 100 CHECK (rollout_percent BETWEEN 1 AND 100),
    status varchar(24) NOT NULL DEFAULT 'active',
    release_notes text NOT NULL DEFAULT '',
    artifact_url text NULL,
    sha256_checksum varchar(64) NOT NULL DEFAULT '',
    signature varchar(128) NOT NULL DEFAULT '',
    shorebird_patch_id varchar(128) NULL,
    published_by uuid NOT NULL,
    published_at_utc timestamptz NOT NULL DEFAULT now(),
    created_at_utc timestamptz NOT NULL DEFAULT now(),
    updated_at_utc timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS ix_app_releases_channel_platform_status
    ON app_releases (channel, platform, status, published_at_utc DESC);

CREATE TABLE IF NOT EXISTS remote_config_versions (
    id uuid PRIMARY KEY,
    version integer NOT NULL,
    channel varchar(16) NOT NULL DEFAULT 'stable',
    config_json text NOT NULL,
    sha256_checksum varchar(64) NOT NULL,
    signature varchar(128) NOT NULL,
    status varchar(24) NOT NULL DEFAULT 'active',
    notes text NOT NULL DEFAULT '',
    published_by uuid NOT NULL,
    published_at_utc timestamptz NOT NULL DEFAULT now(),
    created_at_utc timestamptz NOT NULL DEFAULT now(),
    updated_at_utc timestamptz NOT NULL DEFAULT now(),
    UNIQUE (channel, version)
);

CREATE INDEX IF NOT EXISTS ix_remote_config_versions_channel_status
    ON remote_config_versions (channel, status, version DESC);

CREATE TABLE IF NOT EXISTS update_telemetry_events (
    id uuid PRIMARY KEY,
    user_id uuid NULL,
    device_id varchar(128) NOT NULL,
    platform varchar(16) NOT NULL,
    channel varchar(16) NOT NULL,
    current_version varchar(32) NOT NULL,
    target_version varchar(32) NULL,
    patch_number integer NULL,
    event_type varchar(32) NOT NULL,
    error_code varchar(64) NULL,
    created_at_utc timestamptz NOT NULL DEFAULT now(),
    updated_at_utc timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS ix_update_telemetry_events_created
    ON update_telemetry_events (created_at_utc DESC);
CREATE INDEX IF NOT EXISTS ix_update_telemetry_events_channel_event
    ON update_telemetry_events (channel, event_type);

CREATE TABLE IF NOT EXISTS update_audit_logs (
    id uuid PRIMARY KEY,
    actor_id uuid NOT NULL,
    action varchar(64) NOT NULL,
    target_type varchar(32) NOT NULL,
    target_id varchar(64) NOT NULL,
    detail_json text NOT NULL DEFAULT '{}',
    created_at_utc timestamptz NOT NULL DEFAULT now(),
    updated_at_utc timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS ix_update_audit_logs_created
    ON update_audit_logs (created_at_utc DESC);

-- Append-only guard for update audit logs.
CREATE OR REPLACE FUNCTION reject_update_audit_mutation() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'Append only update audit log';
END;
$$;

DROP TRIGGER IF EXISTS trg_update_audit_immutable ON update_audit_logs;
CREATE TRIGGER trg_update_audit_immutable
    BEFORE UPDATE OR DELETE ON update_audit_logs
    FOR EACH ROW EXECUTE FUNCTION reject_update_audit_mutation();

-- Optional: Enable Supabase Realtime for instant remote config change broadcasts.
-- Run in Supabase SQL Editor if using Supabase Realtime:
-- ALTER PUBLICATION supabase_realtime ADD TABLE remote_config_versions;
-- ALTER TABLE remote_config_versions ENABLE ROW LEVEL SECURITY;
-- CREATE POLICY "Allow public read of active remote config"
--   ON remote_config_versions FOR SELECT
--   USING (status = 'active');
