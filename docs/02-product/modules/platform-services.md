# Platform Services

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

Shared services that every business module uses:
- the audit log (PLT-01);
- file storage (PLT-02);
- transactional email (PLT-03);
- notifications (PLT-04).

They have little UI of their own. Their contracts are what other modules call, so they are kept small
and stable. Database contexts follow [ADR 0009](../../adr/0009-rls-session-contexts.md).

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md).

**`audit_logs`** (mixed: group events have `company_id IS NULL`; append-only)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | `uuidv7()`, so IDs sort by time |
| `occurred_at` | `timestamptz` | Default `now()` |
| `actor_type` | `text` | `user`, `system` (jobs) or `cli` (`CHECK`) |
| `actor_user_id` | `uuid` null | References `users(id)`. Required when `actor_type = 'user'` |
| `company_id` | `uuid` null | References `companies(id)`. Null for group-level events |
| `entity_type` | `text` | `snake_case` noun: `company`, `user`, `group_settings`, `role_assignment`, `tenant`, … |
| `entity_id` | `text` null | Usually a UUID. Text, so composite or external keys also fit |
| `action` | `text` | `create`, `update`, `archive`, `unarchive`, `delete`, `login`, `logout`, `access`, … |
| `changes` | `jsonb` null | `{ "<field>": { "from": …, "to": … } }` for updates; the created values for creates |
| `metadata` | `jsonb` null | Extra context, for example a reason or the session ID |
| `request_id` | `text` null | Correlates with the API logs |
| `ip` | `inet` null | |
| `user_agent` | `text` null | Truncated to 500 chars |

- Indexes: `(company_id, occurred_at DESC)`, `(entity_type, entity_id, occurred_at DESC)`,
  `(actor_user_id, occurred_at DESC)`.
- RLS is forced:
  - the tenant policy, for reads in the company context;
  - the group policy, for reads across all rows in the group context;
  - inserts with `company_id IS NULL OR company_id = <current company>`.
- **Append-only:** the migration revokes `UPDATE` and `DELETE` on `audit_logs` from `erp_app`. Nothing
  in the app can change or remove an entry.

---

## PLT-01 — Audit log

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As a Group Super Admin, I want to see who changed what, when and from where, across the group, so
  that I can investigate problems and answer audits.
- As a Company Admin, I want to see the change history of my company, so that I can check what my team
  did.
- As a developer, I want one simple call that records a mutation in the same transaction, so that no
  change can happen without its audit entry.

### Acceptance criteria
- [ ] Given any mutating service call, when it commits, then exactly one audit entry per changed entity
      exists in the same transaction. When it rolls back, then no audit entry remains.
- [ ] Given an update, then `changes` holds only the fields that actually changed, with `from` and `to`
      values. Sensitive fields (`password_hash`, `token_hash`, secrets, raw tokens) are never stored,
      even if they changed. They appear as `"[redacted]"`.
- [ ] Given `erp_app`, when it tries `UPDATE` or `DELETE` on `audit_logs`, then PostgreSQL refuses.
- [ ] Given a Company Admin of DF18, when they open the audit log, then they see only DF18's entries,
      newest first, filterable by date range, actor, entity type and action, with cursor pagination.
- [ ] Given a Group Super Admin, when they open the group audit log, then they see entries from every
      company and the group-level entries, with an extra company filter.
- [ ] Given an entry, when it is opened, then the detail shows the actor, time (in the viewer's
      timezone, with the zone shown), company, entity, action, IP, user agent, request ID and a
      readable before-and-after diff.
- [ ] Given a user without `platform.audit_log.read`, then the audit endpoints return `403`.
- [ ] On mobile, entries render as cards with a filter sheet, and the detail opens full-screen. On
      desktop, a table with a side detail panel. No horizontal scroll at 360 px.

### Business rules and edge cases
- `AuditService.record({ entityType, entityId, action, changes?, metadata? })` takes the actor, company,
  request ID, IP and user agent from the request context. Jobs record `actor_type = 'system'` and the
  CLI records `cli`. It must be called with the current transaction. A helper builds `changes` from
  before and after objects with the redaction list applied.
- Reads are not audited, except super-admin tenant access (ORG-03) and, later, exports of personal data
  ([security.md](../../04-engineering/security.md)).
- Entries are kept indefinitely in the MVP. Location data is not stored in the audit log; attendance has
  its own retention rules.
- The viewer shows entity and action labels through i18n keys (`audit.entity.company`,
  `audit.action.archive`). Unknown keys fall back to the raw value.
- Actor names come from a join on `users` (group-scoped), so a renamed user shows the current name. The
  actor ID is always kept.
- The date filter is required on the group viewer, with a maximum range of 1 year and a default of the
  last 30 days. This keeps queries on the indexes.
- Export is out of scope for the MVP.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View the company audit log | `platform.audit_log.read` (company) | company |
| View the group audit log | `platform.audit_log.read` (group role) | group |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/audit-logs` | Tenant: `?from=&to=&actorUserId=&entityType=&action=&limit=&cursor=` |
| GET | `/api/v1/audit-logs/{id}` | Tenant: one entry |
| GET | `/api/v1/group/audit-logs` | Group context: the same filters plus `companyId` (or `none` for group-level entries) |
| GET | `/api/v1/group/audit-logs/{id}` | Group context: one entry |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Company audit log (`/{code}/settings/audit`) | Card list (action icon, "<actor> <action> <entity>", relative time, StatusBadge for the action type); filter button opens a FilterSheet; active filters shown as chips; infinite scroll | Card list or compact table | Table (time, actor, action, entity, IP) with a filter bar; a side panel for the detail |
| Group audit log (`/group/audit`) | Same, with a company chip filter | Same | Same, with a company column |
| Entry detail | Full-screen page: summary card, then a diff list (field, old → new) | Dialog or split | Side panel |

### Notifications and jobs
- None.

### Audit
- Not applicable. This feature is the audit log, and reading it is not audited.

### Tests
- Unit: the change-diff builder (nested values, arrays, unchanged fields omitted, redaction list).
- Integration:
  - the entry rolls back with its transaction;
  - `UPDATE` and `DELETE` are refused for `erp_app`;
  - RLS: tenant isolation through the ORG-03 suite, the group policy sees all rows, and inserts of
    group-level (`NULL`) rows work from any context;
  - the filter queries use the indexes (`EXPLAIN` in a test on a seeded table).
- HTTP: the permission matrix for both endpoints; validation of the date range; cursor pagination is
  stable under concurrent inserts.
- E2E: a super admin edits a company, then finds the change in the group audit log with its diff;
  responsive checks at 360, 768 and 1280 px.

### Implementation notes (2026-12-02)
- The 30-day default and the 1-year maximum range apply to the company viewer as well as the group viewer (`AUDIT_RANGE_INVALID`, `AUDIT_RANGE_TOO_LONG`).
- Extra index `(occurred_at DESC, id DESC)` serves the group viewer without a company filter. The cursor is `(occurred_at, id)` at microsecond precision.
- Owner decision (2026-12-02): company profile events (`company` · `create`, `update`, `archive`, `unarchive`) carry that company's `company_id`, so Company Admins see them in their company log. The group context may insert audit rows for any company (see [multi-tenancy.md](../../01-architecture/multi-tenancy.md)). Built in erp-api #13 (migration 0009). Entries written before that keep `company_id` null.
- The session purge job writes a `session` · `purge` entry with `actor_type = 'system'`.
- Web: on tablet the entry opens as a full page. There is no actor picker: the actor filter is set from an entry and shown as a chip, because Company Admins cannot search users across the group.

### Open questions
- Resolved 2026-12-02: audit entries are kept indefinitely in the MVP.

---

## PLT-03 — Transactional email

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As the platform, I want to send templated emails (password reset, invitations, later notifications)
  reliably in the background, so that requests stay fast and temporary SMTP failures are retried.
- As a recipient, I want clear emails in my language with the group's branding, so that I trust them
  and know what to do.

### Acceptance criteria
- [ ] Given a service that calls `EmailService.send({ template, to, locale, data, companyId? })`, then
      a job is added to the BullMQ `email` queue inside the caller's flow, and the API request does not
      wait for SMTP.
- [ ] Given the worker, when it processes the job, then it renders the template in the recipient's
      locale (`id` or `en`), with a shared layout (group name, and the logo once PLT-02 exists), as
      both HTML and plain text, and sends it over SMTP.
- [ ] Given an SMTP failure, then the job retries with exponential backoff (5 attempts over about
      30 minutes) and is logged as failed after the last attempt, without the email body or tokens.
- [ ] Given local development, then emails arrive in Mailpit (`http://localhost:8025`).
- [ ] Given `pnpm cli email:test --to <email>`, then a test email is sent through the same path.
- [ ] Given a template's `data`, then every link in it is absolute and built from `APP_ORIGIN`.

### Business rules and edge cases
- Templates are TypeScript functions returning `{ subject, html, text }`, with copy in the i18n
  resources of erp-api (`id` and `en`). Indonesian is formal ("Anda").
- This feature ships the layout and the `email:test` template. Each feature adds its own templates
  (password reset in IAM-02, invitation in IAM-03).
- Job data holds only what rendering needs. Secret tokens are kept in the job only until it is sent,
  and job history keeps no data payloads (completed jobs are removed; failed jobs keep the template
  name, the recipient and the error only).
- New config: `SMTP_HOST`, `SMTP_PORT`, `SMTP_SECURE`, `SMTP_USER`, `SMTP_PASSWORD`, `MAIL_FROM`
  (for example `Duta Firza ERP <no-reply@example.com>`). The production SMTP provider is decided in
  OPS-01.
- There is no email log table in the MVP. The action that triggered an email is audited by its own
  feature.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Send emails | internal service only | — |
| `email:test` | server access (CLI) | — |

### API
- None (internal service and CLI only).

### Screens
- None.

### Notifications and jobs
- BullMQ queue `email`, processed by the worker.

### Audit
- None of its own (the triggering action is audited).

### Tests
- Unit: template rendering in both locales (subject, HTML, text, absolute links); job payload contains
  no unnecessary data.
- Integration: a job is processed against a fake SMTP server (or Mailpit in Testcontainers), and
  retries happen on SMTP failure.

### Clarifications (2026-12-02)
- SMTP goes through `nodemailer`. The worker builds one transport from the `SMTP_*` config.
- Once PLT-02 exists, the layout embeds the group logo as an **inline attachment** (`cid:`), read from
  storage at send time. Presigned URLs expire after minutes, so they cannot be used in emails. If the
  logo is missing or cannot be read, the email shows the group name only.
- Locally, `SMTP_PORT` follows the Mailpit port in `infra/.env` (the default is 1025).

### Implementation notes (2026-12-03)
- Built in erp-api #19 with `nodemailer` 10.6. `EmailService.send()` checks `data` against the
  template's zod schema before it queues the job, and throws `EmailQueueUnavailableError` if Redis does
  not answer within 5 seconds.
- Retries back off after 2, 4, 8 and 16 minutes (5 attempts, about 30 minutes). A job that fails for
  good keeps only `{ template, to }`.
- `SMTP_HOST` and `MAIL_FROM` have development defaults and are required in production. `SMTP_USER` and
  `SMTP_PASSWORD` are set together or not at all.
- `email:test` sends once without retries, so a wrong SMTP setting fails at once.

### Open questions
- None (the SMTP provider is an OPS-01 decision).

---

## PLT-02 — File storage

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As a Group Super Admin, I want to upload the group logo and company logos, so that the app and
  emails show the right branding.
- As a user, I want to upload my profile photo (PPL-05), so that colleagues recognize me.
- As a developer, I want one upload and download service with type and size limits, so that later
  features (leave attachments, documents) reuse it safely.

### Acceptance criteria
- [ ] Given an allowed purpose, type and size, when the client calls
      `POST /api/v1/files/uploads`, then it receives an `uploadId` and a presigned `PUT` URL valid for
      10 minutes, and the upload intent is remembered for 15 minutes.
- [ ] Given a disallowed type or size, then the API returns `422` `FILE_TYPE_NOT_ALLOWED` or
      `FILE_TOO_LARGE` before any upload.
- [ ] Given the browser uploaded directly to storage, when it calls
      `POST /api/v1/files/uploads/{uploadId}/complete`, then the server checks the stored object's
      size and its first bytes (magic number) against the declared type, moves it to its final key,
      inserts the `files` row, audits it, and returns `{ id, url }`. A mismatch deletes the object and
      returns `422` `FILE_CONTENT_MISMATCH`.
- [ ] Given a company file, then only members of that company (and super admins in its tenant context)
      can get its download URL. Given a shared image (group logo, avatar), then any signed-in user can.
- [ ] Given a download, then the API returns a presigned `GET` URL valid for 5 minutes. Image URLs
      embedded in API responses (`logoUrl`, `avatarUrl`) are presigned the same way.
- [ ] Given the group settings and company forms, then admins can upload, replace and remove the logo,
      with an image preview, and the logo appears in the shell, the login page and emails.
- [ ] Given uploads that were never completed, then a daily job deletes their temporary objects after
      24 hours. Soft-deleted files are purged from storage after 30 days.

### Business rules and edge cases
- **Purposes and limits:**
  - `group_logo`, `company_logo` and `avatar`: PNG, JPEG or WebP, at most 2 MB;
  - `attachment`: PDF, PNG or JPEG, at most 10 MB.
  
  Later features may add purposes in their specs.
- **`files` table** (mixed: `company_id` is null for shared images):
  - `id`, `company_id`, `owner_user_id`, `purpose`, `storage_key`;
  - `original_name`, `mime_type`, `size_bytes`;
  - `created_at`, `created_by`, `deleted_at`.
  
  `group_logo` and `avatar` rows have no company. `company_logo` and `attachment` rows belong to a
  company.
- **RLS** (forced, following ADR 0009 and its naming convention):
  - `tenant_isolation` for company rows;
  - `shared_read` (SELECT where `company_id IS NULL`, because shared images are non-sensitive identity
    images);
  - `tenant_or_group_insert`;
  - `shared_update` (soft delete of shared rows, only by the owner in the self context or in the
    group context).
  
  The new policy names are added to the guard test's convention.
- **Object keys:** `tmp/<uploadId>` while uploading. Final keys are `company/<companyId>/<purpose>/<fileId>`
  and `shared/<purpose>/<fileId>`. File names never appear in keys, and downloads set
  `Content-Disposition` with the original name.
- The bucket stays private. A CORS rule on the bucket allows `PUT` and `GET` from `APP_ORIGIN` only
  (local: set up by `infra`; production: OPS-01). The CSP allows the storage origin in `img-src` and
  `connect-src`.
- Replacing a logo soft-deletes the previous file.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Upload or remove the group logo | `org.group_settings.update` (group) | group |
| Upload or remove a company logo | `org.company.update` (group) | group |
| Upload an avatar | authenticated (own avatar only, PPL-05) | self |
| Upload an attachment | as defined by the feature that uses it | company |
| Get a download URL | company membership, or any signed-in user for shared images | company / shared |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/files/uploads` | `{ purpose, fileName, mimeType, sizeBytes }` → `{ uploadId, url, headers, expiresAt }` |
| POST | `/api/v1/files/uploads/{uploadId}/complete` | Verify, finalize and create the file → `{ id, url }` |
| GET | `/api/v1/files/{id}/url` | A short-lived download URL |
| PATCH | `/api/v1/group/settings`, `/api/v1/group/companies/{id}` | Now accept `logoFileId` (or `null` to remove) |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Logo field (group settings, company form) | Avatar-style preview with "Ganti" and "Hapus" buttons; picking opens the camera roll or files; progress bar while uploading | Same | Same |

### Notifications and jobs
- Daily job `files.cleanup`: deletes `tmp/` objects older than 24 hours and purges soft-deleted files
  older than 30 days.

### Audit
- `file` · `create` and `delete`. `group_settings` and `company` · `update` record `logoFileId`
  changes.

### Tests
- Unit: purpose limits; magic-number sniffing; key building.
- Integration: the full upload flow against Garage in Testcontainers (presign, `PUT`, complete, move,
  download URL); mismatch handling; RLS for company and shared rows; the cleanup job.
- HTTP: the permission matrix; error codes; logo `PATCH` validation.
- E2E: upload a company logo and see it in the switcher (with a mocked storage in CI).

### Clarifications (2026-12-02)
- **Bucket CORS** is applied by an idempotent CLI command, `pnpm cli storage:setup`, which calls
  `PutBucketCors` with `APP_ORIGIN` (the local Garage key has owner rights on its bucket).
  `scripts/bootstrap.sh` runs it after the migrations, and deployments run it too (OPS-01).
- New config: `S3_ENDPOINT`, `S3_REGION` (`garage` locally), `S3_BUCKET`, `S3_ACCESS_KEY_ID`,
  `S3_SECRET_ACCESS_KEY`, and `S3_FORCE_PATH_STYLE` (true for Garage). The client is AWS SDK v3, as in
  ADR 0008.
- The public `GET /api/v1/branding` gains `logoUrl` (presigned, because the group logo is a shared
  image), so the login page can show the logo before sign-in. `/me` companies and company responses
  gain `logoUrl` for the switcher.
- Emails embed the group logo inline (see PLT-03 clarifications).

### Implementation notes (2026-12-03)
- Built in erp-api #23 with AWS SDK v3 (`@aws-sdk/client-s3`, presigner), path-style.
- `POST /files/uploads` takes an optional `companyId`, required for `company_logo` and `attachment`. The
  permission is checked per purpose in the service, so the file routes are session-only routes.
- Extra codes: `UPLOAD_NOT_FOUND`, `UPLOAD_INCOMPLETE`. Extra column `files.purged_at` (the object was
  removed from storage). `files` rows are never deleted.
- `GET /files/{id}/url` tries each company the user can open in its own tenant context, then the
  shared rows.
- `files.cleanup` runs daily at 02:00 WIB. Emails embed the group logo as `cid:group-logo`.
- Avatars can be uploaded, but nothing sets `users.avatar_file_id` until PPL-05.
- Production: `S3_ENDPOINT` must be reachable from browsers (see
  [deployment](../../04-engineering/deployment.md)).
- Web in erp-web #22:
  - `LogoField` in group settings and the company edit form, saved with the form;
  - the company create form has no logo field (add it after creating);
  - logos show in the switcher, the company picker and list, and the public pages. Initials are the
    fallback;
  - the purpose limits are mirrored client-side.
- Follow-up: `storage:setup` allows one origin (`APP_ORIGIN`). Accepting several would help when more
  than one local dev server runs.

### Open questions
- None. Production storage (Garage on the VPS or Cloudflare R2) is an OPS-01 decision (ADR 0008).
