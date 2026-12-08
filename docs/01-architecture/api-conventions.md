# API Conventions

## Basics

- REST over HTTPS. JSON bodies use `camelCase` keys.
- Base path: `/api/v1`. A breaking change requires a new version prefix for the affected resources.
- Resource names are plural nouns: `/api/v1/employees`, `/api/v1/leave-requests/{id}`.
- Non-CRUD actions use sub-resources with a verb: `POST /api/v1/leave-requests/{id}/cancel`,
  `POST /api/v1/approvals/{id}/approve`.
- Group-level resources live under `/api/v1/group/...` (for example `/api/v1/group/companies`).

## Headers

| Header | Direction | Use |
|---|---|---|
| `Cookie: erp_session=…` | request | Authentication (web) |
| `Authorization: Bearer …` | request | Authentication (native app, later) |
| `X-Company-Id` | request | Tenant context. Required on tenant-scoped endpoints (marked `x-tenant-scoped: true` in OpenAPI). The web fetch wrapper sends it; it is not declared per operation. |
| `Idempotency-Key` | request | Required on clock events and other create endpoints that clients may retry |
| `X-Request-Id` | both | Correlation ID. An incoming value is kept only if it is at most 64 characters of `[A-Za-z0-9._-]`; otherwise a UUIDv7 is generated. Always echoed back |
| `Accept-Language` | request | `id` or `en`, for server-generated messages |

## Health and docs

- Health probes are unversioned:
  - `GET /api/health` is liveness and checks no dependencies.
  - `GET /api/health/ready` is readiness: it checks the database and Redis, and returns `503` with
    code `NOT_READY` and a `checks` member when a check fails.
  - `GET /api/health/worker` (OPS-04) answers `200 { status, lastHeartbeatSeconds }` when a worker
    wrote its heartbeat to Redis in the last 90 seconds, and `503 WORKER_DOWN` otherwise. The uptime
    monitor and the worker's healthcheck use it.

  The probes are public, not logged, and `no-store`.
- `GET /api/v1/client-config` (OPS-04) is public and cached for 5 minutes. It hands the browser its
  runtime settings: `{ environment, sentry: { dsn, tracesSampleRate } | null }`.
- Swagger UI is served at `/api/docs`, and the JSON document at `/api/docs/openapi.json`. Both are off
  in production unless `API_DOCS_ENABLED=true` (OPS-05).
- `pnpm openapi` in `erp-api` writes the committed `openapi.json`:
  - OpenAPI 3.0 with keys sorted;
  - operation IDs are the controller method names;
  - schema names come from zod `.meta({ id })`;
  - every operation has a `default` `Problem` response.
  
  Commit it with the contract change. CI fails on a stale file.

## Validation and schemas

- Zod schemas define every request and response. The same schemas validate at runtime and generate the
  OpenAPI document ([ADR 0007](../adr/0007-openapi-driven-typed-client.md)).
- Unknown fields are rejected on input.

## Errors

Errors use RFC 9457 `application/problem+json`:

```json
{
  "type": "/problems/validation-failed",
  "title": "Validation failed",
  "status": 422,
  "code": "VALIDATION_FAILED",
  "detail": "One or more fields are invalid.",
  "instance": "/api/v1/leave-requests",
  "requestId": "01J…",
  "errors": [{ "path": "startDate", "code": "too_small", "message": "Start date must be in the future" }]
}
```

- `code` is a stable, machine-readable `UPPER_SNAKE_CASE` value. The web app maps codes to i18n
  messages.
- **Standard codes:**
  - client errors: `BAD_REQUEST`, `UNAUTHENTICATED`, `FORBIDDEN`, `NOT_FOUND`,
    `METHOD_NOT_ALLOWED`, `CONFLICT`, `PAYLOAD_TOO_LARGE`, `UNSUPPORTED_MEDIA_TYPE`,
    `VALIDATION_FAILED`, `RATE_LIMITED`;
  - server errors: `INTERNAL_ERROR`, `SERVICE_UNAVAILABLE`, `NOT_READY`.
  
  Features add their own codes in their specs.
- `type` is `/problems/<code in kebab-case>`.
- `errors[].path` is dot-separated with array indices (`items.0.qty`). Each unknown field is its own
  `unrecognized_keys` entry.
- `401` means unauthenticated, `403` means authenticated but not allowed (including the wrong tenant),
  `404` means not found **or not visible** (never leak existence across tenants), `409` is a conflict or
  duplicate idempotency key with a different payload, and `422` is a validation failure.
- Responses never include stack traces.

## Pagination, filtering, sorting

- Lists use cursor pagination: `?limit=20&cursor=<opaque>` and return
  `{ "data": [...], "nextCursor": "…" | null }`.
- Filters use plain query parameters (`?status=pending&departmentId=…`). Sorting uses
  `?sort=-createdAt,name`.
- The default `limit` is 20 and the maximum is 100. A malformed cursor returns `422` `INVALID_CURSOR`. Exports use dedicated export endpoints and jobs, not
  large pages.

## Data formats

- IDs are UUIDv7 strings.
- Instants are ISO 8601 in UTC (`2026-12-01T01:30:00Z`). Local calendar dates are `YYYY-MM-DD`. Times of
  day are `HH:mm`.
- Coordinates are `{ "latitude": -6.2, "longitude": 106.8, "accuracyM": 12 }`.
- Durations are integer minutes (`workedMinutes`). Leave amounts are decimal days (`1.5`).

## Files

Clients request a presigned upload URL, upload directly to object storage, then reference the returned
`fileId`. Downloads use short-lived presigned URLs. Buckets are private.

## Rate limits

Authentication endpoints are strictly limited. Other endpoints have a generous per-session limit.
Exceeding a limit returns `429` with `Retry-After`.
