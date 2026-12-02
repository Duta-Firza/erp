# Deployment

Decision: [ADR 0006](../adr/0006-vps-docker-compose-hosting.md). Status: **planned**. Implemented in
OPS-01 (staging), OPS-02 (production) and OPS-03 (backups).

## Topology (one VPS)

```
VPS
├── caddy            # TLS, static erp-web build, reverse proxy /api → api
├── api              # erp-api in HTTP mode
├── worker           # erp-api in worker mode (BullMQ)
├── postgres         # PostgreSQL 18, volume-backed
├── redis            # BullMQ + cache
└── garage           # S3-compatible object storage, or an external store such as R2 (ADR 0008)
```

Staging and production run as **separate compose projects**, with separate databases, buckets and
secrets, on the same VPS at first and on separate VPSes later if needed.

## Delivery pipeline

1. A PR is merged to `main` in a submodule.
2. GitHub Actions builds and tests, then pushes images to GHCR (`ghcr.io/duta-firza/erp-api`,
   `erp-web`). The tag is the commit SHA.
3. The pipeline deploys to staging automatically: SSH to the VPS, run `docker compose pull`, run
   migrations as `erp_owner`, then `docker compose up -d`.
4. Production is promoted manually (a workflow dispatch with an approval) and uses the same image tag.
5. Rollback means redeploying the previous tag. Migrations must be backward-compatible with the previous
   release.

## API configuration and first install

- Required:
  - `APP_ORIGIN`: the web origin, for example `https://erp.example.com`;
  - `TRUST_PROXY`: Caddy's network CIDR or hop count.
- Leave `COOKIE_SECURE` unset (it defaults to `true`, and `false` is refused in production).
- Optional tuning: `SESSION_IDLE_DAYS`, `SESSION_MAX_DAYS`, `LOGIN_*`.
- Always run the worker. It runs the daily session purge, and future jobs depend on it too.
- First install, after migrations:
  `printf '%s\n' "$PW" | node dist/cli/main.js bootstrap --email … --name "…" --password-stdin`.

## Serving the web app

- Serve `index.html` and `sw.js` with `Cache-Control: no-cache`, and `/assets/*` as immutable.
- The SPA fallback serves `index.html` for unknown paths, except `/api/*`.
- Production builds must not set `VITE_ENABLE_SHOWCASE` (the dev component gallery).
- Set Fastify `trustProxy` for the API behind Caddy, so logs and audit entries record the client IP.
- The container healthcheck uses `/api/health`, and readiness uses `/api/health/ready`. Migrations run
  with `node dist/db/migrate.js` as `erp_owner`.

## Backups (OPS-03)

- A nightly `pg_dump` (custom format) and an object-storage sync go to off-site storage, encrypted.
- Retention: 7 daily, 4 weekly and 6 monthly backups.
- A restore drill is documented and rehearsed before the pilot, and then quarterly.

## Open items

- Domain names for staging and production
- VPS provider and size
- SMTP provider
- Off-site backup destination
- Object storage for staging and production: Garage on the VPS or a managed store such as Cloudflare
  R2 ([ADR 0008](../adr/0008-garage-object-storage.md))
