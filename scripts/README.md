# Scripts

Interactive TUI shell scripts for spinning up development infrastructure and scaffolding projects.

---

## Table of Contents

- [create-redis.sh](#create-redissh)
- [create-express.sh](#create-expresssh)

---

## create-redis.sh

An interactive TUI that spins up a production-grade Redis container in Docker. It walks you through every setting step by step, validates your choices, pulls the image, starts the container, runs a health check, and prints the final connection URL.

### Requirements

- Docker installed and daemon running
- `bash` 4+

### Usage

```bash
bash create-redis.sh
```

### Interactive Prompts

#### Container Configuration

| Prompt | Default | Description |
|--------|---------|-------------|
| Container name | `redis-<timestamp>` | Name for the Docker container. Spaces are replaced with `-`. If a container with this name already exists, you are asked whether to remove and recreate it. |

#### Redis Image Tag

Choose the Redis version to run:

| Option | Tag | Notes |
|--------|-----|-------|
| 7.4 (latest stable) | `redis:7.4` | Recommended for new projects |
| 7.2 (LTS) | `redis:7.2` | Long-term support release |
| 6.2 (legacy) | `redis:6.2` | Older environments / compatibility |
| Custom tag | any | Enter any valid Docker Hub tag (e.g. `7.4-alpine`) |

#### Network & Port

| Prompt | Default | Description |
|--------|---------|-------------|
| Host port | `6379` | Port on your machine that maps to Redis's internal port 6379. Validated to be 1–65535. A warning is shown if the port is already in use. |

**Network mode:**

| Option | Description |
|--------|-------------|
| `bridge` (default) | Isolated bridge network — standard Docker networking |
| `host` | Container shares the host's network stack. Port mapping is skipped; Redis listens directly on the host. |
| `custom network` | Attach to a named Docker network. Lists existing custom networks and creates the network if it does not exist yet. |

#### Authentication

| Prompt | Default | Description |
|--------|---------|-------------|
| Set a Redis password? | No | If yes, you enter and confirm a password that is passed as `--requirepass` to `redis-server`. The password is hidden during input. |

#### Persistence

| Option | Redis flags set | Description |
|--------|----------------|-------------|
| None (ephemeral) | `--save ""` | Data is lost when the container stops. Good for caching or dev. |
| RDB snapshots | `--save 900 1 --save 300 10 --save 60 10000` | Periodic point-in-time snapshots to disk. |
| AOF (append-only log) | `--appendonly yes --appendfsync everysec` | Logs every write operation. More durable than RDB but slightly slower. |
| RDB + AOF | Both sets above | Maximum durability. Recommended for production. |

If persistence is enabled you are also asked whether to mount a host directory for data:

| Prompt | Default | Description |
|--------|---------|-------------|
| Mount a host directory? | Yes | Binds a local path to `/data` inside the container so data survives container deletion. |
| Host data directory | `~/.local/share/redis/<name>` | Path is created automatically if it does not exist. |

#### Resource Limits

| Prompt | Default | Description |
|--------|---------|-------------|
| Set a memory limit? | No | If yes, pass a value like `256m` or `1g`. Sets both `--memory` and `--memory-swap` on the container. |

#### Eviction Policy

Only asked if you enabled a memory limit. Controls what Redis does when it runs out of memory:

| Option | Policy flag | Description |
|--------|------------|-------------|
| noeviction | `noeviction` | Returns errors when memory is full. No keys are deleted. |
| allkeys-lru | `allkeys-lru` | Evicts any key using Least Recently Used algorithm. |
| volatile-lru | `volatile-lru` | Evicts only keys with a TTL set, using LRU. |
| allkeys-lfu | `allkeys-lfu` | Evicts any key using Least Frequently Used algorithm. |
| allkeys-random | `allkeys-random` | Evicts a random key from all keys. |
| volatile-ttl | `volatile-ttl` | Evicts the key with the nearest expiry time first. |

#### Restart Policy

Determines what Docker does if the container stops:

| Option | Flag | Description |
|--------|------|-------------|
| no | `--restart no` | Never automatically restart the container. |
| always | `--restart always` | Always restart, including after a system reboot. |
| unless-stopped | `--restart unless-stopped` | Restart unless you manually stopped the container. Recommended for dev servers. |
| on-failure | `--restart on-failure` | Restart only when the container exits with a non-zero code. |

#### Advanced Options

| Prompt | Default | Flag added | Description |
|--------|---------|-----------|-------------|
| Disable protected-mode? | No | `--protected-mode no` | Required when accessing Redis from outside localhost (e.g. from another container on a custom network). |
| Enable slow-log? | No | `--slowlog-log-slower-than 10000` | Logs any command that takes longer than 10 ms. Useful for performance debugging. |

### After Launch

The script:
1. Pulls the image (with a spinner)
2. Starts the container in detached mode
3. Polls `redis-cli PING` up to 30 times (0.5 s apart) until it gets `PONG`
4. Prints the full connection URL, container ID, and useful management commands
5. Optionally copies the connection URL to your clipboard (`wl-copy`, `xclip`, or `xsel`)

### Example Connection URL

```
redis://:mypassword@127.0.0.1:6379/0   # with password
redis://127.0.0.1:6379/0               # without password
```

### Useful Commands After Setup

```bash
docker logs -f <container-name>
docker exec -it <container-name> redis-cli
docker stop <container-name>
docker rm   <container-name>
```

---

## create-express.sh

An interactive scaffolder that generates a complete, production-ready Express.js project with your chosen stack. It installs all dependencies, generates boilerplate files, sets up tooling, and optionally initialises a git repository.

### Requirements

- Node.js 18+
- Git
- At least one of: `npm`, `pnpm`, `yarn`, `bun`
- (Optional) [`gum`](https://github.com/charmbracelet/gum) — enables a richer TUI. Falls back to plain prompts automatically.
- `python3` — used internally to generate JSON files.

### Usage

```bash
# Fully interactive
bash create-express.sh

# Pass project name as an argument (skips the name prompt)
bash create-express.sh my-api
```

The script creates a new directory named after your project in the **current working directory**.

### Interactive Prompts

#### Project Name

| Prompt | Default | Description |
|--------|---------|-------------|
| Project name | `my-express-app` | Must match `[a-zA-Z0-9._-]+`. The directory must not already exist. Can also be supplied as the first CLI argument. |

#### Package Manager

Detected automatically. Only managers that are installed on your system appear as choices:

| Option | Description |
|--------|-------------|
| `npm` | Node's built-in package manager |
| `pnpm` | Fast, disk-efficient alternative |
| `yarn` | Facebook's package manager |
| `bun` | All-in-one JS runtime and package manager |

#### Language

| Option | Description |
|--------|-------------|
| TypeScript | Full TypeScript setup with `tsconfig.json`, path aliases, `tsx` dev runner, and `tsc` build. |
| JavaScript | Plain JS with `node --watch` dev runner. No compilation step. |

#### Database

| Option | Description |
|--------|-------------|
| PostgreSQL | Relational — connection via `DATABASE_URL` |
| MongoDB | Document store — connection via `DATABASE_URL` or `MONGODB_URI` |
| MySQL | Relational — connection via `DATABASE_URL` |
| SQLite | File-based relational — good for local dev or embedded use |
| None | No database wired up |

#### ORM / ODM

Shown based on the database you selected:

**For PostgreSQL / MySQL / SQLite:**

| Option | Description |
|--------|-------------|
| Prisma | Schema-first ORM with migration tooling. Generates a `prisma/schema.prisma` and `src/db/index` client wrapper. Adds `db:generate`, `db:migrate`, `db:push`, `db:studio` npm scripts. |
| Drizzle ORM | Lightweight, type-safe ORM. Generates `drizzle.config.ts`, `src/db/schema.ts`, and a `src/db/index` connection. Adds `db:generate`, `db:migrate`, `db:push` scripts. |
| TypeORM | Decorator-based ORM with `reflect-metadata`. |
| Sequelize | Promise-based ORM, works with multiple dialects. |
| None | No ORM configured. |

**For MongoDB:**

| Option | Description |
|--------|-------------|
| Mongoose | Schema-based ODM. Generates `src/db/connection` with `connectDB()`. |
| Prisma Mongo | Prisma with the MongoDB connector. |
| Native Driver | Official MongoDB Node.js driver without an ODM layer. |

#### Features (multi-select)

You may select any combination. Each item is independent:

| Feature | Packages installed | What gets generated |
|---------|-------------------|---------------------|
| **JWT Auth** | `jsonwebtoken`, `bcryptjs` (+ `@types` in TS) | `src/utils/jwt` (sign/verify helpers), `src/middlewares/auth` (`authenticate` + `authorize` middleware) |
| **RBAC** | — | Enables role checks inside the `authorize` middleware |
| **Redis** | `redis` | `src/lib/redis` client, `REDIS_URL` env var, auto-connect in `server` entry point |
| **Docker** | — | Multi-stage `Dockerfile`, `docker-compose.yml` (with DB and Redis services if selected), `.dockerignore` |
| **Swagger** | `swagger-jsdoc`, `swagger-ui-express` (+ `@types`) | `src/docs/swagger` setup, mounted at `/api-docs` |
| **Rate Limiting** | `express-rate-limit` | `src/middlewares/rateLimiter` — 100 req / 15 min window, applied globally |
| **Helmet** | `helmet` | Applied in `app` setup as first middleware |
| **CORS** | `cors` (+ `@types/cors`) | Applied in `app` setup, reads `CORS_ORIGIN` env var |
| **Winston Logging** | `winston` | `src/lib/logger` — console + file transports, JSON in prod / pretty-print in dev |
| **Pino Logging** | `pino`, `pino-pretty` | `src/lib/logger` — fast structured logger, pretty output in dev |
| **Zod** | `zod` | Validation schemas. If combined with **Env Validation**, generates a strict `src/config/env.ts` that validates all env vars at startup. |
| **Joi** | `joi` | Available for use in validators. |
| **Valibot** | `valibot` | Available for use in validators. |
| **Vitest** | `vitest`, `supertest`, `@vitest/coverage-v8` (+ `@types/supertest`) | `vitest.config`, a sample `src/tests/health.test` with a supertest assertion, and a `test` npm script |
| **Jest** | `jest`, `supertest` (`ts-jest`, `@types/jest` for TS) | `jest.config.js` and a `test` npm script |
| **ESLint** | `eslint` (+ `@typescript-eslint/*` for TS) | `eslint.config.js` (TS flat config) or `.eslintrc.json` (JS), `lint` npm script |
| **Prettier** | `prettier` | `.prettierrc` with opinionated defaults, `.prettierignore`, `format` npm script |
| **Husky** | `husky`, `lint-staged` | `.husky/pre-commit` hook that runs lint-staged (ESLint fix + Prettier write) on staged files |
| **GitHub Actions** | — | `.github/workflows/ci.yml` — runs install, lint, type-check, and tests on push/PR to `main` and `develop` |
| **Multer** | `multer` (+ `@types/multer`) | `src/middlewares/upload` — disk storage, 10 MB limit, image/PDF/DOCX filter, files land in `src/uploads/` |
| **Socket.IO** | `socket.io` | `src/sockets/index` with `initSocket(httpServer)` setup, CORS configured |
| **Bull Queue** | `bull` (+ `@types/bull`) | `src/jobs/index` — an `emailQueue` example with a processor, and an `addEmailJob` helper |
| **Nodemailer** | `nodemailer` (+ `@types/nodemailer`) | `src/lib/email` — `sendEmail(to, subject, html)` using SMTP transport, reads `SMTP_*` env vars |
| **Env Validation** | — | Requires **Zod** to be selected. Generates a Zod-validated `src/config/env.ts` that exits at startup if required env vars are missing or wrong. |

#### Architecture

| Prompt | Description |
|--------|-------------|
| Use modular architecture? | Creates `src/modules/user/` and `src/modules/auth/` with separate types, schema, service, controller, and route files per feature instead of flat `controllers/`, `services/` directories. |

### Generated Project Structure

```
<project-name>/
├── src/
│   ├── config/          # env config (with optional Zod validation)
│   ├── controllers/     # route handler functions
│   ├── services/        # business logic
│   ├── repositories/    # data access layer
│   ├── routes/          # Express routers (index + health built-in)
│   ├── middlewares/     # errorHandler, notFound, rateLimiter, auth, upload
│   ├── validators/      # request validation schemas
│   ├── utils/           # ApiError, ApiResponse, asyncHandler, jwt helpers
│   ├── lib/             # redis client, logger, email, socket.io
│   ├── db/              # ORM connection / schema / Prisma client
│   ├── types/           # TypeScript type definitions
│   ├── interfaces/      # TypeScript interfaces
│   ├── constants/
│   ├── tests/           # sample health check test
│   ├── modules/         # (modular arch only) feature modules
│   ├── sockets/         # (Socket.IO only)
│   ├── jobs/            # (Bull Queue only)
│   ├── docs/            # (Swagger only)
│   ├── uploads/         # (Multer only)
│   ├── app.ts/js        # Express app setup
│   └── server.ts/js     # entry point, starts HTTP server
├── prisma/              # (Prisma only) schema.prisma
├── drizzle/             # (Drizzle only) migrations
├── .github/workflows/   # (GitHub Actions only) ci.yml
├── .husky/              # (Husky only) pre-commit hook
├── logs/                # (Winston only) error.log, combined.log
├── .env                 # pre-filled with sane defaults
├── .env.example         # copy of .env for committing
├── .gitignore
├── package.json         # scripts, deps
├── tsconfig.json        # (TypeScript only) with path aliases
├── Dockerfile           # (Docker only) multi-stage
├── docker-compose.yml   # (Docker only)
├── eslint.config.js     # (ESLint + TS) or .eslintrc.json (ESLint + JS)
├── .prettierrc          # (Prettier only)
├── vitest.config.ts/js  # (Vitest only)
├── jest.config.js       # (Jest only)
└── README.md            # generated project README
```

### Available npm Scripts

| Script | Command | When present |
|--------|---------|-------------|
| `dev` | `tsx watch src/server.ts` / `node --watch src/server.js` | Always |
| `build` | `tsc` | TypeScript only |
| `start` | `node dist/server.js` / `node src/server.js` | Always |
| `lint` | `eslint src` | ESLint selected |
| `format` | `prettier --write src` | Prettier selected |
| `test` | `vitest` or `jest` | Vitest or Jest selected |
| `db:generate` | `prisma generate` / `drizzle-kit generate` | Prisma or Drizzle |
| `db:migrate` | `prisma migrate dev` / `drizzle-kit migrate` | Prisma or Drizzle |
| `db:push` | `prisma db push` / `drizzle-kit push` | Prisma or Drizzle |
| `db:studio` | `prisma studio` | Prisma only |

### Environment Variables

The generated `.env` is pre-filled based on your choices:

| Variable | Default | Used when |
|----------|---------|-----------|
| `NODE_ENV` | `development` | Always |
| `PORT` | `3000` | Always |
| `DATABASE_URL` | dialect-specific URL | Database selected |
| `JWT_SECRET` | placeholder string | JWT Auth selected |
| `JWT_EXPIRES_IN` | `7d` | JWT Auth selected |
| `REDIS_URL` | `redis://localhost:6379` | Redis selected |
| `CORS_ORIGIN` | `http://localhost:3000` | CORS selected |
| `SMTP_HOST` | `smtp.ethereal.email` | Nodemailer selected |
| `SMTP_PORT` | `587` | Nodemailer selected |
| `SMTP_USER` | _(empty)_ | Nodemailer selected |
| `SMTP_PASS` | _(empty)_ | Nodemailer selected |
| `SMTP_FROM` | `"App" <noreply@app.com>` | Nodemailer selected |

### Built-in API Endpoints

Every generated project includes these out of the box:

| Method | Path | Description |
|--------|------|-------------|
| `GET` | `/api/health` | Returns `{ status: "ok", timestamp, uptime }` |
| `GET` | `/api-docs` | Swagger UI (Swagger feature only) |
