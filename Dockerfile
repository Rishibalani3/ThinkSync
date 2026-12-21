# ==============================================================================
# Stage 1: Build Frontend (thinkSyncFE - React + Vite)
# ==============================================================================
FROM node:20-slim AS frontend-builder

WORKDIR /app/thinkSyncFE

ARG VITE_BACKEND_URL=http://localhost:3000
ARG VITE_SOCKET_URL=http://localhost:3000
ARG VITE_FRONTEND_URL=http://localhost:5173

ENV VITE_BACKEND_URL=${VITE_BACKEND_URL} \
    VITE_SOCKET_URL=${VITE_SOCKET_URL} \
    VITE_FRONTEND_URL=${VITE_FRONTEND_URL}

COPY thinkSyncFE/package*.json ./
RUN npm ci

COPY thinkSyncFE/ ./
RUN npm run build

# ==============================================================================
# Stage 2: Centralized Single-Container Runtime (PostgreSQL + AI + BE + FE)
# ==============================================================================
FROM node:20-bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

# Install Python 3, PostgreSQL, and curl
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 \
    python3-pip \
    python3-venv \
    postgresql \
    postgresql-client \
    ca-certificates \
    curl \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Setup thinkSyncAI (Flask service inside isolated Python venv)
COPY thinkSyncAI/requirements.txt /app/thinkSyncAI/requirements.txt
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir --upgrade pip \
    && /opt/venv/bin/pip install --no-cache-dir -r /app/thinkSyncAI/requirements.txt
COPY thinkSyncAI/ /app/thinkSyncAI/

# Setup thinkSyncBE (Express + Socket.IO + Prisma)
COPY thinkSyncBE/package*.json /app/thinkSyncBE/
RUN cd /app/thinkSyncBE && npm ci
COPY thinkSyncBE/ /app/thinkSyncBE/
RUN cd /app/thinkSyncBE && npx prisma generate

# Setup thinkSyncFE (built bundle + Vite preview server)
COPY --from=frontend-builder /app/thinkSyncFE/package*.json /app/thinkSyncFE/
COPY --from=frontend-builder /app/thinkSyncFE/node_modules /app/thinkSyncFE/node_modules
COPY --from=frontend-builder /app/thinkSyncFE/dist /app/thinkSyncFE/dist
COPY --from=frontend-builder /app/thinkSyncFE/vite.config.js /app/thinkSyncFE/vite.config.js

# Default environment variables
ENV NODE_ENV=development \
    PORT=3000 \
    FLASK_PORT=5001 \
    FLASK_ENV=production \
    FLASK_DEBUG=False \
    AI_SERVICE_URL=http://127.0.0.1:5001 \
    CORS_ORIGIN=http://localhost:5173 \
    SESSION_SECRET=thinksync-local-dev-secret-change-me

# Exposed ports: Frontend (5173), Backend (3000), AI Engine (5001)
EXPOSE 5173 3000 5001

VOLUME ["/var/lib/postgresql"]

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD curl -sf http://127.0.0.1:5173/ >/dev/null \
     && curl -sf http://127.0.0.1:3000/health >/dev/null \
     && curl -sf http://127.0.0.1:5001/health >/dev/null || exit 1

# Single inline command to start PostgreSQL (if DATABASE_URL is unset),
# run Prisma migrations, and launch AI + Backend + Frontend together.
CMD ["bash", "-lc", "\
  set -euo pipefail; \
  if [ -z \"${DATABASE_URL:-}\" ]; then \
    PG_USER=\"${POSTGRES_USER:-postgres}\"; \
    PG_PASSWORD=\"${POSTGRES_PASSWORD:-password123}\"; \
    PG_DB=\"${POSTGRES_DB:-thinksync}\"; \
    service postgresql start; \
    until pg_isready -h 127.0.0.1 -p 5432 >/dev/null 2>&1; do sleep 1; done; \
    su - postgres -c \"psql -v ON_ERROR_STOP=1 -c \\\"ALTER USER ${PG_USER} WITH PASSWORD '${PG_PASSWORD}';\\\"\" >/dev/null; \
    if ! su - postgres -c \"psql -tAc \\\"SELECT 1 FROM pg_database WHERE datname='${PG_DB}'\\\"\" | grep -q 1; then \
      su - postgres -c \"createdb -O ${PG_USER} ${PG_DB}\"; \
    fi; \
    export DATABASE_URL=\"postgresql://${PG_USER}:${PG_PASSWORD}@127.0.0.1:5432/${PG_DB}\"; \
  fi; \
  if [ \"${SKIP_MIGRATIONS:-false}\" != \"true\" ]; then \
    (cd /app/thinkSyncBE && npx prisma migrate deploy); \
  fi; \
  trap 'kill 0 2>/dev/null || true; service postgresql stop >/dev/null 2>&1 || true; exit 0' SIGTERM SIGINT; \
  (cd /app/thinkSyncAI && exec /opt/venv/bin/python app.py) & \
  (cd /app/thinkSyncBE && exec node server.js) & \
  (cd /app/thinkSyncFE && exec npx vite preview --host 0.0.0.0 --port 5173) & \
  wait -n \
"]
