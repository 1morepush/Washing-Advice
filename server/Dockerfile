# Multi-stage, non-root image for the Washing Advice perception-layer server.
# Build from the repo root with:
#   docker build -f server/Dockerfile -t washing-advice-server server
# Or simply:
#   docker compose up --build

FROM python:3.11-slim AS builder

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never

COPY --from=ghcr.io/astral-sh/uv:0.14 /uv /usr/local/bin/uv

WORKDIR /src

# Install locked runtime dependencies first so code edits reuse this layer.
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project

# Copy the application (including bundled u2netp cutout weights) and install it.
COPY app ./app
RUN uv sync --frozen --no-dev --no-editable


FROM python:3.11-slim AS runtime

# RATE_LIMIT_TRUST_FORWARDED_FOR is off here, unlike the server's own default,
# which suits Render's proxy. Facing a network directly, that header is whatever
# the caller writes, and believing it would let anyone dodge the request limit.
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PATH="/src/.venv/bin:$PATH" \
    SYNC_DB_PATH=/data/sync.db \
    RATE_LIMIT_TRUST_FORWARDED_FOR=false \
    PORT=8000

# Create a dedicated non-root user and writable directory for sync SQLite data.
RUN groupadd --gid 10001 appuser \
    && useradd --uid 10001 --gid appuser --home-dir /nonexistent --shell /usr/sbin/nologin appuser \
    && mkdir -p /data \
    && chown appuser:appuser /data

WORKDIR /app

COPY --from=builder --chown=appuser:appuser /src/.venv /src/.venv

USER appuser

VOLUME ["/data"]
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD ["python", "-c", "import os, urllib.request; urllib.request.urlopen(f'http://127.0.0.1:{os.environ.get(\"PORT\", \"8000\")}/v1/health', timeout=3)"]

CMD ["sh", "-c", "exec uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}"]
