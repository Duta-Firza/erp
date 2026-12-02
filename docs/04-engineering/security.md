# Security and Privacy Baseline

## Secrets
- Real secrets never enter git. Each repo commits a `.env.example` with placeholder values only.
- Production secrets live on the server in files readable only by the deploy user, and are injected
  into containers through the environment.
- Rotate the database, SMTP and storage credentials if they are ever exposed.

## Authentication and sessions
- Passwords are hashed with argon2id (`@node-rs/argon2`, OWASP parameters m=19456, t=2, p=1, rehashed
  on login when parameters change). The minimum length is 10 characters, and passwords are checked
  against a 9,124-entry common-password list (SecLists, MIT).
- Session tokens are random. Only their hashes are stored. Cookies are `HttpOnly`, `Secure` and
  `SameSite=Lax`.
- Login and password-reset endpoints are rate-limited (Redis, keyed by email hash and by IP), and
  accounts lock temporarily after repeated failures. Login fails closed with `503` when Redis is down.
- CSRF: state-changing requests must carry an `Origin` equal to `APP_ORIGIN`, or
  `Sec-Fetch-Site: same-origin` when `Origin` is absent.
- TOTP 2FA for admin roles arrives in Phase 4 (OPS-05).

## Authorization
- Permission guards run on every endpoint, and data scope is applied in services.
- Tenant isolation uses a guard plus PostgreSQL RLS ([multi-tenancy](../01-architecture/multi-tenancy.md)).
- Group Super Admin access to company data is audited.

## Input, output and transport
- Zod validates every input, and unknown fields are rejected.
- Database access is parameterized only (Drizzle or tagged SQL), with no string-built SQL.
- Error responses never include stack traces or internal details.
- The CSP allows `img-src https://tile.openstreetmap.org` for map tiles. The `Referrer-Policy` must send
  the origin (`strict-origin-when-cross-origin`), as the OSM tile policy requires.
- erp-web ships no inline scripts (the pre-paint theme script is the external `/theme-init.js`), so the
  CSP can use `script-src 'self'`. `VITE_*` variables are public and never hold secrets.
- Caddy terminates TLS and sets HSTS, a CSP, `X-Content-Type-Options`, `Referrer-Policy` and a
  `Permissions-Policy` that allows geolocation and camera only for the app's own origin.

## Files
- Uploads go directly to object storage through presigned URLs, with type and size limits. Buckets are
  private, and downloads use short-lived URLs.

## Personal data (UU PDP, UU 27/2022)
- Location is captured **only at clock events**. There is no continuous tracking.
- On first use of attendance, employees see a consent notice explaining what is collected (location
  at clock events, device info), why, who can see it, and how long it is kept.
- Location data retention is configurable per company (`attendance_policies.retention_days`). A job
  anonymizes coordinates older than the retention period, keeping only the daily status.
- Access to other people's personal data is permission-gated and audited.
- Exports containing personal data are logged.

## Dependencies and operations
- CI fails on high or critical advisories in production dependencies
  (`pnpm audit --prod --audit-level high`).
- Dependabot opens weekly grouped npm minor and patch PRs, plus monthly GitHub Actions PRs (FND-09).
- Backups are encrypted at rest at the off-site destination (OPS-03).
