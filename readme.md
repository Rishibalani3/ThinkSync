# ThinkSync — The Intelligent Collaboration Stack

> Where AI meets real-time intelligence. Built for scale, speed, and smart thinking.

---

## Overview

**ThinkSync** is a full-stack AI-driven ecosystem designed for seamless interaction between users, data, and machine intelligence.

It is composed of three core layers:

| Module | Description | Tech Stack |
| :--- | :--- | :--- |
| **thinkSyncAI** | Flask-based AI recommendation and moderation server | Python · Flask · scikit-learn · pandas |
| **thinkSyncBE** | Core backend APIs, real-time messaging, and admin services | Node.js · Express · Prisma ORM · Socket.IO |
| **thinkSyncFE** | Frontend client for the ThinkSync ecosystem | React · Vite · TailwindCSS · Framer Motion |

---

## Architecture

```text
                         ┌──────────────────┐
                         │  thinkSyncFE     │
                         │ (React Frontend) │
                         └───────▲──────────┘
                                 │ REST / WS
                                 ▼
                       ┌─────────────────────┐
                       │  thinkSyncBE        │
                       │ (Express Backend)   │
                       │   - Auth API        │
                       │   - User / Post API │
                       │   - Moderation AI   │
                       └────────▲────────────┘
                                │ REST
                                ▼
                       ┌─────────────────────┐
                       │  thinkSyncAI        │
                       │ (Flask Engine)      │
                       │   - AI Processing   │
                       │   - Text Analysis   │
                       │   - Content Filter  │
                       └────────▲────────────┘
                                │
                                ▼
                        ┌──────────────┐
                        │ PostgreSQL   │
                        │ (via Prisma) │
                        └──────────────┘
```

---

## Running the Entire Project (Centralized Dockerfile)

ThinkSync includes a root-level **centralized [`Dockerfile`](./Dockerfile)** that packages and runs the **entire stack in a single container** instead of separate service containers:

- **thinkSyncFE** — React + Vite production bundle served via `vite preview` on port `5173`
- **thinkSyncBE** — Node.js + Express + Socket.IO + Prisma API on port `3000`
- **thinkSyncAI** — Python + Flask AI recommendation and moderation engine on port `5001`
- **PostgreSQL** — Embedded database started automatically when `DATABASE_URL` is not provided (or connect to an external PostgreSQL database by passing `DATABASE_URL`)

Supporting file:

- [`.dockerignore`](./.dockerignore) — Excludes `node_modules`, `venv`, `.env` files, and build artifacts from the Docker build context

> No separate `nginx.conf` or `start.sh` is needed. All services are built and launched directly from the single root [`Dockerfile`](./Dockerfile).

### 1. Build the Image

From the repository root:

```bash
docker build -t thinksync .
```

To customize frontend API URLs at build time (embedded into the Vite bundle):

```bash
docker build \
  --build-arg VITE_BACKEND_URL=http://localhost:3000 \
  --build-arg VITE_SOCKET_URL=http://localhost:3000 \
  --build-arg VITE_FRONTEND_URL=http://localhost:5173 \
  -t thinksync .
```

### 2. Run the Container

#### Option A: Self-contained (embedded PostgreSQL)

No external database required. Starts PostgreSQL, runs Prisma migrations, and boots all three services:

```bash
docker run --name thinksync \
  -p 5173:5173 \
  -p 3000:3000 \
  -p 5001:5001 \
  -v thinksync_pgdata:/var/lib/postgresql \
  thinksync
```

#### Option B: External PostgreSQL database

Pass your `DATABASE_URL` to skip the embedded PostgreSQL instance:

```bash
docker run --name thinksync \
  -p 5173:5173 \
  -p 3000:3000 \
  -p 5001:5001 \
  -e DATABASE_URL="postgresql://user:password@host:5432/dbname" \
  -e SESSION_SECRET="your-secret" \
  -e CORS_ORIGIN="http://localhost:5173" \
  thinksync
```

#### Option C: Environment file (OAuth, Cloudinary, SMTP, etc.)

```bash
docker run --name thinksync \
  -p 5173:5173 \
  -p 3000:3000 \
  -p 5001:5001 \
  --env-file .env.docker \
  thinksync
```

> **Note:** For local HTTP usage (`http://localhost:5173`), keep `NODE_ENV=development` (the container default). Setting `NODE_ENV=production` enables `secure: true` and the `.thinksync.me` session cookie domain plus SSL in `pgPool`, which is intended for the deployed HTTPS domain.

### 3. Access the Running Stack

| Service | URL | Health Check |
| :--- | :--- | :--- |
| **Frontend (UI)** | `http://localhost:5173` | `http://localhost:5173/` |
| **Backend (API)** | `http://localhost:3000` | `http://localhost:3000/health` |
| **AI Engine** | `http://localhost:5001` | `http://localhost:5001/health` |

### Useful Container Commands

```bash
# Run in detached (background) mode
docker run -d --name thinksync -p 5173:5173 -p 3000:3000 -p 5001:5001 thinksync

# View logs from all services
docker logs -f thinksync

# Stop and remove the container
docker stop thinksync && docker rm thinksync
```

### Centralized Container Environment Variables

| Variable | Default | Description |
| :--- | :--- | :--- |
| `DATABASE_URL` | *(empty — uses embedded PostgreSQL)* | External PostgreSQL connection string |
| `POSTGRES_USER` | `postgres` | Embedded PostgreSQL username |
| `POSTGRES_PASSWORD` | `password123` | Embedded PostgreSQL password |
| `POSTGRES_DB` | `thinksync` | Embedded PostgreSQL database name |
| `SKIP_MIGRATIONS` | `false` | Set `true` to skip `npx prisma migrate deploy` |
| `PORT` | `3000` | Backend Express + Socket.IO port |
| `FLASK_PORT` | `5001` | AI Engine Flask port |
| `AI_SERVICE_URL` | `http://127.0.0.1:5001` | Internal URL used by backend to call AI Engine |
| `CORS_ORIGIN` | `http://localhost:5173` | Allowed CORS origin for API and Socket.IO |
| `NODE_ENV` | `development` | Runtime mode (controls cookie flags and PG SSL) |
| `SESSION_SECRET` | `thinksync-local-dev-secret-change-me` | Express session signing secret |

---

## Local Development Setup (Without Centralized Container)

### Database Setup (via Docker Compose)

ThinkSync uses **PostgreSQL** with **Prisma ORM**.

```yaml
version: "3.8"
services:
  db:
    image: postgres:latest
    container_name: prisma-db
    restart: always
    environment:
      POSTGRES_USER: <your_user>
      POSTGRES_PASSWORD: <your_password>
      POSTGRES_DB: <your_database>
    ports:
      - "5432:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data

volumes:
  postgres_data:
```

Start the database and run Prisma migrations:

```bash
docker compose up -d
cd thinkSyncBE
npx prisma migrate dev
```

### Start Services Individually

```bash
# 1. Clone the repository
git clone https://github.com/<your-username>/thinksync.git
cd thinksync

# 2. Start PostgreSQL container
docker compose up -d

# 3. Start backend
cd thinkSyncBE
npm install
npm run dev

# 4. Start AI engine
cd ../thinkSyncAI
pip install -r requirements.txt
python app.py

# 5. Start frontend
cd ../thinkSyncFE
npm install
npm run dev
```

---

## Modules

### thinkSyncAI

AI-powered engine built with Flask. Handles:

- Content moderation
- Topic, user, and post recommendations
- Text analysis and personalized feed scoring

### thinkSyncBE

Node.js and Express backend powering ThinkSync's data flow and APIs:

- RESTful API endpoints and real-time Socket.IO events
- Prisma ORM with PostgreSQL
- Admin tools and analytics
- Session-based and OAuth authentication

### thinkSyncFE

React-based web client for the ThinkSync ecosystem:

- Real-time updates via Socket.IO
- Responsive dashboards and PWA support

---

## Tech Stack

| Category | Tools |
| :--- | :--- |
| **Frontend** | React · TailwindCSS · Vite · Framer Motion |
| **Backend** | Node.js · Express · Prisma ORM · Socket.IO |
| **AI Engine** | Python · Flask · scikit-learn · pandas |
| **Database** | PostgreSQL |
| **DevOps** | Docker |
| **Security** | Session Auth · Rate Limiting · Input Validation |

---

## Environment Variables (Local Development)

Each module uses its own `.env` file.

### thinkSyncBE

```env
DATABASE_URL=
SESSION_SECRET=
GOOGLE_CLIENT_ID=
GOOGLE_CLIENT_SECRET=
PORT=
CLOUDINARY_CLOUD_NAME=
CLOUDINARY_API_KEY=
CLOUDINARY_API_SECRET=

SMTP_EMAIL=
SMTP_PASSWORD=

AI_SERVICE_URL=
```

### thinkSyncAI

```env
DATABASE_URL=
FLASK_PORT=
FLASK_DEBUG=
```

### thinkSyncFE

```env
VITE_BACKEND_URL=
VITE_SOCKET_URL=
VITE_FRONTEND_URL=
```

---

## Roadmap

- [x] Enhanced AI moderation system
- [x] Advanced analytics
- [x] Real-time stats for posts
- [ ] AI feed synchronization
- [ ] Collaborative boards
- [ ] Multi-user sync layer

---

## Contributing

Contributions are welcome. Fork the repository, create a feature branch, and submit a pull request:

```bash
git checkout -b feature/your-feature
git commit -m "Add your feature"
git push origin feature/your-feature
```

---

## Authors

Built by [Akshay Komale](https://github.com/akshay08k) and [Rishi Balani](https://github.com/rishibalani3).
