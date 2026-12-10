# Platform Services

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

Shared services that every business module uses:
- the audit log (PLT-01);
- file storage (PLT-02);
- transactional email (PLT-03);
- notifications (PLT-04);
- global search (PLT-05), the search field in the content header.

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
  resources of erp-api (`id` and `en`). Indonesian follows the friendly professional voice with "kamu"
  ([voice-and-tone.md](../../03-design/voice-and-tone.md), BRD-02). It was formal "Anda" until
  2026-12-08.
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

---

## PLT-04 — Notifications

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

One service stores a notification for a person and delivers it in the app, by email (PLT-03) and by
Web Push to the installed PWA ([ADR 0013](../../adr/0013-web-push-notifications.md)). Approvals
(APR-01) are its first big sender. The missing clock-out reminder (ATT-11) moves onto it.

### User stories
- As an approver, I want to know at once when a request waits for me, on my phone even when the app is
  closed, so that employees do not wait.
- As an employee, I want to know when my request is decided, so that I can plan.
- As a person who works for two companies, I want one list of notifications from all of them, so that
  I miss nothing and land in the right company when I open one.
- As a user, I want to choose which notifications reach me by email or push, so that I am not flooded.
- As a developer, I want one call that stores and delivers a notification in the recipient's language
  and channels, so that features do not each build their own delivery.

### Acceptance criteria
- [ ] Given a module that calls `NotificationService.notify(…)` inside its transaction, then one
      `notifications` row is stored in that transaction, and email and push delivery is queued only
      after the commit. A rollback stores and sends nothing.
- [ ] Given an unregistered type or a payload that fails the type's schema, then `notify` throws
      before anything is stored. Given a disabled account, then nothing is stored or sent.
- [ ] Given a signed-in user, then the bell in the shell shows the number of unread notifications from
      the group level and from every company they can open ("9+" above nine), with the label
      "Notifikasi, 3 belum dibaca".
- [ ] Given the notification list, then it is newest first. Each item has:
  - an icon for its category, a title, a text of at most two lines;
  - the company code, when the user can open more than one company;
  - a relative time and an unread mark.
  
  "Belum dibaca" filters the list.
- [ ] Given a notification, when the user opens it, then it is marked read and the app goes to its
      link. A link about another company carries that company's code, so the app switches company on
      the way (for example a DF18 approval opened while in DF).
- [ ] Given "Tandai semua dibaca", then every unread notification up to the newest one shown is marked
      read. One that arrived in the meantime stays unread.
- [ ] Given a company the user can no longer open, then its notifications are hidden from the list and
      the count.
- [ ] Given "Akun saya → Pengaturan notifikasi" (`/account/notifications`), then every type the user can receive
      is listed by category with the switches "Email" and "Push", starting from the defaults below.
      In-app is always on and shown as "Selalu tampil di aplikasi". A change is saved at once, applies
      in every company, and is audited.
- [ ] Given email on for a type, then the email goes through the PLT-03 queue in the user's language,
      with a title, a short text and a button to the absolute link (built from `APP_ORIGIN`), and none
      of the details listed under "Privacy".
- [ ] Given a browser that supports Web Push and a server with VAPID keys, when the user taps
      "Aktifkan" on the card "Notifikasi push di perangkat ini", then:
  - the browser asks for permission (only after this tap);
  - the device subscribes with the server's public key;
  - the subscription is stored for the current session.
  
  "Kirim notifikasi uji" then sends one to this device.
- [ ] Given iOS or iPadOS when the app is not installed to the Home Screen, then the card explains how
      to install it (iOS 16.4 or later) instead of offering "Aktifkan". Given permission denied, then
      the card explains how to allow notifications in the browser settings.
- [ ] Given "Nonaktifkan di perangkat ini", then the browser unsubscribes and the server deletes the
      subscription.
- [ ] Given push on for a type, then each active subscription of the user receives one encrypted push,
      and the service worker shows it with its title, text, the app icon and a tag, even when the app
      is closed. A newer push with the same tag (for example the same request) replaces the older one.
- [ ] Given a click on a push notification, then an open app window is focused and goes to the link,
      or the app opens at the link, and the notification is marked read.
- [ ] Given the push service answers `404` or `410`, or `403` because the key no longer matches, then
      the subscription is deleted. `429`, `5xx` and network errors are retried with backoff, honoring
      `Retry-After`, up to 5 attempts.
- [ ] Given a session that ended (sign-out, revocation, expiry, password reset), then its subscriptions
      receive nothing more and are deleted.
- [ ] Given a subscription endpoint that is not HTTPS or not on a known push service, then the API
      returns `422` `PUSH_ENDPOINT_NOT_ALLOWED`.
- [ ] Given notifications older than 180 days, then the daily purge deletes them.
- [ ] Given the missing clock-out reminder (ATT-11), then it is sent as `attendance.clock_out_reminder`
      (in the app, by push and by email by default), and its email keeps the current template.
- [ ] At 360 px the list is a full-screen page and the settings fit without horizontal scroll. From
      768 px the bell opens a panel.

### Business rules and edge cases
- **The contract** (shared with APR-01 and the leave and attendance modules):

  ```ts
  type NotificationChannel = 'in_app' | 'email' | 'push';

  interface NotifyInput {
    userId: string;
    companyId?: string | null; // the company the notification is about; null for account-level ones
    type: NotificationType; // a registered type, for example 'approval.requested'
    payload: unknown; // checked against the type's zod schema
    channels?: NotificationChannel[]; // narrows the type's channels; never forces one the user turned off
    dedupeKey?: string; // a second notification with the same user, type and key is ignored
  }

  interface NotificationService {
    /** The new notification's ID, or null when skipped (disabled account, duplicate key). */
    notify(input: NotifyInput): Promise<string | null>;
    notifyMany(inputs: readonly NotifyInput[]): Promise<(string | null)[]>;
  }
  ```

  - Call it inside the caller's transaction: a tenant request, a per-company job, or the group context.
    In a tenant context, `companyId` must be the current company (RLS checks it).
  - Delivery by email and push is queued with `DbContext.afterCommit()`.
- **Notification types** are defined in code by the module that sends them. Each has:
  - a name `<module>.<event>` and a category (`approvals`, `requests`, `attendance`, `leave`,
    `account`);
  - whether it has an in-app entry, and its default email and push settings;
  - a zod payload schema;
  - the push time-to-live (24 hours by default, 4 hours for reminders);
  - an optional dedicated email template;
  - the audience whose settings list it (for example Group Super Admins only);
  - a renderer, `render(locale, payload, variant)` → `{ title, body, path }`. The `full` variant is
    for the app. The `public` variant is for push and email (see "Privacy").
- **Defaults in Phase 3:**

  | Type | Category | Sent by | In-app | Push | Email |
  |---|---|---|---|---|---|
  | `approval.requested` | Persetujuan | APR-01 | yes | on | on |
  | `approval.reminder` | Persetujuan | APR-01 | no (the inbox badge already shows it) | on | on |
  | `approval.cancelled` | Persetujuan | APR-01 | yes | off | off |
  | `approval.unassigned` | Persetujuan | APR-01, to Group Super Admins | yes | on | on |
  | `approval.decided` | Pengajuan | APR-01 | yes | on | on |
  | `attendance.clock_out_reminder` | Absensi | ATT-11 | yes | on | on |
  | Leave types | Cuti | LEV specs | set there | set there | set there |

- **Which channels are used:**
  - **in-app:** stored whenever the type has an in-app entry, whatever the settings;
  - **email:** when the type allows it, the caller's `channels` allow it, and the user's setting (or
    the default) is on;
  - **push:** the same, plus the server has VAPID keys and the user has at least one active
    subscription.
- **Rendering:**
  - In-app text is rendered when the list is read, in the user's current language. A new type
    therefore needs strings in erp-api only.
  - Push and email are rendered when they are sent, in the recipient's language.
  - Payloads hold IDs, names, local dates and codes, not finished sentences.
  - Example (`id`, public variant): title "Persetujuan baru", text "Andi Pratama mengajukan cuti untuk
    10–12 Des 2026."
- **Links:** the payload's path is relative to the company (`approvals/<id>`). The API returns the full
  web path with the company code (`/df/approvals/<id>`). Account-level notifications use plain paths
  (`/account/…`). If the user lost access to the company, the app shows its no-access page.
- **Privacy:**
  - Push and email never carry reasons (of requests or rejections), leave type names (they can
    reveal health information), attachments, locations, coordinates, phone numbers, email addresses or
    balances. The app may show more, because it is behind the sign-in.
  - Push payloads are encrypted end to end (RFC 8291). Push services see the endpoint, the time and
    the size, not the content.
  - The push payload is JSON of at most 2 KB: `{ v: 1, id, title, body, url, tag }`.
- **Tenant rules:**
  - Notifications belong to a **person**, not to a company. One person has one list across companies.
  - `company_id` says which company a notification is about. It comes from the sender's tenant
    context, so a company can only create notifications about itself.
  - They are read in the **self context**, so a user reads only their own rows, and no company admin
    can read anyone's notifications.
  - The list and the count leave out the companies the user can no longer open (`OpenableCompanies`).
- **Unread count and badges:**
  - The web app reads `unread-count` when it regains focus, every 60 seconds while visible, and when
    the service worker reports a push.
  - Where the Badging API exists (installed apps on Chromium and on iOS 16.4+), the app icon shows the
    unread count while the app runs. The service worker sets a plain badge when a push arrives.
- **Retention:** notifications are deleted 180 days after they are created, read or not.
- **Push subscriptions:**
  - There is one per browser profile on a device. It is stored by endpoint: when someone else signs in
    on the same browser and turns push on, the row moves to them.
  - It belongs to the session that registered it. Delivery skips and deletes subscriptions whose
    session is no longer active. Signing out also unsubscribes in the browser. A shared or lost device
    therefore stops receiving notifications.
  - A user has at most 10. Adding an eleventh removes the oldest.
  - At start (at most once a day per device), the app compares the browser's subscription with the
    server's public key and stored endpoint, and subscribes again when they differ.
    `pushsubscriptionchange`, where the browser has it, re-subscribes from the service worker.
  - **Endpoint allowlist** (against server-side request forgery): HTTPS only, no IP address, and a
    host under `fcm.googleapis.com`, `push.services.mozilla.com`, `push.apple.com` or
    `notify.windows.com`. `WEB_PUSH_ALLOWED_HOSTS` can extend the list.
  - The keys `p256dh` and `auth` are never logged.
- **Web Push configuration** ([ADR 0013](../../adr/0013-web-push-notifications.md)):
  - `WEB_PUSH_VAPID_PUBLIC_KEY`, `WEB_PUSH_VAPID_PRIVATE_KEY` (a secret) and `WEB_PUSH_SUBJECT` (a
    `mailto:` or `https:` contact, never localhost);
  - `pnpm cli push:vapid-keys` prints a new key pair;
  - without keys, push is off: `GET /push/config` answers `enabled: false`, and the settings say
    "Notifikasi push belum tersedia.";
  - rotating the keys makes every device subscribe again at its next start.
- **iOS and iPadOS:**
  - Web Push works only in a web app added to the Home Screen, on version 16.4 or later.
  - Permission is asked only after a tap.
  - Every push shows a notification. Silent pushes are not used, because Safari stops delivering to
    sites that send them.
- **The service worker** moves to vite-plugin-pwa's `injectManifest` strategy (`src/sw.ts`). It keeps
  the precache, the offline app shell and the update prompt, and adds:
  - `push`: show the notification, set the badge, and tell open windows to refresh their counts;
  - `notificationclick`: focus a window of the app and send it to the link, or open one;
  - `pushsubscriptionchange`: subscribe again and send the new subscription to the API.
- **Delivery:**
  - `notification.deliver` (one job per notification) reads the person's settings, language, email
    and account status, queues the email on PLT-03's `email` queue, and adds one `notification.push`
    job per active subscription.
  - `notification.push` sends one push with its time-to-live, `Urgency: normal` and a `Topic` from the
    tag, so a push service that still holds an older push for the same request replaces it.
  - Job data holds the notification ID, user, type, company and payload. Completed jobs are removed.
    Failed jobs keep only the type, the user and the error, as in PLT-03.
- **No batching:** each notification is its own email and push. The daily approval reminder is the
  only digest (see the open questions).
- **ATT-11 moves to this service.** The reminder job calls `notify` with `attendance.clock_out_reminder`
  and a `dedupeKey` for the day. `clock_out_reminded_at` stays. The email template
  `attendance_clock_out_reminder` becomes this type's email template. The attendance spec gets a note
  when this is built.
- **Error codes:**
  - `PUSH_DISABLED` (`409`): the server has no VAPID keys;
  - `PUSH_ENDPOINT_NOT_ALLOWED` (`422`);
  - `NOTIFICATION_TYPE_UNKNOWN` (`422`): in the settings;
  - test pushes are limited to 5 per hour per user (`429` `RATE_LIMITED`).
- **Web route:** `/notifications` is a new top-level route. `NOTIFICATIONS` is longer than the 10
  characters a company code may have, so it cannot clash, but it is added to ORG-02's reserved list
  for completeness.

### Data model

**`notifications`** (per person, with an optional company)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | UUIDv7, generated in the app (see RLS) |
| `user_id` | `uuid` | References `users(id)`. The recipient |
| `company_id` | `uuid` null | References `companies(id)`. The company the notification is about |
| `type` | `text` | A registered type |
| `payload` | `jsonb` | Checked against the type's schema; at most 4 KB |
| `dedupe_key` | `text` null | A partial unique index on `(user_id, type, dedupe_key) WHERE dedupe_key IS NOT NULL` |
| `created_at` | `timestamptz` | |
| `read_at` | `timestamptz` null | |

- Indexes: `(user_id, created_at DESC, id DESC)` for the list, `(user_id) WHERE read_at IS NULL` for the
  count, `(created_at)` for the purge, and `(company_id)`.
- **RLS is forced.** The table has `company_id`, so the guard test requires it, and the rows hold
  tenant-derived text. The policies:
  - `self_read` (SELECT): `user_id = app.user_id`;
  - `self_update` (UPDATE, **new name**): the same condition in `USING` and `WITH CHECK`. `erp_app` may
    update only `read_at` (a column grant);
  - `tenant_or_group_insert` (INSERT): `company_id IS NULL`, or the current company, or the group
    context;
  - `group_purge` (DELETE, **new name**): `app.scope = 'group'`, used only by the purge job.
- There is no tenant read policy. A company context can create notifications about itself, but never
  read them.
- Senders insert without `RETURNING`, because their context cannot read the new row. The ID comes from
  the app's UUIDv7 helper.
- **Why the self context:** a notification is one person's message, read in one list across companies,
  like their own employments and role assignments, which already use `self_read`. A tenant policy
  would let any code in a company context read other people's notifications, and a table without RLS
  would break the rule that every table with `company_id` has forced RLS.
- The two new policy names need an amendment to
  [ADR 0009](../../adr/0009-rls-session-contexts.md) and to the RLS guard test's list. The guard test
  should require `self_update` to read `app.user_id`, and `group_purge` to read `app.scope`.

**`notification_preferences`** (group-scoped, no RLS): `user_id`, `type`, `email` (`boolean`), `push`
(`boolean`), `updated_at`. Primary key `(user_id, type)`. A row exists only for a type the person
changed. Unknown types (a type removed from the code) are ignored.

**`push_subscriptions`** (group-scoped, no RLS, like `sessions`)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | |
| `user_id` | `uuid` | References `users(id)`. Indexed |
| `session_id` | `uuid` | References `sessions(id)` `ON DELETE CASCADE` |
| `endpoint` | `text` UNIQUE | HTTPS, at most 1,000 chars, an allowed host |
| `p256dh`, `auth` | `text` | The subscription's keys (base64url). Never logged |
| `vapid_key_id` | `text` | A short hash of the public key used, to spot devices after a key rotation |
| `device` | `jsonb` | `{ label, kind }` from the IAM-04 user-agent parser |
| `created_at` | `timestamptz` | |
| `last_success_at`, `last_failure_at` | `timestamptz` null | |
| `failure_count` | `int` | Consecutive failures |

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read, mark as read, settings, own push subscriptions, test push | authenticated (session-only routes) | self |
| Send notifications | internal service only | — |
| `push:vapid-keys` | server access (CLI) | — |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/notifications` | `?unread=true&limit=&cursor=` → `{ data: [{ id, type, category, title, body, url, company: { id, code, displayName } \| null, createdAt, readAt }], nextCursor }` |
| GET | `/api/v1/notifications/unread-count` | `{ count }` |
| POST | `/api/v1/notifications/{id}/read` | → `204` (also for a notification already read) |
| POST | `/api/v1/notifications/read-all` | `{ upTo }`, the `createdAt` of the newest notification shown → `{ updated }` |
| GET | `/api/v1/me/notification-preferences` | `[{ type, category, inApp, email: { value, default }, push: { value, default } }]` for the types the user can receive |
| PUT | `/api/v1/me/notification-preferences` | `{ items: [{ type, email?, push? }] }` → `204` |
| GET | `/api/v1/push/config` | `{ enabled, vapidPublicKey }` |
| PUT | `/api/v1/me/push-subscriptions` | `{ endpoint, keys: { p256dh, auth } }` → `{ id }`. Stored for the current session |
| GET | `/api/v1/me/push-subscriptions` | `[{ id, device, createdAt, lastSuccessAt, current }]` |
| DELETE | `/api/v1/me/push-subscriptions/{id}` | → `204` |
| POST | `/api/v1/me/push-subscriptions/{id}/test` | Sends a test push → `202` |

None of these takes `X-Company-Id`. They are added to the session-only route list.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Bell (shell) | In the TopAppBar between the company switcher and the avatar; 44 px; a count badge | At the top right of the content header | Same |
| Notifikasi (`/notifications`) | Full-screen page: "Semua"/"Belum dibaca" SegmentedControl, NotificationItems, "Tandai semua dibaca" in the top bar menu, infinite scroll; empty state "Belum ada notifikasi." | A panel from the bell (at most 400 px wide and 70dvh) with the latest 20 and "Lihat semua" | Same as tablet |
| Pengaturan notifikasi (`/account/notifications`, AccountLayout; called "Notifikasi" until 2026-12-09) | The card "Notifikasi push di perangkat ini" (state and action), then the types grouped by category, each row with "Email" and "Push" switches (44 px) and "Selalu tampil di aplikasi"; then "Perangkat dengan notifikasi push" with "Hapus" | Same | Section menu and page |
| Push prompt card | On Home and on the approvals inbox when push is supported and the permission is undecided: "Aktifkan notifikasi agar Anda tahu saat ada pengajuan baru." with "Aktifkan" and "Nanti saja" (hidden for 30 days on this device) | Same | Same |
| Install guide (iOS) | Bottom sheet: tap "Bagikan", choose "Tambahkan ke Layar Utama", open the app from the Home Screen, then tap "Aktifkan" | Dialog | Dialog |

New shared components: NotificationBell, NotificationList and NotificationItem, PushPermissionCard,
InstallGuideSheet.

### Notifications and jobs
- Queue `notifications`:
  - `notification.deliver`;
  - `notification.push`: 5 attempts, backoff from 1 minute, `Retry-After` honored;
  - `notifications.purge`: daily at 03:30 WIB, in the group context.
- Email: a new PLT-03 template `notification` (title, text and a button, in `id` and `en`). A type may
  name its own template instead, as ATT-11 does.

### Audit
- `notification_preference` · `update`, with the diff.
- `push_subscription` · `create` and `delete`. Deletions by the system record `actor_type = system`
  and `metadata.reason`: `gone`, `session_ended`, `key_changed` or `limit`.
- `notification` · `purge`: one entry per run, with the count and `actor_type = system`.
- Not audited:
  - storing a notification, because the action that caused it is audited, as with emails;
  - marking as read, because it is the person's own reading state, like a session's `last_seen_at`;
  - test pushes.

### Tests
- Unit:
  - the channel rule (type, caller, settings, VAPID, subscriptions);
  - each type's renderer in `id` and `en`, and that the `public` variant leaves out the private fields;
  - the endpoint allowlist: `http`, IP addresses, private and unknown hosts;
  - the payload size limit;
  - the service worker's handlers as plain functions: the notification options from a payload, and
    the choice of window on click.
- Integration:
  - `notify` stores in the caller's transaction, and a rollback leaves nothing and queues nothing;
  - RLS: `self_read` shows only the user's rows; a tenant context can insert for its own company but
    cannot read; another company is refused; only `read_at` can change; only the group context can
    delete;
  - the count leaves out companies the user can no longer open;
  - delivery against a fake push service: `TTL`, `Urgency`, `Topic`, the VAPID `Authorization` and
    `Content-Encoding: aes128gcm`, and a payload that decrypts;
  - `410` deletes the subscription, `429` retries, an ended session receives nothing;
  - disabled users are skipped, and the settings are honored;
  - the email reaches Mailpit in the recipient's language;
  - the purge.
- HTTP: the session-only routes; validation; `NOTIFICATION_TYPE_UNKNOWN`; `PUSH_ENDPOINT_NOT_ALLOWED`;
  the test-push limit.
- E2E (typed mock API):
  - the bell count, the list and "Tandai semua dibaca";
  - Rina, in DF, opens a DF18 notification and lands in DF18;
  - the settings switches;
  - the push card in each state (not supported, iOS not installed, undecided, denied, on), with
    `Notification` and `PushManager` mocked;
  - responsive and axe checks.
- Full stack: a real push to a Chromium profile in a local run, and the ATT-11 reminder as an in-app
  notification and an email.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #46 (migrations `0043` and `0044`).
  - **RLS on `notifications`:**
    - `self_read`;
    - `self_update`, a new policy name: `erp_app` may update only `read_at`;
    - `tenant_or_group_insert`;
    - `group_purge`, a new policy name for `DELETE` in the group context;
    - `group_read`, because PostgreSQL needs `SELECT` for the purge's `DELETE … WHERE`.

    The RLS guard test knows both new names.
  - **Types without an in-app entry,** such as `approval.reminder`, are stored with `in_app = false`.
    They are kept for delivery and dedupe only, and are never listed or counted.
  - **Push delivery:**
    - the request goes out with `fetch` and does not follow redirects;
    - the endpoint host must be in `WEB_PUSH_ALLOWED_HOSTS`;
    - `notification.push` tries 5 times, with backoff from 1 minute that honours `Retry-After`;
    - `404`, `410` and `403` delete the subscription;
    - subscriptions of ended sessions are skipped and deleted;
    - a person can have at most 10 devices, and 5 test pushes per hour (`429` `RATE_LIMITED`);
    - `WEB_PUSH_SUBJECT` defaults to the `MAIL_FROM` address;
    - `pnpm cli push:vapid-keys` prints a key pair. Without keys, push is off (`409` `PUSH_DISABLED`).
  - **Other error codes:**
    - `PUSH_ENDPOINT_NOT_ALLOWED` (`422`);
    - `NOTIFICATION_TYPE_UNKNOWN` (`422`).
  - **The purge** runs daily at 03:30 WIB on the `notifications` queue. It removes notifications older
    than 180 days and is audited once per run.
  - **ATT-11** now sends `attendance.clock_out_reminder` through `notify`:
    - in-app, push and email, with a 4-hour TTL and a per-day `dedupeKey`;
    - the email keeps the `attendance_clock_out_reminder` template;
    - the push and the public in-app text name no place.
  - **Seed:** two sample clock-out reminders in DF, for Rina Wijaya and Andi Pratama.
- **Web:** built in erp-web #40 (the service worker) and #41.
  - **The service worker** uses `injectManifest` with `src/sw.ts`.
    - The push logic is in `src/sw/push.ts` as plain functions with unit tests.
    - `tsconfig.sw.json` type-checks the worker against the `WebWorker` library.
    - A payload the worker cannot read still shows a notification, because Safari stops delivering to
      sites that receive a push without one.
  - **The bell on tablet and desktop** sits in a new content header of the shell
    (`AppShell.headerActions`). The header scrolls with the page, because many side panels stick to the
    top of the viewport.
  - **"Tandai semua dibaca"** is in the page header of `/notifications`, not in a top bar menu.
  - **The app icon badge** is set only when the app runs standalone. It shows only on installed apps
    anyway, and headless Chromium crashes on `setAppBadge`.
  - **Notifications about another company** carry its code, so opening one switches the company.
  - **Push on the device:**
    - a daily check at start re-subscribes after a key rotation;
    - signing out unsubscribes in the browser;
    - the push prompt card is on Home and at the top of "Menunggu" in the approvals inbox.
  - **Full-stack check (2026-12-04):** with throwaway VAPID keys, `GET /push/config` answered
    `enabled: true`. The approval and leave emails arrived in Mailpit, and the bell read "Notifikasi, 3
    belum dibaca". Delivery to a real browser was not tried, because headless Chromium denies the
    notification permission.
  - **E2E:** pushes are delivered through the DevTools protocol (`ServiceWorker.deliverPushMessage`).
    Headless Chromium never grants the notification permission, so the notification itself is covered
    by unit tests.

### Later changes (OPS-05, 2026-12-08)
- **`account.security`** (category `account`; in-app and email, never push). It tells the person about
  `mfa_enabled`, `mfa_disabled`, `mfa_reset`, `recovery_codes_regenerated`, `recovery_code_used` (with
  `remaining`) and `mfa_locked`. Built in erp-api #59.
- **`emailLocked`:** a type can force its email on. The settings answer carries `locked` for each
  channel, and turning a locked email off answers `422 NOTIFICATION_EMAIL_LOCKED`. `account.security` is
  the first locked type, because a stranger with the password must not be able to silence it.

### Later changes (2026-12-09): the settings get their own name
Owner decision, 2026-12-09: the user menu showed two kinds of "Notifikasi" (the bell's list and the
settings), which read as the same thing.

- The settings are **"Pengaturan notifikasi"** ("Notification settings") everywhere: the user menu,
  Lainnya, the "Akun saya" section menu and hub, and the page title. "Notifikasi" is only the list.
- The list page (`/notifications`) links to "Pengaturan notifikasi" beside "Tandai semua dibaca".
- The footer of notification emails says "Akun saya → Pengaturan notifikasi" ("My account →
  Notification settings").
- Built in erp-web #74 and erp-api #68. The full change is under PPL-05's change "the user menu fits
  each width" in [people.md](people.md).

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. Are the default channels in the table above right? Proposed: yes.
2. Is the in-app entry always on (only email and push can be turned off)? Proposed: yes.
3. How long are notifications kept? Proposed: 180 days, read or not.
4. Does a push subscription end with the session that created it? Proposed: yes, so a shared or lost
   device stops receiving notifications.
5. Do push and email show only names, request types and dates, never reasons or leave types? Proposed:
   yes.
6. Is marking as read left out of the audit log? Proposed: yes.
7. Does every approval request also send an email when the person has push on? Proposed: yes; each
   person can turn email off. The alternative is to email only people without a push device.
8. Batching and quiet hours: none in the MVP, apart from the daily approval reminder? Proposed: yes.
9. Which contact goes in `WEB_PUSH_SUBJECT`? Proposed: the `MAIL_FROM` address until the owner names a
   mailbox during OPS-01.
10. Is Safari's Declarative Web Push (iOS 18.4+) needed now? Proposed: no; the service worker handles
    every browser.

---

## PLT-05 — Global search

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-10

The owner asked for a search bar in the empty middle of the desktop content header (2026-12-09), next
to the sticky header, the sidebar toggle and the user menu (FND-08 change, erp-web #71). This feature
fills that space. It finds **where to go**: a page, a colleague or a Bantuan article. It does not search
records (requests, attendance days, audit entries) in this version.

### User stories
- As an employee, I want to type "cuti" and jump to the leave page, so I do not have to remember which
  menu holds it.
- As an employee, I want to find a colleague by name and open their profile from anywhere.
- As anyone, I want to find the Bantuan article for my question without opening Bantuan first.
- As a keyboard user, I want one shortcut that opens the search from any page.

### Acceptance criteria
- [ ] Given a signed-in page at 768 px or wider, then the content header shows a search field between
      the sidebar toggle and the bell: "Cari menu, rekan, atau bantuan" with a ⌘K hint (Ctrl K outside
      macOS). Below 768 px, a search icon in the top app bar, before the bell, does the same.
- [ ] Given I click the field, tap the icon or press ⌘K / Ctrl+K anywhere, then the search opens with
      the cursor in the input. It is a centered dialog near the top on tablet and desktop, and a
      full-screen sheet on phones. Pressing the shortcut again, or Esc, closes it.
- [ ] Given the input is empty, then the main menu destinations show as suggestions.
- [ ] Given I type, then results show as I type, grouped as **Menu**, **Rekan kerja** and **Bantuan**,
      up to five per group. Matching ignores case and accents, and matches word prefixes and synonyms
      ("izin" finds Cuti, "absen" finds Absensi), in Indonesian and English.
- [ ] Given ↑/↓, then the active result moves across groups; Enter opens it; a click or tap opens it.
      Opening a result closes the search and navigates.
- [ ] Given at least 2 characters inside a company where I may read the directory, then "Rekan kerja"
      lists matching colleagues of the active company (avatar, name, position), and "Lihat semua di
      Direktori" opens Direktori with the same query (`?q=`).
- [ ] Given no result in any group, then BILO `search` shows "Hmm, belum ketemu “{{query}}”" with links
      to Bantuan and, when allowed, Direktori.
- [ ] Given the device is offline, then Menu and Bantuan still work, and "Rekan kerja" says that
      colleagues can be searched when online.
- [ ] Given the colleague search fails, then that group shows a compact error with "Coba lagi", and
      the other groups still work.
- [ ] Given the group area (`/group`), then Menu lists the group pages and there is no colleague group.

### Business rules and edge cases
- **Menu** comes from the same role-aware navigation list as the sidebar (`useNavItems`), plus the
  account sections and the way into the group area when allowed. It never offers a page the person
  cannot open. Each entry has synonyms in the `common` namespace, in both languages.
- **Rekan kerja** calls the existing `GET /api/v1/directory?query=&limit=5` after a 250 ms pause, with
  at least 2 characters. It shows exactly what Direktori shows, under the same visibility rules
  (PPL-03). Stale answers are dropped when the query changes.
- **Bantuan** uses the in-house Bantuan search (`help-search.ts`, OPS-06) over the articles the person
  can see, offline included.
- Ranking: a title or label match ranks above a synonym or keyword match. Within a tie, the menu order
  or the article order applies.
- **Privacy:** queries are not stored or logged anywhere, are not sent anywhere but the directory
  endpoint, and never appear in error reports. There are no recent searches in this version.
- The shortcut works while the search is closed and no other dialog is open. Inside text fields it
  still works, because ⌘K / Ctrl+K types nothing.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Search menu and Bantuan | signed in | own navigation and articles |
| Search colleagues | `people.directory.read` | active company, PPL-03 visibility |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/directory` | Existing (PPL-03): `?query=&limit=5` for the colleague group |

No new endpoint and no API change.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Entry point | Search icon in the top app bar, before the bell | Search field in the content header, after the toggle (it shrinks to fit) | Search field in the content header, after the toggle, up to 28 rem wide |
| Search | Full-screen sheet: the input on top with "Batal", results as a list below | Centered dialog near the top, up to 36 rem wide, results scroll inside | Same as tablet, with ⌘K and ↑↓ ↵ hints in the footer |

### Notifications and jobs
- None.

### Audit
- None: searching reads only, as in Direktori and Bantuan.

### Tests
- Unit: matching (case, accents, word prefixes, synonyms in both languages), ranking, the Menu source
  follows permissions, no colleague group without `people.directory.read` or in the group area,
  stale directory answers are dropped, offline and error states, and the keyboard (⌘K, ↑/↓, Enter, Esc).
- E2E: ⌘K opens the search on desktop; "cuti" then Enter opens Cuti; a colleague opens their profile;
  "Lihat semua di Direktori" carries the query; the phone icon opens the full-screen sheet; axe on the
  open search in both themes; no overflow at 360, 768 and 1280 px.

### Implementation notes (2026-12-10)
- **Web:** built in erp-web #75, in `src/modules/platform/search/`:
  - `global-search.tsx`, in the shell: `SearchField` (the header), `SearchButton` (the phone's top
    bar), `useSearchShortcut` and `GlobalSearch`, which loads the dialog on first use (3 KB gzip stay
    in the shell). The first CI run bundled everything with the shell, Bantuan's article content
    included, and Lighthouse on `/df/leave` fell to 51, under its floor of 55;
  - `search-dialog.tsx`, loaded on first use (and on hover or focus of the field and the icon): a
    WAI-ARIA combobox whose input keeps focus and points at the active option
    (`aria-activedescendant`). Options are links with `role="option"`, so a click, a tap or Enter
    (which clicks the active one) navigates, and the search closes;
  - `menu-search.ts`: the index and ranking, reusing Bantuan's `normalizeWords`;
  - `use-menu-entries.ts`: the entries from `useNavItems`, plus "Notifikasi" and the account pages.
    Each entry's keywords hold its label in both languages, the synonyms
    (`common:globalSearch.synonyms`) in both languages, and the name of its sidebar group, which also
    shows beside it ("Pengaturan · Pengaturan perusahaan").
- **Details decided while building:**
  - "Rekan kerja" disappears when no colleague matches and the other groups have results; when
    nothing matches at all, BILO's empty state offers Bantuan and Direktori;
  - after an error, "Coba lagi" is an option of the colleague group, so the keyboard reaches it;
  - an answer is shown only for the query on screen: while the 250 ms pause or the request runs, the
    group says "Mencari rekan kerja…";
  - the Bantuan strings are a lazy namespace: the group appears once they have loaded (they are
    precached, so offline too);
  - ⌘K / Ctrl+K is matched by `event.code`, so it also works on non-Latin keyboard layouts.
- **Guides:** "Mengenal BILO" gains a step for the search.
- **API:** no change.

### Open questions
Resolved on 2026-12-10: the owner approved the spec with every recommendation.
1. Sources in this version: pages, colleagues and Bantuan. Records such as a request by its number
   are left for later, since they need a new API and a permission review.
2. Phones: the search icon in the top app bar, before the bell.
3. Recent searches: none, for privacy.
