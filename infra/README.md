# Infrastructure

| File | Feature | Status | Contents |
|---|---|---|---|
| `docker-compose.dev.yml` | FND-04 | done | PostgreSQL 18, Redis, Garage (S3) and Mailpit for local development |
| `.env.example` | FND-04 | done | Optional overrides for the dev compose file (ports, local credentials) |
| `postgres/init/10-erp-roles.sh` | FND-04 | done | Creates the ERP database and the `erp_owner` and `erp_app` roles |
| `garage/garage.toml` | FND-04 | done | Single-node Garage configuration |
| `docker-compose.prod.yml` | OPS-01, OPS-02 | planned | Caddy, api, worker, PostgreSQL, Redis and object storage for staging and production |
| `caddy/Caddyfile` | OPS-01 | planned | TLS, static web build, `/api` reverse proxy, security headers |

## Local services

Start, stop and inspect them with `scripts/services.sh`:

```bash
scripts/services.sh up          # start, wait until healthy, apply the Garage key restriction
scripts/services.sh ps          # status
scripts/services.sh logs [svc]  # follow logs
scripts/services.sh psql [app|owner|superuser]
scripts/services.sh down        # stop, keep data
scripts/services.sh reset --yes # stop and delete all local data
```

`scripts/bootstrap.sh` runs `up` for you when Docker is running.

| Service | Image | Host address | Purpose |
|---|---|---|---|
| `postgres` | `postgres:18-alpine` | `localhost:5432` | Main database, server timezone UTC |
| `redis` | `redis:8-alpine` | `localhost:6379` | BullMQ queues and cache (`noeviction`, AOF on) |
| `garage` | `dxflrs/garage:v2.6.0` | `http://localhost:3900` | S3-compatible object storage ([ADR 0008](../docs/adr/0008-garage-object-storage.md)) |
| `mailpit` | `axllent/mailpit:v1` | SMTP `localhost:1025`, UI `http://localhost:8025` | Catches all outgoing email |

Every port binds to `127.0.0.1` only. If a port is already taken, copy `.env.example` to `.env` and
change it. Compose reads `infra/.env` automatically, and git ignores it.

## Connection settings for the apps

The apps define their own `.env.example` files (`erp-api/.env.example`, `erp-web/.env.example`).
`DATABASE_MIGRATION_URL` is read only by `pnpm db:migrate`, and the API and worker refuse a
`DATABASE_URL` that uses the migration role. With the defaults, the apps connect like this:

| Setting | Value |
|---|---|
| Runtime database URL (role `erp_app`) | `postgres://erp_app:erp_app_dev@localhost:5432/erp` |
| Migration database URL (role `erp_owner`) | `postgres://erp_owner:erp_owner_dev@localhost:5432/erp` |
| Redis URL | `redis://localhost:6379` |
| S3 endpoint and region | `http://localhost:3900`, region `garage`, path-style addressing |
| S3 bucket | `erp` |
| S3 access key ID | `GKfa16c1bbc3e36a07d0d21854` |
| S3 secret access key | `3caaf5eb469dd756e2e1934dda579a1642faf22834c0a595f9cd0a24c0307407` |
| SMTP | `localhost:1025`, no TLS, any username and password |

These credentials exist only on your machine. Never reuse them in staging or production.

## Database roles

`postgres/init/10-erp-roles.sh` runs once, when the PostgreSQL volume is first created. It sets up the
roles described in [multi-tenancy](../docs/01-architecture/multi-tenancy.md):

- `erp_owner` owns the `erp` database and the `public` schema, and runs migrations.
- `erp_app` is the runtime role. It is not a superuser, has no `BYPASSRLS`, owns nothing and cannot
  create objects. Default privileges give it `SELECT`, `INSERT`, `UPDATE` and `DELETE` on every table
  that `erp_owner` creates, plus sequence usage.

Staging and production run the same script (OPS-01, OPS-02). Changing `ERP_*` values in `infra/.env`
takes effect only after `scripts/services.sh reset --yes`.

## Object storage

Garage runs as a single node. On first start it creates the `erp` bucket and an access key with read,
write and owner rights on that bucket only. Then the one-shot `garage-init` service removes the key's
right to create buckets, so the app fails locally the same way it would in production. Buckets are
private: anonymous requests get `403`.

Browser uploads need a CORS rule on the bucket that allows `PUT` and `GET` from `APP_ORIGIN`. Apply it
with `cd erp-api && pnpm cli storage:setup` (idempotent). `scripts/bootstrap.sh` runs it after the
migrations. Run it again whenever `APP_ORIGIN` changes, for example when the web dev server uses
another port.

## Email

Mailpit catches every email that the erp-api worker sends (`cd erp-api && pnpm dev:worker`). Open the
UI on the `MAILPIT_UI_PORT` (default 8025) to read them, including password reset and invitation
links. `pnpm cli email:test --to <address>` sends a test email through the same path. If you change
`SMTP_PORT` in `infra/.env`, use the same port in `erp-api/.env` (`bootstrap.sh` copies it into a new
`.env`).

## Notes

- PostgreSQL 18 images keep their data under `/var/lib/postgresql/18/docker`, so the volume is mounted
  at `/var/lib/postgresql`, not at `/var/lib/postgresql/data` as with older images.
- `docker compose up` does not pull a newer image when the tag already exists locally. Run
  `docker compose -f infra/docker-compose.dev.yml pull` now and then to pick up patch releases.

See [docs/04-engineering/deployment.md](../docs/04-engineering/deployment.md) for staging and production.
