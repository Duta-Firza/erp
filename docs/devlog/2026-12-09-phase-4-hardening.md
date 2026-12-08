# 2026-12-09 — Phase 4: monitoring, security, guides and performance

- **Phase:** 4 (rollout and hardening)
- **Features:**
  - OPS-04, OPS-05 and OPS-06: done;
  - OPS-07: review (API done; web in review until the owner decides the Lighthouse performance gate).
- **Repos touched:** erp / erp-api / erp-web

## Done
- **Specs.** OPS-04 to OPS-07 were specified and approved on 2026-12-08. The owner asked to build with
  every proposed default and to review afterwards. ADRs 0015 (Sentry), 0016 (TOTP 2FA and the QR
  library) and 0017 (Lighthouse CI and the bundle budget) were accepted.
- **erp-api** (`54ec17b`, CI green), PRs #58 to #67:
  - **OPS-05:**
    - TOTP sign-in step, recovery codes, admin enforcement and the group reset (migration
      `0058_user_mfa`);
    - API security headers and `API_DOCS_ENABLED`;
    - the generated permission matrix, checked in CI;
    - `privacy:export`;
    - the reserved codes `HELP` and `PRIVACY`.
  - **OPS-04:**
    - Sentry, off without a DSN, with a scrubber and cron check-ins;
    - the worker heartbeat and job run records;
    - `GET /api/health/worker`, `GET /api/v1/client-config` and `GET /api/v1/group/system-status`
      (migration `0059_monitoring_status`);
    - two log leaks fixed: a recipient address and failed-query parameters.
  - **OPS-06:** feedback with a screenshot, the group inbox, `feedback.received` and `feedback.resolved`
    notifications, and a daily purge (migrations `0060` and `0061`, with the `files` RLS policies
    `self_read` and `group_read`).
  - **OPS-07:** slow request and slow query logs without parameter values, and a query-plan test on a
    seed of 500 employees with 90 days of attendance.
- **erp-web** (`#65` merges last), PRs #55 to #65:
  - **OPS-05:**
    - the CSP mirror in `vite preview`, and e2e failing on any CSP violation (zod now runs jitless);
    - `/privacy`;
    - the sign-in second step, forced setup, "Keamanan" and the group "Reset 2FA".
  - **OPS-07:**
    - the bundle budget check and the Lighthouse CI job;
    - only `id` bundled, the route search validation cleaned, the `ui` vendor group split, the font
      preloaded;
    - initial JavaScript 327.9 to 264.4 KiB, budget 291 KiB.
  - **OPS-06:**
    - "Bantuan": 33 articles, search, page help through "?", offline after a reload, and the install
      guide;
    - "Kirim masukan", "Masukan saya" and the group inbox.
  - **OPS-04:**
    - Sentry loaded on demand only with a DSN;
    - route and service worker errors reported;
    - "Status sistem". After the full-stack check, its scheduled jobs table moved to full width
      (#65).
- **Full-stack checks** (scratch worktrees, database `erp_smoke`, API on 3210, web preview on 5210):
  - **API:**
    - 2FA sign-in, a wrong code, the right code, and replay refused;
    - the group reset, then `MFA_SETUP_REQUIRED`, setup and recovery codes;
    - the system status, all up;
    - feedback from submit to resolve, with notifications and audit;
    - log scan: no emails, secrets or messages.
  - **Web** (Playwright against the real API, under the production CSP):
    - sign-in with TOTP;
    - Bantuan home, search and an article;
    - "Kirim masukan";
    - "Masukan saya";
    - the group inbox and detail with a real screenshot from storage;
    - setting "Selesai" with a note;
    - "Status sistem" at 360, 1024 and 1280 px;
    - "Keamanan";
    - page help;
    - Bantuan offline after a reload.

    No CSP violations, no 5xx, and no Sentry requests without a DSN.
- **Docs:**
  - implementation notes in `operations.md` for all four features;
  - the new [permission-review.md](../04-engineering/permission-review.md);
  - `security.md`, `privacy.md`, `deployment.md`, `testing.md` and the architecture docs (2FA, data
    model, API conventions, frontend, system overview);
  - the design docs (components, BILO placements, Phase 4 navigation).

## Decisions
- **Defaults built as proposed:**
  - Sentry SaaS in the EU region, off without a DSN;
  - TOTP 2FA required for any group role and for `company_admin` or `hr_admin` in any company;
  - guides in the app, outside any company;
  - feedback as an in-app form, kept 12 months after it is done;
  - Status sistem read-only;
  - logs kept 30 days;
  - slow thresholds of 1,000 ms for requests and 500 ms for queries.
- **The Lighthouse job** blocks on accessibility and best practices only. Performance, LCP, TBT and CLS
  warn until the owner decides (OPS-07 open question 5).
- **Bantuan sits outside `_app`** so it opens offline after a reload. Offline, it skips the session
  check and shows no personal data.
- **Feedback detail** opens as its own page on desktop, not a side panel.
- The other deviations are listed per feature in [operations.md](../02-product/modules/operations.md).

## Open questions
- **OPS-07 open question 5:** which Lighthouse gate should block merges? Home, Cuti and Persetujuan score
  70 to 74, with LCP of 5 to 6 seconds. Proposed: a regression gate at today's level, plus a follow-up
  to load page data in parallel with the code.
- **Permission review F-1:** `hr_admin` manages approval flows, attendance policy and leave types.
  Proposed: keep.
- **Permission review F-2:** `hr_admin` holds both exports. Proposed: keep.
- **Permission review F-4:** the super admin wildcard. Accepted earlier, still to confirm.
- **HR** reviews the Bantuan employee and HR articles before rollout.
- **Counsel** reviews `privacy.md` and the `/privacy` page.

## Problems and notes
- **Storage CORS in local full-stack runs.** The shared Garage bucket allows only `APP_ORIGIN`
  (`localhost:5174`). A preview on another port cannot upload from the browser. Do not rerun
  `storage:setup` with another origin: it would replace the owner's rule. The smoke test uploaded the
  screenshot with curl, and the browser only displayed it.
- **Mailpit.** The smoke worker shares Mailpit with the owner's environment, so its emails (2FA reset,
  feedback) may appear there.
- **A flaky unit test.** `today-card.test.tsx` ("is hidden for a member without an employment") once
  missed its 1-second `findBy` timeout in CI. A rerun passed.
- **The bundle headroom is 8.3 KiB** (282.7 of 291 KiB). The next large feature needs another
  improvement, or a budget raise with a reason.
- **A language bug in forced setup.** The English e2e spec found that `/two-factor-setup` ignored
  `users.locale`. It was fixed in erp-web #57.
- **Dev admins must now pass 2FA.** Seeded admins have the dev TOTP secret
  `MJUWY3ZNMRSXMLLUN52HALLTMVRXEZLU`, or use `pnpm cli mfa:code --email <email>` in development. An
  existing dev database without a re-seed sends admins to the forced setup.

## Next step
- The owner reviews Phase 4 and answers OPS-07 open question 5 and F-1, F-2 and F-4. Then set the
  Lighthouse gate and close OPS-07.
- OPS-01 (staging) when a VPS and a domain are available. It also runs Phase 4's deferred live checks.
