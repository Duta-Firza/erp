# 2026-12-01 — Local infrastructure (session 2)

- **Phase:** 0 — Workspace and engineering foundation
- **Features:** FND-04 done
- **Repos touched:** erp

## Done
- Added `infra/docker-compose.dev.yml` (compose project `erp-dev`) with four services:
  - `postgres:18-alpine`, with the server timezone set to UTC;
  - `redis:8-alpine`, with `noeviction` for BullMQ and AOF on;
  - `dxflrs/garage:v2.6.0` for S3-compatible storage;
  - `axllent/mailpit:v1`.
- Every service has a healthcheck, and every port binds to `127.0.0.1` only. Every value has a default,
  and `infra/.env.example` documents the optional overrides that go in `infra/.env`.
- Added `infra/postgres/init/10-erp-roles.sh`. It creates the `erp` database, owned by `erp_owner`, and
  the runtime role `erp_app` (no superuser, no `BYPASSRLS`, owns nothing). Default privileges give
  `erp_app` DML on every table that `erp_owner` creates. The same script is meant for staging and
  production.
- Garage runs in single-node mode with `--default-bucket`, which creates the `erp` bucket and a key for
  it. A one-shot `garage-init` service (profile `init`) removes that key's right to create buckets.
- Added `scripts/services.sh` (`up`, `down`, `reset --yes`, `ps`, `logs`, `psql`), and made
  `scripts/bootstrap.sh` start the services when Docker is running.
- Verified on fresh volumes:
  - `erp_app` can use tables that `erp_owner` creates, and cannot create tables or schemas or disable
    RLS.
  - Native `uuidv7()` works.
  - S3 PUT, GET and DELETE work with the key. Anonymous GET and CreateBucket both return `403`.
  - Mail sent over SMTP arrives in Mailpit.
  - Data survives `down` and `up`, and `garage-init` is safe to run again.
  - `bootstrap.sh` runs end to end. `shellcheck` and `check-docs` pass.
- Updated `infra/README.md`, the root README, the architecture docs, the deployment doc and the feature
  catalog.

## Decisions
- The Indonesian UI tone is formal: address the user as "Anda", never "kamu". Recorded in
  [design principles](../03-design/design-principles.md) and resolves the FND-08 question.
- Foundation features (`FND-xx`) use their feature-catalog row as the spec and have no module file.
  Their superproject changes go directly to `main`, and their submodule changes still go through PRs.
  Recorded in the [workflow](../04-engineering/workflow.md).
- Garage replaces MinIO, because the MinIO community edition is archived and its images are gone from
  Docker Hub. The app uses the plain S3 API only. See
  [ADR 0008](../adr/0008-garage-object-storage.md), which supersedes the MinIO part of ADR 0006.
- The apps' own `.env.example` files move to FND-05 and FND-06, because their contents follow each
  app's config schema. FND-04 ships `infra/.env.example` only. The feature catalog is updated.

## Open questions
- Production object storage: Garage on the VPS or a managed store such as Cloudflare R2. Decide in
  OPS-01 (listed in the [deployment](../04-engineering/deployment.md) open items).
- The other open questions from the bootstrap session still stand: company codes and legal names
  (ORG-02), whether the holding employs staff, and the domains, VPS, SMTP and backup destination
  (OPS-01 to OPS-03).

## Problems and notes
- PostgreSQL 18 images keep their data under `/var/lib/postgresql/18/docker`, so the volume is mounted
  at `/var/lib/postgresql`.
- Over the unix socket, `pg_isready` reports ready while the init scripts are still running. The
  healthcheck therefore uses TCP (`-h 127.0.0.1`).
- `docker compose up --wait` fails when a one-shot container exits, even with code 0. That is why
  `garage-init` sits in a profile and `services.sh up` runs it with `compose run --rm`. The Garage CLI
  needs the node key, so the init service mounts the Garage volume read-only and shares the Garage
  network namespace.
- On the owner's machine, ports 1025 and 8025 are taken by another project's Mailpit. A local, ignored
  `infra/.env` maps Mailpit to 1026 and 8026.
- For FND-05: the `erp-api` CI cannot read the superproject's role script. The Testcontainers setup
  must create `erp_owner` and `erp_app` itself, mirroring `10-erp-roles.sh`.

## Next step
- FND-05: the API skeleton in `erp-api` on a `feat/FND-05-api-skeleton` branch. Scope:
  - NestJS + Fastify, zod config with `.env.example`, pino with request IDs, `/health` and problem+json
    errors;
  - Drizzle migrations run as `erp_owner`, with the runtime connecting as `erp_app`;
  - Vitest + Testcontainers, with the role setup mirrored;
  - the BullMQ worker entrypoint.
- FND-06 (the web skeleton) can run in parallel.
