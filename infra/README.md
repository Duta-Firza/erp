# Infrastructure

Status: **planned**.

| File | Feature | Contents |
|---|---|---|
| `docker-compose.dev.yml` | FND-04 | PostgreSQL 18, Redis, MinIO and Mailpit for local development |
| `docker-compose.prod.yml` | OPS-01, OPS-02 | Caddy, api, worker, PostgreSQL, Redis and MinIO for staging and production |
| `caddy/Caddyfile` | OPS-01 | TLS, static web build, `/api` reverse proxy, security headers |

See [docs/04-engineering/deployment.md](../docs/04-engineering/deployment.md).
