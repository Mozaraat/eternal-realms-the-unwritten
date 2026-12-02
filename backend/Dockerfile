FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PYTHONHASHSEED=0 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /srv/eternal-realms

RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd -r eternalrealms \
    && useradd -r -g eternalrealms -u 10001 eternalrealms

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app ./app
COPY ops ./ops

RUN chown -R eternalrealms:eternalrealms /srv/eternal-realms

USER eternalrealms:eternalrealms

EXPOSE 8080

# Each worker opens its own pool, so ER_WORKERS * ER_DB_POOL_MAX must stay
# below PostgreSQL max_connections.
ENV ER_WORKERS=2

HEALTHCHECK --interval=30s --timeout=15s --start-period=15s --retries=5 \
    CMD curl -f http://localhost:8080/health || exit 1

CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port 8080 --workers ${ER_WORKERS} --timeout-graceful-shutdown 30 --access-log"]
