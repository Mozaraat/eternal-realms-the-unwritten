-- Elyndor performance and tamper-audit objects.
-- Runs once from the PostgreSQL init directory. Everything here is idempotent
-- and does not change application semantics.
--
-- Deliberately NOT ported from the reference backend:
--   * "ALTER TABLE ... ADD CONSTRAINT IF NOT EXISTS" (invalid PostgreSQL syntax)
--     and the CHECK constraints it added, which 001 already declares.
--   * Partial indexes with now() predicates (rejected: not IMMUTABLE).
--   * The 5-active-session trigger: login issues a new session without revoking
--     older ones, so the cap would eventually lock accounts out.
--   * The pg_stat_monitor extension (not shipped with postgres:16-alpine).

BEGIN;

-- Query statistics. Collection starts because docker-compose preloads the
-- library; CREATE EXTENSION still succeeds if an operator removes the preload.
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

-- Index bloat inspection via pgstattuple().
CREATE EXTENSION IF NOT EXISTS pgstattuple;

-- Only high-frequency path not already covered by 001-006.
-- (currency_ledger(character_id, created_at DESC), world_events(world_id,
-- occurred_at DESC) and world_entities(world_id, region_id, entity_kind)
-- already exist.)
CREATE INDEX IF NOT EXISTS gameplay_transactions_actor_type_idx
    ON gameplay_transactions(actor_character_id, transaction_type, created_at DESC);

ALTER TABLE inventory_items SET (STATISTICS_TARGET = 200);
ALTER TABLE currency_ledger SET (STATISTICS_TARGET = 200);
ALTER TABLE characters SET (STATISTICS_TARGET = 200);
ALTER TABLE world_entities SET (STATISTICS_TARGET = 200);

-- Aggregate views for economy dashboards. Ledger tables stay append-only;
-- these are derived read models.
CREATE MATERIALIZED VIEW IF NOT EXISTS organization_treasury_balances AS
SELECT
    organization_id,
    world_id,
    COALESCE(SUM(amount), 0) AS balance,
    COUNT(*) AS entry_count,
    MAX(created_at) AS last_activity
FROM organization_treasury_ledger
GROUP BY organization_id, world_id;

CREATE UNIQUE INDEX IF NOT EXISTS org_treasury_balances_org_idx
    ON organization_treasury_balances(organization_id, world_id);

CREATE MATERIALIZED VIEW IF NOT EXISTS regional_economy_balances AS
SELECT
    region_id,
    world_id,
    commodity_id,
    COALESCE(SUM(quantity_delta), 0) AS net_quantity,
    COALESCE(SUM(quantity_delta * unit_value), 0) AS estimated_value,
    COUNT(*) AS transaction_count,
    MAX(created_at) AS last_activity
FROM regional_economy_ledger
GROUP BY region_id, world_id, commodity_id;

CREATE UNIQUE INDEX IF NOT EXISTS regional_economy_balances_idx
    ON regional_economy_balances(region_id, world_id, commodity_id);

-- Plain REFRESH (not CONCURRENTLY) so this can be called inside a transaction,
-- including from psql sessions and operational scripts. It takes a short
-- exclusive lock per view.
CREATE OR REPLACE FUNCTION refresh_economy_views() RETURNS void AS $$
BEGIN
    REFRESH MATERIALIZED VIEW organization_treasury_balances;
    REFRESH MATERIALIZED VIEW regional_economy_balances;
END;
$$ LANGUAGE plpgsql;

-- Tamper audit. Ledgers are append-only by design, so a UPDATE/DELETE is a
-- security event; characters are normally updated constantly, so only their
-- deletion is recorded. Rows are copied with to_jsonb() so the function does
-- not depend on each table's column list.
CREATE OR REPLACE FUNCTION audit_row_change() RETURNS trigger AS $$
DECLARE
    rec jsonb;
    wid text;
BEGIN
    rec := CASE WHEN TG_OP = 'DELETE' THEN to_jsonb(OLD) ELSE to_jsonb(NEW) END;
    wid := rec->>'world_id';
    IF wid IS NULL THEN
        RETURN COALESCE(NEW, OLD);
    END IF;
    INSERT INTO world_events(event_id, world_id, event_type, region_id, payload)
    VALUES (
        gen_random_uuid(),
        wid,
        'audit_' || lower(TG_OP) || '_' || TG_TABLE_NAME,
        rec->>'region_id',
        jsonb_build_object(
            'operation', TG_OP,
            'table', TG_TABLE_NAME,
            'old', CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
            'new', CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END
        )
    );
    RETURN COALESCE(NEW, OLD);
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS audit_characters ON characters;
CREATE TRIGGER audit_characters
    AFTER DELETE ON characters
    FOR EACH ROW EXECUTE FUNCTION audit_row_change();

DROP TRIGGER IF EXISTS audit_currency_ledger ON currency_ledger;
CREATE TRIGGER audit_currency_ledger
    AFTER UPDATE OR DELETE ON currency_ledger
    FOR EACH ROW EXECUTE FUNCTION audit_row_change();

DROP TRIGGER IF EXISTS audit_organization_treasury ON organization_treasury_ledger;
CREATE TRIGGER audit_organization_treasury
    AFTER UPDATE OR DELETE ON organization_treasury_ledger
    FOR EACH ROW EXECUTE FUNCTION audit_row_change();

COMMIT;

-- Maintenance:
--   1. SELECT refresh_economy_views();  -- every few minutes, outside a write spike
--   2. ANALYZE after bulk imports.
--   3. pg_stat_statements is preloaded in deploy/docker-compose.yml; without that
--      setting the extension exists but records nothing until PostgreSQL restarts.
