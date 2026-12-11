# Operations

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

Operations covers what the platform needs before real people depend on it (Phase 4, "Rollout and
hardening"):
- **OPS-04 Monitoring:** error tracking with Sentry, heartbeats for the scheduled jobs, uptime checks,
  log retention, and an in-app "Status sistem" page for Group Super Admins;
- **OPS-05 Security hardening:** TOTP two-factor authentication for admins, HTTP security headers and
  the Content-Security-Policy, the dependency audit routine, a permission review, and the UU PDP
  privacy notes with an in-app "Kebijakan privasi" page;
- **OPS-06 User guides and feedback:** "Bantuan", an in-app guide per role that works offline, with
  contextual links from pages, and "Kirim masukan", an in-app feedback form;
- **OPS-07 Performance:** a mobile Lighthouse gate and a bundle size budget in erp-web CI, and slow
  request and slow query logs in erp-api;
- **OPS-08 Page data preloading** (follow-up to OPS-07): the page's code loads with the session and
  its data with its code, code for what the first screen does not show loads later, and small chunks
  merge, so the data pages paint their content sooner without shifting and the Lighthouse gate can
  rise.

OPS-01 to OPS-03 (staging, production, backups) are deferred while the project runs locally
(2026-12-03). Everything here that needs a server is specified **ready for deployment**: the code,
configuration and documents ship now, and each feature lists its **deferred live checks**, which
OPS-01 runs.

**Who uses it:**
- every user: 2FA (required for admins, optional for others), Bantuan, Kirim masukan and the privacy
  page;
- Group Super Admins: "Status sistem", the feedback inbox and 2FA resets;
- the operator (the owner and the developer): Sentry, uptime alerts and logs.

**Where the code lives:**
- erp-api:
  - `src/monitoring/` (Sentry setup, the scrubber, job monitoring, the worker heartbeat and the status
    service);
  - `src/iam/mfa/` (2FA);
  - `src/platform/feedback/` (feedback);
  - the slow request and slow query logs in `src/logging/` and `src/db/`.
- erp-web:
  - `src/lib/monitoring.ts` (error reporting, Sentry loaded on demand);
  - `src/modules/help/` (Bantuan and the feedback form);
  - `src/modules/iam/mfa/` (2FA screens);
  - `src/modules/platform/system-status/` and `src/modules/platform/feedback/` (admin pages);
  - `src/modules/privacy/` (the privacy page);
  - the bundle budget script and the Lighthouse configuration.
- Superproject:
  - `infra/caddy/security.caddy` (headers and CSP, wired at OPS-01);
  - `docs/04-engineering/privacy.md` and `docs/04-engineering/permission-review.md`;
  - `.github/dependabot.yml`.

**Relations:**
- IAM (sessions, login, roles: [identity-and-access.md](identity-and-access.md));
- PLT-02 files and PLT-04 notifications ([platform-services.md](platform-services.md));
- ORG-02's reserved company codes ([organization.md](organization.md));
- the design system ([components.md](../../03-design/components.md)), BILO
  ([bilo.md](../../03-design/bilo.md)) and the voice ([voice-and-tone.md](../../03-design/voice-and-tone.md)).

Every mutation is audited (PLT-01). Database contexts follow
[ADR 0009](../../adr/0009-rls-session-contexts.md).

**Decisions behind this module:**
- [ADR 0015](../../adr/0015-sentry-error-tracking.md): Sentry for error tracking (Proposed);
- [ADR 0016](../../adr/0016-totp-2fa-and-qr-library.md): TOTP 2FA and the QR library (Proposed);
- [ADR 0017](../../adr/0017-lighthouse-ci-and-bundle-budget.md): Lighthouse CI and the bundle budget
  (Proposed).

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md). Every new table is group-scoped (no
`company_id`, no RLS, guarded by the API), like `users` and `sessions`.

**`user_mfa`** (OPS-05; group-scoped): one row per user with TOTP set up or being set up.

| Column | Type | Rules |
|---|---|---|
| `user_id` | `uuid` PK | References `users(id)` |
| `status` | `text` | `pending` (setup started, not confirmed) or `active` (`CHECK`) |
| `secret_encrypted` | `bytea` | AES-256-GCM: 12-byte IV ‖ ciphertext of the 20-byte secret ‖ 16-byte tag. The user ID is the additional authenticated data, so a row cannot be copied to another user |
| `key_id` | `text` | The first 8 hex characters of SHA-256 of the encryption key that sealed it (key rotation) |
| `pending_expires_at` | `timestamptz` null | Set while `pending`: 15 minutes after the setup started |
| `confirm_attempts` | `smallint` | Wrong codes on a pending setup. After 5, the setup must start again |
| `last_used_step` | `bigint` null | The last accepted TOTP time step. A code whose step is not greater is refused (no replay) |
| `enabled_at` | `timestamptz` null | Set when it becomes `active` |
| `created_at`, `updated_at` | `timestamptz` | |

**`user_recovery_codes`** (OPS-05; group-scoped)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | |
| `user_id` | `uuid` | References `users(id)` `ON DELETE CASCADE`. Indexed |
| `code_hash` | `text` | argon2id (PHC string) of the normalized code, with the password parameters |
| `created_at` | `timestamptz` | |
| `used_at` | `timestamptz` null | Set once, atomically (`WHERE used_at IS NULL`) |

Ten codes per set. Regenerating deletes the user's earlier rows. Turning 2FA off or an admin reset
deletes them all.

**`sessions`** (OPS-05, new columns)
- `mfa_verified_at` (`timestamptz` null): when this session passed a second factor (a code at sign-in,
  or the confirmation code of a setup made in it). Null for sessions created with a password alone.
- `mfa_method` (`text` null): `totp`, `recovery_code` or `setup` (`CHECK`).
- `revoked_reason` gains `mfa_enabled` (the other sessions, when 2FA is turned on) and `mfa_reset` (an
  admin reset). It is a `CHECK` list, so a new migration widens it. Applied migrations are never edited.

**`feedback`** (OPS-06; group-scoped)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | `uuidv7()` |
| `reporter_user_id` | `uuid` | References `users(id)`. Indexed |
| `category` | `text` | `bug`, `suggestion` or `question` (`CHECK`) |
| `message` | `text` | 10–2,000 characters after trimming (`CHECK` on `char_length`) |
| `attachment_file_id` | `uuid` null | References `files(id)`. A `feedback_attachment` file of the reporter |
| `context_company_id` | `uuid` null | References `companies(id)`. The company that was active when the form was sent |
| `route` | `text` | The web path only (no query, no fragment), at most 300 characters |
| `app_version`, `app_release` | `text`, `text` null | erp-web's version and git SHA |
| `user_agent` | `text` | From the request header, truncated to 500 characters. Parsed into browser, system and device kind at read time with the IAM-04 parser |
| `client` | `jsonb` | `{ viewport: { width, height }, displayMode, language, timezone, online, requestId?, errorEventId? }`, checked by zod |
| `status` | `text` | `new`, `in_review` or `done` (`CHECK`). Default `new` |
| `admin_note` | `text` null | Internal, at most 2,000 characters. Never shown to the reporter |
| `status_changed_at`, `status_changed_by` | `timestamptz` null, `uuid` null | The last status change and who made it |
| `resolved_at` | `timestamptz` null | Set when the status becomes `done`, cleared when it leaves `done` |
| `created_at`, `updated_at` | `timestamptz` | |

- Indexes: `(status, created_at DESC, id DESC)` for the inbox, `(created_at DESC, id DESC)`,
  `(reporter_user_id, created_at DESC)` for "Masukan saya", and `(resolved_at) WHERE resolved_at IS NOT
  NULL` for the purge.
- **Why `context_company_id` and not `company_id`:** a feedback item belongs to the group and to its
  reporter, not to a company. Company admins never read it. The company is context, like the route and
  the app version. The RLS guard test requires forced RLS on every table with a `company_id` column, and
  that rule is for tenant-owned rows, so the column is named for what it is.

**`files`** (OPS-06 change): new purpose `feedback_attachment`.
- **Limits:** PNG, JPEG or WebP, at most 5 MB.
- **Scope:** a new third scope, `group`: no company, and readable only through the feedback endpoints.
  Today's two scopes are `shared` (any signed-in user) and `company`.
- **One new migration:**
  - widens the `files_purpose` check;
  - widens `files_company_by_purpose` to `(purpose IN ('group_logo', 'avatar', 'feedback_attachment')) = (company_id IS NULL)`;
  - narrows the `shared_read` policy to `company_id IS NULL AND purpose IN ('group_logo', 'avatar')`,
    so a screenshot is never readable as a shared image;
  - adds a `self_read` policy (SELECT where `company_id IS NULL AND owner_user_id = app.user_id`), so
    the uploader can complete the upload and attach the file in the self context;
  - adds a `group_read` policy (SELECT where `app.scope = 'group'`) for the feedback inbox.

  `self_read` and `group_read` are existing policy names, so the guard test's list does not change.
  Soft deletes by the purge use the existing `shared_update` policy in the group context.
- `GET /files/{id}/url` refuses the purpose with `404`, as it does for `request_attachment`.

**Redis keys** (no tables). All keys are prefixed `erp:`.

| Key | Feature | Content and lifetime |
|---|---|---|
| `erp:worker:heartbeat:<instanceId>` | OPS-04 | `{ startedAt, at, version, release, queues, smtp: { status, latencyMs, checkedAt } }`, written every 30 s, TTL 10 min |
| `erp:jobs:runs` (hash) | OPS-04 | One field per scheduler ID: `{ startedAt, finishedAt, status, durationMs }` of the last run |
| `erp:status:cache` | OPS-04 | The last status response, TTL 10 s |
| `erp:mfa:challenge:<sha256>` | OPS-05 | `{ userId, attempts }` of a sign-in waiting for its second factor, TTL 5 min |
| `erp:mfa:user:<userId>:failures`, `…:lock` | OPS-05 | Second-factor failures in the window, and the lock |
| `erp:feedback:user:<userId>:hour`, `…:day` | OPS-06 | Submission counters |

**New permissions** (catalog style, in `permission-catalog.ts`; module `platform` or `iam`)

| Code | Scope | Purpose | Feature |
|---|---|---|---|
| `platform.system_status.read` | group | View the system status: dependencies, queues, scheduled jobs and versions | OPS-04 |
| `iam.user_mfa.reset` | group | Reset another user's two-factor authentication | OPS-05 |
| `platform.feedback.read` | group | Read the feedback inbox and its screenshots | OPS-06 |
| `platform.feedback.manage` | group | Change a feedback item's status and admin note | OPS-06 |

They are group permissions, so only group roles hold them. In the MVP that is the Group Super Admin,
through its wildcard. Nothing changes in the company role mapping.

**New web routes** (each added to `e2e/routes.ts`)

| Route | Feature | Frame |
|---|---|---|
| `/group/system` | OPS-04 | Group area |
| `/two-factor-setup` | OPS-05 | Shell-less, `PublicPage` frame, needs a session |
| `/account/security`, `/account/security/setup` | OPS-05 | AccountLayout |
| `/privacy` | OPS-05 | Public, outside `_app`, a long-form variant of the public frame |
| `/help`, `/help/$articleId`, `/help/feedback` | OPS-06 | Signed-in shell, outside any company |
| `/group/feedback`, `/group/feedback/$feedbackId` | OPS-06 | Group area |

`HELP` and `PRIVACY` fit the company-code pattern (`^[A-Z][A-Z0-9]{1,9}$`), so both are added to
ORG-02's reserved codes in erp-api (`RESERVED_COMPANY_CODES`) and in
[organization.md](organization.md) before the routes exist. `two-factor-setup` contains a hyphen, which
the pattern refuses, so it needs no reservation (like `/forgot-password`).

---

## OPS-04 — Monitoring

**Status:** approved · **Owner approval:** approved · **Approved on:** 2026-12-08

Owner decision (2026-12-08): **Sentry SaaS** for error tracking. The SDKs are installed now and stay
off unless a DSN is configured; development has none. Events leave Indonesia, so personal data is
scrubbed before sending, and Sentry is recorded as a processor in the privacy notes (OPS-05).

### User stories
- As the developer, I want unexpected errors from the API, the worker and the browser grouped with their
  release and request ID, so that I can fix bugs before users report them.
- As the operator, I want to be told when a scheduled job stops running or keeps failing, so that
  reminders, accruals and purges never silently stop.
- As the operator, I want an external check that the site and the API answer, with an email when they
  do not, so that an outage is noticed in minutes.
- As a Group Super Admin, I want one page that shows whether the database, Redis, storage, email and the
  worker are healthy, how full the queues are and when each scheduled job last ran, so that I can
  answer "is the system OK?" without server access.
- As an employee, I want my personal data kept out of error reports and logs, so that monitoring does not
  become a leak.

### Acceptance criteria
- [ ] Given no `SENTRY_DSN` (or `SENTRY_WEB_DSN` for the browser), then the SDK is never initialised:
      nothing is sent, the web loads no Sentry code, and the app behaves as today.
- [ ] Given a DSN, when an API handler throws an unexpected error (a `5xx` that is not a
      `ProblemException`), then one Sentry event is sent with:
  - the release (`erp-api@<git SHA>`) and the environment;
  - the route pattern (`GET /api/v1/employees/:id`) and the tags `requestId`, `companyId` (when in a
    tenant context) and `service` (`api`);
  - the user as `{ id }` only;
  - the stack trace.

  Expected problems (`4xx`, and `ProblemException`s such as `NOT_READY`) send nothing.
- [ ] Given a captured API event, then it holds no request body, query string, cookie, `Authorization`
      or `Cookie` header, token, email address, name, phone number or coordinate. A test sends an error
      through a capturing transport with a request that carries all of them, and asserts that none
      reaches the envelope.
- [ ] Given a worker job that fails on its **last** attempt (or with an `UnrecoverableError`), then one
      event is sent with the tags `queue`, `job` and `attempts`, a fingerprint of queue, job and error
      type, and no job data. Earlier attempts that will be retried send nothing.
- [ ] Given a browser error (an uncaught error, an unhandled rejection, a React root error or a route
      error component), then one event is sent with the web release, the route ID (for example
      `/_app/$company/attendance/`) instead of the URL, and the user `{ id }`. API problems with a
      status below 500, offline failures and aborted requests send nothing.
- [ ] Given a browser event, then its URLs carry no query string or fragment (where reset and activation
      tokens live), there are no console or DOM-click breadcrumbs, and fetch breadcrumbs keep only the
      method, the path and the status.
- [ ] Given the service worker hits an error in `push`, `notificationclick` or
      `pushsubscriptionchange`, then it posts `{ type: 'erp:sw-error', message, stack }` to the open app
      windows, and the app reports it with the tag `source: service-worker`.
- [ ] Given a DSN on the worker, when a scheduled job starts, succeeds or fails for good, then a cron
      check-in is sent for its monitor (`in_progress`, `ok` or `error`). The monitor is created or
      updated from code with the job's schedule, timezone, a check-in margin and a maximum runtime, so a
      missed run raises an alert.
- [ ] Given the worker runs, then it writes its heartbeat to Redis every 30 seconds, and every scheduled
      job run records its start, end, status and duration in `erp:jobs:runs`, with or without Sentry.
- [ ] Given `GET /api/health/worker`, then it answers `200 { status: 'ok', lastHeartbeatSeconds }` when
      a heartbeat is at most 90 seconds old, and `503` `WORKER_DOWN` otherwise. It is public, unlogged
      and `no-store`, like the other probes.
- [ ] Given a Group Super Admin on "Status sistem" (`/group/system`), then they see:
  - the overall state ("Semua sistem berjalan normal." or what is wrong);
  - the database, Redis, storage and email (SMTP), each with its state and latency;
  - the worker: up, late or down, with its last heartbeat;
  - every queue with its waiting, active, delayed and failed counts, the age of the oldest waiting job,
    and the last five failures (job, time, attempts and a scrubbed reason);
  - every scheduled job with its schedule, last run (time, result, duration), next run, and an "Overdue"
    badge when it missed its window;
  - the versions (API and worker release, web release), the environment, and which integrations are on
    (error tracking, Web Push, geocoder, 2FA enforcement).
  
  The page refreshes every 30 seconds while visible and has a "Periksa lagi" button.
- [ ] Given a user without `platform.system_status.read`, then the status endpoint returns `403` and the
      page shows the no-access state. The navigation lists it only for holders of that permission.
- [ ] Given a dependency is down, then the status endpoint still answers `200` with that dependency
      `down`. It never hangs: each check has a 2-second timeout, and results are cached for 10 seconds.
- [ ] Given the log hygiene test, when it runs a sign-in, a clock-in, a leave request and an approval
      against the seeded database while capturing every log line of the API and the worker, then no
      seeded email address, full name, phone number or coordinate appears in the output.
- [ ] The status page works at 360 px with cards, and at 1280 px with a two-column layout. Axe passes in
      both themes.

### Business rules and edge cases

**Sentry configuration** ([ADR 0015](../../adr/0015-sentry-error-tracking.md))
- **SDKs:**
  - `@sentry/node` in erp-api, for the API and the worker (one codebase, two processes);
  - `@sentry/react` in erp-web.

  Both are pinned exactly and follow the monthly dependency routine (OPS-05).
- **Projects:** two Sentry projects in the EU data region, `bilo-api` (the API and the worker,
  told apart by the `service` tag) and `bilo-web`. Staging and production share them, separated by
  environment.
- **API and worker configuration** (zod-validated, in `src/config/env.ts`):

  | Variable | Default | Use |
  |---|---|---|
  | `APP_ENVIRONMENT` | `NODE_ENV` | `development`, `test`, `staging` or `production`: the status page, the log field `env` and the Sentry environment |
  | `APP_RELEASE` | unset (`null`) | The git SHA, set by the image build (OPS-01). The status page, the log field `release` and the Sentry release |
  | `SENTRY_DSN` | unset | The API and worker project. Off without it |
  | `SENTRY_ENVIRONMENT` | `APP_ENVIRONMENT` | Optional override |
  | `SENTRY_RELEASE` | `erp-api@<APP_RELEASE>` | Optional override |
  | `SENTRY_SAMPLE_RATE` | `1.0` | The share of error events sent |
  | `SENTRY_TRACES_SAMPLE_RATE` | `0` | Performance tracing. Off by default |
  | `SENTRY_WEB_DSN` | unset | The browser project, handed to the web at runtime (below) |
  | `SENTRY_WEB_TRACES_SAMPLE_RATE` | `0` | Browser tracing. Off by default |

- **Initialisation:** the SDK is initialised in `src/monitoring/instrument.ts`, the first import of
  `main.ts` and `worker.ts`, so it sees every module it instruments. Without a DSN the file does
  nothing. `includeLocalVariables` stays off, because local variables can hold personal data.
- **The web gets its configuration at runtime, not at build time.** The deployment rule is one image per
  commit, promoted from staging to production unchanged ([deployment](../../04-engineering/deployment.md)),
  so a `VITE_SENTRY_DSN` baked into the build could not differ per environment.
  - A new public endpoint, `GET /api/v1/client-config`, returns the browser DSN, the environment and the
    sample rate.
  - The app fetches it after the first render. Only when a DSN is present does it load `@sentry/react`
    with a dynamic `import()`.
  - Builds without a DSN, development and the Lighthouse build therefore ship no Sentry code in the
    initial bundle.
  - Errors raised before the SDK loads are kept in a small buffer (at most 20) and sent once it loads.
  - The web release is `erp-web@<git SHA>`, baked in at build time as `__APP_RELEASE__` from the
    `APP_RELEASE` build variable. CI sets it from `GITHUB_SHA`. Locally it falls back to
    `git rev-parse --short=12 HEAD`, then to `dev`.
- **Source maps:**
  - the web build emits hidden source maps (`build.sourcemap: 'hidden'`). They are not served (Caddy
    answers `404` for `*.map`) and not precached;
  - the deploy workflow uploads them to Sentry at OPS-01, with a CI secret `SENTRY_AUTH_TOKEN`. Until
    then, browser stack traces are minified;
  - the API already runs with `--enable-source-maps`.

**Privacy and scrubbing** (one scrubber in each repo, unit-tested, used by `beforeSend`,
`beforeSendTransaction` and `beforeBreadcrumb`)
- `sendDefaultPii` is `false`. The user is set as `{ id: <user UUID> }` and nothing else: no email,
  username or IP address. A user UUID means nothing outside our database.
- **Requests (API):**
  - drop `request.data`, `request.cookies` and `request.query_string`;
  - drop every header except `user-agent` and `x-request-id`;
  - reduce `request.url` to the path.
- **URLs anywhere** (event URLs, breadcrumbs, stack frame `abs_path`): strip the query and the fragment.
- **Messages and values:** exception messages, breadcrumb messages and `extra` values are scanned and
  masked:
  - email addresses become `[email]`;
  - Indonesian phone numbers (`+62…`, `08…`) become `[phone]`;
  - coordinate pairs (two decimals with four or more digits) become `[coords]`;
  - strings of 32 or more base64url characters become `[token]`;
  - `Bearer …` becomes `Bearer [token]`.
- **Names cannot be found by a pattern.** The rule is therefore:
  - code never puts names, emails or free text from users into error messages, `extra` or tags;
  - only an allowlist of tags is set: `service`, `requestId`, `route`, `companyId`, `queue`, `job`,
    `attempts`, `source`, `locale`.
- **Browser breadcrumbs:**
  - console and DOM breadcrumbs are off, because click targets carry labels such as "Setujui Andi
    Pratama";
  - navigation breadcrumbs keep the route ID;
  - fetch breadcrumbs keep the method, the path and the status.
- **Never enabled:** session replay, user feedback widgets, profiling and screenshots. The replay
  integration is not imported, so it is not in the bundle.
- **Server-side settings, part of the OPS-01 checklist** (a second layer):
  - "Data Scrubber" and "Use Default Scrubbers" on;
  - "Prevent Storing of IP Addresses" on;
  - the shortest event retention the plan offers;
  - the EU data region.

**Capture points**
- **API:** `ProblemDetailsFilter` already logs unexpected `5xx` errors. It also calls `captureException`
  there, with the tags above. The SDK's process handlers report uncaught exceptions and unhandled
  rejections.
- **Worker:**
  - a shared base class for the processors (`MonitoredWorkerHost`) reports `failed` events when the
    attempt was the last one;
  - worker `error` events (lost Redis connections) are reported at most once per 5 minutes per queue,
    so an outage does not flood Sentry.
- **Web:**
  - `src/lib/monitoring.ts` exposes `reportError(error, context)`;
  - the SDK's global handlers cover uncaught errors and unhandled rejections;
  - the React 19 root options (`onUncaughtError`, `onCaughtError`) and the route error components
    (`SessionErrorPage` and the default error component) call `reportError`;
  - an `ApiProblem` is reported only when its status is 500 or more **and** it has no `requestId` from
    the server (the server already reported its own `5xx` errors);
  - a failed dynamic import (a chunk missing after a deploy) is reported at `warning` level.
- **Service worker:** no SDK, because it would grow `sw.js`. Errors go to an open window through
  `postMessage`, and the window reports them. With no window open, the error is lost, which is accepted.
- **Context:**
  - the request ID connects a Sentry event to the API logs and the audit log;
  - the feedback form (OPS-06) sends the last browser event ID with a bug report.

**Scheduled-job monitoring**
- **Every repeatable job** registered with a BullMQ job scheduler is monitored. A job created by a
  scheduler carries that scheduler's ID, which names its monitor. Today's schedulers:

  | Scheduler ID | Queue | Schedule |
  |---|---|---|
  | `iam.sessions.purge` | `iam` | Daily 03:00 WIB |
  | `iam.tokens.purge` | `iam` | Daily 03:15 WIB |
  | `iam.invitations.expire` | `iam` | Daily 01:00 WIB |
  | `people.employments.close:<timezone>` (×3) | `people` | Daily 00:00 in Asia/Jakarta, Asia/Makassar and Asia/Jayapura |
  | `people.import.cleanup` | `people-imports` | Daily 03:00 WIB |
  | `files.cleanup` | `storage` | Daily 02:00 WIB |
  | `notifications.purge` | `notifications` | Daily 03:30 WIB |
  | `attendance.location.anonymize` | `attendance` | Hourly |
  | `attendance.geocode.sweep` | `attendance` | Hourly |
  | `attendance.clockout.remind` | `attendance` | Every 15 minutes |
  | `day.tick` | `attendance-days` | Hourly |
  | `approvals.remind`, `approvals.assignees.verify` | `approvals` | Hourly |
  | `leave.accrual.tick`, `leave.expiry.warn`, `leave.reconcile` | `leave` | Hourly |
  | `leave.imports.cleanup` | `leave` | Daily 03:30 WIB |
  | `platform.feedback.purge` (OPS-06) | `system` | Daily 04:00 WIB |

- **Monitor slugs** are the scheduler IDs in Sentry's slug alphabet: lower case, with `.`, `:` and `/`
  replaced by `-` (`people-employments-close-asia-jakarta`).
- **Monitor settings,** sent with the check-ins (upsert):
  - the crontab and the timezone;
  - a 5-minute check-in margin;
  - the maximum runtime: 10 minutes for hourly and 15-minute jobs, 30 minutes for daily ones;
  - alert after 1 missed or failed check-in for daily jobs, and after 2 for hourly ones.
- **Check-ins:** `in_progress` when the first attempt becomes active, then `ok` on success or `error`
  when the last attempt fails. A retried attempt that later succeeds still ends `ok`.
- **The local record** in `erp:jobs:runs` is written for every run, with or without Sentry. It feeds
  "Status sistem". A scheduled job counts as **overdue** when its last successful start is older than
  twice its interval (about 2 hours for hourly jobs, 30 minutes for the reminder, 26 hours for daily
  ones). Overdue is not checked until the worker has run one full interval since it started.

**Worker heartbeat**
- **What it writes:** every 30 seconds, `erp:worker:heartbeat:<instanceId>` (hostname and process ID)
  with a TTL of 10 minutes. It holds the time of writing, the start time, version and release, the
  queues the worker consumes, and the result of its own SMTP check. A stopped worker's key expires on
  its own, so old instances disappear from the page.
- **The SMTP check:** nodemailer's `verify()` on the worker's transport, every 5 minutes, with a
  10-second timeout. The worker is the process that sends mail, so it reports SMTP, not the API.
- **The worker's state:**
  - **up:** the newest heartbeat is 90 seconds old or less;
  - **late:** the newest heartbeat is older than 90 seconds;
  - **down:** no heartbeat key is left (none in the last 10 minutes).

**Health probes and uptime**
- **Existing probes** (unchanged, [api-conventions.md](../../01-architecture/api-conventions.md)):
  - `GET /api/health` is liveness. It answers `200 { status: 'ok' }`, checks nothing, is `no-store` and
    is left out of the request log;
  - `GET /api/health/ready` is readiness. It runs `select 1` as `erp_app` and a Redis `PING`, each with
    a 2-second timeout. It answers `200 { status: 'ok', checks: { database, redis } }` with each
    check's state and latency, or `503` `NOT_READY` with the same `checks`.
- **New:** `GET /api/health/worker`, as above. Readiness deliberately leaves storage, SMTP and the
  worker out: the API can serve requests without them, and the container must not restart because the
  mail server is slow.
- **The external uptime monitor** (configured at OPS-01; Sentry Uptime Monitoring if the plan includes
  enough monitors, otherwise a free external service, decided at OPS-01):

  | Check | Interval | Pass | Alert |
  |---|---|---|---|
  | `GET https://<domain>/api/health/ready` | 1 min | `200` and `"status":"ok"` in the body | After 2 failures in a row |
  | `GET https://<domain>/` | 5 min | `200` and `<div id="root">` in the body | After 2 failures in a row |
  | `GET https://<domain>/api/health/worker` | 5 min | `200` | After 2 failures in a row |
  | TLS certificate | Daily | More than 14 days left | Once |

**Alert routing**
- **Recipients:** alerts go by email to the **operations contacts**: the owner and the developer
  mailbox, listed in [deployment.md](../../04-engineering/deployment.md) under "Monitoring and alerts".
  They are configured in Sentry and the uptime service, never in code.
- **Sentry issue alerts:** a new issue, a regression, and more than 20 events of one issue in 5 minutes.
- **Sentry cron alerts:** a missed or failed check-in, with the thresholds above.
- **Uptime:** down and recovered.
- **Noise control:** an alert repeats at most once an hour per issue or monitor.
- **No in-app or push alerts in the MVP.** When the worker is down it cannot send notifications anyway.

**Log retention and log hygiene**
- **Format:** the API and the worker write pino JSON lines to stdout (pretty output only in development).
- **Fields** (existing and new):
  - `level`, `time` (ISO UTC), `name` (`erp-api` or `erp-worker`) and `msg`;
  - `requestId`;
  - `req: { id, method, path, remoteAddress }` (no headers, no query string), `res: { statusCode }` and
    `responseTime`;
  - `err: { type, message, stack }`;
  - **new:** `env` and `release` on every line, `userId` on request lines (from the request context),
    and `durationMs` on the slow logs.
- **The rule:** logs never hold names, email addresses (only the SHA-256 hash, as login already does),
  phone numbers, coordinates, addresses, request or response bodies, query strings, cookies, tokens,
  secrets, notification texts, file contents or spreadsheet cells.
- **What logs may hold:** IP addresses and opaque IDs (user, company, request, job), for security and
  tracing, under the 30-day retention.
- **How the rule is enforced:**
  - the existing redaction list (`REDACT_PATHS`) and the request serializers;
  - the log hygiene integration test (acceptance criteria);
  - the code review checklist in [security.md](../../04-engineering/security.md).
- **Retention (applied at OPS-01):**
  - the containers use Docker's `journald` log driver;
  - journald keeps `MaxRetentionSec=30day` and `SystemMaxUse=2G`, whichever comes first, so logs are
    kept about 30 days;
  - `docker logs` still works with that driver;
  - Caddy's access log goes to the same place, with the filters in OPS-05 (no query strings, no
    headers).
- **PostgreSQL** (OPS-01 configuration):
  - `log_min_duration_statement = 1000`;
  - `log_parameter_max_length = 0` and `log_parameter_max_length_on_error = 0`, so parameter values
    (personal data) are never logged;
  - the `pg_stat_statements` extension on, for the slow query review (OPS-07).

**"Status sistem"**
- **Where it lives:** `/group/system`, in the group area. It is listed for holders of
  `platform.system_status.read`: in the sidebar on tablet and desktop, and on the group "Lainnya" page
  on phones.
- **The service:** `SystemStatusService` in the API reads:
  - **database:** `select 1`, the server version and the latest applied migration (from
    `drizzle.__drizzle_migrations`, read as `erp_app`; the grant is added if missing);
  - **Redis:** `PING`, plus the server version and the used memory from `INFO`;
  - **storage:** S3 `HeadBucket`;
  - **SMTP:** the newest worker heartbeat;
  - **queues:** BullMQ `getJobCounts` and the last five failed jobs of each of the 12 queues;
  - **scheduled jobs:** BullMQ's job schedulers (pattern, timezone, next run) joined with
    `erp:jobs:runs`;
  - **integrations:** read from the configuration. It shows whether each is on, never a key or a
    password.
- **Failure reasons** are cut to their first line and 300 characters, and passed through the same
  scrubber as Sentry, because an SMTP error can quote a recipient's address.
- **The overall state:**
  - **down:** the database or Redis is down;
  - **degraded:** storage or SMTP is down, the worker is not up, a scheduled job is overdue, a queue
    has a failure from the last 24 hours, or a waiting job is older than 15 minutes;
  - **ok:** anything else.
- **Read-only.** Retrying or removing failed jobs from the page is an open question.

**Deferred live checks (OPS-01)**
- Create the two Sentry projects in the EU region, apply the server-side scrubbing settings, set
  `SENTRY_DSN` and `SENTRY_WEB_DSN`, and trigger a test error in each service.
- Upload web source maps from the deploy workflow.
- Create the uptime checks and the alert rules, and send one test alert to each operations contact.
- Apply the journald log driver and retention, and the PostgreSQL logging settings.
- Confirm the first cron check-ins arrive for every monitor, and that a stopped worker raises a
  missed-check-in alert within 20 minutes (the 15-minute reminder).

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View "Status sistem" | `platform.system_status.read` (group, new) | group |
| Read the browser monitoring configuration | public | — |
| Read the worker probe | public | — |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/health/worker` | Public probe: `200 { status: 'ok', lastHeartbeatSeconds }` or `503` `WORKER_DOWN` |
| GET | `/api/v1/client-config` | Public: the browser monitoring configuration |
| GET | `/api/v1/group/system-status` | `platform.system_status.read`: the status below |

```ts
// GET /api/v1/client-config (public, Cache-Control: public, max-age=300)
const clientConfig = z.object({
  environment: z.string(),
  sentry: z.object({ dsn: z.string(), tracesSampleRate: z.number().min(0).max(1) }).nullable(),
});

// GET /api/v1/group/system-status
const check = z.object({
  status: z.enum(['up', 'down', 'not_configured']),
  latencyMs: z.int().min(0).nullable(),
});
const systemStatus = z.object({
  checkedAt: z.iso.datetime(),
  overall: z.enum(['ok', 'degraded', 'down']),
  environment: z.string(),
  api: z.object({
    version: z.string(), release: z.string().nullable(),
    startedAt: z.iso.datetime(), node: z.string(),
  }),
  worker: z.object({
    status: z.enum(['up', 'late', 'down']),
    instances: z.array(z.object({
      id: z.string(), version: z.string(), release: z.string().nullable(),
      startedAt: z.iso.datetime(), lastHeartbeatAt: z.iso.datetime(),
    })),
  }),
  dependencies: z.object({
    database: check.extend({ serverVersion: z.string().nullable(), migration: z.string().nullable() }),
    redis: check.extend({ serverVersion: z.string().nullable(), usedMemoryMb: z.number().nullable() }),
    storage: check,
    smtp: check.extend({ checkedAt: z.iso.datetime().nullable() }),
  }),
  queues: z.array(z.object({
    name: z.string(),
    waiting: z.int(), active: z.int(), delayed: z.int(), failed: z.int(),
    oldestWaitingSeconds: z.int().nullable(),
    recentFailures: z.array(z.object({
      job: z.string(), failedAt: z.iso.datetime(), attempts: z.int(), reason: z.string(),
    })).max(5),
  })),
  scheduledJobs: z.array(z.object({
    id: z.string(), queue: z.string(), job: z.string(),
    schedule: z.object({ pattern: z.string(), timezone: z.string() }),
    nextRunAt: z.iso.datetime().nullable(),
    lastRun: z.object({
      startedAt: z.iso.datetime(), finishedAt: z.iso.datetime().nullable(),
      status: z.enum(['running', 'ok', 'failed']), durationMs: z.int().nullable(),
    }).nullable(),
    overdue: z.boolean(),
  })),
  integrations: z.object({
    errorTracking: z.object({ api: z.boolean(), worker: z.boolean(), web: z.boolean() }),
    webPush: z.boolean(),
    geocoder: z.enum(['geoapify', 'nominatim', 'none']),
    mfaEnforced: z.boolean(),
  }),
});
```

- Error codes: `WORKER_DOWN` (`503`, the probe). The status endpoint has only the standard `401` and
  `403`: a failing dependency is data, not an error.
- `getClientConfig` and `getWorkerHealth` join the public list of the route-access test.
- The web does not show its own release from the API. It knows it (`__APP_RELEASE__`) and shows both.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Status sistem (`/group/system`) | PageHeader "Status sistem" with "Periksa lagi"; an overall card (StatusBadge with a label and an icon, and "Diperiksa 12 detik lalu"); then cards: Layanan (database, Redis, penyimpanan, email: a row each with a badge and latency), Worker, Antrean (one ListItem per queue with the counts; tapping opens a bottom sheet with the last failures), Tugas terjadwal (a ListItem per job: name, "Terakhir: 03:00 · berhasil · 2 dtk", "Berikutnya: 03:00 besok", an "Terlambat" badge), Versi dan integrasi | Same, cards in one column | Two columns: services, worker and versions on the left; queues (table) and scheduled jobs (table) on the right |
| Loading, error, no access | Skeleton cards; `QueryStates` with BILO `error`; `NoAccessState` | Same | Same |

- Copy: "Semua sistem berjalan normal." (ok), "Ada layanan yang perlu dicek." (degraded) and "Sistem
  sedang bermasalah." (down). A down service row reads "Tidak terhubung". The worker row reads "Aktif",
  "Terlambat" or "Tidak aktif". Times show the viewer's timezone with the zone ("03:00 WIB").
- Job and queue names show the technical ID under a translated label (`system.jobs.leave.accrual.tick`
  → "Akrual cuti"). An unknown ID shows the raw value.

### Notifications and jobs
- No notifications.
- The worker heartbeat (an interval timer, not a BullMQ job) and the SMTP check, as above.
- No new queues or scheduled jobs. `platform.feedback.purge` (OPS-06) is monitored like the others.

### Audit
- None. Reading the status page is not audited: it shows no personal data. Sentry and the uptime service
  are configured outside the app.

### Tests
- **Unit (erp-api):**
  - the scrubber: request bodies, cookies, headers, query strings, fragments, emails, phones,
    coordinates, tokens and `Bearer` values, in messages, URLs, breadcrumbs and `extra`;
  - `beforeSend` drops `ProblemException`s and `4xx` problems;
  - the slug conversion;
  - the overdue rule for hourly, 15-minute and daily schedules, including a fresh worker start;
  - the overall state rules;
  - reasons cut and scrubbed.
- **Unit (erp-web):**
  - the browser scrubber, including a `#token=` fragment and a `?search=` query;
  - `reportError` buffers before the SDK loads and flushes after;
  - `ApiProblem` rules (below 500, server-reported `5xx`, offline, aborted);
  - the service worker's error message.
- **Integration (Testcontainers):**
  - the status service with PostgreSQL, Redis, Garage and Mailpit, then with Garage stopped (storage
    `down`, overall `degraded`);
  - a worker that writes heartbeats and job runs;
  - a captured Sentry envelope (an in-memory transport) for an API `5xx` and for a job that fails for
    good, asserting the tags and the absence of personal data;
  - no event for an earlier attempt that is retried;
  - check-ins `in_progress`, `ok` and `error`;
  - the log hygiene test.
- **HTTP:**
  - the permission matrix of the status endpoint;
  - `/health/worker` with and without a heartbeat;
  - `/client-config` with and without `SENTRY_WEB_DSN`;
  - the public route list.
- **E2E (mock API):**
  - "Status sistem" in the ok, degraded and down states, the failures sheet, and the no-access state;
  - a build without a DSN requests no Sentry chunk (network log);
  - responsive and axe checks at 360, 768 and 1280 px.

### Implementation notes (2026-12-09)
- **API:** built in erp-api #60 (status, worker probe, client config, heartbeat and run records;
  migration `0059_monitoring_status`), #63 (the Sentry SDK, the scrubber, 5xx and job capture, cron
  check-ins, log fields, the log hygiene test), #64 and #65.
  - **Contract:**
    - `GET /api/health/worker` answers `200 { status, lastHeartbeatSeconds }`, or `503 WORKER_DOWN`;
    - `GET /api/v1/client-config` answers `{ environment, sentry: { dsn, tracesSampleRate } | null }`
      with `Cache-Control: public, max-age=300`;
    - `GET /api/v1/group/system-status` (`platform.system_status.read`) answers the `SystemStatus` shape
      above. It is always `200`, each check has 2 seconds, and the answer is cached for 10 seconds
      in `erp:status:cache`.
  - **The heartbeat** is a 30-second timer in the worker, not a job. It writes
    `erp:worker:heartbeat:<host>:<pid>` (TTL 10 minutes) and runs the SMTP check every 5 minutes. SMTP
    shows `down` when no heartbeat carries a check.
  - **Every processor** extends `MonitoredWorkerHost`, which records runs in `erp:jobs:runs` and sends
    the cron check-ins when a DSN is set.
  - **Two log leaks fixed on the way:** the "email failed for good" line logged the recipient's
    address, and Drizzle put a failed query's parameter values in its error message (#64). Neither
    reaches the logs or Sentry now.
  - **Deviations:**
    - Sentry 11 has no `sendDefaultPii`. `dataCollection` turns off everything personal, the Console,
      ProcessSession, LocalVariables and web-framework error integrations are dropped, and
      `traceLifecycle: 'static'` keeps transactions scrubbable;
    - **overdue** is `min(2 × interval, interval + 2 h)`, which gives exactly the 2 hours, 30 minutes and
      26 hours above (twice a day's interval would be 48 hours);
    - BullMQ 6 made `job.opts.repeat` internal, so a monitor's schedule is read with `getJobScheduler`
      and cached for an hour;
    - `client-config` carries no release: the web knows its own;
    - a queue's `waiting` count includes prioritized jobs;
    - `erp_app` may read the migration history (`0059`), which the `database-roles` test now states.
  - **Tests:** a real listening server with an in-memory Sentry transport, real-worker heartbeat, run
    record and check-in tests, the status endpoint against every local service (also with Garage
    stopped), and the log hygiene test.
- **Web:** built in erp-web #63.
  - **Sentry in the browser** (`src/lib/monitoring.ts`, `monitoring-sentry.ts`, `monitoring-scrub.ts`):
    - `@sentry/react` 11.17.0 is loaded with a dynamic `import()` only when `client-config` returns a
      DSN. Its chunk is not precached, so a build without a DSN never downloads it;
    - errors that happen before it loads wait in a buffer of 20;
    - `defaultIntegrations: false`, the user is set by UUID only, and session replay, feedback,
      profiling, tracing and screenshots are off;
    - the scrubber matches erp-api's: the same patterns and tag allowlist, route IDs instead of URLs,
      paths without query strings, and console and DOM breadcrumbs dropped;
    - captured: React root errors, route error pages (the new default `RouteErrorPage`), and service
      worker errors posted to an open window as `erp:sw-error`;
    - the release is `erp-web@<git SHA>` (`__APP_RELEASE__`, from `APP_RELEASE` at build time), and the
      build writes hidden source maps.
  - **"Status sistem"** at `/group/system` (`platform.system_status.read`):
    - read-only;
    - cards on phones. From 1024 px, two columns with the queues table, then the scheduled jobs
      table at full width (erp-web #65: in a half column every job wrapped over several lines);
    - a sheet lists a queue's recent failures;
    - refresh every 30 seconds;
    - the no-access state for everyone else.
  - **Deviations:**
    - browser tracing is not wired, because its rate defaults to 0;
    - "a 5xx the API reported itself" means a response with a problem document. A 5xx without one
      (`UNEXPECTED_RESPONSE`) is reported, because it points at the proxy or the host.
- **Deferred to OPS-01:**
  - the two Sentry projects (EU region), their DSNs, and the server-side scrubbing settings;
  - the Sentry ingest origin in the CSP `connect-src`: erp-api's `security-headers.ts` and the Caddy
    snippet's `{$SENTRY_INGEST_ORIGIN}`;
  - uploading the web source maps;
  - uptime checks and alert routing, with a test alert to each contact;
  - the journald log driver with 30 days of retention, and the PostgreSQL logging settings with
    `pg_stat_statements`;
  - confirming the first check-in of every monitor, and that a stopped worker raises a missed check-in.

### Open questions
Resolved on 2026-12-08: the owner asked to build Phase 4 with every proposed default below, and will
review the result afterwards. The questions stay listed as the record of those decisions.

1. Which Sentry plan? Proposed: the free Developer plan while local and in the pilot; Team when more than
   one person needs access, or when the free plan's cron monitor allowance is too small for the 20
   monitors. If monitors cost too much, monitor only the daily jobs and the 15-minute reminder.
2. Which data region? Proposed: the EU region (Frankfurt). Its GDPR protection makes the UU PDP
   cross-border transfer easier to justify (OPS-05).
3. Who receives the alerts? Proposed: the owner and the developer mailbox, named at OPS-01.
4. Should "Status sistem" let admins retry or remove failed jobs? Proposed: not in the MVP. The page is
   read-only, and retries stay with the operator.
5. Should Group Super Admins get an in-app notification when the worker is down or a job is overdue?
   Proposed: no. Alerts go to the operations contacts by email, and the worker could not send in-app
   alerts while it is down anyway.
6. How long are logs kept? Proposed: 30 days.

---

## OPS-05 — Security hardening

**Status:** approved · **Owner approval:** approved · **Approved on:** 2026-12-08

Earlier decisions:
- TOTP 2FA is required for admin roles ([identity-and-access.md](../../01-architecture/identity-and-access.md));
- Caddy sets the web security headers and the CSP once a server exists (OPS-01).

This feature has five parts:
1. two-factor authentication;
2. HTTP security headers and the CSP;
3. the dependency audit routine;
4. the permission review;
5. the UU PDP privacy notes.

### User stories
- As a Group Super Admin, Company Admin or HR Admin, I want a second factor on my account, so that a
  stolen password alone cannot open the admin areas or other people's data.
- As an employee, I want to turn on 2FA if I like, and turn it off again, so that I choose how careful
  to be.
- As a user who lost my phone, I want to sign in with a recovery code, or have a Group Super Admin reset
  my 2FA, so that I am not locked out for good.
- As a user, I want an email when my 2FA changes or a recovery code is used, so that I notice if it was
  not me.
- As the operator, I want strict security headers and a CSP written down and ready for the server, so
  that the first deployment is hardened from day one.
- As the developer, I want dependency updates and advisories to arrive on a schedule with a monthly
  review, so that known vulnerabilities do not linger.
- As the owner, I want a documented review of who can do what, so that no role has more access than it
  should.
- As an employee, I want to read in plain language what data BILO keeps about me, why, for how long
  and who sees it, and how to ask for a copy or a correction, as UU PDP requires.

### Acceptance criteria

**Two-factor authentication**
- [ ] Given a user with a group role, or with `company_admin` or `hr_admin` in any company, then
      `GET /me` reports `mfa.required: true`.
- [ ] Given such a user without 2FA, when they sign in with the right password, then a session is
      created, `/me` reports `mfa.setupRequired: true`, and every endpoint outside the setup allowlist
      answers `403` `MFA_SETUP_REQUIRED`. The web sends them to `/two-factor-setup`. The same applies to
      a session that existed before the requirement (a role granted later, or this feature's release).
- [ ] Given the setup page, then the user confirms their password when the session signed in more than
      10 minutes ago, and then:
  - sees a QR code, the manual key in groups of four characters with "Salin", and on phones an
    "Buka di aplikasi autentikator" link (`otpauth://`);
  - enters a 6-digit code;
  - sees 10 recovery codes once, with "Salin" and "Unduh (.txt)";
  - ticks "Saya sudah menyimpan kode ini" to finish.
  
  2FA is then active, this session counts as verified, and every other session of the user is revoked
  (`mfa_enabled`).
- [ ] Given a wrong code during setup, then `422` `MFA_CODE_INVALID`. After 5 wrong codes or 15 minutes,
      `409` `MFA_SETUP_NOT_STARTED`, and the setup starts again with a new secret.
- [ ] Given a user with 2FA, when they enter the right password, then no session is created yet. The API
      answers `200 { status: 'mfa_required', methods, expiresAt }` and sets the `erp_mfa` challenge
      cookie (`HttpOnly`, `Secure`, `SameSite=Strict`, `Path=/api/v1/auth/mfa`, 5 minutes). The login
      page shows the step "Verifikasi dua langkah".
- [ ] Given that step, when the user enters the current 6-digit code, or an unused recovery code, then
      the session is created with `mfa_verified_at`, the challenge ends, and the user lands where they
      were going.
- [ ] Given a code that was already accepted in its time window, then it is refused, even within the
      ±30-second tolerance (`last_used_step`).
- [ ] Given wrong second-factor codes:
  - 5 on one challenge end that challenge (`401` `MFA_CHALLENGE_INVALID`, back to the password);
  - 5 for one user within 15 minutes lock the second factor for 15 minutes (`429` `TOO_MANY_ATTEMPTS`
    with `Retry-After`), and send the user a security notification;
  - failures also count toward the login limit per IP.
  
  When Redis is down, the step fails closed with `503`.
- [ ] Given a recovery code used to sign in, then it can never be used again, the user gets a security
      notification with the number of codes left, and with 3 or fewer left the app suggests "Buat ulang
      kode pemulihan".
- [ ] Given "Akun saya → Keamanan" (`/account/security`), then the user sees whether 2FA is on, since
      when, whether their roles require it, and how many recovery codes are left. They can:
  - turn it on;
  - create new recovery codes (the old ones stop working);
  - turn it off when it is not required.
  
  Changing 2FA or the codes asks for the password unless the session signed in less than 10 minutes
  ago. Turning it off while it is required answers `409` `MFA_REQUIRED_FOR_ROLE`, and the button is
  not shown.
- [ ] Given a Group Super Admin on another user's detail (`/group/users/$userId`), then they see the 2FA
      state ("Aktif", "Belum diatur", or "Wajib, belum diatur") and can reset an active 2FA with a reason
      of 5 to 500 characters. The reset:
  - deletes the secret and the recovery codes;
  - revokes every session of that user (`mfa_reset`);
  - is audited;
  - sends the user a security notification.

  Resetting their own 2FA answers `422` `CANNOT_RESET_OWN_MFA`.
- [ ] Given the group user list, then a "2FA" filter shows the admins who still have to set it up.
- [ ] Given `pnpm cli mfa:reset --email <email> --reason "<text>"` on the server, then the same reset
      happens, audited with `actor_type = cli`. This is the way back when the only Group Super Admin
      loses their phone and their codes.
- [ ] Given the database, then TOTP secrets are stored only AES-256-GCM encrypted with
      `MFA_ENCRYPTION_KEY`, and recovery codes only as argon2id hashes. Neither appears in logs, audit
      entries, API responses after the setup, or Sentry.
- [ ] Given a password reset (IAM-02) or an activation (IAM-03), then 2FA still applies at the next
      sign-in. Neither flow bypasses it.

**Headers and CSP**
- [ ] Given any API response, then it carries:
  - `X-Content-Type-Options: nosniff`;
  - `X-Frame-Options: DENY`;
  - `Content-Security-Policy: default-src 'none'; frame-ancestors 'none'; base-uri 'none'`;
  - `Referrer-Policy: no-referrer`;
  - `Cross-Origin-Resource-Policy: same-origin`;
  - `Cache-Control: no-store`, unless the handler set its own (`client-config` and the probes).
- [ ] Given `NODE_ENV=production`, then Swagger UI and the OpenAPI JSON at `/api/docs` are off unless
      `API_DOCS_ENABLED=true`.
- [ ] Given `infra/caddy/security.caddy`, then it holds the full header set, the CSP, the cache rules for
      static files and the access-log filters below, ready to import at OPS-01.
- [ ] Given `vite preview` (used by the e2e suite), then it sends the same CSP with the local storage
      origin, and the e2e suite fails on any `securitypolicyviolation` event.

**Dependencies, permissions and privacy**
- [ ] Given each submodule's CI, then `pnpm audit --prod --audit-level high` still gates every PR, as
      today. The superproject gets `.github/dependabot.yml` for the `infra` images.
- [ ] Given [security.md](../../04-engineering/security.md), then it describes the monthly dependency
      review routine, and the first review is recorded in the devlog.
- [ ] Given `docs/04-engineering/permission-review.md`, then it holds:
  - the role and permission matrix;
  - the access rule of every session-only route;
  - the findings, with their fixes or accepted risks.
  
  erp-api CI fails when its generated matrix file is stale.
- [ ] Given `docs/04-engineering/privacy.md`, then it holds the data inventory, the processors, the
      data subject rights procedures and the breach procedure (3 × 24 hours).
- [ ] Given `/privacy`, then anyone, signed in or not, can read "Kebijakan privasi" in Indonesian or
      English, with its version and date. It is linked from the login page, Bantuan, "Akun saya" and
      the attendance consent notice.
- [ ] Given `pnpm cli privacy:export --email <email> --out <file>`, then a JSON file of that person's
      data across companies is written, and the export is audited.
- [ ] The 2FA screens, the security page and the privacy page work at 360 px with the keyboard open, and
      pass axe in both themes.

### Business rules and edge cases

**Who must use 2FA**
- **Required:** a user who holds any group role assignment (today `group_super_admin`), or a
  `company_admin` or `hr_admin` assignment in any company, active or archived.
- **The rule is computed per request** with the permission resolution: `group_role_assignments`, plus
  `company_role_assignments` through the self context. It is not stored, so granting or removing a role
  takes effect on the next request.
- **Optional:** everyone else may turn it on and off.
- **Losing the role:** 2FA stays on. The person may then turn it off.
- **Enforcement switch:** `MFA_ENFORCE_FOR_ADMINS` (default `true`) turns enforcement off for local
  experiments only. Startup refuses `false` when `NODE_ENV=production`, like `COOKIE_SECURE`.

**TOTP** ([ADR 0016](../../adr/0016-totp-2fa-and-qr-library.md))
- **Algorithm:** RFC 6238 on `node:crypto`: HMAC-SHA-1, 6 digits, a 30-second step. These parameters
  work with every common authenticator (Google Authenticator, Microsoft Authenticator, Authy,
  1Password, Bitwarden, Aegis, 2FAS).
- **Secret:** 20 random bytes, shown as RFC 4648 base32.
- **otpauth URI:** `otpauth://totp/BILO:<email>?secret=…&issuer=BILO&algorithm=SHA1&digits=6&period=30`.
  The issuer is the short product name from `src/platform/branding/product.ts`.
- **Checking a code:**
  - the step before and after the current one are accepted, for clock drift;
  - the comparison is constant-time;
  - the accepted step must be greater than `last_used_step`. A conditional update makes two parallel
    requests with the same code succeed at most once.
- **The QR code** is drawn by the API as SVG with `qrcode-generator` and returned as a
  `data:image/svg+xml;base64,…` URL. The web shows it in an `<img>` with alt text. `img-src data:` is
  already in the CSP, the web bundle gains nothing, and a future native app gets the same image.
- **Server time** must be synchronised (NTP on the VPS, an OPS-01 checklist item).

**Secrets at rest**
- **Encryption:** AES-256-GCM with a random 12-byte IV per seal and the user ID as additional
  authenticated data.
- **The key:** `MFA_ENCRYPTION_KEY`, 32 bytes in base64, required in production. Development and test
  have a fixed default labelled for development.
- **Rotation:**
  - `MFA_ENCRYPTION_KEY_PREVIOUS` (optional) decrypts rows sealed with the old key;
  - `pnpm cli mfa:rotate-key` re-encrypts every row with the current key;
  - `key_id` tells which key sealed a row.
- **The key is a secret.** It joins the OPS-01 secrets list. **Losing it disables every 2FA**, so it is
  backed up apart from the database backups.
- **Pending setups** older than 15 minutes are ignored and replaced at the next start. The session purge
  job also deletes pending rows older than a day.

**Recovery codes**
- **Format:** 10 codes, each 10 characters of Crockford base32 (no I, L, O or U), about 50 bits each.
  They are shown as `XXXXX-XXXXX`.
- **Input:** normalized by upper-casing it and removing spaces and hyphens.
- **Storage:** argon2id, with the parameters of `PasswordHasher`. A database leak alone cannot reveal
  them cheaply, and no key is involved, so a key rotation does not affect them.
- **Checking one** compares against the user's unused hashes (at most 10 argon2 checks, about half a
  second). That is acceptable for a rare action that is rate-limited.
- **Shown once,** in the response of the setup confirmation or of the regeneration. The web keeps them in
  memory only. "Unduh (.txt)" builds the file in the browser.

**Sign-in with a second factor**
- **The password step** (`POST /auth/login`) runs the existing checks: the limits, the dummy hash for
  unknown emails, and the disabled-account rule.
  - **With 2FA active,** it creates a challenge instead of a session: a random 256-bit token in the
    `erp_mfa` cookie, stored hashed in Redis for 5 minutes. `last_login_at` waits for the second step.
  - **Without 2FA,** the session is created as today, with `mfa_verified_at` null.
  - A correct password still resets the email's failure count.
- **The second step** (`POST /auth/mfa/verify`) is public and needs the challenge cookie and the app
  `Origin`. It accepts either `code` or `recoveryCode`, never both.
  - On success it creates the session, writes `user` · `login` with `metadata.mfaMethod`, clears the
    challenge cookie and sets the session cookie.
  - A recovery code adds `recoveryCodesRemaining` to the response.
- **"Kembali"** on the login page returns to the password step. A new password attempt replaces the
  challenge.
- **Limits:**
  - per challenge: 5 wrong codes;
  - per user: 5 wrong codes in 15 minutes, then a 15-minute lock. These are the `LOGIN_*` settings, so
    the second factor matches the login limiter;
  - per IP: failures count toward `LOGIN_MAX_FAILURES_PER_IP`.
  
  A lock writes `user` · `mfa_locked` and sends `account.security` with the event `mfa_locked`, because
  it means someone knows the password.
- **"Trust this device"** is not offered in the MVP (open question 1). Sessions already last 30 days
  idle and 90 days at most, so the second factor is asked only at sign-in.
- **The native app (later)** reuses the flow with the challenge token in the response body instead of a
  cookie.

**Sessions without a second factor**
- **When it applies:** an account that requires 2FA, has none, and uses a session with
  `mfa_verified_at` null is restricted. That covers:
  - a fresh sign-in;
  - an older session when a role is granted, or when this feature ships;
  - a sign-in after an admin reset.
- **The setup allowlist** (by operation ID):
  - `getMe`, `logout`;
  - `getMyMfa`, `startMfaSetup`, `confirmMfaSetup`;
  - `getBranding`, `getClientConfig`;
  - the health probes.
  
  Every other route answers `403` `MFA_SETUP_REQUIRED`. The check sits in the auth guard, after the
  session is resolved, and costs one role lookup, which the permission resolution caches per request.
- **Clocking in:** an HR Admin who is also an employee cannot clock in until they finish the setup
  (about two minutes). There is no grace period (open question 2).
- **The web app:**
  - the fetch wrapper turns `MFA_SETUP_REQUIRED` into a redirect to `/two-factor-setup?redirect=…`;
  - the `_app` guard redirects too when `/me` says `setupRequired`;
  - the setup page offers "Keluar" as a way out;
  - an offline clock event queued before the redirect stays queued and replays after the setup.
- **Turning 2FA on revokes every other session** (`mfa_enabled`), like a password change. After that,
  all of an enrolled user's sessions have passed a second factor.

**Turning off, regenerating and resetting**
- **Recent sign-in rule:** turning off and regenerating ask for the password unless the session signed
  in less than 10 minutes ago (`sessions.created_at`). So does starting a setup, because a stolen
  session must not be able to bind the account to an attacker's phone and lock the owner out.
  - `GET /me/mfa` reports `reauthRequired`, so the web knows whether to show the password field.
  - A missing password answers `422` `CURRENT_PASSWORD_REQUIRED`, and a wrong one
    `CURRENT_PASSWORD_INVALID`.
  - 5 wrong passwords in 15 minutes lock these actions for 15 minutes (`429`), sharing the password
    change counter of IAM-02.
- **Turning off** deletes the secret and the codes. Sessions stay.
- **Admin reset:**
  - needs `iam.user_mfa.reset`;
  - works only on another user whose 2FA is active (`409` `MFA_NOT_ENABLED` otherwise);
  - needs a reason;
  - revokes every session of the target, so an attacker holding a session is thrown out too.

  At their next sign-in, a target who requires 2FA sets it up again.
- **The last-admin case:** the only Group Super Admin cannot reset their own 2FA in the app. Their ways
  back are a recovery code or the CLI with server access. The group user detail warns "Kamu satu-satunya
  Super Admin grup. Simpan kode pemulihanmu baik-baik." when the viewer is the last active one.

**Development and tests**
- **Seeded admins:** the seed (`pnpm cli db:seed`) gives them 2FA with one published development secret.
  Local admins then work like production.
- **Current code:** `pnpm cli mfa:code --email <email>` prints the current code for a seeded account.
  Both the dev secret and this command are refused when `NODE_ENV=production`.
- **Seeded employees** have no 2FA.
- **erp-web e2e:** the mock API returns the `mfa` fields, and its default personas are already verified.
  Dedicated specs cover the setup and the sign-in step.

**Security notifications**
- **A new PLT-04 type, `account.security`** (category `account`):
  - in-app on, email on, push off;
  - payload `{ event, remaining? }`, where `event` is one of `mfa_enabled`, `mfa_disabled`,
    `mfa_reset`, `recovery_codes_regenerated`, `recovery_code_used` or `mfa_locked`;
  - the link is `/account/security`.
- **Its email cannot be turned off.** PLT-04's type definition gains `emailLocked: true`. The settings
  then show the email switch on and disabled, with "Selalu dikirim demi keamanan akunmu".
- **Example** (public variant, `id`): "Verifikasi dua langkah baru saja diaktifkan di akunmu. Kalau ini
  bukan kamu, segera hubungi admin."

**API response headers**
- **One Fastify `onSend` hook** in `configureApp` adds the headers listed in the acceptance criteria
  to every `/api` response. No new dependency.
- **`Cache-Control: no-store` is the default.** Handlers that set their own keep it: the downloads are
  already `no-store`, and `client-config` caches for 5 minutes.
- **`/api/docs`:** it is not covered by the strict CSP, because Swagger UI needs scripts and styles. It
  is off in production by default (`API_DOCS_ENABLED`), so that the full API surface is not published.

**The Caddy policy** (`infra/caddy/security.caddy`, imported by the site block at OPS-01)

```caddy
# Security headers, CSP, caching and access-log filters for BILO (OPS-05).
# Environment placeholders, set at OPS-01:
#   STORAGE_ORIGIN       the S3 endpoint as browsers reach it (presigned uploads and downloads)
#   SENTRY_INGEST_ORIGIN the ingest host of the bilo-web DSN, for example https://o123.ingest.de.sentry.io
#   CSP_REPORT_URI       the bilo-web project's security endpoint; leave the report-uri out without Sentry

(bilo_security_headers) {
	header {
		Strict-Transport-Security "max-age=31536000; includeSubDomains"
		X-Content-Type-Options "nosniff"
		X-Frame-Options "DENY"
		Referrer-Policy "strict-origin-when-cross-origin"
		Permissions-Policy "geolocation=(self), camera=(self), microphone=(), payment=(), usb=(), serial=(), bluetooth=(), browsing-topics=()"
		Cross-Origin-Opener-Policy "same-origin"
		Cross-Origin-Resource-Policy "same-origin"
		Content-Security-Policy "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https://tile.openstreetmap.org {$STORAGE_ORIGIN}; font-src 'self'; connect-src 'self' {$STORAGE_ORIGIN} {$SENTRY_INGEST_ORIGIN}; worker-src 'self'; manifest-src 'self'; frame-src 'none'; frame-ancestors 'none'; object-src 'none'; base-uri 'self'; form-action 'self'; upgrade-insecure-requests; report-uri {$CSP_REPORT_URI}"
		-Server
	}
}

(bilo_static_cache) {
	@hashed path /assets/*
	header @hashed Cache-Control "public, max-age=31536000, immutable"
	@entry path / /index.html /sw.js /manifest.webmanifest /theme-init.js
	header @entry Cache-Control "no-cache"
	@private path /.vite/* *.map
	respond @private 404
	encode zstd gzip
}

(bilo_access_log) {
	log {
		output stdout
		format filter {
			wrap json
			request>headers delete
			resp_headers delete
			request>uri regexp "\?.*$" ""
		}
	}
}
```

- **Why each source is there:**
  - `'unsafe-inline'` in `style-src` is needed because sonner (toasts) and react-remove-scroll (Radix
    dialogs) insert `<style>` elements at runtime. Both were found in today's build. Scripts stay
    strict (`script-src 'self'`), which is the part that stops injected code. The pre-paint theme script
    is already the external `/theme-init.js`;
  - map tiles come from `https://tile.openstreetmap.org` (`img-src`);
  - object storage needs `img-src` (presigned logos, photos and screenshots) and `connect-src` (direct
    `PUT` uploads);
  - Sentry needs only `connect-src` for its ingest host, and the CSP reports go to its security
    endpoint;
  - **Web Push needs no CSP source.** The browser talks to its push service itself, the worker sends
    pushes from the server, and the service worker calls only the same origin;
  - the geocoder (Geoapify) is called by the worker only.
- **HSTS** has no `preload`, because the domain is a subdomain whose parent is not ours alone.
- **Rollout:** at OPS-01 staging first sends the CSP as `Content-Security-Policy-Report-Only` for a week.
  Production then enforces it.
- **The filter syntax** follows the Caddy version chosen at OPS-01. The filters' purpose is fixed: no
  headers and no query strings in the access log.
- **The local mirror:** `vite.config.ts` sets `preview.headers` to the same CSP, with the local Garage
  origin and the mock storage origin of the e2e suite. A shared Playwright fixture fails a test on any
  `securitypolicyviolation` event.

**Dependency audit**
- **Kept as is:**
  - `pnpm audit --prod --audit-level high` in both submodules' CI;
  - Dependabot in both submodules: weekly grouped npm minor and patch updates, and monthly GitHub
    Actions updates.
- **New:** `.github/dependabot.yml` in the superproject:
  - the `docker-compose` ecosystem for `infra/docker-compose.dev.yml`, monthly and grouped;
  - majors of `postgres` and `redis` ignored, because they are deliberate upgrades.
  
  The superproject has no npm packages. Submodule pointers are not managed by Dependabot, because they
  move with the docs in one commit.
- **Owner action:** turn on Dependabot alerts and security updates in each repository's settings.
- **Monthly review** (the first working day of the month, recorded in the devlog as "Monthly maintenance
  YYYY-MM"):
  1. merge or close every open Dependabot PR in the three repositories;
  2. run `pnpm audit` at every severity, dev dependencies included, and triage the moderate ones;
  3. run `pnpm outdated` and check the held majors:
     - NestJS 12 waits for `nestjs-zod`;
     - TypeScript 7 in erp-api waits for `@swc-node/register`;
     - `@fastify/static` 10 is held by NestJS 11;
  4. check the exactly pinned libraries of the ADRs: `web-push`, `read-excel-file`, `write-excel-file`,
     `csv-parse`, `nodemailer`, `qrcode-generator` and the Sentry SDKs;
  5. check the Node.js 24 patch level, and once a server exists, the base images (Caddy, PostgreSQL,
     Redis, Garage);
  6. review Sentry's unresolved issues and the cron monitors (OPS-04).

**Permission review** (`docs/04-engineering/permission-review.md`)
- **When:** first during OPS-05, then every quarter and whenever a role mapping changes.
- **A generated matrix in erp-api.** A test writes `docs/permission-matrix.md` in erp-api, with:
  - the role × permission table from `permission-catalog.ts`;
  - every route: operation ID, method, path, and `public`, `session-only` or its permission, read from
    the same metadata as `route-access.http.spec.ts`.

  CI fails when the committed file is stale, like `openapi:check`, so every access change shows in the
  PR diff.
- **The review document** has:
  - the matrix, copied at review time;
  - for each session-only route (53 today, plus the new ones of Phase 4), the service check that
    limits it and the test that proves it;
  - the UI gating rules, which are cosmetic only;
  - a findings table: ID, finding, severity, fix or accepted risk, and status.
- **Items to check first,** noticed while writing this spec (not yet confirmed as findings):
  1. **HR settings:** `hr_admin` holds `approvals.flow.manage`, `attendance.policy.update` and
     `leave.type.manage`, so HR can change who approves requests and the leave rules. Confirm this is
     intended.
  2. **HR exports:** `hr_admin` holds both export permissions (`attendance.report.export` with
     coordinates, `leave.report.export`). Confirm this is intended.
  3. **Session-only routes:** each one relies on a service rule, for example:
     - approvals: `approval_assignees`;
     - team attendance: the manager tree or `attendance.record.read`;
     - files: the rules per purpose;
     - leave and correction details.
     
     Each needs a named HTTP test that a user outside the rule gets `403` or `404`.
  4. **The wildcard:** the Group Super Admin holds every future permission automatically. That is
     accepted and documented. It means every new group permission reaches every super admin at once.
  5. **Admin areas:** they are shown for `company_admin`, `hr_admin` and any group role. Check that each
     admin page's API refuses an `employee`-only user.
  6. **Phase 4 permissions:** `platform.system_status.read`, `platform.feedback.*` and
     `iam.user_mfa.reset` are group-only.

**UU PDP privacy notes** (`docs/04-engineering/privacy.md`)
- **A draft for counsel.** It is an engineering record. The company's legal or HR adviser reviews it
  before rollout, including:
  - who the data controller is: each company for its employees, with Duta Firza Group operating the
    platform, as a joint controller or a processor;
  - whether a data protection officer is needed.
- **Data inventory** (the draft, to be completed in the document):

  | Category | Examples | Purpose | Legal basis (draft) | Retention | Who sees it |
  |---|---|---|---|---|---|
  | Account | Name, email, phone, photo, language | Sign-in, identification, contact | Contract (employment) | While the account exists. Disabled accounts are kept, and deletion is a manual procedure (below) | The person; colleagues see directory fields; admins of their companies; Group Super Admins |
  | Authentication | Password hash, sessions (IP, user agent), 2FA secret (encrypted), recovery code hashes | Account security | Legitimate interest, and the duty to secure processing | Sessions and tokens: 30 days after they end. 2FA: until turned off | The person (their sessions); Group Super Admins |
  | Employment | Employee number, type, department, positions, manager, work location, dates | HR administration | Contract; legal obligation (labour law) | The employment plus the statutory period (to confirm with HR) | The person, their managers (limited), HR |
  | Attendance | Clock times, flags, notes; at clock events only: coordinates, accuracy, address, device | Attendance and working time | Contract and legal obligation; location with the consent notice of ATT-04 | Location: `location_retention_days` per company (default 365), then anonymized. Events and days: with the employment records | The person, their managers, HR |
  | Leave and approvals | Requests, reasons, attachments, balances, decisions | Leave administration | Contract and legal obligation. Leave types and attachments can reveal **health information, which is specific personal data** under UU 27/2022 and needs extra care | With the employment records | The person, the approvers, HR |
  | Notifications and push | Texts, links; push endpoint and keys | Informing people | Contract; the browser permission for push | Notifications: 180 days. Push: until the session ends | The person |
  | Audit log | Actor, action, changes, IP, user agent | Accountability and security | Legal obligation and legitimate interest | Indefinitely (decision of 2026-12-02, to be reviewed with counsel) | Company Admins (their company), Group Super Admins |
  | Files | Logos, photos, request attachments, import files, feedback screenshots | Per feature | Per feature | Imports: 30 days. Deleted files: purged after 30 days | Per feature |
  | Feedback | Message, screenshot, device and app details | Improving the product | Legitimate interest | 12 months after it is done | The reporter, Group Super Admins |
  | Operational logs | IP, path, user ID, request ID | Operations and security | Legitimate interest | 30 days | The operator |
  | Error events | Stack traces, route, release, browser and system, user UUID | Fixing errors | Legitimate interest | The shortest Sentry retention (30 days on the free plan) | The operator |
  | Backups | All of the above | Recovery | Legitimate interest | Up to 6 months (OPS-03) | The operator |

- **Processors and third parties** (each with what it receives, where, and the safeguard):

  | Recipient | Receives | Where | Safeguard |
  |---|---|---|---|
  | Sentry (Functional Software, Inc.) | Scrubbed error events with a user UUID; cron check-ins | EU data region (proposed) | DPA, scrubbing in the app and on the server |
  | Geoapify | Coordinates rounded to about 11 m, without identity, outside work locations | Germany | [ADR 0012](../../adr/0012-reverse-geocoding-provider.md) |
  | SMTP provider (chosen at OPS-01) | Recipient name and email; notification and account emails without reasons, leave types or balances | To be decided | DPA |
  | Web Push services (Google, Mozilla, Apple, Microsoft) | The endpoint, an encrypted payload, its time and size | Global | RFC 8291 encryption, [ADR 0013](../../adr/0013-web-push-notifications.md) |
  | OpenStreetMap tile servers | The viewer's IP address and the map area viewed | UK and a CDN | No account; mentioned in the notice |
  | VPS and object storage (chosen at OPS-01) | Everything, as the host | To be decided (an Indonesian or Singapore region is proposed) | Contract |
  | Backup storage (chosen at OPS-03) | Encrypted backups | To be decided | Encryption at rest |

- **Transfers abroad:** Sentry, Geoapify, the push services and the tile servers process data outside
  Indonesia. UU 27/2022 Pasal 56 allows a transfer to a country with equal or higher protection, or
  with adequate and binding safeguards, or with consent. The EU region and the vendors' data processing
  agreements are the proposed basis, which counsel confirms.
- **Data subject rights procedures:**
  - requests go to the privacy contact (open question 4) or the person's HR. Identity is verified
    against the account email;
  - every request is logged in a request register (date, person, right, answer, closed on);
  - the answer deadlines follow UU 27/2022, which sets 3 × 24 hours for several obligations. The
    document lists them per right after counsel confirms them;
  - **how each right is met today:**
    - **information:** the privacy page;
    - **access and copy:** `privacy:export`;
    - **rectification:** "Akun saya" for profile fields, HR for employment data;
    - **withdrawing consent for location:** the employee stops using GPS clock-in and HR records
      attendance another way;
    - **deletion:** a manual, documented anonymization of the account after employment ends, weighed
      against the duty to keep employment records. A built-in offboarding flow belongs to the HRX epic;
    - **objection and restriction:** decided case by case and recorded.
- **Breach procedure:**
  1. detect: Sentry, the uptime checks, the audit log or a report;
  2. contain: revoke sessions, rotate keys, disable accounts;
  3. assess: what data, how many people, which companies, the likely harm;
  4. **notify within 3 × 24 hours** (UU 27/2022 Pasal 46): a written notice to the affected people and
     to the data protection authority. It states the personal data disclosed, when and how it was
     disclosed, and the handling and recovery steps;
  5. record it in an incident register, and write a post-mortem.
  
  Roles: the owner leads, the developer handles the technical side, and each company's HR handles
  communication with its employees. The document includes an Indonesian notice template.
- **"Kebijakan privasi"** (`/privacy`):
  - **A public page,** outside the signed-in shell, so people can read it before signing in.
  - **Its content** is typed data with i18n strings in a lazy `privacy` namespace, like the help
    articles (OPS-06), so no Markdown parser is needed.
  - **The sections:**
    1. Siapa kami;
    2. Data yang kami kumpulkan;
    3. Untuk apa;
    4. Dasar pemrosesan;
    5. Berapa lama disimpan;
    6. Siapa yang bisa melihat;
    7. Pihak ketiga dan transfer ke luar negeri;
    8. Hakmu dan cara mengajukannya;
    9. Keamanan;
    10. Kontak;
    11. Perubahan kebijakan.
  - **Version:** `PRIVACY_NOTICE_VERSION` (for example `2026-12`) and the date are shown at the top.
  - **No acceptance step.** The page informs. Consent stays where it is needed: the ATT-04 location
    notice and the browser's push permission.
- **Super admin reads** (the open question from 2026-12-03). Proposed default: keep today's rule.
  - **Audited:**
    - a Group Super Admin entering a company they are not a member of (`tenant` · `access`, once per
      company and day, ORG-03);
    - views of other people's locations;
    - personal data exports;
    - `privacy:export`.
  - **Not audited:** the employment summaries in the group user detail and "My companies". They show
    one person's employment summary to a role that can already open every company, and auditing them
    would add noise without a new safeguard.
- **`privacy:export`** (CLI, server access only):
  - **What it writes:** a JSON file with the person's profile, employments per company, attendance
    events and days, leave requests and ledger, the approval actions they took, their notifications,
    their active sessions (device and IP), and the audit entries where they are the actor or the
    entity;
  - **How it reads:** each company in its own tenant context, after finding the companies through the
    self context;
  - **Audit:** `user` · `privacy_export` with `actor_type = cli`;
  - **File contents** are never logged.

**Deferred live checks (OPS-01)**
- **Caddy:** wire `security.caddy`, run the CSP in Report-Only on staging for a week, then enforce. Check
  the headers with an external scanner (Mozilla Observatory).
- **2FA on staging:** generate and store `MFA_ENCRYPTION_KEY` with its separate backup, and set up 2FA
  for every admin account.
- **Time:** confirm NTP synchronisation on the VPS.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Set up, regenerate, turn off own 2FA; read own 2FA state | authenticated (session-only) | self |
| The second sign-in step | public (challenge cookie) | — |
| See another user's 2FA state | `iam.user.read` (group) | group |
| Reset another user's 2FA | `iam.user_mfa.reset` (group, new) | group |
| `mfa:reset`, `mfa:rotate-key`, `privacy:export` | server access (CLI) | — |
| `mfa:code` | server access (CLI), development only | — |
| Read "Kebijakan privasi" | public (web page) | — |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/auth/login` | The response becomes a union: signed in, or a second factor is needed |
| POST | `/api/v1/auth/mfa/verify` | Public, with the `erp_mfa` cookie: `{ code }` or `{ recoveryCode }` → signed in |
| GET | `/api/v1/me/mfa` | Own 2FA state |
| POST | `/api/v1/me/mfa/totp/setup` | Start (or restart) a setup → secret, URI, QR code |
| POST | `/api/v1/me/mfa/totp/confirm` | Confirm with a code → 10 recovery codes |
| POST | `/api/v1/me/mfa/recovery-codes` | Replace the recovery codes → 10 new codes |
| POST | `/api/v1/me/mfa/disable` | Turn 2FA off (when not required) → `204` |
| POST | `/api/v1/group/users/{id}/mfa/reset` | Reset another user's 2FA → `204` |
| GET | `/api/v1/me`, `/api/v1/group/users`, `/api/v1/group/users/{id}` | Gain the 2FA fields below |

```ts
const loginResponse = z.discriminatedUnion('status', [
  z.object({ status: z.literal('signed_in'), user: userSummary }),
  z.object({
    status: z.literal('mfa_required'),
    methods: z.array(z.enum(['totp', 'recovery_code'])),
    expiresAt: z.iso.datetime(),
  }),
]);

const mfaVerifyRequest = z.union([
  z.object({ code: z.string().regex(/^\d{6}$/) }).strict(),
  z.object({ recoveryCode: z.string().trim().min(10).max(14) }).strict(),
]);
const mfaVerifyResponse = z.object({
  status: z.literal('signed_in'),
  user: userSummary,
  recoveryCodesRemaining: z.int().min(0).max(10).nullable(), // only after a recovery code
});

const myMfa = z.object({
  enabled: z.boolean(),
  required: z.boolean(),
  setupRequired: z.boolean(), // required, not enabled, and this session is not verified
  enforced: z.boolean(), // MFA_ENFORCE_FOR_ADMINS
  enabledAt: z.iso.datetime().nullable(),
  recoveryCodesRemaining: z.int().min(0).max(10).nullable(),
  reauthRequired: z.boolean(), // the session signed in more than 10 minutes ago
});

const reauth = z.object({ currentPassword: z.string().min(1).max(256).optional() });
const mfaSetupResponse = z.object({
  secret: z.string(), // base32, in groups of four
  otpauthUri: z.string(),
  qrCodeSvg: z.string(), // data:image/svg+xml;base64,…
  expiresAt: z.iso.datetime(),
});
const mfaConfirmRequest = z.object({ code: z.string().regex(/^\d{6}$/) });
const recoveryCodesResponse = z.object({ recoveryCodes: z.array(z.string()).length(10) });

const mfaResetRequest = z.object({ reason: z.string().trim().min(5).max(500) });

// MeResponse gains:  mfa: { enabled, required, setupRequired }
// GroupUser gains:   mfa: z.enum(['enabled', 'required_missing', 'off'])
//   and the list gains the filter ?mfa=required_missing
// The group user detail gains: mfa: { enabled, required, enabledAt }
```

- **Error codes:**

  | Code | Status | When |
  |---|---|---|
  | `MFA_SETUP_REQUIRED` | `403` | Any route outside the setup allowlist, for a restricted session |
  | `MFA_CHALLENGE_INVALID` | `401` | No, an expired or a used-up challenge |
  | `MFA_CODE_INVALID` | `401` at sign-in, `422` in the setup | A wrong code or recovery code. At sign-in it carries `attemptsLeft` |
  | `TOO_MANY_ATTEMPTS` | `429` | The second-factor lock, or the shared password lock, with `Retry-After` |
  | `MFA_ALREADY_ENABLED` | `409` | Starting or confirming a setup while 2FA is active |
  | `MFA_SETUP_NOT_STARTED` | `409` | Confirming without a pending setup, or after 5 wrong codes or 15 minutes |
  | `MFA_NOT_ENABLED` | `409` | Regenerating, turning off or resetting without 2FA |
  | `MFA_REQUIRED_FOR_ROLE` | `409` | Turning off while a role requires it |
  | `CURRENT_PASSWORD_REQUIRED` | `422` | The password is needed and missing |
  | `CURRENT_PASSWORD_INVALID` | `422` | The password is wrong (the existing code) |
  | `CANNOT_RESET_OWN_MFA` | `422` | An admin resetting their own 2FA |
  | `SERVICE_UNAVAILABLE` | `503` | Redis is down during the second factor |

- **Limits:** starting a setup is limited to 10 times per user per hour (`429` `RATE_LIMITED`).
- **Route-access test:**
  - `verifyMfa` joins the public list;
  - `getMyMfa`, `startMfaSetup`, `confirmMfaSetup`, `regenerateMyRecoveryCodes` and `disableMyMfa`
    join the session-only list;
  - a new list holds the setup allowlist, and a test checks that every other route refuses a
    restricted session.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Login, step 2 (`/login`) | In the `PublicPage` frame with BILO `security` `sm`: "Verifikasi dua langkah", "Masukkan kode 6 digit dari aplikasi autentikatormu.", one code field (`inputmode="numeric"`, `autocomplete="one-time-code"`, 44 px, sends itself at 6 digits), "Verifikasi"; "Pakai kode pemulihan" switches the field; "Kembali" | Centred card | BILO `xl` beside the card, as on step 1 |
| 2FA setup (`/two-factor-setup`, forced; `/account/security/setup`, voluntary) | Full screen with `Steps`: 1 "Pasang aplikasi autentikator" (names of common apps), 2 "Pindai kode QR" (QR 200 px, "Tidak bisa memindai? Masukkan kunci ini" with the key and "Salin", and "Buka di aplikasi autentikator" on phones), 3 "Masukkan kode" (the code field), 4 "Simpan kode pemulihan" (10 codes in two columns, "Salin", "Unduh (.txt)", the tick "Saya sudah menyimpan kode ini", "Selesai"). The password field comes first when `reauthRequired`. The forced variant opens with "Amankan akunmu dengan verifikasi dua langkah" and "Karena kamu punya akses admin, akunmu wajib memakai verifikasi dua langkah. Cuma butuh sekitar 2 menit." and has "Keluar" | Centred card, wider (at most 560 px) | The same card; the voluntary variant sits in the AccountLayout content area |
| Keamanan (`/account/security`, a new AccountLayout section after "Kata sandi") | A status card ("Verifikasi dua langkah · Aktif sejak 8 Des 2026", or "Belum aktif", or "Wajib untuk peranmu"), "Kode pemulihan · 7 tersisa" (a warning badge at 3 or fewer), the actions "Aktifkan", "Buat ulang kode pemulihan" and "Nonaktifkan" (each confirming with the password in a bottom sheet when needed), and links to "Kata sandi" and "Perangkat & sesi" | Same | Section menu and page |
| Group user detail (`/group/users/$userId`) | A "Verifikasi dua langkah" row with a StatusBadge; "Reset 2FA" in the actions sheet opens a ConfirmSheet with a reason field (5–500 characters, with a counter) | Same | Side panel or page, with the action inline |
| Group user list | A "2FA" filter chip ("Wajib, belum diatur") and a badge on the card | Same | A column and a filter |
| Kebijakan privasi (`/privacy`) | Full-screen long-form page: the product name, "Kebijakan privasi", the version and date, a contents list that jumps to the sections, then the sections; language switch at the bottom | Readable column (at most 720 px) | Same, with the contents list sticky on the left |

- **New shared components:** `OtpInput` (one `<input>`, not six boxes, so paste and autofill work),
  `RecoveryCodeList`, `QrCodeImage` and `PasswordConfirmSheet` (reused by the three actions).
- **Copy for the lock:** "Terlalu banyak percobaan. Coba lagi dalam {{minutes}} menit, ya."

### Notifications and jobs
- **The notification type `account.security`,** as above. Its email cannot be turned off.
- **No new jobs.** The daily `iam.sessions.purge` also deletes pending 2FA setups older than a day.

### Audit
- **2FA:**
  - `user` · `mfa_enable`, `mfa_disable`, `mfa_recovery_codes_regenerate`;
  - `user` · `mfa_reset` (with the reason, and the actor: a user, or `cli`);
  - `user` · `mfa_failed` (each wrong second factor, like `login_failed`) and `mfa_locked`;
  - `user` · `login` gains `metadata.mfaMethod`, and `recoveryCodeUsed: true` when one was used;
  - `session` · `revoke` for each session revoked by enabling or resetting, with `metadata.reason`.
- **Privacy:** `user` · `privacy_export` (`cli`).
- **Never in an entry:** secrets, codes or QR images. The redaction list gains `recoveryCode`,
  `recoveryCodes`, `code`, `otpauthUri`, `qrCodeSvg` and `secret` (already there).
- **No entries for headers, Dependabot or the privacy page.**

### Tests
- **Unit (erp-api):**
  - TOTP against the RFC 6238 SHA-1 test vectors;
  - the ±1 step window and the replay rule;
  - base32 and the otpauth URI;
  - the AES-256-GCM seal and open, a wrong user ID (AAD) failing, and rotation with the previous key;
  - recovery code generation, normalization and argon2 checking;
  - the requirement rule (each role, archived companies);
  - the setup allowlist;
  - the recent sign-in rule;
  - the header hook;
  - the QR code decoding to the same URI (with a test-only decoder, or a fixed snapshot of the SVG).
- **Integration:**
  - the full sign-in with a challenge in Testcontainers Redis: success, a wrong code, 5 per challenge,
    5 per user (lock and notification), the IP counter, and Redis down giving `503`;
  - two parallel verifications with the same code;
  - a recovery code used once;
  - setup, confirm, and other sessions revoked;
  - a role granted to a signed-in user restricting the next request;
  - turning off refused while required;
  - the admin reset revoking sessions, and refused on oneself;
  - the CLI reset, rotation and export (the export file's sections, and its audit entry);
  - the `files` and `sessions` migrations.
- **HTTP:**
  - the permission matrix of the new routes;
  - every error code;
  - every API response carrying the headers and `no-store` (a sample of routes, including `4xx`
    problems);
  - `/api/docs` off in production mode;
  - the route-access lists;
  - the permission-matrix file is fresh.
- **E2E (mock API):**
  - sign-in with TOTP, with a recovery code, the lock message, and "Kembali";
  - the forced setup from sign-in to the recovery codes, and its redirect from a deep link;
  - the security page: turn on, regenerate, turn off, and the required state;
  - the group reset with a reason;
  - `/privacy` signed out and signed in;
  - no CSP violation on any route (the shared fixture);
  - responsive and axe checks at 360, 768 and 1280 px.
- **Full stack (local):** an admin with a real authenticator app (the seeded dev secret) signs in, a
  new admin is forced through the setup, and an HR Admin's existing session is restricted after the
  role is granted.

### Implementation notes (2026-12-08)
- **API:** built in erp-api #59, #61 and #62 (migration `0058_user_mfa`).
  - **Data:** `user_mfa` and `user_recovery_codes` are group-scoped tables without RLS, like `users`.
    `sessions` gains `mfa_verified_at` and `mfa_method` (`totp`, `recovery_code` or `setup`), and the
    revocation reasons gain `mfa_enabled` and `mfa_reset`.
  - **Contract:** the login union, `POST /auth/mfa/verify`, `/me/mfa` and its setup, confirm, recovery
    codes and disable routes, and `POST /group/users/{id}/mfa/reset`. `/me` gains `mfa { enabled,
    required, setupRequired }`. The group user list gains `mfa` (`enabled`, `required_missing`, `off`)
    with a `?mfa=` filter. The detail gains `viewerIsLastSuperAdmin`, which drives the "only Super
    Admin" warning.
  - **Redis keys:** `erp:mfa:challenge:<sha256>`, and `erp:mfa:user:<id>:failures`, `…:lock` and
    `…:setups` (more than 10 setups an hour answers `429 RATE_LIMITED`).
  - **No new job.** `iam.sessions.purge` also deletes setups pending for more than a day, audited as
    `user_mfa` · `purge`.
  - **CLI:** `mfa:code` (development only, any account with 2FA), `mfa:reset` (needs Redis, to queue
    the email), `mfa:rotate-key` and `privacy:export` (format `bilo-privacy-export/1`, which also
    includes roles and attendance consents).
  - **The permission matrix** is `docs/permission-matrix.md` in erp-api, generated by
    `pnpm permission-matrix` and checked in CI. It also has Company and 2FA-setup columns. The review is
    in [permission-review.md](../../04-engineering/permission-review.md).
  - **API headers** and `API_DOCS_ENABLED` are described in
    [security.md](../../04-engineering/security.md#input-output-and-transport).
  - **Deviations:**
    - `setupRequired` is `enforced && required && !enabled`, whatever the session. That is stricter: it
      also covers someone who turned 2FA off before being given an admin role;
    - the 5th wrong setup code answers `409 MFA_SETUP_NOT_STARTED` and drops the pending setup;
    - turning 2FA off is refused only when a role requires it **and** enforcement is on;
    - the test environment has enforcement off by default, and the 2FA tests turn it on;
    - the bare `code` key is not on the log redaction lists, because company, leave-type and error
      codes use it. Request bodies are never logged, and `recoveryCode(s)`, `otpauthUri`, `qrCodeSvg`
      and `secretEncrypted` are redacted;
    - seeded admins get no recovery codes, so their `methods` is `['totp']`.
  - **Tests:** about 100 new cases (1,565 in the full run), including RFC 6238 vectors, replay, the
    secret box, every non-allowlisted route answering `MFA_SETUP_REQUIRED`, and the permission review.
- **Web:** built in erp-web #55 (the CSP mirror), #58 (`/privacy`), #60 (the sign-in step) and #61 (setup,
  security page, enforcement and the group reset).
  - **Sign-in:** step 2 "Verifikasi dua langkah" with BILO `security`, `OtpInput` (one field, so paste
    and one-time-code autofill work) and "Pakai kode pemulihan". It shows `attemptsLeft`, and the lock
    time from `Retry-After`. Signing in with a recovery code when 3 or fewer remain shows a toast with
    "Buat ulang kode pemulihan".
  - **Enforcement:** `MfaSetupRedirect` sends a session with `mfa.setupRequired`, or any
    `403 MFA_SETUP_REQUIRED`, to `/two-factor-setup` after a fresh `/me` read.
  - **Setup** (forced at `/two-factor-setup`, in a wider `PublicPage`; voluntary at
    `/account/security/setup`): an intro, then the QR code (`QrCodeImage`, the API's SVG) with the manual
    key and "Buka di aplikasi autentikator" below 768 px, the code, then `RecoveryCodeList` (copy and
    `.txt` download built in the browser) and "Saya sudah menyimpannya". The setup's 15 minutes start
    after step 1. When `reauthRequired`, the password field is in step 1.
  - **"Keamanan"** (`/account/security`) shows the status, turns 2FA on or off when allowed, and
    regenerates codes. `PasswordConfirmSheet` asks for the password when the sign-in is older than
    10 minutes.
  - **Group users:** a 2FA badge and filter on the list, and "Reset 2FA" with a reason on the detail
    (`iam.user_mfa.reset`, another user with 2FA on). The last-Super-Admin warning shows on the admin's
    own detail page.
  - **Notifications:** `account.security` has a shield icon. Its email switch ("Keamanan akun") is on
    and disabled, with "Selalu dikirim demi keamanan akunmu".
  - **`/privacy`:** the long-form public page, content version 2026-12 in
    `src/modules/privacy/privacy-notice.ts` with the lazy `privacy` namespace. It is linked from the
    footer of every public page, a "Privasi" section in Akun saya, and the location consent notice (in
    a new tab, so a clock-in in progress is kept). The contact is the company's HR until the `privasi@`
    mailbox exists.
  - **The CSP mirror:** `src/app/security-headers.ts` builds the policy, and a unit test keeps it equal
    to `infra/caddy/security.caddy`. `vite preview` and the e2e build send it without HSTS,
    `upgrade-insecure-requests`, `report-uri` and the Sentry origin, because the preview is plain HTTP.
    A shared Playwright fixture fails any test on a `securitypolicyviolation`.
  - **zod runs in jitless mode** (`src/lib/zod-config.ts`, imported first): its `new Function` probe was
    the only violation the suite found.
  - **E2E mock:** admin personas have 2FA on and already verified. An account gets the second step only
    when a spec adds it to `api.mfaLogins`, and a `/me` with `mfa.setupRequired` answers
    `403 MFA_SETUP_REQUIRED` outside the setup allowlist. `E2E_PORT` serves the suite on another port.
  - **Tests:** 625 unit tests, and the new e2e specs `security-headers`, `privacy`, `two-factor-login`
    and `two-factor-setup`. The four new routes are in `e2e/routes.ts`.
  - **A later fix** (erp-web #57): `/two-factor-setup` did not apply the user's language (`users.locale`),
    so English users saw the setup in Indonesian. OPS-07's English e2e spec found it.
- **Deferred to OPS-01:**
  - generate `MFA_ENCRYPTION_KEY`, keep it with the secrets, and back it up apart from the database;
  - NTP time sync on the server;
  - every admin sets up 2FA on staging;
  - Caddy imports the security snippets, with a week of `Content-Security-Policy-Report-Only` on staging;
  - `API_DOCS_ENABLED` only where the docs are wanted;
  - a full-stack check with a real authenticator app.

### Open questions
Resolved on 2026-12-08: the owner asked to build Phase 4 with every proposed default below, and will
review the result afterwards. The questions stay listed as the record of those decisions.

1. "Trust this device"? Proposed: no in the MVP. Sessions already last 30 days idle and 90 days at most,
   so the code is asked only at sign-in. The alternative is a 30-day device cookie, which adds a table
   and a revocation story.
2. A grace period for existing admin sessions when the requirement starts? Proposed: none. Admins are
   told before the release, and the setup takes about two minutes. The alternative is 7 days with a
   banner, keeping admin pages open meanwhile.
3. Is HR Admin really required? Proposed: yes (owner decision), because HR reads everyone's personal
   data and locations.
4. Who is the privacy contact named on the privacy page? Proposed: a `privasi@` mailbox on the
   production domain, created at OPS-01. Until then, each company's HR.
5. Is `privacy:export` built in OPS-05? Proposed: yes, as a CLI only. A self-service "Unduh dataku"
   comes later if people ask for it.
6. Who confirms the legal basis, the controller roles and the deadlines in `privacy.md`? Proposed: the
   group's legal or HR adviser, before rollout to all companies.
7. Should the audit log be kept indefinitely (decided 2026-12-02) under UU PDP? Proposed: keep it for
   now, and ask counsel for a limit (for example 5 years) during the review.

---

## OPS-06 — User guides and feedback

**Status:** approved · **Owner approval:** approved · **Approved on:** 2026-12-08

Owner decisions (2026-12-08):
- **The guides live in the app** ("Bantuan"): per role, step by step with BILO, available offline, with
  contextual links from pages, including the PWA install guide.
- **Feedback is an in-app form** ("Kirim masukan"):
  - a category (bug, saran, pertanyaan), a message and an optional screenshot;
  - the page, device and app version are captured automatically;
  - it is stored in the database and visible to Group Super Admins, with a notification.

### User stories
- As an employee, I want short step-by-step guides in Indonesian for clocking in, leave and requests, so
  that I can help myself without asking HR.
- As a manager, I want a guide to approving requests and reading my team's attendance, so that I decide
  quickly and correctly.
- As an HR Admin or Company Admin, I want guides for setting up my company, so that I do not miss a step.
- As a Group Super Admin, I want guides for the group tasks, such as companies, users and 2FA resets.
- As a user on a page, I want a "?" button that opens the guide for that page, so that I do not have to
  search.
- As a new user, I want to know how to install BILO on my Android phone, iPhone or computer, so that it
  opens like an app and can send me notifications.
- As a user without a connection, I want the guides to still open, so that I can read how offline
  clock-in works while offline.
- As a user who hit a problem or has an idea, I want to tell the team from inside the app with a
  screenshot, so that I do not need to explain which page or phone I used.
- As a Group Super Admin, I want every report in one inbox with its context, a status and my notes, and a
  notification when one arrives, so that nothing gets lost.
- As a reporter, I want to know when my report is handled, so that I know it was heard.

### Acceptance criteria

**Bantuan**
- [ ] Given a signed-in user, when they open "Bantuan" (`/help`, from the user menu, the More page and
      the sidebar's "Akun" group), then they see:
  - a search field;
  - "Untuk kamu": the topics that match their roles;
  - every topic as a card;
  - a "Pasang aplikasi" card when the app is not installed;
  - "Kirim masukan" and "Masukan saya";
  - links to "Kebijakan privasi" and the app version.
- [ ] Given the audiences derived from `/me`, then "Untuk kamu" shows:
  - Karyawan: an active employment in any company;
  - Atasan: `canApprove` in any company;
  - HR/Admin perusahaan: `company_admin` or `hr_admin` in any company;
  - Admin grup: any group role;
  - "Memulai" and "Akun dan keamanan": everyone.
  
  "Lihat semua topik" shows every article. Admin guides are not secret, so this is display only.
- [ ] Given an article (`/help/$articleId`), then it shows:
  - the title, a one-line summary and an optional BILO pose;
  - its blocks: paragraphs, numbered steps (each with an optional BILO pose and UI hints that look like
    the real button or tab, with its icon and its real label), tips with BILO `tip`, notes, platform
    tabs and links into the app;
  - related articles;
  - "Apakah ini membantu?", which opens the feedback form with the article prefilled.
- [ ] Given a search of at least 2 characters, then matching articles are listed as you type, ranked by
      matches in the title, then the keywords, then the summary, then the steps. Matching ignores case
      and accents and matches word prefixes. No match shows BILO `search` with "Hmm, belum ketemu artikel
      yang cocok. Coba kata kunci lain, yuk."
- [ ] Given a page with a guide, then its `PageHeader` shows a 44 px "?" button ("Bantuan untuk halaman
      ini"). It opens the article in a bottom sheet on phones and a side panel from 1024 px, without
      leaving the page or losing a form in progress, with "Buka di Bantuan".
- [ ] Given the device is offline, then Bantuan, every article and the search work, including after a
      reload with the service worker active. The help chunk and its strings are precached with the
      build.
- [ ] Given "Pasang aplikasi" (`install-app`), then:
  - the tab of the current platform (Android, iPhone/iPad or Komputer) is selected first;
  - where the browser offered an install prompt (`beforeinstallprompt`), "Pasang sekarang" starts it;
  - when the app already runs installed, it says "BILO sudah terpasang di perangkat ini."
  
  PLT-04's `InstallGuideSheet` renders the iOS steps of this article, so the steps live in one place.
- [ ] Given the help content, then a unit test checks:
  - every article has its strings in `id` and `en`;
  - every UI hint names an existing i18n key;
  - every pose exists in the BILO registry;
  - every related article and every page's `help` ID exists;
  - every audience has at least one article.

**Kirim masukan**
- [ ] Given "Kirim masukan" from Bantuan, the user menu, an article, or "Laporkan masalah" on an
      `ErrorState` and on the app error page, then a form opens: a bottom sheet on phones, a dialog from
      768 px. It has:
  - the category ("Bug", "Saran" or "Pertanyaan"); "Laporkan masalah" preselects "Bug";
  - the message, 10–2,000 characters, with a counter;
  - an optional screenshot (PNG, JPEG or WebP, at most 5 MB) from the photo library or files;
  - an expandable "Info yang ikut terkirim" that lists what is captured.
- [ ] Given a valid form, when it is sent, then the API stores the item with status `new`. The context
      is captured:
  - the path (without query or fragment), the app version and release;
  - the browser, system and device from the user agent;
  - the viewport, whether the app runs installed, the language and the device timezone;
  - whether the device was online;
  - the active company, kept only when the user can open it;
  - from an error state, the request ID and the last browser error event ID;
  - the server time.
  
  The user sees "Terima kasih! Masukanmu sudah terkirim."
- [ ] Given more than 5 items in an hour or 20 in a day from one user, then `429` `RATE_LIMITED` with
      `Retry-After`, and the form says when to try again.
- [ ] Given the device is offline, then "Kirim" is disabled with "Kamu sedang offline. Kirim masukan saat
      sudah terhubung, ya." Feedback is not queued offline.
- [ ] Given a new item, then every active Group Super Admin except the reporter gets `feedback.received`
      in the app and by email (push off by default). Neither carries the message text.
- [ ] Given a Group Super Admin on "Masukan" (`/group/feedback`), then they see the items newest first,
      with the counts "Baru" and "Ditinjau". Filters: status (default "Terbuka" = new and in review),
      category, company and a date range. Each item shows the category, status, the first 140
      characters, the reporter, the company code, a screenshot icon and the time.
- [ ] Given an item's detail, then the admin sees:
  - the full message (plain text, line breaks kept, no automatic links);
  - the screenshot (a presigned URL valid for 5 minutes, opened full size);
  - the context, and the reporter's name and email with "Balas lewat email" (`mailto:`);
  - the status control ("Baru", "Ditinjau" or "Selesai") and the internal note (at most 2,000
    characters).
  
  Saving needs `platform.feedback.manage`.
- [ ] Given an item becomes "Selesai" for the first time, then the reporter gets `feedback.resolved` in
      the app ("Masukanmu sudah kami tindak lanjuti. Terima kasih!"), linking to "Masukan saya".
- [ ] Given "Masukan saya" (`/help/feedback`), then the user sees their own items with category, first
      line, status and date. It is read-only, and the internal note is never shown.
- [ ] Given a user without `platform.feedback.read`, then the group feedback endpoints return `403`. The
      screenshot can be downloaded only through the feedback detail, never through `GET /files/{id}/url`.
- [ ] Given an item 12 months after it was resolved, then the daily purge deletes it and soft-deletes
      its screenshot, which `files.cleanup` removes 30 days later.
- [ ] The Bantuan pages, the article sheet, the form and the feedback inbox work at 360, 768 and
      1280 px without horizontal scroll, and pass axe in both themes.

### Business rules and edge cases

**Content model** (`erp-web/src/modules/help/`): typed data and i18n strings, with no Markdown and no
parser dependency.

```ts
type HelpAudience = 'employee' | 'manager' | 'hr' | 'group_admin' | 'everyone';
type HelpTopicId =
  | 'getting_started' | 'attendance' | 'leave' | 'approvals' | 'notifications'
  | 'account' | 'company_admin' | 'group_admin';

interface HelpArticle {
  id: HelpArticleId; // a stable kebab-case slug, used in URLs and page links
  topic: HelpTopicId;
  audiences: readonly HelpAudience[];
  pose?: BiloPose; // the article's illustration, `sm`
  blocks: readonly HelpBlock[];
  related?: readonly HelpArticleId[];
}
// Strings live in the `help` namespace: `articles.<id>.title`, `.summary`, `.keywords`
// (comma-separated synonyms for search), and the block keys.

type HelpBlock =
  | { kind: 'paragraph'; text: HelpKey }
  | { kind: 'steps'; items: readonly HelpStep[] }
  | { kind: 'tip'; text: HelpKey } // with BILO `tip` `xs`
  | { kind: 'note'; tone: 'info' | 'warning'; text: HelpKey }
  | { kind: 'platforms'; tabs: readonly { platform: 'android' | 'ios' | 'desktop'; steps: readonly HelpStep[] }[] }
  | { kind: 'link'; to: AppLinkTarget; label: HelpKey }; // a typed in-app destination

interface HelpStep {
  text: HelpKey;
  pose?: BiloPose; // `xs`, beside the step
  hints?: readonly UiHint[];
}
interface UiHint {
  kind: 'button' | 'tab' | 'menu' | 'field' | 'toggle';
  label: AnyI18nKey; // the real UI string key, for example 'attendance:clock.clockIn', so guides
  //                    follow renamed buttons
  icon?: LucideIconName;
}
```

- **Loading:**
  - the `help` namespace is not in the eagerly bundled `resources`. The active language's
    `locales/<lng>/help.json` is imported with the help chunk (a dynamic `import()`) and added with
    `i18n.addResourceBundle`;
  - switching the language loads the other file;
  - the initial bundle therefore does not grow (OPS-07);
  - the service worker precaches every built JS file, so the help chunk and both language files work
    offline from the first start, before Bantuan was ever opened.
- **Search** is written in-house in `help-search.ts` (no dependency):
  - **the index:** built once per language from the titles, keywords, summaries and step texts, with
    UI hints resolved to their labels;
  - **normalization:** lower case, accents removed (NFD), and punctuation split;
  - **ranking:** each query word must prefix-match a word of the article. The score is 8 for a title
    match, 4 for keywords, 2 for the summary and 1 for the body;
  - **results:** ties keep the topic order, and at most 20 are shown.
- **Contextual links:**
  - `PageHeader` gains `help?: HelpArticleId`;
  - the button and `HelpSheet` load the help chunk on demand;
  - the map from pages to articles is part of the content model, and the unit test keeps it valid.
- **Voice:** articles follow [voice-and-tone.md](../../03-design/voice-and-tone.md):
  - "kamu", short steps, verbs first;
  - precise where it matters (balances, approvals, security);
  - no emoji;
  - BILO only where it helps, at most one pose per step.
  
  `en` mirrors `id`.
- **Content ownership:** the developer writes the first version from the specs. HR reads the employee
  and HR articles before rollout. A UI change that breaks a hint fails the unit test, and its PR updates
  the article.

**Proposed articles** (33, in eight topics; audiences in brackets)

| Topic | Article ID | Title (id) | Covers |
|---|---|---|---|
| Memulai | `getting-started` | Mengenal BILO | Signing in, Home, the company switcher, language and theme [everyone] |
| | `install-app` | Pasang aplikasi BILO | Android (Chrome), iPhone/iPad (Safari, iOS 16.4+ for push), computer (Chrome, Edge) [everyone] |
| | `offline` | Saat tidak ada koneksi | What works offline (clock events queue, Bantuan) and what waits [everyone] |
| Absensi | `clock-in-out` | Absen masuk dan pulang | The Today card, location, accuracy, notes, the location notice [employee] |
| | `location-permission` | Izin lokasi dan akurasi GPS | Allowing location on Android Chrome and iOS Safari, improving accuracy [employee] |
| | `offline-clock` | Absen saat offline | The queue, syncing, "Tidak terkirim" [employee] |
| | `my-attendance` | Riwayat absensimu | The calendar, the list, statuses (Hadir, Terlambat, Tidak lengkap…), the monthly summary [employee] |
| | `attendance-correction` | Mengajukan koreksi absensi | Changing, removing or adding a clock event, the approval [employee] |
| Cuti | `leave-request` | Mengajukan cuti | Type, dates, half days, attachment, handover, the balance preview [employee] |
| | `leave-balance` | Memahami saldo cuti | Entitlement, accrual, carry-over, expiry, pending days, the ledger [employee] |
| | `leave-cancel` | Menarik atau membatalkan cuti | Withdrawing a pending request, cancelling approved leave [employee] |
| Persetujuan | `approvals-inbox` | Menyetujui pengajuan | The inbox, approve and reject, reasons, bulk approval on a computer [manager] |
| | `team-attendance` | Absensi tim | Who is in, late or not yet clocked in, the map, a member's days [manager] |
| | `team-leave` | Kalender cuti tim | Who is off per day, week and month [manager] |
| Notifikasi | `notifications` | Notifikasi | The list, email and push, the settings, push on iPhone [everyone] |
| Akun dan keamanan | `account-profile` | Akun saya | Photo, phone in the directory, language, theme, default company [everyone] |
| | `password` | Kata sandi | Changing it, forgetting it, the reset link [everyone] |
| | `two-factor` | Verifikasi dua langkah | Authenticator apps, setup, recovery codes, a lost phone, who must use it [everyone] |
| | `sessions` | Perangkat dan sesi | Seeing and signing out devices [everyone] |
| | `privacy` | Data pribadimu | What BILO keeps, the privacy page, asking for a copy or a correction [everyone] |
| | `feedback` | Kirim masukan | Reporting a problem, ideas, screenshots, "Masukan saya" [everyone] |
| Admin perusahaan | `admin-employees` | Mengelola karyawan | Adding, editing, ending employment, the import [hr] |
| | `admin-invitations` | Mengundang karyawan | Invitations, account statuses, resending [hr] |
| | `admin-organization` | Struktur organisasi | Work locations, departments, positions and job levels [hr] |
| | `admin-schedules` | Jadwal, hari libur, kebijakan absensi | Schedules and assignment, company holidays, the attendance policy [hr] |
| | `admin-attendance` | Laporan dan koreksi absensi | Reports and export, HR clock-out, HR corrections, recomputing [hr] |
| | `admin-approval-flows` | Alur persetujuan | Steps, resolvers, "Coba alur", reassigning [hr] |
| | `admin-leave` | Mengelola cuti | Types and policies, balances and adjustments, bulk grants, opening balances, reconciliation [hr] |
| | `admin-access` | Akses dan audit | Company roles, the audit log, 2FA for admins [hr] |
| Admin grup | `group-companies` | Perusahaan dan admin | Creating and archiving companies, assigning company admins [group_admin] |
| | `group-users` | Pengguna grup | Searching, disabling and enabling accounts, revoking sessions, resetting 2FA [group_admin] |
| | `group-holidays` | Hari libur nasional | The group calendar and collective leave [group_admin] |
| | `group-operations` | Masukan dan status sistem | The feedback inbox, "Status sistem" [group_admin] |

**Contextual "?" links** (the first set; the map keeps them valid)
- Home → `getting-started`. Its Today card's location help → `location-permission`.
- Attendance:
  - Absensi → `my-attendance`, with the Tim tab → `team-attendance` and Laporan →
    `admin-attendance`;
  - the correction form → `attendance-correction`.
- Leave and requests:
  - Cuti → `leave-balance`, with Tim → `team-leave` and Kelola → `admin-leave`;
  - the leave form → `leave-request`;
  - Pengajuan → `leave-request`.
- Persetujuan → `approvals-inbox`.
- Notifications:
  - Notifikasi and its settings → `notifications`.
- Account:
  - Akun saya → `account-profile`;
  - Kata sandi → `password`;
  - Keamanan → `two-factor`;
  - Perangkat & sesi → `sessions`.
- Company administration:
  - Pegawai → `admin-employees`, and its import → `admin-employees`;
  - lokasi, departemen and jabatan → `admin-organization`;
  - jadwal, hari libur and kebijakan absensi → `admin-schedules`;
  - alur persetujuan → `admin-approval-flows`;
  - pengaturan cuti → `admin-leave`;
  - akses and audit → `admin-access`.
- Group area:
  - perusahaan → `group-companies`;
  - pengguna → `group-users`;
  - hari libur nasional → `group-holidays`;
  - masukan and status sistem → `group-operations`.

**Feedback rules**
- **Who can send:** any signed-in user, including people without an employment (`session-only`). The
  user agent comes from the request header, not from the body.
- **The screenshot:**
  - is uploaded with the PLT-02 flow and the purpose `feedback_attachment`;
  - `POST /feedback` accepts only a completed file of that purpose, uploaded by the same user within
    the last hour and not used by another item (`422` `FEEDBACK_ATTACHMENT_INVALID`);
  - the app cannot take a screenshot by itself without a heavy library or a screen-sharing prompt, so
    the form explains: "Ambil tangkapan layar dengan tombol di HP-mu, lalu pilih di sini."
- **Privacy:**
  - the form warns "Tangkapan layar bisa memuat data pribadi. Pastikan hanya yang perlu terlihat, ya.";
  - the message and the screenshot can hold personal data, so they stay out of notifications, emails,
    logs and the audit log, and are deleted 12 months after resolution.
- **Status changes:** any status can follow any other.
  - `resolved_at` is set when an item becomes `done` and cleared when it leaves `done`.
  - `feedback.resolved` is sent only the first time an item becomes `done` (the `dedupeKey` is the item
    ID).
- **The feedback inbox count** ("Masukan" with the number of new items) shows on the group area's nav
  item. It refreshes on focus and every 60 seconds while visible, like the other counts.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read Bantuan | authenticated (web only, no API) | — |
| Send feedback, upload its screenshot, list own feedback | authenticated (session-only) | self |
| Read the feedback inbox, an item and its screenshot | `platform.feedback.read` (group, new) | group |
| Change status and note | `platform.feedback.manage` (group, new) | group |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/feedback` | Send an item → `201 { id }` |
| GET | `/api/v1/me/feedback` | Own items, newest first: `?limit=&cursor=` |
| GET | `/api/v1/group/feedback` | The inbox: `?status=new,in_review&category=&companyId=&from=&to=&limit=&cursor=` |
| GET | `/api/v1/group/feedback/summary` | `{ new, inReview }` for the nav count |
| GET | `/api/v1/group/feedback/{id}` | One item, with a presigned screenshot URL |
| PATCH | `/api/v1/group/feedback/{id}` | `{ status?, adminNote? }` |
| POST | `/api/v1/files/uploads` | Accepts the purpose `feedback_attachment` (no `companyId`) |

```ts
const feedbackCategory = z.enum(['bug', 'suggestion', 'question']);
const feedbackStatus = z.enum(['new', 'in_review', 'done']);

const createFeedback = z.object({
  category: feedbackCategory,
  message: z.string().trim().min(10).max(2000),
  attachmentFileId: z.uuid().optional(),
  context: z.object({
    route: z.string().max(300).regex(/^\/[^?#]*$/), // path only
    appVersion: z.string().max(40),
    appRelease: z.string().max(40).optional(),
    companyId: z.uuid().optional(), // dropped when the user cannot open it
    viewport: z.object({ width: z.int().min(1).max(10000), height: z.int().min(1).max(10000) }),
    displayMode: z.enum(['browser', 'standalone']),
    language: localeSchema,
    timezone: z.string().max(64), // the device's IANA zone
    online: z.boolean(),
    requestId: z.string().max(64).optional(),
    errorEventId: z.string().max(64).optional(),
  }).strict(),
}).strict();

const myFeedbackItem = z.object({
  id: z.uuid(), category: feedbackCategory, status: feedbackStatus,
  excerpt: z.string(), createdAt: z.iso.datetime(), resolvedAt: z.iso.datetime().nullable(),
});

const feedbackListItem = z.object({
  id: z.uuid(), category: feedbackCategory, status: feedbackStatus,
  excerpt: z.string(), // the first 140 characters
  hasAttachment: z.boolean(),
  reporter: z.object({ id: z.uuid(), fullName: z.string(), avatarUrl: z.string().nullable() }),
  company: z.object({ id: z.uuid(), code: z.string(), displayName: z.string() }).nullable(),
  createdAt: z.iso.datetime(),
});

const feedbackDetail = feedbackListItem.extend({
  message: z.string(),
  adminNote: z.string().nullable(),
  reporter: z.object({
    id: z.uuid(), fullName: z.string(), email: z.string(), avatarUrl: z.string().nullable(),
  }),
  context: z.object({
    route: z.string(), appVersion: z.string(), appRelease: z.string().nullable(),
    device: z.object({ label: z.string().nullable(), browser: z.string().nullable(),
      os: z.string().nullable(), kind: z.string() }),
    viewport: z.object({ width: z.int(), height: z.int() }),
    displayMode: z.enum(['browser', 'standalone']), language: z.string(), timezone: z.string(),
    online: z.boolean(), requestId: z.string().nullable(), errorEventId: z.string().nullable(),
  }),
  attachment: z.object({
    id: z.uuid(), url: z.string(), mimeType: z.string(), sizeBytes: z.int(),
  }).nullable(), // the URL is valid for 5 minutes
  statusChangedAt: z.iso.datetime().nullable(),
  statusChangedBy: z.object({ id: z.uuid(), fullName: z.string() }).nullable(),
  resolvedAt: z.iso.datetime().nullable(),
  updatedAt: z.iso.datetime(),
});

const updateFeedback = z.object({
  status: feedbackStatus.optional(),
  adminNote: z.string().trim().max(2000).nullable().optional(),
}).strict().refine((body) => body.status !== undefined || body.adminNote !== undefined);
```

- **Error codes:**
  - `FEEDBACK_ATTACHMENT_INVALID` (`422`): the file is not a completed `feedback_attachment` of the
    user, is older than an hour, or is already used;
  - `RATE_LIMITED` (`429`) with `Retry-After`;
  - `NOT_FOUND` (`404`);
  - the group inbox's date filter: a reversed range, or one longer than a year, returns `422`
    `VALIDATION_FAILED` with a field error.
- **Route-access test:** `createFeedback` and `listMyFeedback` join the session-only list.
- **No context:** none of these routes takes `X-Company-Id`.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Bantuan (`/help`) | PageHeader "Bantuan"; a search field ("Cari bantuan, misalnya \"absen\""); "Untuk kamu" as a list of topic rows; all topics as cards; the "Pasang aplikasi" card (BILO `tip` `xs`); "Kirim masukan" and "Masukan saya" rows; version and "Kebijakan privasi" at the bottom | Topic cards in two columns | Topic cards in three columns, search on top |
| Search results | A list replacing the topics while the field has text: title, topic, summary | Same | Same |
| Article (`/help/$articleId`) | Full page: title, summary, BILO `sm` beside the summary; steps as a numbered list with hint chips; platform tabs as a SegmentedControl; "Artikel terkait"; "Apakah ini membantu?" | Readable column (at most 720 px) | Same, with the topic's article list on the left |
| HelpSheet (from "?") | Bottom sheet (90dvh) with the article and "Buka di Bantuan" | Dialog | Side panel (at most 480 px) |
| Kirim masukan | Bottom sheet: category SegmentedControl, message with counter, screenshot field (AttachmentField pattern: pick, progress, replace, remove), "Info yang ikut terkirim" disclosure, privacy hint, sticky "Kirim" | Dialog | Dialog |
| Masukan saya (`/help/feedback`) | Card list (category badge, first line, StatusBadge, date); empty state BILO `empty` "Belum ada masukan. Ceritakan pengalamanmu, yuk!" with "Kirim masukan" | Same | Table |
| Masukan (group, `/group/feedback`) | FilterSheet (status, category, company, dates); count chips "Baru 3 · Ditinjau 1"; cards; tapping opens the detail page | List/detail split | Table (time, category, excerpt, reporter, company, status) with a side panel |
| Feedback detail (`/group/feedback/$feedbackId`) | Full page: the message, the screenshot thumbnail (opens full size), the context list, the reporter with "Balas lewat email", the status SegmentedControl, the note Textarea, sticky "Simpan" | Split | Side panel |

- **New shared pieces:**
  - `HelpButton`, the "?" in `PageHeader`;
  - `HelpSheet`;
  - `UiHintChip`, a non-interactive look-alike of a button or tab, with `aria-hidden` on its icon;
  - `FeedbackSheet`, mounted once in the shell and opened through `useFeedback().open({ category?,
    requestId?, errorEventId?, articleId? })`.
- **Navigation:**
  - "Bantuan" joins the user menu, the More page and the sidebar's "Akun" group;
  - "Masukan" (`desktopOnly`, with the count) and "Status sistem" (OPS-04, `desktopOnly`) join the group
    area's navigation and the group "Lainnya" page on phones.

### Notifications and jobs
- **New category** `feedback` ("Masukan"), with an icon.
- **`feedback.received`:**
  - sent to the active Group Super Admins except the reporter;
  - in-app yes, email on, push off; the audience is `group_super_admin`;
  - payload `{ feedbackId, category, reporterName }`; link `/group/feedback/<id>`;
  - public variant: "Masukan baru (Bug) dari Andi Pratama."
- **`feedback.resolved`:**
  - sent to the reporter;
  - in-app yes, email off, push off (the person may turn them on);
  - payload `{ feedbackId, category }`; link `/help/feedback`.
- **Daily job `platform.feedback.purge`** (04:00 WIB, `system` queue, group context):
  - deletes items resolved more than 12 months ago;
  - soft-deletes their screenshots, which `files.cleanup` removes later;
  - is monitored by OPS-04.

### Audit
- `feedback` · `create`, by the reporter, with `metadata: { category, hasAttachment }`. There is no copy
  of the message, because the audit log is kept indefinitely and the message is deleted after 12
  months.
- `feedback` · `update` with `changes.status` (from, to) and `metadata.adminNoteChanged: true`. The note
  text is left out for the same reason.
- `feedback` · `purge`: one entry per run, with the count and `actor_type = system`.
- `file` · `create` and `delete` for the screenshot, as in PLT-02.
- Not audited: reading Bantuan, searching, and opening the inbox.

### Tests
- **Unit (erp-web):**
  - the content validity test (above);
  - the search: accents, prefixes, ranking, the 2-character minimum, both languages;
  - the audience derivation from `/me`;
  - the platform detection for the install guide;
  - the context builder: the path only, no query or fragment, the company only when openable;
  - the feedback form validation and the counter.
- **Unit (erp-api):** the rate limiter; the attachment rule; the purge selection.
- **Integration:**
  - `POST /feedback` with and without a screenshot (Garage);
  - the attachment rule (another user's file, an old file, a reused file);
  - `files` RLS: a feedback screenshot is invisible through `shared_read` and to another user, and
    visible in the group context;
  - notifications to the super admins, but not to a reporter who is a super admin;
  - `feedback.resolved` only once;
  - the purge with its audit entry.
- **HTTP:** the permission matrix; validation (unknown fields, a route with a query string); `429`;
  `GET /files/{id}/url` refusing the purpose; the session-only list.
- **E2E (mock API):**
  - Bantuan as an employee and as a group admin ("Untuk kamu" differs);
  - search with and without results;
  - an article with steps and hints;
  - the "?" sheet on Absensi keeping a half-filled form;
  - the install guide tabs, and "Pasang sekarang" with a mocked `beforeinstallprompt`;
  - Bantuan offline after the first load (`setOffline`), and in `pwa.spec` with the service worker,
    after a reload;
  - sending feedback with a screenshot;
  - "Laporkan masalah" from an `ErrorState` carrying the request ID;
  - the rate-limit message;
  - the group inbox and detail, with a status change;
  - "Masukan saya";
  - responsive and axe checks at 360, 768 and 1280 px.

### Implementation notes (2026-12-09)
- **API:** built in erp-api #66 (migrations `0060_platform_feedback` and the hand-written
  `0061_platform_feedback_rls`). The reserved codes `HELP` and `PRIVACY` came in #58.
  - **Contract:**
    - `POST /feedback` (session only): `{ category, message, attachmentFileId?, context }` → `201 { id }`;
    - `GET /me/feedback`: `{ id, category, status, excerpt, createdAt, resolvedAt }`, with a cursor.
      `excerpt` is the first line, at most 140 characters;
    - `GET /group/feedback`, `…/summary` (`{ new, inReview }`) and `…/{id}` need
      `platform.feedback.read`; `PATCH /group/feedback/{id}` (`{ status?, adminNote? }`) needs
      `platform.feedback.manage`.
  - **Screenshots:** `POST /files/uploads` accepts `feedback_attachment` (PNG, JPEG or WebP, 5 MB) without a
    `companyId`. The object key is `group/feedback_attachment/<id>`. `GET /files/{id}/url` answers `404` for
    the purpose, and the detail carries the screenshot URL.
  - **Errors:** `FEEDBACK_ATTACHMENT_INVALID` (`422`, field `attachmentFileId`), `RATE_LIMITED` (`429`
    with `Retry-After`), and `SERVICE_UNAVAILABLE` (`503`), because the counters fail closed without
    Redis.
  - **Notifications:** the new category `feedback`. `feedback.received` goes to every active Group
    Super Admin except the reporter (in-app and email). `feedback.resolved` goes to the reporter the
    first time an item is done (in-app). Neither carries the message.
  - **The purge** `platform.feedback.purge` runs daily at 04:00 WIB on `system`, and writes its audit
    entry even when it deleted nothing.
  - **Deviations:**
    - the RLS guard's `self_read` rule accepts `owner_user_id`, because `files` has no `user_id`;
    - `feedback.user_agent` is an empty string when the header is missing.
  - **Tests:** 13 integration tests, including the files RLS isolation cases.
- **Web:** built in erp-web #62 (Bantuan) and #64 (feedback).
  - **Bantuan** (`/help`, `/help/$articleId`):
    - outside `_app` and outside any company. The signed-in shell is now shared as `SignedInShell`;
    - offline, the route guard skips the session check, so the precached guides open even after a
      reload. "Untuk kamu" then falls back to everyone's topics, and no personal data is shown;
    - the 33 articles in 8 topics are typed data (`src/modules/help/content/`), with the lazy `help`
      namespace in `id` and `en`;
    - "Untuk kamu" filters by the roles in `/me`;
    - search is in-house (`help-search.ts`): an index per language, every query word must
      prefix-match, with weights 8 for the title, 4 for keywords, 2 for the summary and 1 for the body,
      and at most 20 results;
    - BILO appears in articles (at most one pose per step), on tips (`tip`), and on an empty search.
  - **Page help:** `PageHeader help="<article>"` shows a "?" (`HelpButton`) that opens `HelpSheet` over
    the page, so a form in progress keeps its state. It is a bottom sheet (90dvh) on phones, a dialog on
    tablets, and a side panel of at most 480 px from 1024 px. The map from pages to articles is
    `content/page-help.ts`. `UiHintChip` is a look-alike of the control a step names.
  - **Install guide:** PLT-04's install sheet renders the `install-app` article's iPhone steps.
    "Pasang sekarang" uses `beforeinstallprompt` where the browser offers it.
  - **Entries:** the user menu, the More pages, and the sidebar's Akun group.
  - **"Kirim masukan":**
    - `FeedbackProvider` in the root layout opens a lazy `FeedbackSheet` from Bantuan, the user menu
      and every `ErrorState` ("Laporkan masalah", for signed-in users, carrying the request ID);
    - the form has the category, the message with a counter (10 to 2,000 characters), an optional
      screenshot (`feedback_attachment`), and "Info yang ikut terkirim", which lists the context. It
      is disabled offline;
    - the context (`buildFeedbackContext`) is the path without query or fragment, the app version and
      release, the viewport, the display mode, the language, the timezone, the online flag, the active
      company when the user can open it, and from an error state the request and error event IDs;
    - `RATE_LIMITED` shows "Coba lagi dalam N menit" from `Retry-After`.
  - **"Masukan saya"** (`/help/feedback`) lists the user's items with their status.
  - **The group inbox** (`/group/feedback`, `platform.feedback.read`): filters in the URL for status
    (open by default), category, company and dates, the counts, and a badge on the group nav from the
    summary. The detail (`/group/feedback/$feedbackId`)
    shows the message, screenshot and context, with the status and the internal note for
    `platform.feedback.manage`.
  - **Deviations:**
    - desktop opens an item on its own page, not in a side panel;
    - the inbox and form strings live in the `help` namespace;
    - the Today card's location help has no "?" of its own;
    - `UiHint.icon` is a lucide component rather than an icon name, so only the icons in use are
      bundled;
    - the `two-factor` article has no UI hints yet; they can be added now that the security page
      exists.
  - **Tests:** unit tests for audiences, search, content integrity (topics, UI hint keys, poses, links,
    audiences, the iPhone install steps) and the feedback context; the e2e specs `help` and `feedback`,
    plus offline Bantuan in `pwa.spec`. The new pages and their empty and not-found states are in
    `e2e/routes.ts`.
- **Before rollout:** HR reviews the employee and HR articles (open question 2).

### Open questions
Resolved on 2026-12-08: the owner asked to build Phase 4 with every proposed default below, and will
review the result afterwards. The questions stay listed as the record of those decisions.

1. Can Bantuan be read before signing in? Proposed: no in the MVP. The public pages keep their own
   hints, and `/privacy` is public. Opening `getting-started`, `install-app` and `password` publicly
   later is a routing change.
2. Is the article list above right for the first version? Proposed: yes. HR reviews the employee and HR
   articles before rollout.
3. Should reporters see the admin's note, or get a reply in the app? Proposed: no. The note stays
   internal, and replies go by email from the detail page ("Balas lewat email").
4. How long is feedback kept? Proposed: 12 months after it is resolved. Open items are kept until
   resolved.
5. Should the "Selesai" notification also go by email? Proposed: in-app only by default. The reporter
   can turn email on in the notification settings.
6. Should Company Admins see the feedback from their company? Proposed: no in the MVP. Feedback is about
   the product, which the group runs.

---

## OPS-07 — Performance

**Status:** approved · **Owner approval:** approved · **Approved on:** 2026-12-08

### User stories
- As an employee on a mid-range Android phone with a weak connection, I want BILO to open and become
  usable quickly, so that clocking in takes seconds.
- As the developer, I want CI to fail when a change makes the app noticeably slower or heavier, so that
  performance does not erode one PR at a time.
- As the operator, I want slow requests and slow queries logged, so that I find the cause before users
  complain.

### Acceptance criteria
- [ ] Given a PR in erp-web, then a `Lighthouse` CI job audits the production build on the mobile preset
      (Moto G Power emulation, simulated throttling), 3 runs per URL, judged on the median run. The URLs
      are:
  - `/login` (signed out);
  - `/df` (Home with the Today card);
  - `/df/attendance` (Absensi);
  - `/df/leave` (Cuti);
  - `/df/approvals` (Persetujuan).
- [ ] Given those runs, then the job fails unless every URL reaches:

  | Category or metric | Target |
  |---|---|
  | Performance | ≥ 90 |
  | Accessibility | ≥ 95 |
  | Best practices | ≥ 95 |
  | Largest Contentful Paint | ≤ 2.5 s |
  | Total Blocking Time | ≤ 200 ms |
  | Cumulative Layout Shift | ≤ 0.1 |

- [ ] Given the Lighthouse reports, then they are uploaded as a workflow artifact (14 days), never to a
      public report store, and the job summary shows each URL's scores and metrics.
- [ ] Given `pnpm build`, then `scripts/check-bundle-size.mjs` reads the build manifest and fails CI when
      a budget is exceeded. It prints every measure with its budget and the headroom, and writes them to
      the job summary.
- [ ] Given the budgets (gzip, measured with `node:zlib` at its default level), then:

  | Measure | Today (2026-12-08) | Budget |
  |---|---|---|
  | Initial JS: the entry and everything `index.html` preloads (36 files) | 327.9 KiB (1,068.9 KiB raw) | **360 KiB** |
  | Initial CSS | 15.9 KiB (92.2 KiB raw) | **20 KiB** |
  | Largest route chunk (a `src/routes/**` component chunk) | 7.7 KiB (`attendance/reports`) | **15 KiB** |
  | Largest other lazy chunk | 44.9 KiB (`leaflet-map`) | **60 KiB** |

  Budgets go down when an improvement lands (a ratchet to the new size plus 10%). Raising one needs a
  reason in the PR description and the devlog.
- [ ] Given the improvements below, then each is checked, and either done or recorded as not worth it
      with its measured effect. After them, the initial JS budget is lowered to the new size plus 10%.
- [ ] Given an API request slower than `SLOW_REQUEST_MS` (default 1,000), then one `warn` line
      "slow request" is logged with `requestId`, `method`, `route` (the pattern, not the raw path),
      `status`, `durationMs` and `userId`.
- [ ] Given a database query slower than `SLOW_QUERY_MS` (default 500), then one `warn` line "slow query"
      is logged with `requestId` or the job name, `durationMs` and the statement text cut to 500
      characters. Parameter values are never logged.
- [ ] Given the integration suite, then a query-plan test runs the hot read paths on a scaled seed (500
      employees, 90 days of attendance) and asserts that no large table is scanned sequentially and that
      each query runs under 100 ms:
  - the Today card;
  - my attendance month;
  - team attendance today;
  - my leave balances;
  - the approvals inbox;
  - the notification list and count;
  - the audit list.

### Business rules and edge cases

**Lighthouse CI** ([ADR 0017](../../adr/0017-lighthouse-ci-and-bundle-budget.md))
- **`@lhci/cli`** is an erp-web dev dependency, pinned exactly, with a `lighthouserc.json` at the repo
  root. The assertions use `aggregationMethod: 'median-run'`, and `upload.target` is `filesystem`.
- **The mock API.** The build is the one CI already makes, served by `vite preview`, whose `/api` proxy
  points at a small mock API server (`e2e/lighthouse/mock-server.ts`).
  - It reuses the e2e `MockApi` through an adapter that implements the `BrowserContext.route` calls
    `MockApi` makes, so the data stays typed from the generated client.
  - It is bundled with `vite build --ssr`, so the `@/` alias resolves without a new dependency.
  - **Personas:**
    - the signed-out run (`/login`) answers `401` for `/me`;
    - the signed-in run answers as Andi Pratama, an employee and manager in DF with requests waiting,
      so Home shows the Today card and Persetujuan has items.
  - **Map tiles** answer with a stub image, as in the e2e suite.
- **The fallback.** If the adapter proves fragile, the job runs Lighthouse through Playwright's Chromium
  on a debugging port, with the e2e mocks on the context, and `lhci assert` checks the saved reports.
  The targets stay the same.
- **CI placement:**
  - a job of its own, in parallel with the e2e shards;
  - part of the final `CI` status;
  - Chrome is the runner's preinstalled one (`CHROME_PATH`);
  - it takes about 4 minutes.
- **The bundle check** runs in the `Checks` job after the build. The build enables `build.manifest`, so
  `dist/.vite/manifest.json` gives the entry's static import graph (the initial set) and the dynamic
  entries (route and lazy chunks). The manifest is not served (Caddy, OPS-05) and is not precached (it
  is JSON).
- **Precache and service worker sizes** are printed for information, not enforced. Today: 229 entries,
  2,499.8 KiB raw; `sw.js` 6.7 KiB gzip.

**Measured on 2026-12-08** (erp-web `024f37e`, `pnpm build` in a scratch worktree)
- **The initial load:** 37 files (36 JS and 1 CSS), 343.8 KiB gzip in total. The largest initial chunks
  (gzip):

  | Chunk | Size |
  |---|---|
  | i18n resources: every namespace in `id` **and** `en`, rolled into the chunk named `problem-*` | 82.7 KiB |
  | `ui` vendor group (radix-ui, sonner, lucide-react, cva) | 68.1 KiB |
  | `react` | 65.7 KiB |
  | `tanstack` | 35.5 KiB |
  | `index`: the app entry with the route tree, including every route's search validation | 25.9 KiB |
  | `i18n` (i18next) | 17.6 KiB |
  | `bilo-illustration` (the pending screen and the login hero) | 9.7 KiB |

- **Lazy chunks:**
  - 81 route component chunks, the largest 7.7 KiB (attendance reports) and 7.5 KiB (Home);
  - `leaflet-map` 44.9 KiB;
  - `schemas` 37.7 KiB, react-hook-form and zod, loaded with the first form, which on `/login` is the
    sign-in form.
- **Everything:** 705 KiB gzip of JS in 214 files.
- **Lighthouse scores were not measured** in this session. The first CI run sets the baseline. Expect
  Total Blocking Time to be the hardest target, because about 1 MB of JavaScript is parsed at start
  under 4× CPU throttling.

**Improvements to check** (in this order)
1. **i18n resources** (about 83 KiB gzip, the largest initial chunk). Bundle only the active language at
   start. `id` is the default; `en` loads on demand, before the first paint for English users (read
   from `/me` or the device choice). Load `dev` and `brand`, and the new `help` and `privacy`, only with
   their pages. Expected saving: about 40 KiB gzip.
2. **Route-level code splitting** is on (`autoCodeSplitting`), but each route's options stay in the entry.
   Today the entry preloads helpers such as `audit-range`, `year-switcher`, `filter-sheet` and
   `native-select`, through route search validation and shared imports. Keep search schemas small and
   free of component imports, so those helpers move to their routes.
3. **Vendor groups:** the `ui` group puts every Radix primitive, sonner and every used lucide icon in
   one eager chunk. Take lucide out of the group, and keep only the shell's primitives eager, so icons
   and rarely used primitives ship with their routes.
4. **Heavy modules** are already lazy and stay so:
   - Leaflet (`leaflet-map`, loaded with a map);
   - the BILO brand page (`/dev/brand`, 3.3 KiB);
   - Sentry (OPS-04, loaded only with a DSN).
   
   erp-web has no spreadsheet library: XLSX and CSV exports are built by the API and downloaded
   (`apiDownload`), so there is nothing to split there.
5. **Fonts:** only Inter's Latin and Latin Extended subsets are precached. The others load through
   `unicode-range` only when needed. Check whether preloading the Latin subset (48 KiB) improves LCP or
   CLS on `/login` and Home.
6. **Caching headers at Caddy** (OPS-01, in OPS-05's snippet):
   - `/assets/*` immutable for a year;
   - `index.html`, `sw.js`, the manifest and `theme-init.js` as `no-cache`;
   - zstd and gzip compression.
   
   The service worker already serves the shell offline, so repeat visits do not wait for the network.
7. **The login path:** `/login` loads the forms chunk (react-hook-form and zod). Check whether
   preloading it, or moving the sign-in form's validation to a lighter check, helps the login LCP.

**Slow request and query logs**
- **Slow requests:** pino-http already measures `responseTime`. A hook after the response compares it
  with `SLOW_REQUEST_MS` and writes the warning. The route pattern comes from Fastify's
  `routeOptions.url`.
- **Slow queries:** a small wrapper around the `pg` pool's `query` (`src/db/instrument-pool.ts`) times
  each query and warns above `SLOW_QUERY_MS`. It covers Drizzle and raw SQL alike, because both go
  through the pool. The statement text is logged with its placeholders (`$1`), never the values.
- **Both thresholds** are zod-validated settings (`positiveInt(1000, 60000)` and
  `positiveInt(500, 60000)`). Logs are kept 30 days (OPS-04).
- **Monthly review** (part of OPS-05's routine, once a server exists): the 20 statements with the highest
  mean and total time from `pg_stat_statements`, plus the "slow request" counts per route from the
  logs.

**Deferred live checks (OPS-01)**
- Lighthouse against staging on a real Android mid-range phone and through PageSpeed Insights, compared
  with the CI numbers.
- Confirm the Caddy caching headers and compression on the real host.
- Turn on `pg_stat_statements` and `log_min_duration_statement`.

### Permissions
- None. These are CI checks and logs.

### API
- No new endpoints. New settings: `SLOW_REQUEST_MS` and `SLOW_QUERY_MS`.

### Screens
- None. The improvements change load behaviour, not screens. Every route still passes the responsive and
  axe checks at 360, 768 and 1280 px.

### Notifications and jobs
- None.

### Audit
- None.

### Tests
- **Unit (erp-web):** the bundle script on a fixture manifest: the initial set, route and lazy chunks,
  gzip sizes, a budget exceeded giving exit code 1, and the summary output.
- **CI (erp-web):** the Lighthouse job with its assertions; the bundle check.
- **Unit (erp-api):** the slow request hook (threshold, fields, no query string); the pool wrapper
  (threshold, statement cut, no parameters).
- **Integration (erp-api):** the query-plan test on the scaled seed.
- **E2E:** after the i18n change, switching to English still translates every page; the existing suite
  guards the rest.

### Implementation notes (2026-12-09)
- **API:** built in erp-api #67.
  - `SLOW_REQUEST_MS` (default 1000) and `SLOW_QUERY_MS` (default 500) flag slow requests and queries in
    the JSON logs, without query strings or parameter values.
  - **The query-plan test** seeds 500 employees with 90 days of attendance. No hot query may scan a
    table of 10,000 rows or more sequentially, and every statement must finish under 100 ms. It takes
    about 15 seconds in CI.
- **Web:** built in erp-web #56 (the bundle check and the Lighthouse job) and #57 (the improvements).
  - **The bundle check** runs in the `Checks` job and writes a job summary.
  - **The Lighthouse job** (`lighthouserc.json`) runs as described above. The mock-server adapter
    worked, so the fallback was not needed.
    - `e2e/lighthouse/mock-server.ts` starts `vite preview` itself.
    - `/login` runs signed out. The other pages run as the fixture persona Andi Wijaya, chosen from the
      `Referer`.
    - Reports go to the `lighthouse-reports` artifact (14 days), and the scores to the job summary.
  - **Improvements** (in the order above):
    1. **i18n:** only `id`'s core namespaces are in the bundle. English loads before the first render
       for English users, and `brand`, `dev`, `help` and `privacy` load with their pages. W-A's lazy
       loader for `privacy` was unified with it.
    2. **Route search validation** no longer imports components (`holiday-search.ts`, `lib/day.ts`). Route
       files must keep it that way.
    3. **The `ui` vendor group** no longer holds lucide, or the tabs, switch, popover and label
       primitives.
    4. **Heavy modules** stay lazy, now including Sentry.
    5. **The Inter Latin font is preloaded.** It removed the layout shift of the font swap.
    6. **Caddy caching** waits for OPS-01.
    7. **The login path** needed nothing: `/login` scores 100.

    Also:
    - Home prefetches its data and the approvals count;
    - the push prompt on Home moved below the cards, because it shifted them when it appeared.
  - **Bundle:** the initial JavaScript went from 327.9 to 264.4 KiB gzip, and its budget ratcheted from
    360 to **291 KiB**. After the 2FA, Bantuan, feedback and Sentry work it is 282.7 KiB, which leaves
    8.3 KiB of headroom. The other budgets are unchanged.
  - **Lighthouse** (mobile, median of 3, the CI run of erp-web #63):

    | URL | Perf | A11y | BP | LCP | TBT | CLS |
    |---|---:|---:|---:|---:|---:|---:|
    | `/login` | 100 | 100 | 96 | 0.96 s | 0.09 s | 0.000 |
    | `/df` | 72 | 100 | 100 | 5.31 s | 0.35 s | 0.062 |
    | `/df/attendance` | 94 | 98 | 100 | 0.97 s | 0.27 s | 0.070 |
    | `/df/leave` | 70 | 100 | 100 | 5.92 s | 0.31 s | 0.083 |
    | `/df/approvals` | 74 | 100 | 100 | 5.15 s | 0.26 s | 0.093 |

    - **The baseline** (erp-web #56, before the improvements): `/df` performance 55 with CLS 0.345, and
      `/df/approvals` CLS 0.188.
    - **Noise:** TBT swings between 0.24 and 0.73 s from run to run on the shared runners. CLS is under
      0.1 in the run above but varies.
    - **Why LCP stays near 5 seconds** on Home, Cuti and Persetujuan: the largest element renders only
      after the page's data arrives. That data waits for the JavaScript, the session and the company.
      Lighthouse's simulated LCP then roughly equals its time to interactive.
  - **Deviation: the performance targets do not block yet.** Accessibility and best practices fail the
    job when they miss. Performance, LCP, TBT and CLS only warn, because three pages miss them after
    the improvements, and lowering a target needs the owner's agreement (open question 1). See open
    question 5.
  - **The gate (2026-12-09, erp-web #66).** The owner approved a regression gate at today's level
    (open question 5). `lighthouserc.json` now uses an `assertMatrix`, judged on each URL's median run:

    | Page | Performance (blocks) | CLS (blocks) |
    |---|---:|---:|
    | `/login` | ≥ 90 | ≤ 0.1 |
    | `/df/attendance` | ≥ 80 | ≤ 0.1 |
    | `/df` | ≥ 55 | ≤ 0.1 |
    | `/df/leave`, `/df/approvals` | ≥ 55 | ≤ 0.25 |

    - Accessibility and best practices still block at 95. LCP and TBT warn.
    - **Deviation from the proposal** (`/df/attendance` ≥ 90, the others ≥ 65, CLS ≤ 0.1 everywhere).
      The proposal came from one run. The reports of twelve CI runs showed how much the shared runners
      vary:
      - `/df/attendance`: 85 to 95;
      - Home, Cuti and Persetujuan: 59 to 74;
      - `/login`: 94 to 100;
      - CLS on `/df/leave` and `/df/approvals`: 0 to 0.185, depending on when the data lands.

      The proposed numbers would have failed several of those runs at random. The performance floors
      sit about five points below the worst run. The two shifting pages fail only above 0.25, the Web
      Vitals "poor" boundary.
    - **The late shift:** on Persetujuan the request type chips arrive after the first paint, wrap to
      a second line and push the list down. Cuti shifts in the same way when its sections arrive.
      OPS-08 removes both shifts and then raises the gate.
    - **Check:** `lhci assert` against the downloaded reports of all twelve runs passes. Raising the
      `/df/attendance` floor to 90 fails the slowest run, so the gate does block.
    - The job summary still marks every value against the goal (performance 90, LCP 2.5 s, TBT 200 ms,
      CLS 0.1), and says that the gate lives in `lighthouserc.json`.
  - **Tests:** the bundle script's unit tests on a fixture manifest, and the new e2e spec `english`, which
    fails on any raw i18n key in English. It found the language bug on `/two-factor-setup` (OPS-05).

### Open questions
Resolved on 2026-12-08: the owner asked to build Phase 4 with every proposed default below, and will
review the result afterwards. The questions stay listed as the record of those decisions.

1. Are the targets right for every URL, including the data-heavy Absensi and Persetujuan? Proposed: yes.
   If a page cannot reach performance 90 after the improvements, its target is lowered to 85 only with
   the owner's agreement, and recorded here.
2. Should the Lighthouse job block merges from its first run? Proposed: yes, after one PR that applies
   improvements 1 to 3 and confirms the baseline. That PR may run the job as a warning.
3. Should the bundle budgets also cap the total JS or the precache size? Proposed: no. They are printed
   for information, because lazy chunks do not slow the first load.
4. Is 1 second the right slow-request threshold? Proposed: yes, with 500 ms for queries. Exports and
   imports run in jobs, so a 1-second request is worth a look.
5. **Resolved (2026-12-09): the owner approved the proposal below.** The gate was built with floors
   adjusted to the measured CI noise; see "The gate" in the implementation notes. The follow-up is
   OPS-08. The question was: Home, Cuti and Persetujuan reach performance 70 to 74, with LCP around 5
   to 6 seconds, after improvements 1 to 5. What should block merges? Proposed:
   - keep accessibility and best practices blocking;
   - turn performance into a regression gate at today's level: `/login` and `/df/attendance` ≥ 90,
     the other three ≥ 65, CLS ≤ 0.1 everywhere, with LCP and TBT warning only;
   - keep 90 as the goal, and plan a follow-up to bring the data pages' LCP down: start the page's
     data requests in parallel with its code, and render a stable largest element before the data
     arrives;
   - compare with a real phone on staging (OPS-01) before tightening again.

## OPS-08 — Page data preloading

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-11

The follow-up the owner approved with the OPS-07 gate on 2026-12-09 (open question 5 there): bring
the data pages' Largest Contentful Paint down, then raise the gate toward 90. The owner asked to build
it on 2026-12-11.

**Why the data pages are slow** (local Lighthouse, mobile preset, 2026-12-11). On Home, Cuti and
Persetujuan the largest element is a line of the page's data, for example "Hak 2026: 12 hari ·
Terbawa 3 hari" on Cuti. It paints at the end of four steps that wait for one another:
1. the HTML, the entry JavaScript and the 27 files it preloads;
2. `/api/v1/me`, which the `_app` guard awaits before any page code loads;
3. the page's code: 35 to 52 more files, most of them 1 to 2 KiB (icons, small helpers), loaded
   after `/me`. Cuti's code includes the request form, the request page, the decision sheet and the
   team calendar, none of which the first screen shows;
4. the page's data, requested only once that code has run (Home already starts its data in its
   loader, OPS-07).

Lighthouse simulates a slow 4G connection with 150 ms of latency, and the preview server speaks
HTTP/1.1 with six connections per origin. Every step and every extra file therefore costs round trips,
and LCP lands near 5 to 6 seconds.

### User stories
- As an employee on a weak connection, I want Cuti and Persetujuan to show my balances and requests as
  soon as the page appears, without the list jumping down a moment later.
- As the developer, I want the Lighthouse gate to protect the faster pages, so a later change cannot
  quietly undo this work.

### Acceptance criteria
- [ ] Given a signed-in page opened cold, then the page's code starts loading together with `/me`,
      not after it. The guard still decides before anything renders.
- [ ] Given Cuti (`/$company/leave`) or Persetujuan (`/$company/approvals`), then their first
      screen's data is requested by the route's loader, with the page's code, as Home's is. A
      loader waits at most one second, and only for the queries that decide the layout; a failed
      request still shows the page's own error state.
- [ ] Given the first screen of Cuti and Persetujuan, then code for what it does not show (the
      request form, the request page, the decision sheet, the team calendar, the detail panel and
      dialogs) loads when it is used, with a preload on intent where a delay would show.
- [ ] Given the build, then small shared chunks are merged, so a cold load of each data page requests
      at most half as many JavaScript files as today, and the bundle budgets still pass.
- [ ] Given Persetujuan and Cuti, then nothing shifts when their data arrives: the request type filter
      and the sections keep their place, and CLS is at most 0.1 on every page of the gate.
- [ ] Given the Lighthouse job after these changes, then the gate rises to what the pages now reach:
      each page's performance floor sits five points below its worst run in at least six CI runs
      (never lower than today), and CLS blocks at 0.1 on every page. LCP and TBT keep warning, and 90
      stays the goal.

### Business rules and edge cases
- **Code with the session.** At startup the app asks the router for the chunks of the routes that
  match the opening URL and starts loading them at once. If the guard then redirects (no session, 2FA
  setup), the loaded code is unused; nothing renders before the guard decides.
- **Data with the code.** A loader prefetches with the same query options the page uses, so the page
  reads the cache and requests nothing twice. Loaders run only after the guard, because tenant data
  needs the company ID from `/me`.
- **Waiting, only for layout.** A loader waits, at most one second, only for the small queries that
  decide the height of the first screen; everything else is prefetched without waiting, and shows a
  skeleton until it lands. The waited queries are Home's waiting approvals count (a second line and a
  button in the greeting) and Today card (the leave card sits under it), Cuti's direct reports (the
  "Saya | Tim" tabs) and balances (the first section), and Persetujuan's request types (the filter's
  chips wrap). A slow or failed query only costs that second: the page then renders as before.
- **What counts as the first screen:** the page's header, its tabs or filters, and the first list or
  cards. Anything behind a tap (a sheet, a dialog, a form, a detail page, another tab) loads lazily.
- **Chunk merging** follows ADR 0017's budgets: the initial JavaScript budget (291 KiB gzip) and the
  route chunk budget (15 KiB) still hold. Library groups stay as they are, so caching across releases
  does not change.
- **No user-visible change** other than speed, with one exception: on Persetujuan the push prompt
  card moves below the list, as it did on Home in OPS-07, because it appears once the push config
  lands and pushed the whole list down.

### Permissions
- None new. Loaders prefetch only what the page itself would request for that person.

### API
- No change.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Cuti, Persetujuan, Home | Unchanged; content paints sooner and does not shift | Same | Same |

### Notifications and jobs
- None.

### Audit
- None.

### Tests
- Unit: each new loader prefetches the queries its page reads, for the right persona; the startup
  chunk preload calls the router for the matched routes.
- E2E: the full suite, unchanged in behavior, plus a check that the request form, the decision sheet
  and the detail panel still open where they did.
- Lighthouse: at least six CI runs before the new floors are set, recorded in the implementation
  notes with each page's range.

### Implementation notes (2026-12-11)
- **Web:** built in erp-web #76. **API:** no change.
- **Code with the session:** `startOpeningLoads` in `src/app/router.ts`, called from `app.tsx` before
  React renders. It calls `router.loadRouteChunk` for every route matching the opening URL, and starts
  `/me` when one of them is `/_app`, `/help` or `/login`.
- **Data with the code:**
  - `my-leave-queries.ts` (Cuti) and `inbox-queries.ts` (Persetujuan) build the queries that both
    the page and its route loader use;
  - `cursorListOptions` (`src/api/use-cursor-list.ts`) gives a loader the infinite query behind
    `useCursorList`;
  - unit tests check that each endpoint is asked once, which would fail if the loader's key and the
    page's key differed.
- **Waiting for layout:** `settleWithin` (`src/lib/settle-within.ts`, 1 s). The rule ended up a little
  wider than first written: Home waits for its whole first screen. It waits for the approvals count,
  the Today card and the leave balances, because the first CI runs showed the leave card painting
  last and becoming the largest element.
- **First screen only:**
  - Cuti no longer loads the request page, the request form, the decision sheet and the team calendar.
    `leave-request-rows.tsx` imported `LeaveStatusBadge` from the request page, and the tabs imported
    `useShowsLeaveTeam` from the calendar; both now live in small modules (`leave-status.tsx`,
    `use-shows-leave-team.ts`);
  - Persetujuan loads the detail panel (`lazy()`, preloaded when the pointer or focus enters the list)
    and the bulk dialog on use. `ApprovalStatusBadge`, `decisionSummary` and `BULK_MAX` moved to small
    modules;
  - the push prompt moved below the list.
- **Chunks** (`vite.config.ts`):
  - an `app` group takes the entry's own code (`$initial`): 7 initial files instead of 27;
  - a `shared` group takes the components, helpers and icons that two or more chunks use, 22 KiB
    gzip;
  - inlining the icon-only chunks into their users was tried and dropped: it copied icons into the
    initial chunk and added 16 KiB to it;
  - JavaScript files on a cold load: Home 81 → 27, Persetujuan 86 → 28, Cuti 93 → 24;
  - the initial JavaScript is 280.1 KiB gzip (282.7 before), within its 291 KiB budget.
- **What Lighthouse now measures** on the data pages. The first paint usually holds the content, so
  the largest element paints with it, and Lighthouse's simulation scores LCP like FCP: about 1 second.
  That flatters the result. The simulated FCP counts only render-blocking files, while a real phone
  still downloads the JavaScript, `/me` and the data before that first paint. The real gain is that
  these now load in parallel, in about a quarter as many files, and the page no longer shifts. Real
  phone timings wait for staging (OPS-01).
- **The gate** (`lighthouserc.json`, erp-web #76) was set from twelve CI runs over the PR's first two
  commits, each the median of three:

  | Page | Range | Performance (blocks) | CLS (blocks) |
  |---|---|---:|---:|
  | `/login` | 92–99 | ≥ 90 (unchanged) | ≤ 0.1 |
  | `/df/attendance` (Absensi) | 84–96 | ≥ 80 (unchanged) | ≤ 0.1 |
  | `/df` (Home) | 82–93, and 76 and 77 | ≥ 71 (was 55) | ≤ 0.1 |
  | `/df/leave` (Cuti) | 85–93 | ≥ 80 (was 55) | ≤ 0.1 (was 0.25) |
  | `/df/approvals` (Persetujuan) | 84–96 | ≥ 79 (was 55) | ≤ 0.1 (was 0.25) |

  - **Home's two low runs** came from slow runners. When the load takes over 400 ms, BILO's loading
    screen (BRD-01) paints first and the content becomes the largest element later. That is the
    intended behavior, so the floor follows the data rather than hiding it.
  - CLS was at most 0.07 in every run.
  - LCP and TBT keep warning, and 90 stays the goal.
- **e2e:** `company-settings.spec.ts` counted the "Pengaturan" links on Lainnya before the page had
  rendered. It passed only for that reason, and the faster load exposed it. It now waits for the page
  and leaves "Pengaturan notifikasi" out.

### Open questions
- None that block the work. Measuring over HTTP/2, as Caddy will serve it (OPS-01), would cut the
  cost of many small files further; it waits for staging, so the gate keeps today's HTTP/1.1 preview
  as its yardstick.
