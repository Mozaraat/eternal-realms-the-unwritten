# Eternal Realms Backend Deployment Guide

The backend is a FastAPI service that owns authentication, characters, inventory,
economy ledgers, world entities and the single-writer world lease. The Godot client
works offline without it; this guide covers the online path only.

## Prerequisites

- Docker Engine 24+ and Docker Compose v2
- `openssl` for secret generation
- For a public deployment: a TLS-terminating reverse proxy (compose publishes
  the API on `127.0.0.1:8080` only) and a firewall

The compose file sizes PostgreSQL for roughly 2 GB RAM / 1 CPU and the API for
1 GB / 2 CPUs.

## First deployment

```bash
cd backend/deploy
cp .env.example .env
# edit .env: set ER_POSTGRES_PASSWORD, ER_JWT_SECRET (32+ chars),
# ER_CONTROL_PLANE_TOKEN, and ER_ALLOWED_HOSTS for your hostname(s)
docker compose up -d --build
```

Generate secrets without shell history leaks, for example:

```bash
printf 'ER_JWT_SECRET=%s\n' "$(openssl rand -base64 48)"
```

Verify:

```bash
curl -fsS http://127.0.0.1:8080/health
# {"status":"ok","database":"connected","world_id":"..."}

TOKEN=$(grep '^ER_CONTROL_PLANE_TOKEN=' .env | cut -d= -f2-)
curl -fsS -H "Authorization: Bearer $TOKEN" http://127.0.0.1:8080/internal/metrics
```

`/health` returns 503 when the database is unreachable. `/internal/metrics`
requires the service token and reports row counts, the world lease and live
connection-pool statistics.

## Configuration

| Variable | Default | Meaning |
|---|---|---|
| `ER_DATABASE_URL` | - | Set by compose from the Postgres password |
| `ER_JWT_SECRET` | - | HS256 signing key; under 32 chars makes login fail |
| `ER_CONTROL_PLANE_TOKEN` | - | Bearer token for `/internal/*` and lease endpoints; empty disables them |
| `ER_ACCESS_TOKEN_TTL` | 900 | Access-token lifetime (seconds) |
| `ER_REFRESH_TOKEN_TTL_DAYS` | 30 | Refresh-session lifetime |
| `ER_WORKERS` | 2 | Uvicorn workers; each has its own pool |
| `ER_DB_POOL_MIN` / `ER_DB_POOL_MAX` | 2 / 10 | Connections per worker |
| `ER_DB_POOL_TIMEOUT` | 10.0 | Seconds to wait for a free connection |
| `ER_ALLOWED_HOSTS` | `*` | TrustedHost allowlist (comma-separated) |
| `ER_CORS_ORIGINS` | empty | Browser origins; empty disables CORS |
| `ER_DISABLE_DOCS` | 0 | `1` removes the OpenAPI UI |
| `ER_LOG_LEVEL` | INFO | Application logger level |
| `ER_BACKUP_RETENTION_DAYS` | 14 | Local dump retention |
| `ER_BACKUP_INTERVAL_SECONDS` | 86400 | Delay between backups |

Pool sizing: `ER_WORKERS * ER_DB_POOL_MAX` plus backup and admin sessions must
stay under PostgreSQL `max_connections` (default 100). The defaults use 20.

## Database migrations

`postgres/001`-`008` are mounted into `/docker-entrypoint-initdb.d` and run only
when the data volume is created. On an existing deployment, apply changes
manually:

```bash
docker compose exec -T postgres psql -U er_service -d eternalrealms \
    < ../postgres/007_performance_and_security.sql
docker compose exec -T postgres psql -U er_service -d eternalrealms \
    < ../postgres/008_production_config.sql
docker compose restart postgres   # 008 needs a restart for shared_buffers
```

`007` adds the economy materialized views, tamper-audit triggers and query
statistics. Refresh the views outside write spikes:

```bash
docker compose exec postgres psql -U er_service -d eternalrealms \
    -c "SELECT refresh_economy_views();"
```

## Backups

The `backup` service runs `ops/backup_script.sh` on a loop, writing custom-format
dumps and SHA-256 files to the `er_postgres_backups` volume. Each dump is
validated with `pg_restore -l` before the checksum file is written.

```bash
docker compose logs backup --since=24h
docker compose run --rm backup sh /backup_script.sh   # on demand
```

S3 upload is optional and only works in an image that provides the `aws` CLI.
The stock `postgres:16-alpine` image does not, so the script logs a warning and
keeps the local dump.

### Restore drill (non-destructive)

```bash
docker compose exec postgres createdb -U er_service er_restore_test
docker compose exec -T backup sh -c 'pg_restore -h postgres -U er_service \
    -d er_restore_test --no-owner --no-privileges /backups/elyndor_<STAMP>.dump'
docker compose exec postgres psql -U er_service -d er_restore_test \
    -c "SELECT count(*) FROM characters; SELECT count(*) FROM inventory_items;"
docker compose exec postgres dropdb -U er_service er_restore_test
```

Replacing the live database requires stopping the backend first; see
`ops/RUNBOOK.md`.

## Scaling and the single-writer rule

The API is stateless except for the world lease, so additional backend
containers can serve reads and character traffic. Only one server instance may
hold the lease; `/v1/world/lease/acquire` rejects a second live claim. Do not
scale workers or replicas without also lowering `ER_DB_POOL_MAX` to keep total
connections bounded.

## Security notes for operators

- Terminate TLS at a reverse proxy and forward only to `127.0.0.1:8080`. The app
  does not implement TLS or HSTS itself.
- Set `ER_ALLOWED_HOSTS` and `ER_CORS_ORIGINS` to your real hostnames; the
  defaults are permissive. `localhost` and `127.0.0.1` remain allowed for the
  container health probe.
- The API rejects request bodies larger than 1 MiB, including streamed bodies
  without `Content-Length`. Keep an equivalent or smaller limit at the reverse
  proxy to reject oversized requests before they reach the application.
- Set `ER_DISABLE_DOCS=1` on public deployments.
- The compose database user (`er_service`) is the database owner. A
  least-privilege split (DDL owner vs. runtime role) is not implemented yet; see
  `SECURITY_AUDIT.md`.
- Back up `.env` secrets in your secret manager, not in the repository.
