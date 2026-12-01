# 0008. Garage for S3-compatible object storage

- **Status:** Accepted
- **Date:** 2026-12-01
- **Related:** FND-04, PLT-02, OPS-01; supersedes the MinIO choice in
  [0006](0006-vps-docker-compose-hosting.md)

## Context

ADR 0006 chose MinIO for S3-compatible object storage. The MinIO community edition is no longer usable
as a dependency:

- MinIO stopped publishing community binaries and container images in late 2025. It put the repository
  in maintenance mode in December 2025 and archived it in April 2026. The project now ships source only
  and gets no security fixes.
- The `minio/minio` and `minio/mc` images are gone from Docker Hub. On 2026-12-01 the Docker Hub API
  returned "object not found" for both.

The ERP stores attachments (leave documents, later attendance photos and employee files). It needs:

- the plain S3 API with SigV4, presigned GET and PUT URLs, private buckets and CORS;
- a single container that is light enough for a laptop and for one VPS;
- an open-source project that is still maintained.

## Decision

- Use **Garage** (`dxflrs/garage`, v2.x, AGPL-3.0) as the S3-compatible store for local development.
  It runs in single-node mode with `--default-bucket`, which creates the bucket and an access key on
  first start. The key can use that bucket only and cannot create buckets.
- The app talks to object storage **only through the plain S3 API**: AWS SDK v3, path-style addressing,
  and the endpoint, region, bucket and keys taken from config. It uses no Garage admin API. Switching
  stores is a config change.
- **OPS-01 decides production storage**: Garage on the VPS (the same as local) or a managed store such
  as Cloudflare R2. Both fit the same S3 config.

## Consequences

- **Positive:** an actively maintained project with a small single binary and low memory use. The
  single-node bootstrap needs no extra tooling, and per-key bucket permissions make least privilege
  simple.
- **Negative / trade-offs:**
  - There is no built-in web console, so local files are inspected with an S3 client.
  - Garage covers less of the S3 API than MinIO. It has no bucket policies and no ACLs (access is
    granted per key), and CORS must be set per bucket through `PutBucketCors`.
  - Garage is AGPL-3.0. That is fine for running it unmodified as a separate service. Changes to Garage
    itself would have to be published.
  - Images are pinned to an exact version (there is no floating minor tag), so updates are manual.
- **Follow-ups:**
  - PLT-02 sets the bucket CORS rule for browser uploads and keeps storage code to the plain S3 API.
  - OPS-01 picks production storage and records that choice in the deployment doc, with a new ADR if it
    is not Garage.
  - OPS-03 covers object-storage backups.

## Alternatives considered

| Option | Why not |
|---|---|
| MinIO from source, or vendor-patched images (Chainguard, Docker hardened images) | Upstream is archived, so security depends on a third party's patch stream or our own builds. |
| RustFS (Apache-2.0, MinIO-compatible, with a console) | It reached 1.0 only recently and has a short track record. Worth revisiting if Garage falls short. |
| SeaweedFS (Apache-2.0) | Mature, but it has more moving parts (master, volume and filer) and more to configure for a plain S3 bucket. |
| Cloudflare R2 for local development | It needs network access and an account for every developer, and offline development would not work. It remains an option for production. |
