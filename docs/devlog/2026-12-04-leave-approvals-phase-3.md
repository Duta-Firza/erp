# 2026-12-04 — Phase 3 leave and approvals: PLT-04, APR-01 to LEV-08, ATT-12, ATT-13

- **Phase:** 3 — Leave and approvals. All thirteen features are done. OPS-01 to OPS-03 stay deferred,
  so the exit criteria of Phases 2 and 3 wait for a server.
- **Features:** PLT-04, APR-01, APR-02, LEV-01 to LEV-08, ATT-12 and ATT-13 done.
- **Repos touched:** erp, erp-api, erp-web

## Done
- **Specs:** drafted and approved by the owner on 2026-12-03. The owner accepted every proposed
  default. [ADR 0013](../adr/0013-web-push-notifications.md) (Web Push) was accepted the same day. The
  specs are in [approvals.md](../02-product/modules/approvals.md),
  [leave.md](../02-product/modules/leave.md), [platform-services.md](../02-product/modules/platform-services.md)
  (PLT-04) and [attendance.md](../02-product/modules/attendance.md) (ATT-12, ATT-13). Each feature has
  implementation notes.
- **erp-api** (#46 to #56, migrations `0043` to `0057`, 1350 tests):
  - #46: notifications, with in-app, email and Web Push delivery. The clock-out reminder moves onto
    them.
  - #47: the approval engine, its flows and decisions.
  - #48: the approvals inbox, bulk approval and the request list.
  - #49: leave types, policies and settings, seeded from 17 statutory templates.
  - #50: the append-only leave ledger, the accrual tick and the reconciliation.
  - #51: leave requests, their approval handlers and recounts, and the working calendar port.
  - #52: approved leave on attendance days and in the attendance views.
  - #53: attendance correction requests, with voided events.
  - #54: my leave and the team leave calendar.
  - #55: HR leave administration, bulk grants, the opening-balance import and exports.
  - #56: HR previews for recorded leave and corrections, and `canOpen` on calendar entries.
- **erp-web** (#40 to #49, 521 unit tests; every route is checked at 360, 768 and 1280 px with axe):
  - #40: the service worker moves to `injectManifest`, with push handlers.
  - #41: the notification centre, its settings and push on this device.
  - #42: approval flows, "Coba alur" and the approval detail.
  - #43: "Persetujuan", bulk approval and "Pengajuan".
  - #44: leave settings, the ledger, leave requests and their detail.
  - #45: leave on attendance days.
  - #46: correction requests.
  - #47: "Cuti saya" and the team leave calendar.
  - #48: "Kelola" for HR.
  - #49: the HR previews and `canOpen`.
- **Full-stack run** against the real API and worker, with throwaway VAPID keys:
  - Dewi's two-day leave, approved by Andi, then by HR;
  - her balance going from 7 to 5, and "Cuti" in her calendar, the team attendance and the team leave
    calendar;
  - Budi's clock-in correction, approved by Siti;
  - HR recording sick leave for Rina with the preview, and adjusting her balance;
  - a bulk grant preview and the balance export;
  - the emails in Mailpit and the notifications in the bell.
- **Superproject:**
  - amendments to [ADR 0009](../adr/0009-rls-session-contexts.md): `self_update` and `group_purge`,
    endpoints with their own transactions, append-only grants, and security-invoker views;
  - [ADR 0010](../adr/0010-module-boundaries-and-cross-tenant-counters.md) lists the Phase 3 ports and
    hooks;
  - updates to the system overview, frontend architecture, security, deployment, testing and design
    docs, and to ORG-02's reserved codes.

## Decisions
- **The owner approved every proposed default of the thirteen specs.** Among them:
  - leave follows UU 27/2026, effective 28 October 2026, with UU 13/2003 noted as the earlier basis;
  - cuti bersama never deducts annual leave;
  - the 17 leave templates stay "Belum diverifikasi" until HR checks them;
  - approvals use per-company flows of up to 5 steps, and the first decision wins;
  - push and email never name a leave type or carry reasons or balances.
- **Deviations from the specs**, each recorded in its implementation notes:
  - leave type codes may have 30 characters;
  - `CHILD_RITE` has no backdating;
  - the "already decided" problem carries `approvalStatus`;
  - `test_request` is in the request type enum;
  - the bell sits in a content header from 768 px;
  - "Cuti" is reached on phones from Home, "Lainnya" and "Pengajuan", so the tab bar keeps five items.
- **HR previews added:** the owner-approved LEV-08 says "Catat cuti pegawai" uses the LEV-04 form,
  which has a live preview. erp-api #56 added HR previews for leave and corrections, and `canOpen` for
  the team calendar.
- **Repositories made public:** on 2026-12-04, GitHub Actions stopped for the Duta-Firza organization
  because of a billing or spending-limit problem. The owner made the three repositories public for now,
  so Actions runs again. Before that, the git history was checked for secrets. The only key found is
  the local Garage default key, which is documented on purpose and bound to `127.0.0.1`.

## Open questions
- **When to make the repositories private again.** That needs the GitHub billing fixed.
- **HR verification of the 17 leave templates** and their values.
- **A gender field for people.** Menstrual, maternity and paternity leave are offered to everyone until
  PPL has one.
- **The exit criteria of Phases 2 and 3** (the pilot, the rollout to all companies, the restore drill)
  wait for OPS-01 to OPS-03.
- Still open from earlier sessions:
  - real company codes and legal names;
  - whether the holding company employs staff;
  - whether super admin reads should be audited;
  - branch protection, which needs GitHub Team.

## Problems and notes
- **CI was blocked** by the billing problem from about 01:30 WIB. While it was, PRs were built and their
  checks run locally, but not merged. Merges resumed after the repositories became public.
- **Local e2e runs under load:** with both agents running full Playwright suites, some 768 px tests
  timed out and passed on rerun. With CI back, agents ran only the specs they touched, and CI ran the
  full suite.
- **Dev data:** the smoke run left records in the dev database:
  - Dewi's leave on 8 and 9 December;
  - two corrections for Budi;
  - Rina's sick leave and a +1 adjustment;
  - the first approval of Dewi's seeded 21–22 December request.

  Rina's seeded pending correction needs a fresh database, because her incomplete day is outside the
  7-day window on an older one.
- **Final verification on main:**
  - erp-api `a629f6c`: lint, typecheck, build, `openapi:check` and 1350 tests in 138 files pass;
  - erp-web `848fa74`: the client check, lint, typecheck and build pass, and the 521 unit tests pass;
  - CI was green on every merged PR.

  A first web unit run, made while the API suite and its containers ran at the same time, had 5
  timeouts. Two later runs passed in full.
- **Push to a real browser** was not tried, because headless Chromium denies the notification
  permission. The API tests decrypt pushes sent to a fake push service, and the web e2e delivers pushes
  to the service worker through the DevTools protocol.
- **Owner's dev servers:** the API on 3000 (pid 30993) and the web on 5174 were never stopped. Agents
  used their own ports and worktrees. The dev database is migrated to `0057`.

## Next step
- **Phase 4** (OPS-04 to OPS-07: monitoring, security hardening, user guides, performance). Part of it
  needs a server.
- **When the owner wants a server:** OPS-01 to OPS-03, then the pilot.
- **Before rollout:** HR checks the leave templates, and the repositories go back to private.
