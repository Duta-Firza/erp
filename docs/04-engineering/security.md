# Security and Privacy Baseline

## Secrets
- Real secrets never enter git. Each repo commits a `.env.example` with placeholder values only.
- Production secrets live on the server in files readable only by the deploy user, and are injected
  into containers through the environment.
- Rotate the database, SMTP and storage credentials if they are ever exposed.
- `SMTP_PASSWORD`, the S3 keys, account tokens and passwords are never logged. Request bodies are not
  logged, and email job data is reduced to the template and recipient when a job fails for good.

## Authentication and sessions
- Passwords are hashed with argon2id (`@node-rs/argon2`, OWASP parameters m=19456, t=2, p=1, rehashed
  on login when parameters change). The minimum length is 10 characters, and passwords are checked
  against a 9,124-entry common-password list (SecLists, MIT).
- Session tokens are random. Only their hashes are stored. Cookies are `HttpOnly`, `Secure` and
  `SameSite=Lax`.
- Login and password-reset endpoints are rate-limited (Redis, keyed by email hash and by IP), and
  accounts lock temporarily after repeated failures. Login fails closed with `503` when Redis is down.
  - Reset requests: 3 per email and 20 per IP per hour. Over the limit the API still answers `202` and
    sends nothing, and the answer never depends on whether the account exists (the lookup runs in a
    job).
  - Invitations: at most 5 invitation emails per person per day.
  - Password change: 5 wrong current passwords within 15 minutes lock changes for 15 minutes
    (`429`), keyed by user and using the login thresholds.
- **Account tokens** (password reset, activation) are random 256-bit values, stored only as SHA-256
  hashes, single use, and revoked when a newer one of the same purpose is issued or a password is set.
  - They are sent only by email, in the URL fragment (`/reset-password#token=…`, `/activate#token=…`),
    so they never reach web-server logs or `Referer` headers.
  - The web app clears the fragment before showing the form, and sends the token in a request body,
    never in an API URL.
- A password reset revokes every session of the account. A password change revokes every other session.
- Users see their active sessions and can sign out any other device, or all of them (IAM-04).
- A Group Super Admin can disable an account (IAM-04). That revokes every session and every unused
  reset and activation token, and login then answers `403 ACCOUNT_DISABLED`. No one can disable their
  own account or the last active Group Super Admin. Only accounts with status `active` count toward
  that rule, here and when a super admin role is removed.
- The password policy also refuses a password equal to the account's email.
- CSRF: state-changing requests must carry an `Origin` equal to `APP_ORIGIN`, or
  `Sec-Fetch-Site: same-origin` when `Origin` is absent.
- **TOTP 2FA** (OPS-05, [ADR 0016](../adr/0016-totp-2fa-and-qr-library.md)) is required for group
  roles, `company_admin` and `hr_admin`, and optional for everyone else. See
  [identity-and-access.md](../01-architecture/identity-and-access.md#two-step-verification-ops-05).
  - Secrets are encrypted with AES-256-GCM under `MFA_ENCRYPTION_KEY`, and the key is backed up apart
    from the database: a database backup alone cannot reveal them, and losing the key means every
    admin sets up 2FA again.
  - Recovery codes are argon2id hashes, and a code works once.
  - The second step has the login limits, and a lock sends an email the person cannot turn off.
  - The redaction lists cover `recoveryCode(s)`, `otpauthUri`, `qrCodeSvg` and `secretEncrypted`.
    The bare `code` key is not on them, because company, leave-type and error codes use it, and
    request bodies are never logged anyway.

## Authorization
- Permission guards run on every endpoint, and data scope is applied in services.
- **The permission review** ([permission-review.md](permission-review.md)) runs every quarter and
  whenever a role mapping changes. erp-api commits a generated role and route matrix
  (`docs/permission-matrix.md`), and CI fails when it is stale, so every access change shows in the PR
  diff.
- Tenant isolation uses a guard plus PostgreSQL RLS ([multi-tenancy](../01-architecture/multi-tenancy.md)).
- Group Super Admin access to company data is audited.

## Input, output and transport
- Zod validates every input, and unknown fields are rejected.
- Database access is parameterized only (Drizzle or tagged SQL), with no string-built SQL.
- Error responses never include stack traces or internal details.
- The CSP allows `img-src https://tile.openstreetmap.org` for map tiles. The `Referrer-Policy` must send
  the origin (`strict-origin-when-cross-origin`), as the OSM tile policy requires.
- The CSP also allows the object-storage origin (`S3_ENDPOINT`) in `img-src` (presigned logos and
  photos) and `connect-src` (direct uploads), plus `blob:` in `img-src` for the preview before saving.
  For example: `img-src 'self' data: blob: https://tile.openstreetmap.org <storage-origin>;
  connect-src 'self' <storage-origin>`. erp-web sets no CSP itself; Caddy does (OPS-01).
- erp-web ships no inline scripts (the pre-paint theme script is the external `/theme-init.js`), so the
  CSP can use `script-src 'self'`. `VITE_*` variables are public and never hold secrets.
- Caddy terminates TLS and sets HSTS, a CSP, `X-Content-Type-Options`, `Referrer-Policy` and a
  `Permissions-Policy` that allows geolocation and camera only for the app's own origin. The policy is
  committed as snippets in [infra/caddy/security.caddy](../../infra/caddy/security.caddy) (OPS-05), and
  OPS-01 imports them.
- **The CSP is tested before a server exists.** erp-web's `vite preview` and the e2e build send the
  same policy, and the e2e suite fails on any CSP violation (erp-web #55).
- **The API sets its own headers** on every `/api` response, problems included (OPS-05, erp-api #62):
  - `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer` and
    `Cross-Origin-Resource-Policy: same-origin`;
  - a CSP of `default-src 'none'; frame-ancestors 'none'; base-uri 'none'`, except on Swagger UI;
  - `Cache-Control: no-store`, unless the handler chose its own (the probes, `client-config`,
    downloads).

  They are a second layer if Caddy is misconfigured.
- **Swagger UI is off in production** unless `API_DOCS_ENABLED=true`. `openapi.json` stays in the
  repository either way.

## Files
- Uploads go directly to object storage through presigned URLs, with type and size limits. Buckets are
  private, and downloads use short-lived URLs.
  - An upload URL is a presigned `PUT` valid for 10 minutes. Before a file is kept, the server checks the
    stored object's size and its magic number against the declared type, and deletes it on a mismatch.
  - Download URLs, and image URLs embedded in API responses, are presigned `GET` URLs valid for
    5 minutes. Emails embed the group logo as an inline attachment instead.
  - Object keys never contain file names. Downloads set `Content-Disposition` with the original name.
  - The bucket CORS rule allows `PUT` and `GET` from `APP_ORIGIN` only. `pnpm cli storage:setup` applies
    it, and it is idempotent.
- **Import files** (PPL-04, LEV-08) need `people.employee.manage` or `leave.balance.adjust` to upload
  and download.
  - An XLSX file must be a real workbook ZIP. Before it is parsed, a ZIP guard rejects ZIP64, encrypted
    entries, more than 200 entries and more than 50 MB unpacked. It measures the unpacked size by
    inflating, not by trusting the declared sizes ([ADR 0011](../adr/0011-spreadsheet-import-libraries.md)).
  - A CSV file must be UTF-8 with no NUL bytes.
  - Spreadsheet content is never logged.
  - The error report prefixes formula-like cells with `'`, so a spreadsheet cannot run them.
- **Request attachments** (LEV-04 and ATT-12, purpose `request_attachment`), such as a doctor's note:
  - uploading one needs an active employment in the company or `leave.request.manage`;
  - only the employee, the request's approvers and holders of `leave.record.read` (or
    `attendance.record.read` for corrections) can read one, through the request's attachment endpoint.
    `GET /files/{id}/url` refuses the purpose.

## Personal data (UU PDP, UU 27/2022)
- Location is captured **only at clock events**. There is no continuous tracking.
- On first use of attendance, employees see a consent notice explaining what is collected (location
  at clock events, device info), why, who can see it, and how long it is kept.
- **Consent:** the notice is versioned (`attendance_consents`), and a new version asks again. Clock
  events are refused until the employee accepts (`CONSENT_REQUIRED`).
- **Retention:** location data is kept for a period set per company
  (`attendance_policies.location_retention_days`, default 365 days).
  - The hourly `attendance.location.anonymize` job clears the coordinates, distance, device and address
    of older clock events.
  - It keeps whether the event was within a work location, and the daily status.
- **Clock events are append-only:**
  - `erp_app` cannot delete them, and can update only the columns that anonymization and geocoding
    change;
  - audit entries for clock events never hold coordinates or addresses.
- **Reverse geocoding** (ATT-05, [ADR 0012](../adr/0012-reverse-geocoding-provider.md)):
  - Geoapify receives only coordinates rounded to about 11 m, with no name, ID, company or time;
  - events inside a work location are not sent;
  - the consent notice mentions the third-party lookup.
- **Viewing other people's locations** (ATT-09, ATT-10) writes an `attendance_location` · `view`
  audit entry, with the employee IDs and the date but no coordinates. It is deduplicated per viewer,
  person and date for 24 hours.
- **Attendance exports** need `attendance.report.export` and are audited with their filters and row
  count. CSV cells that look like formulas get a `'` prefix. XLSX cells are typed strings.
- Access to other people's personal data is permission-gated and audited.
- **The directory** (PPL-03) shows public fields to every member of the company.
  - The phone is shown only when the person turns it on (`users.show_phone_in_directory`, off by
    default).
  - Employment fields are shown only to the person, their managers (up to 10 levels) and holders of
    `people.employee.read`.
  - Hidden fields are left out of the API response, not just hidden in the UI.
- Exports containing personal data are logged.
- **Leave and health information** (Phase 3). A leave type can reveal health information (sick,
  menstrual, maternity, miscarriage):
  - push and email never name the leave type, carry reasons, attachments or balances, or show an
    approval card's title. They use the generic request noun and the dates;
  - team views show leave type names to managers and HR only;
  - the leave ledger is append-only: `erp_app` has only `SELECT` and `INSERT` on `leave_ledger`, and a
    nightly reconciliation checks that balances match their entries;
  - approval actions are append-only, so who decided what, and when, cannot be changed;
  - leave exports (LEV-08) need `leave.report.export`, are audited with their filters and row count,
    and leave out the free-text reason.
- **Attendance corrections** (ATT-12) never edit a clock event. A wrong event is voided in the
  append-only `attendance_event_voids`, and the right one is added with the source `correction`. The
  original stays visible, struck through.
- **Notifications** (PLT-04):
  - push payloads are encrypted end to end (RFC 8291) and limited to 2 KB;
  - the worker calls only push service hosts in `WEB_PUSH_ALLOWED_HOSTS`, and does not follow
    redirects;
  - subscriptions belong to a session, and signing out or ending the session removes them;
  - notifications are deleted after 180 days.

## Dependencies and operations
- CI fails on high or critical advisories in production dependencies
  (`pnpm audit --prod --audit-level high`).
- Dependabot opens weekly grouped npm minor and patch PRs, plus monthly GitHub Actions PRs (FND-09).
  The superproject's Dependabot watches the Docker images of `infra/` monthly, ignoring PostgreSQL and
  Redis majors (OPS-05). Dependabot alerts and security updates must be turned on in each repository's
  settings (an owner action).
- **Monthly maintenance** (the first working day of the month, recorded in the devlog as "Monthly
  maintenance YYYY-MM"):
  1. merge or close every open Dependabot PR in the three repositories;
  2. run `pnpm audit` at every severity, dev dependencies included, and triage the moderate ones;
  3. run `pnpm outdated` and check the held majors (NestJS 12 waits for `nestjs-zod`, TypeScript 7 in
     erp-api waits for `@swc-node/register`, `@fastify/static` 10 is held by NestJS 11);
  4. check the exactly pinned libraries of the ADRs: `web-push`, `read-excel-file`, `write-excel-file`,
     `csv-parse`, `nodemailer`, `qrcode-generator` and the Sentry SDKs;
  5. check the Node.js 24 patch level, and once a server exists, the base images (Caddy, PostgreSQL,
     Redis, Garage);
  6. review Sentry's unresolved issues and the cron monitors (OPS-04).
- Backups are encrypted at rest at the off-site destination (OPS-03).
