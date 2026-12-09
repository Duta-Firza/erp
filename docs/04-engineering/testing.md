# Testing Strategy

## erp-api

| Level | Tooling | What |
|---|---|---|
| Unit | Vitest | Pure logic: schedule and lateness rules, working-day counting, accrual math, approver resolution |
| Integration | Vitest + Testcontainers (real PostgreSQL 18 and Redis) | Repositories, RLS policies, migrations, services with the DB, jobs |
| HTTP | Vitest + Fastify `inject` | Guards (auth, tenant, permission), validation, error shapes, endpoint contracts |

- **Where tests live:**
  - unit tests in `src/**/*.spec.ts`;
  - HTTP tests in `test/http/`;
  - integration tests in `test/integration/`.
- **Integration setup:** the global setup starts Testcontainers `postgres:18-alpine` and `redis:8-alpine`.
  It recreates `erp_owner` and `erp_app` with `test/support/erp-roles.ts`, which mirrors
  [`infra/postgres/init/10-erp-roles.sh`](../../infra/postgres/init/10-erp-roles.sh), because CI cannot
  see the superproject. Change both together.
  - Test files that need them also start Mailpit (`axllent/mailpit:v1.34.1`, assertions through its
    HTTP API) and Garage (`dxflrs/garage:v2.6.0`, single node with a default bucket).
  - Tests that need the worker start it with `startTestWorker(db)`, on a Redis database of its own.
  - The PPL-04 import tests seed an isolated database with `db:seed` and run a real worker. Example
    import files live in `erp-api/test/fixtures/employee-import/` (`contoh-impor.xlsx` and `.csv`), and
    `test/support/zip.ts` builds ZIP archives, including ZIP bombs, for the ZIP guard tests.
- **RLS guard:** the global guard test is `test/integration/rls-guard.int.spec.ts`. It also enforces the
  policy names. A `self_read` policy must match on `user_id`, or on `owner_user_id` for `files`
  (OPS-06).
- **Redis databases:** every one of the 16 Redis databases is now used by some test file (OPS-04 added
  1, 3 and 15). A new test that runs a worker must share one carefully, or reuse its file's database.
- **Logs in tests:** `LOG_DESTINATION` lets a test read the JSON log lines. The log hygiene test
  (OPS-04) signs in, clocks in, requests and approves leave on the seeded data, and checks that no
  email, token, cookie, body or coordinate reaches the logs.
- **Query plans** (OPS-07): a test seeds 500 employees with 90 days of attendance and checks the hot
  queries: no sequential scan of a table with 10,000 rows or more, and every statement under 100 ms. It
  takes about 15 seconds.
- **The permission matrix** (OPS-05): `pnpm permission-matrix:check` fails when
  `docs/permission-matrix.md` is stale, and `permission-review.int.spec.ts` refuses an employee-only user
  on every route that needs a permission employees lack.
- **HTTP tests with a database** live in `test/integration/api/`.
  - `createIsolatedDatabase()` gives a test file its own migrated copy of a template database, for tests
    that touch group-wide state.
  - `expectTenantIsolation()` is the shared isolation helper that every tenant table's tests call.
- **Commands:** `pnpm test` runs everything. `pnpm test:unit` runs the unit and HTTP tests without Docker.

Required for every tenant table:
- **Isolation test**: rows created in company A are invisible and unmodifiable from company B, both via
  repositories (RLS) and via HTTP (`403`/`404`).
- A global test asserts that every table with a `company_id` column has RLS enabled and forced.

## erp-web

| Level | Tooling | What |
|---|---|---|
| Unit/component | Vitest + Testing Library + MSW | Components, hooks, form validation, state handling |
| E2E | Playwright against a typed mock API (`e2e/support/api.ts`, with bodies typed by the generated client) in CI. Before merging tenant or auth changes, an optional full-stack run against erp-api `origin/main` in a separate worktree, with the database `erp_e2e` and Redis DB 1 | Critical flows: login, switch company, clock in/out, submit and approve leave |
| Responsive | Playwright | Every route at 360, 768 and 1280 px: no horizontal overflow, key elements visible, screenshots |
| Accessibility | Playwright + axe | WCAG 2.2 AA on every route in both themes at 360, 768 and 1280 px |

Every route is listed in `erp-web/e2e/routes.ts`. CI cannot reach erp-api (separate private
repositories), so e2e tests in CI mock the API with responses typed from the generated client. Full-stack
checks against a real API run locally.
- **Geolocation in e2e** (ATT-04) uses Playwright's `grantPermissions`, `setGeolocation` and
  `clearPermissions`. Offline cases use `setOffline`.
- **Personas:** a route in `routes.ts` may name a `persona`, for example `home-employee` for the Today
  card. It is checked at 360, 768 and 1280 px with axe.
- **CI shards:** erp-web CI runs `Checks`, then the e2e suite in four parallel shards (`E2E (1/4)` to
  `E2E (4/4)`). A final job named `CI` sums them up, so the check name stays the same. A run takes about
  7 minutes.
- **Attendance mocks** in `e2e/support` cover:
  - holidays, schedules, the policy and the clock;
  - days, the team view and reports;
  - the HR clock-out;
  - geocoding.
  
  Geocoding is mocked, because development uses the provider `none`.
- **Phase 3 mocks** in `e2e/support` cover notifications and push, approval flows (with a small
  resolution engine), the inbox and bulk approval, leave types, policies and settings, the ledger and
  reconciliation, leave requests, and leave on attendance days (`api.attendanceLeave`, with the
  `dayLeaveFixture` and `withLeave` fixtures).
- **Push in e2e** (PLT-04): a push is delivered to the service worker through the DevTools protocol
  (`ServiceWorker.deliverPushMessage`). Headless Chromium never grants the notification permission, so
  the notification itself is covered by unit tests. The push settings states are tested with
  `Notification` and `PushManager` mocked.
- **Axe in the dark theme:** the app starts light whatever the system says (PPL-05, 2026-12-09), so a
  dark pass saves the choice (`erp.theme` = `dark` in `localStorage`) instead of emulating a dark
  system. It must then open the page again by URL; a plain reload sometimes aborted under load. The
  route-wide axe spec also asserts the theme it checks.
- **`e2e/support/axe.ts`** waits for animations to finish before running axe.
- **Seeded routes:** a route in `routes.ts` may set `setup(api)` to seed the mock API before the
  responsive and axe checks.
- **More Phase 3 mocks:** `mock-corrections`, `mock-my-leave` and `mock-leave-admin`.
- **Leave import tests** in erp-api use DF18, or `LONG_REST` in DF, because every seeded DF employee
  already has an annual-leave opening balance. The import integration test uses Redis database 2.
- **CSP in e2e** (OPS-05): the e2e build is served by `vite preview` with the production CSP (without
  the HTTPS-only parts), and a shared fixture fails any test on a `securitypolicyviolation` event.
  `src/app/security-headers.ts` must stay equal to `infra/caddy/security.caddy`; a unit test checks it.
  `E2E_PORT` serves the suite on another port than 4173.
- **2FA in e2e** (OPS-05): admin personas have 2FA on and already verified. A spec adds an account to
  `api.mfaLogins` to get the second step, and a `/me` with `mfa.setupRequired` answers
  `403 MFA_SETUP_REQUIRED` outside the setup allowlist, like the API.
- **Shell tests sign in as Siti** (an employee and a manager in DF), because the Group Super Admin has
  no employment and so no "Pengajuan".
- **English in e2e** (OPS-07): `e2e/english.spec.ts` switches to English and fails on any raw i18n key
  on the page. Text inside `<code>` is ignored. Only `id` is bundled, so this spec guards the lazy
  English load.
- **Bantuan offline** (OPS-06): `pwa.spec` opens `/help` and an article offline after a reload, from the
  precache.
- **Phase 4 mocks:** feedback (`src/test/fixtures/feedback`) and the system status
  (`systemStatusFixture('ok' | 'degraded' | …)`) are seeded in `routes.ts`. `MockApi.install` takes the
  structural `MockContext`, so the Lighthouse mock server can reuse it.
- **Route files** keep search validation free of component imports (OPS-07): the route options stay in
  the entry chunk.

## Seed data

A seed script (`pnpm cli db:seed`, added with the first tables in ORG-01 and ORG-02, then extended by
PPL-01) creates a demo group with at least three companies, departments, positions, managers and
employees. FND-05 shipped no seed because no tables existed yet. It includes **one person employed by two companies** and one Group Super
Admin. E2E tests and local development use this seed. Logins today: `admin@example.test` (Group Super
Admin) and `df18.admin@example.test` (Company Admin of DF18, HR Admin of DF), password
`dev-seed-password`. Companies DF, DF18 and DFT use placeholder names. PPL-01 added 12 employees, who log in as
`<first>.<last>@example.test` with the same password. `rina.wijaya@example.test` is employed in both
DF and DF18.
- **Attendance seed (ATT-01 to ATT-04):**
  - sample group holidays named "… (contoh)" and a DF company holiday;
  - the default "Reguler" schedule in every company;
  - DF's "Fleksibel" schedule, for Dewi Lestari and Rina Wijaya;
  - a default policy row per company;
  - a consent and five days of clock events for Andi Pratama, Budi Santoso and Dewi Lestari.
  
  Siti Rahayu has no consent and no events, so the first clock-in can be tried with her.
- **Attendance seed (ATT-05 to ATT-11):**
  - DF's `attendance_start_date` is the earliest seeded event, and day rows are computed for every
    company;
  - Rina Wijaya (DF) has a clock-in on the last working day before today with no clock-out, so that day
    is `incomplete`;
  - the DF manager tree is Andi → Siti and Dewi, and Siti → Budi. "Andi sees Budi" needs `scope=all`;
  - `df18.admin@example.test` is HR Admin of DF, for the reports and the HR clock-out;
  - the team map is empty until someone clocks in today, because the seed holds past days only.

- **Phase 3 seed (PLT-04, APR-01, LEV-01 to LEV-05, ATT-12):**
  - two sample clock-out reminder notifications in DF, for Rina Wijaya and Andi Pratama;
  - DF's `leave_request` flow: the direct manager, then the HR Admin;
  - every company's leave types, policies and settings, from the templates;
  - annual-leave opening balances in DF: Andi 8, Siti 6, Budi 4, Dewi 9 and Rina 10;
  - DF leave requests: Dewi's pending 2 days, Budi's approved day (Siti, then HR), Siti's rejected
    request, Rina's withdrawn one, and Andi's approved leave with a pending cancellation.
- **A pending correction** for Rina Wijaya (DF), adding a 16:30 clock-out to her incomplete day. An
  older dev database may skip it, because that day can already be outside the 7-day window.
- **API integration tests** of the approval engine use the test-only request type `test_request` and
  its handler.

## CI gates (per submodule)

Lint (Biome), typecheck, unit and integration tests, build, and in `erp-web` the Playwright e2e and
responsive checks. `erp-api` also runs `pnpm openapi:check`. `erp-web` also runs the generated-client check
(`pnpm gen:api:check`) and the committed route-tree check. Both run `pnpm audit --prod --audit-level high`.
Since Phase 4:
- `erp-api` checks the generated permission matrix (`pnpm permission-matrix:check`);
- `erp-web`'s `Checks` job runs the bundle budget (`scripts/check-bundle-size.mjs`) after the build;
- `erp-web` has a `Lighthouse` job, part of the final `CI` status. Accessibility and best practices
  fail it, and so do the per-page performance and CLS floors in `lighthouserc.json` (OPS-07, decided
  2026-12-09). LCP and TBT warn.
A PR cannot merge while any gate fails. The GitHub plan does not allow branch protection on private
repositories, so this rule is enforced by process: check `gh pr checks` before merging.

## Coverage

There is no fixed coverage target. Business rules (attendance status, leave counting, approvals,
permissions, tenant isolation) must have explicit tests for normal paths and edge cases.
