# 0006. Single VPS with Docker Compose

- **Status:** Accepted. The MinIO choice is superseded by
  [0008-garage-object-storage.md](0008-garage-object-storage.md).
- **Date:** 2026-12-01
- **Related:** OPS-01 to OPS-03, [deployment.md](../04-engineering/deployment.md)

## Context

The expected load is modest: hundreds to low thousands of users, with peaks at clock-in times. The owner
already runs other Duta Firza sites on VPSes (nginx or Caddy, systemd) and wants low cost and little
operational overhead.

## Decision

- Run staging and production on a VPS with **Docker Compose**. Caddy handles TLS and serves the web
  build.
- Use container images built in CI and pushed to GHCR. Deploy over SSH.
- Use MinIO for S3-compatible object storage. The app speaks plain S3, so it can switch to R2 or GCS.
- Back up nightly to off-site storage, with restore drills.

## Consequences

- **Positive:** the lowest cost, familiar operations, a portable setup, and Docker everywhere (local
  matches production).
- **Negative:** a single point of failure, and manual OS patching. Mitigated with backups, monitoring
  (OPS-04) and the ability to move to a managed platform later.

## Alternatives considered

| Option | Why not |
|---|---|
| Google Cloud Run + Cloud SQL | Less to operate, but a higher and growing monthly cost for this load. |
| Kubernetes | Far more complexity than one developer needs at this scale. |
