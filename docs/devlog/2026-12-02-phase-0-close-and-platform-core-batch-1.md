# 2026-12-02 — Phase 0 closed and the first two platform-core batches

- **Phase:** 0 done; 1 — Platform core in progress
- **Features:** FND-05, FND-06, FND-07, FND-08 and FND-09 done; PLT-01, IAM-01, IAM-05, ORG-01, ORG-02,
  ORG-03, ORG-04, ORG-05, ORG-06, ORG-07 and PPL-01 done; PLT-02, PLT-03, IAM-02 and IAM-03 at `spec`
  (drafts waiting for approval)
- **Repos touched:** erp, erp-api, erp-web

## Done
- **Process:** at the owner's request the session ran work in parallel.
  - One background agent per submodule, chaining PRs, while the lead wrote specs and docs.
  - The owner gave a standing approval to squash-merge PRs once every check passes (recorded in
    [workflow](../04-engineering/workflow.md)).
- **Phase 0 finished.** Changes are listed below; repo versions and settings are listed in
  [PROGRESS](../progress/PROGRESS.md).
  - **erp-api:**
    - #1: NestJS 11 + Fastify skeleton with zod config, pino, health probes, problem+json, Drizzle,
      Testcontainers and a BullMQ worker.
    - #2: `openapi.json` emit and check.
    - #3, #4: CI and Dependabot.
  - **erp-web:**
    - #1: Vite 8 / React 19 skeleton with TanStack Router and Query, Tailwind 4 + shadcn, i18n, PWA
      and Playwright.
    - #2: design tokens (blue-600 accent), themes, the responsive shell and core components, axe AA
      clean.
    - #3, #5: CI and Dependabot.
    - #4: orval client and fetch wrapper.
  - The exit criteria were verified from a fresh clone:
    - `bootstrap.sh` installs app dependencies and creates `.env`;
    - the built API is healthy against local PostgreSQL and Redis;
    - the web app passes typecheck, build and tests;
    - CI is green in both repos.
- **First Phase 1 batch, all done end to end:**
  - erp-api #5–#12: database contexts, the audit service and viewers, login and sessions, the permission
    catalog and guard, role assignments, group settings and the CLI (`bootstrap`, `user:set-password`,
    `db:seed`), company management, the tenant guard and `/me` companies. 413 tests.
  - erp-web #6–#12: login, the group area and settings, group admins, company management, the
    `/$company` routes with switcher and picker, company access, and the audit viewers.
  - Mock-API e2e ran in CI. Full-stack runs against the real API passed on an isolated `erp_e2e`
    database.
- **Specs:** approved and built PLT-01, IAM-01, IAM-05, ORG-01, ORG-02 and ORG-03. Drafted ORG-04 to
  ORG-07 and PPL-01 ([people.md](../02-product/modules/people.md) is new).
- **Docs:**
  - ADR 0009 (RLS session contexts: tenant, self and group), accepted.
  - The Phase 1 build order moved the audit log first.
  - Superproject docs now match the code: API conventions, multi-tenancy policy names and guard order,
    security, testing, deployment, design tokens and component statuses.

- **Second Phase 1 batch, all done end to end** (owner approval 2026-12-02):
  - erp-api #13–#18:
    - company profile events are audited under the company (ADR 0009 amendment);
    - company settings, work locations, the department tree, positions and job levels;
    - employee records with positions, ending, reassignment, the daily close job and membership
      through employments.
    
    511 tests.
  - erp-web #13–#18:
    - the softer dark theme the owner asked for (`#1e1e21` background, `#dfdfe2` text, AA kept);
    - the settings, locations (Leaflet map), departments, positions and employees pages, plus "My
      employment".
    
    556 e2e tests, with a full-stack run against the real API.
- ADR 0010 records the module lookup ports, read-only display joins and the trigger-maintained
  `users.active_employment_count`.
- Draft specs for the third batch: PLT-03 (email), IAM-02 (password reset), IAM-03 (invitations) and
  PLT-02 (file storage).

## Decisions
- UI tone is confirmed: formal "Anda".
- Garage replaces MinIO ([ADR 0008](../adr/0008-garage-object-storage.md)).
- Database contexts: tenant, self and group ([ADR 0009](../adr/0009-rls-session-contexts.md)).
  Business tables never get a group policy.
- Role assignments are split into `group_role_assignments` and `company_role_assignments`. Roles carry
  no `company_id` until custom roles arrive.
- Spec defaults approved by the owner:
  - sessions last 30 days idle and 90 days at most;
  - company codes are immutable;
  - only Company Admins read the company audit log;
  - audit entries are kept indefinitely;
  - the seeded group is named "Duta Firza Group".
- Version pins: erp-api stays on NestJS 11 and TypeScript 6 until `nestjs-zod` and the SWC runner
  support the next majors. erp-web uses TypeScript 7 and Vite 8.
- erp-web gets the API spec from erp-api `origin/main` (never its working tree), and keeps a committed
  copy that CI checks.

## Open questions
- Approve the draft specs PLT-03, IAM-02, IAM-03 and PLT-02.
- Should employee creation get an email-lookup endpoint, so "akun sudah ada" shows before saving?
- (Resolved: employee numbers are manual; company profile events are audited under the company.)
- Branch protection needs GitHub Team or Pro. Until then, "CI green before merge" is enforced by
  process.
- Still open from earlier sessions:
  - real company codes and legal names (seed uses placeholders);
  - whether the holding company employs staff;
  - the domains, VPS, SMTP and backup destination for OPS-01 to OPS-03.

## Problems and notes
- **The Claude Code session restarted mid-batch** and stopped both agents. They were resumed from their
  transcripts without losing work.
  - A lead verification command used `pkill -f` with a pattern that matched its own shell. From now on,
    stop processes by PID only.
- **The erp-web agent briefly disabled the commit hook** for one throwaway commit in a scratch worktree.
  It was never pushed, and every brief now forbids this explicitly.
- **Invalid OpenAPI from erp-api.** zod records emitted `propertyNames`, which OpenAPI 3.0 forbids and
  orval rejects. erp-api #12 strips it and validates the document with swagger-parser in CI.
- **A network error during a `gh` merge** briefly reset the API agent's next branch. It was restored,
  and later rebases were verified by SHA.
- **Port 5173** on the owner's machine is used by another project. Run `pnpm dev --port <n>`.
- **Seed logins:** `admin@example.test` and `df18.admin@example.test`, password `dev-seed-password`.

## Next step
- After approval, run the third batch in parallel: PLT-03 → IAM-02 → IAM-03 → PLT-02 (API first, web one
  step behind). Invitations then let real employees activate their accounts.
- Then PPL-02 to PPL-05, IAM-04 and OPS-01 (staging; needs the VPS, domain and SMTP decisions).
