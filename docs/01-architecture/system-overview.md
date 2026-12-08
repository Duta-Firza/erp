# System Overview

## Components

```
 Phone (installed PWA) / Tablet / Desktop browser
                    │  HTTPS
                    ▼
        ┌───────────────────────┐
        │ Caddy (TLS, gzip,     │
        │ security headers)     │
        └──────┬─────────┬──────┘
   static files│         │ /api/*
               ▼         ▼
      ┌──────────────┐  ┌───────────────────┐       ┌──────────────┐
      │ erp-web      │  │ erp-api (NestJS)  │──────▶│ PostgreSQL 18│
      │ (Vite build) │  │ REST /api/v1      │       │ (RLS on)     │
      └──────────────┘  └─────────┬─────────┘       └──────────────┘
                                  │ enqueue                ▲
                                  ▼                        │
                         ┌────────────────┐       ┌────────┴───────┐
                         │ Redis          │◀──────│ erp-api worker │
                         │ (BullMQ, cache)│       │ (BullMQ jobs)  │
                         └────────────────┘       └───┬────────┬───┘
                                                      │        │
                                              ┌───────▼──┐  ┌──▼──────────┐
                                              │ SMTP     │  │ S3 storage  │
                                              │ (email)  │  │ files       │
                                              └──────────┘  └─────────────┘
```

- **Same origin.** The web app and the API share one domain, with the API under `/api`. This avoids
  CORS problems and lets the session cookie be `SameSite=Lax`.
- **API and worker** are the same codebase (`erp-api`) started in two modes. The worker runs background
  jobs: emails, reverse geocoding, daily attendance computation, leave accrual and reminders.
  - Queues today: `system`, `email` (PLT-03), `iam` (session and token purges, password reset requests,
    invitation expiry), `people` (employment closing), `people-imports` (PPL-04: `people.import.validate`
    and `people.import.commit`, concurrency 1, 5 attempts with backoff from 1 s, plus
    `people.import.cleanup` daily at 03:00 WIB), `storage` (`files.cleanup`), and three attendance queues:
    - `attendance`: `attendance.location.anonymize` hourly, for the companies whose local hour is 02
      (ATT-04), and `attendance.clockout.remind` every 15 minutes (ATT-11);
    - `attendance-days` (ATT-07): `day.compute`, `day.range` and the hourly `day.tick`;
    - `attendance-geocode` (ATT-05): `attendance.geocode`, rate-limited, with 5 attempts and backoff
      from 2 minutes, plus `attendance.geocode.sweep` hourly, for the companies whose local hour
      is 03.
  - Phase 3 adds three queues:
    - `notifications` (PLT-04): `notification.deliver`, `notification.push` (5 attempts, backoff from
      1 minute that honours `Retry-After`) and `notifications.purge` daily at 03:30 WIB;
    - `approvals` (APR-01): `approvals.remind` hourly for local 08:00, `approvals.assignees.verify`
      hourly for local 01:00, and `approvals.user.disabled`;
    - `leave` (LEV-03 to LEV-05): `leave.accrual.tick` hourly for local 00:00, `leave.expiry.warn`
      hourly for local 08:00, `leave.reconcile` hourly for local 03:00 or on demand,
      `leave.requests.recount`, and the opening-balance import jobs (LEV-08): `leave.imports.validate`,
      `leave.imports.commit` and `leave.imports.cleanup` daily at 03:30 WIB.
  - Phase 4 adds:
    - `platform.feedback.purge` (OPS-06) on `system`, daily at 04:00 WIB: feedback done for more than
      12 months, with its screenshot;
    - a 30-second worker heartbeat (OPS-04), a timer rather than a job: it writes
      `erp:worker:heartbeat:<host>:<pid>` and checks SMTP every 5 minutes, for `GET /api/health/worker`
      and the system status page;
    - run records of every scheduled job in `erp:jobs:runs`, with a Sentry cron check-in when a DSN is
      set. Every processor extends `MonitoredWorkerHost`, which records them.
  - The API produces jobs on `email`, `iam` and `people-imports`. Daily jobs are scheduled by the
    worker. The worker also uses Redis directly, for the invitation rate limit when an import sends
    invitations.
- **Web Push** (PLT-04, [ADR 0013](../adr/0013-web-push-notifications.md)): the worker sends encrypted
  pushes to the browsers' push services, only to hosts in `WEB_PUSH_ALLOWED_HOSTS`. Push is off
  without VAPID keys, as in local development.
- **Monitoring** (OPS-04, [ADR 0015](../adr/0015-sentry-error-tracking.md)): the API, the worker and
  the browser report errors to Sentry (SaaS, EU region) when a DSN is set. A scrubber removes emails,
  tokens, cookies, bodies and coordinates before anything leaves. The API reports 5xx only, and the
  worker a job's final failed attempt. Group Super Admins see "Status sistem" (`/group/system`): the
  database, Redis, storage, SMTP, the worker, the queues and the scheduled jobs. Logs go to stdout as
  JSON, with slow requests (`SLOW_REQUEST_MS`) and slow queries (`SLOW_QUERY_MS`) flagged, never with
  parameter values.
- **Object storage** is S3-compatible (Garage locally, see
  [ADR 0008](../adr/0008-garage-object-storage.md)). The app uses the plain S3 API only, so it can move to
  Cloudflare R2 or GCS without code changes.

## Technology stack

| Layer | Choice | ADR |
|---|---|---|
| Repo layout | Superproject + submodules | [0001](../adr/0001-superproject-with-submodules.md) |
| Backend | NestJS (Fastify adapter), TypeScript, Node.js 24 LTS | [0002](../adr/0002-nestjs-postgresql-drizzle.md) |
| Database | PostgreSQL 18, Drizzle ORM, UUIDv7 IDs | [0002](../adr/0002-nestjs-postgresql-drizzle.md) |
| Multi-tenancy | Shared schema + `company_id` + RLS | [0003](../adr/0003-shared-schema-multi-tenancy-with-rls.md) |
| Frontend | React SPA (Vite, TanStack Router and Query, Tailwind CSS 4, shadcn/ui), PWA | [0004](../adr/0004-react-spa-pwa.md) |
| Auth | Server-side sessions, httpOnly cookie, argon2id | [0005](../adr/0005-session-based-authentication.md) |
| Hosting | VPS + Docker Compose + Caddy | [0006](../adr/0006-vps-docker-compose-hosting.md) |
| API contract | Zod → OpenAPI → generated client (orval) | [0007](../adr/0007-openapi-driven-typed-client.md) |
| Jobs and cache | Redis + BullMQ | [0002](../adr/0002-nestjs-postgresql-drizzle.md) |
| Email | SMTP through `nodemailer`, sent by the worker | — |
| Object storage client | AWS SDK v3 (`@aws-sdk/client-s3`, presigner), path-style | [0008](../adr/0008-garage-object-storage.md) |
| Tooling | pnpm, Biome, Vitest, Testcontainers, Playwright, GitHub Actions | — |

Version pins (2026-12): `erp-api` stays on NestJS 11 until `nestjs-zod` supports NestJS 12, and on
TypeScript 6 until the SWC dev runner (`@swc-node/register`) supports TypeScript 7. Dependabot ignores
those major updates until then.

## Environments

| Environment | Where | Purpose |
|---|---|---|
| Local | Developer machine. Services run via `infra/docker-compose.dev.yml`, apps via pnpm. | Development |
| Staging | VPS, separate compose project and database | Testing, previewing features for the owner |
| Production | VPS, separate compose project and database | Real users |

See [deployment](../04-engineering/deployment.md).
