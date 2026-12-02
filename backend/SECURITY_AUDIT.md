# Backend Security Status

Status of the FastAPI/PostgreSQL backend in `backend/` as of 2026-11-17.
This is an implementation inventory, not a certification: it records what the
code enforces and what is still delegated to the operator or unimplemented.
Verify against the source before relying on any row.

Legend: **Implemented** = enforced in code/config here. **Partial** = present
with a material gap. **External** = must be provided outside this repository.
**Missing** = not implemented.

## Authentication and sessions

| Control | Status | Where / detail |
|---|---|---|
| Password length and composition | Implemented | `register()` rejects < 12 chars or passwords without letters and digits |
| Password hashing | Implemented | Argon2id, time_cost=3, memory=64 MiB, parallelism=2 |
| Rehash on parameter change | Implemented | `ph.check_needs_rehash()` on successful login |
| Access tokens | Implemented | HS256 JWT, 15 min default, `iss`/`exp` checked, constant-time signature compare |
| JWT secret strength | Implemented | Issuing fails with 503 if `ER_JWT_SECRET` is shorter than 32 chars |
| Refresh tokens | Implemented | 48-byte random token, only its SHA-256 is stored, 30-day default TTL |
| Refresh rotation | Implemented | Old session row revoked before a new one is issued |
| Logout revocation | Implemented | Marks the current session `revoked_at` |
| Concurrent-session policy | Missing | Login adds a session without revoking older ones. No cap is enforced; the reference backend's 5-session trigger was rejected because it would lock out accounts. |
| Password reset | Missing | No reset/forgot-password endpoint exists |
| Account deletion | Missing | No delete endpoint, so no self-service erasure flow |

## Rate limiting and abuse controls

| Control | Status | Detail |
|---|---|---|
| Login throttling | Implemented | 5 failed attempts per 15 min, keyed by SHA-256(email + client IP), row-locked in `auth_rate_limits`; returns 429 while blocked |
| Registration throttling | Missing | `register()` has no limit |
| Global/distributed brute-force protection | Missing | The key is per email+IP, so many IPs against one account are only slowed by the 5-per-pair window |
| Request body size limits | Implemented | ASGI middleware rejects bodies over 1 MiB, including streamed requests without `Content-Length`; the reverse proxy should retain its own limit |
| Service API auth | Implemented | Bearer token compared with `hmac.compare_digest`; an empty `ER_CONTROL_PLANE_TOKEN` disables `/internal/*` (401) |

## Authorization

| Control | Status | Detail |
|---|---|---|
| Character ownership | Implemented | Player queries filter by `account_id` (and `world_id`) in SQL; an unowned character returns 404/403 rather than data |
| Service-only endpoints | Implemented | `/internal/*` and world-lease routes require the service token |
| Single-writer world lease | Implemented | Only one live lease per `world_id`; acquisition fails while a lease is valid |
| Admin role | Missing | No admin role or admin surface |
| Organization/territory authorization | Partial | Membership/ownership checks exist, but provisioning endpoints are trusted service calls; review before exposing them |

## Input handling and SQL

| Control | Status | Detail |
|---|---|---|
| Parameterized SQL | Implemented | 234 `conn.execute` sites, all parameterized; no f-string/interpolated SQL |
| Schema validation | Implemented | Pydantic models with UUIDs, length limits, regex patterns and bounded integers |
| Idempotency | Implemented | Ledger/transaction endpoints require idempotency keys (16-128 chars) |
| Arbitrary JSON state | Partial | `character_state`/`entity_state` are stored as JSONB dicts with no shape validation |
| Rate of writes to state | Partial | Revision checks prevent lost updates, not flood writes |

## Database and data protection

| Control | Status | Detail |
|---|---|---|
| Connection pooling | Implemented | `psycopg_pool.ConnectionPool`, bounded by `ER_DB_POOL_*`; `application_name=eternal-realms-api` aids `pg_stat_activity` |
| Least-privilege DB user | Missing | Compose uses `er_service`, the database owner created by `POSTGRES_USER`. A runtime role separated from the DDL owner is not implemented. |
| TLS to PostgreSQL | External | Not configured; relies on a private network or `sslmode` in `ER_DATABASE_URL` |
| Encryption at rest | External | Volume/disk encryption is the operator's responsibility |
| Tamper auditing | Implemented | `postgres/007` records UPDATE/DELETE on both ledgers and DELETE of characters into `world_events` |
| Audit retention | Missing | Audit rows follow the parent database; no separate retention or WORM storage |
| Backups | Implemented | Custom-format dump, `pg_restore -l` verification, SHA-256, retention; optional S3 upload |
| PITR / WAL archiving | Missing | No WAL archive; recovery granularity is the latest dump |
| Expired-session cleanup | Partial | Expired sessions are rejected everywhere but pruned only by the manual command in `ops/RUNBOOK.md` |

## Transport and HTTP

| Control | Status | Detail |
|---|---|---|
| Host header allowlist | Implemented | `TrustedHostMiddleware` from `ER_ALLOWED_HOSTS`; default `*` is permissive. `localhost`/`127.0.0.1` stay allowed for container health probes. |
| CORS | Implemented | Disabled unless `ER_CORS_ORIGINS` is set; credentials only with explicit non-wildcard origins |
| API docs exposure | Implemented | `ER_DISABLE_DOCS=1` removes `/docs`, `/redoc`, `/openapi.json` |
| TLS/HSTS | External | The app serves plain HTTP on `127.0.0.1:8080`; terminate TLS at a reverse proxy |
| Security headers (CSP, HSTS, X-Content-Type-Options) | Missing | Not set by the app; add at the proxy |

## Logging and monitoring

| Control | Status | Detail |
|---|---|---|
| Structured application logs | Implemented | JSON lines for the `eternal-realms` logger at `ER_LOG_LEVEL` |
| Auth failure logging | Implemented | Failed logins and rate-limit hits log client IP (no email) |
| Access logs | Partial | Uvicorn access logs are plain text, not JSON |
| Correlation/request IDs | Missing | No request ID propagation |
| Metrics | Implemented | `/internal/metrics`: counts, lease, pool size/waiters/errors (service token required) |
| Alert delivery | Missing | No integration; thresholds are documented in `ops/RUNBOOK.md` |

## Dependency and build hygiene

| Control | Status | Detail |
|---|---|---|
| Pinned dependencies | Implemented | `requirements.txt` pins every package |
| Dependency vulnerability scanning | Missing | No CI, Dependabot/Renovate or `pip-audit` job |
| Container user | Implemented | Dockerfile runs as uid 10001, `no-new-privileges` on services |
| Container health checks | Implemented | API healthcheck hits `/health`; Postgres uses `pg_isready` |
| Secret management | Partial | Secrets via compose `.env`; no rotation automation or secret manager integration |

## Priority follow-ups

1. Split the database owner from the runtime role and grant only the tables and
   functions the API needs.
2. Put the stack behind a TLS proxy with HSTS and set restrictive
   `ER_ALLOWED_HOSTS`/`ER_CORS_ORIGINS`; set `ER_DISABLE_DOCS=1`.
3. Add registration throttling and a request-body limit at the proxy.
4. Decide the concurrent-session policy. If a cap is wanted, revoke older
   sessions inside `issue_session()` so accounts cannot lock themselves out.
5. Add WAL archiving for point-in-time recovery if dump-level RPO is too coarse.
6. Add CI dependency scanning and image scanning.
