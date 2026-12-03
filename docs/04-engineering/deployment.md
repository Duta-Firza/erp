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
  - `APP_ORIGIN`: the web origin, for example `https://erp.example.com`. Email links and the bucket
    CORS rule are built from it;
  - `TRUST_PROXY`: Caddy's network CIDR or hop count;
  - email (PLT-03): `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `MAIL_FROM`, and `SMTP_USER` with
    `SMTP_PASSWORD` (both or neither);
  - object storage (PLT-02): `S3_ENDPOINT`, `S3_REGION`, `S3_BUCKET`, `S3_ACCESS_KEY_ID`,
    `S3_SECRET_ACCESS_KEY`, `S3_FORCE_PATH_STYLE`.
- `S3_ENDPOINT` must be reachable from **browsers**, because presigned upload and download URLs point
  at it. If the API can reach storage only on an internal hostname, a separate public endpoint for
  presigning is needed (decided in OPS-01).
- Leave `COOKIE_SECURE` unset (it defaults to `true`, and `false` is refused in production).
- Reverse geocoding (ATT-05, [ADR 0012](../adr/0012-reverse-geocoding-provider.md)):
  - `GEOCODER_PROVIDER=geoapify` with `GEOCODER_API_KEY` in production;
  - `GEOCODER_URL` only for a self-hosted Nominatim;
  - `GEOCODER_RATE_PER_SECOND`, default 2.
  
  Without a provider (`none`, the development default), addresses stay empty.
- Web Push (PLT-04, [ADR 0013](../adr/0013-web-push-notifications.md)):
  - `WEB_PUSH_VAPID_PUBLIC_KEY` and `WEB_PUSH_VAPID_PRIVATE_KEY` (a secret). Generate a pair with
    `node dist/cli/main.js push:vapid-keys`. Keep the pair stable: a new pair makes every browser
    subscribe again;
  - `WEB_PUSH_SUBJECT`, which defaults to the `MAIL_FROM` address;
  - `WEB_PUSH_ALLOWED_HOSTS`, the push service hosts the worker may call.

  Without keys, push is off and the app hides it. Development runs without keys, and throwaway keys are
  never committed.
- Optional tuning: `SESSION_IDLE_DAYS`, `SESSION_MAX_DAYS`, `LOGIN_*`.
- **Always run the worker.** It sends every email and push and runs the scheduled jobs: session purge,
  password reset requests, token purge, invitation expiry, employment closing, file cleanup, the
  attendance jobs, the notification purge, approval reminders, and leave accrual and reconciliation.
- On every deploy, after migrations: `node dist/cli/main.js storage:setup` (idempotent; applies the
  bucket CORS rule for `APP_ORIGIN`).
- First install, after migrations:
  `printf '%s\n' "$PW" | node dist/cli/main.js bootstrap --email … --name "…" --password-stdin`.
- Check email delivery with `node dist/cli/main.js email:test --to <address>`.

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
