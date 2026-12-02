-- Elyndor production PostgreSQL tuning.
-- Run from /docker-entrypoint-initdb.d; the init server applies these to
-- postgresql.auto.conf, and the real server that starts afterwards picks them
-- up. On an existing cluster, execute this file manually and restart.
--
-- Sized for the compose limits (postgres 2 GB / 1 CPU). Raise shared_buffers,
-- work_mem and parallel workers together with the container limits.

ALTER SYSTEM SET shared_buffers = '256MB';
ALTER SYSTEM SET effective_cache_size = '1GB';
ALTER SYSTEM SET work_mem = '8MB';
ALTER SYSTEM SET maintenance_work_mem = '64MB';
ALTER SYSTEM SET random_page_cost = 1.1;          -- SSD/NVMe storage
ALTER SYSTEM SET effective_io_concurrency = 200;

ALTER SYSTEM SET max_worker_processes = 4;
ALTER SYSTEM SET max_parallel_workers = 4;
ALTER SYSTEM SET max_parallel_workers_per_gather = 2;
ALTER SYSTEM SET max_parallel_maintenance_workers = 2;

ALTER SYSTEM SET wal_compression = on;
ALTER SYSTEM SET track_io_timing = on;

ALTER SYSTEM SET autovacuum_naptime = '30s';
ALTER SYSTEM SET autovacuum_vacuum_scale_factor = 0.05;
ALTER SYSTEM SET autovacuum_analyze_scale_factor = 0.02;

-- Reap abandoned transactions. Kept global because it does not fire while a
-- statement (including pg_dump's COPY) is actively running.
ALTER SYSTEM SET idle_in_transaction_session_timeout = '300s';

-- statement_timeout / lock_timeout are intentionally NOT set globally: a 30 s
-- statement cap also kills pg_dump COPY streams and long bulk provisioning.
-- Apply them per role if you want them, e.g.
--   ALTER ROLE er_service SET statement_timeout = '60s';

SELECT pg_reload_conf();
