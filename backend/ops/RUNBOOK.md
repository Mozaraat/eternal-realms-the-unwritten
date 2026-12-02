# Eternal Realms Backend Runbook

Operational procedures for the compose stack in `backend/deploy`. All commands
assume you are in that directory.

## Routine checks

```bash
docker compose ps
curl -fsS http://127.0.0.1:8080/health
TOKEN=$(grep '^ER_CONTROL_PLANE_TOKEN=' .env | cut -d= -f2-)
curl -fsS -H "Authorization: Bearer $TOKEN" http://127.0.0.1:8080/internal/metrics
docker compose logs backend --since=1h | grep -i error
docker compose logs backup --since=24h
docker compose exec postgres psql -U er_service -d eternalrealms -c \
  "SELECT count(*) FILTER (WHERE revoked_at IS NULL AND expires_at>now()) AS active_sessions,
          count(*) AS total_sessions FROM account_sessions;"
```

`/internal/metrics` returns `counts`, `lease`, and `pool` (`pool_size`,
`pool_available`, `requests_waiting`, `requests_errors`). Use `pool_available`
near zero plus non-zero `requests_waiting` as the pool-saturation signal.

## Incident procedures

### Health returns 503

1. `docker compose ps postgres` - is it healthy?
2. `docker compose logs postgres --tail=200`
3. From inside the network:
   `docker compose exec postgres pg_isready -U er_service -d eternalrealms`
4. If PostgreSQL is up but the API cannot connect, check `ER_DATABASE_URL` and
   the password in `.env`, then `docker compose restart backend`.

### Pool exhaustion (`503 Database connection pool exhausted`)

```bash
docker compose exec postgres psql -U er_service -d eternalrealms -c \
  "SELECT application_name, state, count(*) FROM pg_stat_activity
   WHERE datname='eternalrealms' GROUP BY 1,2 ORDER BY 3 DESC;"
docker compose exec postgres psql -U er_service -d eternalrealms -c \
  "SELECT pid, state, now()-state_change AS age, left(query,80)
   FROM pg_stat_activity WHERE datname='eternalrealms'
   AND state <> 'idle' ORDER BY age DESC LIMIT 10;"
```

Look for `idle in transaction` sessions (the server enforces a 300 s timeout) and
for total connections approaching `max_connections`. Short-term: restart the
backend. Long-term: lower `ER_DB_POOL_MAX`, `ER_WORKERS`, or raise
`max_connections` with a matching memory budget.

### World lease lost or stuck

```bash
docker compose exec postgres psql -U er_service -d eternalrealms -c \
  "SELECT world_id, active_server_instance_id, lease_id, lease_expires_at,
          lease_expires_at < now() AS expired FROM world_registry;"
```

An expired lease is reclaimed by the next `POST /v1/world/lease/acquire`; restart
the authoritative server instance and watch its logs. Only clear a lease
manually when the recorded instance is known dead:

```bash
docker compose exec postgres psql -U er_service -d eternalrealms -c \
  "UPDATE world_registry SET active_server_instance_id=NULL, lease_id=NULL,
   lease_expires_at=NULL, updated_at=now() WHERE world_id='eternal-realms-one-world';"
```

### High memory

`docker stats` shows per-container usage. Backend memory is dominated by workers
and pools; reduce `ER_WORKERS` first. PostgreSQL memory follows 008's
`shared_buffers` and `work_mem`; lower both (and restart postgres) if the
container is being OOM-killed.

## Backups and restore

Daily dumps land in the `er_postgres_backups` volume as
`elyndor_<UTC timestamp>.dump` plus `.sha256`. Each dump is verified with
`pg_restore -l` before it is published.

```bash
# On demand
docker compose run --rm backup sh /backup_script.sh

# Inspect contents without restoring
docker compose exec backup sh -c \
  'pg_restore -l /backups/elyndor_<STAMP>.dump | head -50'
```

### Restore into a scratch database (safe drill)

```bash
docker compose exec postgres createdb -U er_service er_restore_test
docker compose exec -T backup sh -c \
  'pg_restore -h postgres -U er_service -d er_restore_test \
   --no-owner --no-privileges /backups/elyndor_<STAMP>.dump'
docker compose exec postgres psql -U er_service -d er_restore_test -c \
  "SELECT count(*) FROM characters; SELECT count(*) FROM inventory_items;"
docker compose exec postgres dropdb -U er_service er_restore_test
```

### Full replacement (destructive - confirm twice)

```bash
docker compose stop backend
docker compose exec postgres psql -U er_service -d eternalrealms -c \
  "DROP SCHEMA public CASCADE; CREATE SCHEMA public;"
docker compose exec -T backup sh -c \
  'pg_restore -h postgres -U er_service -d eternalrealms \
   --no-owner --no-privileges /backups/elyndor_<STAMP>.dump'
docker compose start backend
curl -fsS http://127.0.0.1:8080/health
```

This drops every table in `public`. It is the only supported full-restore path
in this repository; there is no WAL archiving.

## Maintenance

- Refresh economy views after large trades or on a timer:
  `docker compose exec postgres psql -U er_service -d eternalrealms -c "SELECT refresh_economy_views();"`
- Expired sessions are rejected by every check but are not deleted
  automatically. Prune them during low traffic:
  `DELETE FROM account_sessions WHERE expires_at < now() - interval '30 days';`
- `ANALYZE` after bulk data loads. 007 sets autovacuum thresholds; do not disable
  autovacuum.
- Apply new SQL migrations to the live volume manually (see
  `deploy/PRODUCTION_GUIDE.md`); init scripts only run on a fresh volume.

## Alert thresholds

| Signal | Warning | Critical |
|---|---|---|
| `/health` non-200 | - | any |
| `pool_available` | 0 for 1 min | with `requests_waiting` > 0 |
| PostgreSQL connections | > 70% of `max_connections` | > 90% |
| Backup age | > 36 h | > 72 h |
| Disk usage on `er_postgres_data` | > 80% | > 90% |
| Backend error rate | > 2% for 5 min | > 5% for 5 min |

Wire these to your own monitoring; the repository does not ship an alerting
integration.
