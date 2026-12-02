#!/bin/sh
# One-shot PostgreSQL logical backup with checksum, verification and retention.
# deploy/docker-compose.yml calls this on a loop; it can also be run manually
# with: docker compose run --rm backup sh /backup_script.sh
set -eu

umask 077

RETENTION_DAYS="${ER_BACKUP_RETENTION_DAYS:-14}"
BACKUP_DIR="${ER_BACKUP_DIR:-/backups}"
POSTGRES_HOST="${ER_POSTGRES_HOST:-postgres}"
POSTGRES_USER="${POSTGRES_USER:-er_service}"
POSTGRES_DB="${POSTGRES_DB:-eternalrealms}"
S3_BUCKET="${ER_BACKUP_S3_BUCKET:-}"
S3_ENDPOINT="${ER_BACKUP_S3_ENDPOINT:-}"
S3_ACCESS_KEY="${ER_BACKUP_S3_ACCESS_KEY:-}"
S3_SECRET_KEY="${ER_BACKUP_S3_SECRET_KEY:-}"

if [ -z "${PGPASSWORD:-}" ] && [ -n "${ER_POSTGRES_PASSWORD:-}" ]; then
    PGPASSWORD="${ER_POSTGRES_PASSWORD}"
    export PGPASSWORD
fi

log() {
    echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] $1"
}

mkdir -p "$BACKUP_DIR"

STAMP=$(date -u +%Y%m%dT%H%M%SZ)
BACKUP_FILE="${BACKUP_DIR}/elyndor_${STAMP}.dump"
PARTIAL_FILE="${BACKUP_FILE}.partial"
CHECKSUM_FILE="${BACKUP_FILE}.sha256"

cleanup_partial() {
    rm -f "${PARTIAL_FILE}" "${CHECKSUM_FILE}"
}
trap cleanup_partial EXIT

log "starting backup -> ${BACKUP_FILE}"

# Custom format (-Fc) is a single file, so --jobs does not apply.
if ! pg_dump \
    -h "${POSTGRES_HOST}" \
    -U "${POSTGRES_USER}" \
    -d "${POSTGRES_DB}" \
    -Fc \
    -f "${PARTIAL_FILE}" \
    --no-owner \
    --no-privileges; then
    log "ERROR: pg_dump failed"
    exit 1
fi

log "verifying archive readability"
if ! pg_restore -l "${PARTIAL_FILE}" > /dev/null 2>&1; then
    log "ERROR: backup verification failed"
    exit 1
fi

mv "${PARTIAL_FILE}" "${BACKUP_FILE}"
sha256sum "${BACKUP_FILE}" > "${CHECKSUM_FILE}"
trap - EXIT

BACKUP_SIZE=$(stat -c%s "${BACKUP_FILE}" 2>/dev/null || wc -c < "${BACKUP_FILE}")
log "backup complete: ${BACKUP_SIZE} bytes"

if [ -n "${S3_BUCKET}" ] && [ -n "${S3_ENDPOINT}" ]; then
    if command -v aws > /dev/null 2>&1; then
        log "uploading to s3://${S3_BUCKET}/elyndor/"
        if AWS_ACCESS_KEY_ID="${S3_ACCESS_KEY}" \
            AWS_SECRET_ACCESS_KEY="${S3_SECRET_KEY}" \
            aws s3 cp "${BACKUP_FILE}" "s3://${S3_BUCKET}/elyndor/${STAMP}.dump" \
                --endpoint-url "${S3_ENDPOINT}" --storage-class STANDARD_IA; then
            AWS_ACCESS_KEY_ID="${S3_ACCESS_KEY}" \
                AWS_SECRET_ACCESS_KEY="${S3_SECRET_KEY}" \
                aws s3 cp "${CHECKSUM_FILE}" "s3://${S3_BUCKET}/elyndor/${STAMP}.dump.sha256" \
                    --endpoint-url "${S3_ENDPOINT}" || log "WARNING: checksum upload failed"
        else
            log "WARNING: dump upload failed; keeping local copy"
        fi
    else
        # postgres:16-alpine has no aws CLI. Build a derived image or mount one.
        log "WARNING: aws CLI not available; skipping S3 upload"
    fi
fi

log "removing backups older than ${RETENTION_DAYS} days"
find "${BACKUP_DIR}" -type f -name "elyndor_*.dump" -mtime "+${RETENTION_DAYS}" -delete
find "${BACKUP_DIR}" -type f -name "elyndor_*.dump.sha256" -mtime "+${RETENTION_DAYS}" -delete

log "backup finished"
