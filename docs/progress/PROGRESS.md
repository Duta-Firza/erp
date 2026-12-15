# Progress Board

Live status of every feature. Update it at the end of every session. Statuses:
`todo` · `spec` · `in-progress` · `review` · `done` · `deferred`
(see [workflow](../04-engineering/workflow.md)). The **API** and **Web** columns show the status per
submodule, or `—` when the submodule is not involved.

**Current phase:** Phase 5 (HR extended) started on 2026-12-15: HRX-01 to HRX-08 are specified and wait for the owner's approval. Phase 4 (rollout and hardening) is done: OPS-04 to OPS-08 are done, and the Lighthouse gate rose with OPS-08 on 2026-12-11. Phases 2 and 3 and the brand and experience work (BRD-01, BRD-02, PLT-05) are done. OPS-01 to OPS-03 are deferred while the project is in local development, so the exit criteria of Phases 2 and 3 and Phase 4's deferred live checks wait for a server.
**Last updated:** 2026-12-15

## Summary

| Phase | Features | Done | State |
|---|---|---|---|
| 0 — Foundation | 9 | 9 | done |
| 1 — Platform core | 21 | 20 | done except OPS-01 (deferred) |
| 2 — Attendance | 13 | 11 | done except OPS-02 and OPS-03 (deferred) |
| 3 — Leave & approvals | 13 | 13 | done (exit criteria wait for OPS-01 to OPS-03) |
| 4 — Rollout & hardening | 5 | 5 | done |
| Cross-cutting — Brand & experience | 3 | 3 | done |
| 5 — HR extended | 8 | 0 | spec |

## Phase 0 — Workspace and engineering foundation

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| FND-01 | Repositories and bootstrap | done | done | done | — | Private repos created; submodules wired; bootstrap script inits submodules and hooks |
| FND-02 | Documentation skeleton | done | — | — | — | Docs tree, ADRs 0001–0007, first devlog |
| FND-03 | Commit guardrails and agent commands | done | done | done | — | commit-msg hook in all repos; attribution disabled; 3 slash commands |
| FND-04 | Local infrastructure | done | — | — | — | Dev compose (PostgreSQL 18, Redis 8, Garage, Mailpit), DB role init script, `scripts/services.sh`; Garage replaces MinIO (ADR 0008) |
| FND-05 | API skeleton | done | done | — | — | erp-api#1: NestJS 11 + Fastify, zod config, pino, health, problem+json, Drizzle, Testcontainers, worker |
| FND-06 | Web skeleton | done | — | done | — | erp-web#1: Vite 8, React 19, TanStack Router/Query, Tailwind 4 + shadcn, i18n, PWA, Playwright |
| FND-07 | API contract pipeline | done | done | done | — | erp-api#2 emits `openapi.json`; erp-web#4 orval client, fetch wrapper, `gen:api:check` |
| FND-08 | Design foundation | done | — | done | — | erp-web#2: tokens (accent blue-600), themes, app shell, core components, axe AA clean; erp-web#13 softer dark theme (#1e1e21 background, off-white text); erp-web#68 and #69 sidebar toggle in the logo row, at the start of the content header with the rail (2026-12-09); erp-web#70 print shows the page content only; erp-web#71 sticky content header with the toggle in one place and the user menu at the top right; erp-web#73 side panels stick below it |
| FND-09 | Continuous integration | done | done | done | — | erp-api#3/#4, erp-web#3/#5: CI + Dependabot; branch protection unavailable on the GitHub plan |

## Phase 1 — Platform core

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| IAM-01 | Login and sessions | done | done | done | [spec](../02-product/modules/identity-and-access.md#iam-01--login-and-sessions) | erp-api#6; erp-web#6 (login, session guard, sign-out) |
| IAM-02 | Password reset and change | done | done | done | [spec](../02-product/modules/identity-and-access.md#iam-02--password-reset-and-change) | erp-api#20, #24; erp-web#19 (forgot, reset, change password) |
| IAM-03 | Invitations | done | done | done | [spec](../02-product/modules/identity-and-access.md#iam-03--invitations) | erp-api#22; erp-web#21 (bulk invite, account status, `/activate`) |
| IAM-04 | Sessions and devices | done | done | done | [spec](../02-product/modules/identity-and-access.md#iam-04--sessions-and-devices) | erp-api#27; erp-web#25 (`/account/sessions`, group users, disable and enable) |
| IAM-05 | Roles and permissions | done | done | done | [spec](../02-product/modules/identity-and-access.md#iam-05--roles-and-permissions) | erp-api#7, #10; erp-web#7, #8, #11 (`can()`, group admins, company access) |
| ORG-01 | Group profile and bootstrap | done | done | done | [spec](../02-product/modules/organization.md#org-01--group-profile-and-bootstrap) | erp-api#8 (CLI bootstrap, seed); erp-web#7 (group area, settings, branding) |
| ORG-02 | Company management | done | done | done | [spec](../02-product/modules/organization.md#org-02--company-management) | erp-api#9; erp-web#9. Real company names still needed (seed uses placeholders) |
| ORG-03 | Tenant context | done | done | done | [spec](../02-product/modules/organization.md#org-03--tenant-context) | erp-api#10; erp-web#10 (`/$company` routes, switcher, picker) |
| ORG-04 | Work locations | done | done | done | [spec](../02-product/modules/organization.md#org-04--work-locations) | erp-api#15; erp-web#15 (Leaflet map, pin picking) |
| ORG-05 | Departments | done | done | done | [spec](../02-product/modules/organization.md#org-05--departments) | erp-api#16, #18; erp-web#16, #18 (tree, heads) |
| ORG-06 | Positions and job levels | done | done | done | [spec](../02-product/modules/organization.md#org-06--positions-and-job-levels) | erp-api#17; erp-web#17 |
| ORG-07 | Company settings | done | done | done | [spec](../02-product/modules/organization.md#org-07--company-settings) | erp-api#14; erp-web#14 |
| PPL-01 | Employee records | done | done | done | [spec](../02-product/modules/people.md#ppl-01--employee-records) | erp-api#18, #21; erp-web#18, #20 (employees, my employment, email lookup); seed has 14 employees |
| PPL-02 | Multi-company person | done | done | done | [spec](../02-product/modules/people.md#ppl-02--multi-company-person) | erp-api#26; erp-web#24 (`/account/companies`, default company opens first) |
| PPL-03 | Employee directory and profile | done | done | done | [spec](../02-product/modules/people.md#ppl-03--employee-directory-and-profile) | erp-api#28, #29; erp-web#26, #27 (directory, profiles, my team, admin navigation rule) |
| PPL-04 | Bulk employee import | done | done | done | [spec](../02-product/modules/people.md#ppl-04--bulk-employee-import) | erp-api#30, #31; erp-web#28 (XLSX/CSV import with preview and error report; [ADR 0011](../adr/0011-spreadsheet-import-libraries.md)) |
| PPL-05 | My profile and account settings | done | done | done | [spec](../02-product/modules/people.md#ppl-05--my-profile-and-account-settings) | erp-api#25; erp-web#23 (`/account` with photo, phone, language and theme), #67 (light by default, "Mode gelap" in the user menu, 2026-12-09); erp-web#72 language, theme and profile (name and roles) in the content header (2026-12-09); erp-web#74 language in the phone's user menu, none of it in the header's |
| PLT-01 | Audit log | done | done | done | [spec](../02-product/modules/platform-services.md#plt-01--audit-log) | erp-api#5, #11, #12; erp-web#12 (company and group viewers) |
| PLT-02 | File storage | done | done | done | [spec](../02-product/modules/platform-services.md#plt-02--file-storage) | erp-api#23; erp-web#22 (logo uploads); production storage still an OPS-01 decision |
| PLT-03 | Transactional email | done | done | — | [spec](../02-product/modules/platform-services.md#plt-03--transactional-email) | erp-api#19 (nodemailer worker, `email:test`); production SMTP provider still to choose (OPS-01) |
| OPS-01 | Staging environment | deferred | — | — | — | Deferred 2026-12-03: the project stays in local development; needs a VPS and a domain later |

## Phase 2 — Attendance

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| ATT-01 | Holiday calendar | done | done | done | [spec](../02-product/modules/attendance.md#att-01--holiday-calendar) | erp-api#32; erp-web#29 (group and company calendars, observance) |
| ATT-02 | Work schedules | done | done | done | [spec](../02-product/modules/attendance.md#att-02--work-schedules) | erp-api#33; erp-web#30 (fixed and flexible schedules, bulk assignment, work-week sync) |
| ATT-03 | Attendance policy | done | done | done | [spec](../02-product/modules/attendance.md#att-03--attendance-policy) | erp-api#34; erp-web#30 (policy page) |
| ATT-04 | Clock in / clock out | done | done | done | [spec](../02-product/modules/attendance.md#att-04--clock-in--clock-out) | erp-api#35; erp-web#31 (Today card, consent, idempotent events, anonymization job) |
| ATT-05 | Reverse geocoding | done | done | done | [spec](../02-product/modules/attendance.md#att-05--reverse-geocoding) | erp-api#39; erp-web#36 (Geoapify adapter, geocode queue and cache, address from a pin) |
| ATT-06 | Offline clock queue | done | done | done | [spec](../02-product/modules/attendance.md#att-06--offline-clock-queue) | erp-api#38, #40; erp-web#35 (IndexedDB queue, corrected device time, alternation check) |
| ATT-07 | Daily attendance computation | done | done | done | [spec](../02-product/modules/attendance.md#att-07--daily-attendance-computation) | erp-api#36; erp-web#34 (attendance_days, triggers, hourly tick, recompute) |
| ATT-08 | My attendance | done | done | done | [spec](../02-product/modules/attendance.md#att-08--my-attendance) | erp-api#37; erp-web#34 (Absensi tab: month summary, calendar, list, day detail) |
| ATT-09 | Team attendance | done | done | done | [spec](../02-product/modules/attendance.md#att-09--team-attendance) | erp-api#41, #44, #45; erp-web#36, #38, #39 (team view, map, member days, location-view audit) |
| ATT-10 | Attendance reports | done | done | done | [spec](../02-product/modules/attendance.md#att-10--attendance-reports) | erp-api#42; erp-web#37, #39 (recap, daily and events reports, XLSX/CSV export) |
| ATT-11 | Missing clock-out handling | done | done | done | [spec](../02-product/modules/attendance.md#att-11--missing-clock-out-handling) | erp-api#43; erp-web#37 (reminder email, HR clock-out, incomplete-day notice) |
| OPS-02 | Production environment | deferred | — | — | — | Deferred 2026-12-03: the project stays in development, and all testing is local |
| OPS-03 | Backups and restore | deferred | — | — | — | Deferred 2026-12-03: no production data yet |

## Phase 3 — Leave and approvals

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| APR-01 | Approval engine | done | done | done | [spec](../02-product/modules/approvals.md#apr-01--approval-engine) | erp-api#47; erp-web#42 (flows, "Coba alur", approval detail) |
| APR-02 | Approvals inbox | done | done | done | [spec](../02-product/modules/approvals.md#apr-02--approvals-inbox) | erp-api#48; erp-web#43 (inbox, bulk approval, "Pengajuan") |
| LEV-01 | Leave types | done | done | done | [spec](../02-product/modules/leave.md#lev-01--leave-types) | erp-api#49; erp-web#44; 17 statutory templates from UU 27/2026, "Belum diverifikasi" until HR checks them |
| LEV-02 | Leave policies | done | done | done | [spec](../02-product/modules/leave.md#lev-02--leave-policies) | erp-api#49; erp-web#44 |
| LEV-03 | Leave balance ledger | done | done | done | [spec](../02-product/modules/leave.md#lev-03--leave-balance-ledger) | erp-api#50; erp-web#44 (ledger list, reconciliation page) |
| LEV-04 | Leave request | done | done | done | [spec](../02-product/modules/leave.md#lev-04--leave-request) | erp-api#51; erp-web#44 |
| LEV-05 | Leave request lifecycle | done | done | done | [spec](../02-product/modules/leave.md#lev-05--leave-request-lifecycle) | erp-api#51; erp-web#44 |
| LEV-06 | My leave | done | done | done | [spec](../02-product/modules/leave.md#lev-06--my-leave) | erp-api#54; erp-web#47 ("Cuti saya", balance detail, Home card) |
| LEV-07 | Team leave calendar | done | done | done | [spec](../02-product/modules/leave.md#lev-07--team-leave-calendar) | erp-api#54, #56 (`canOpen`); erp-web#47, #49 (team leave calendar) |
| LEV-08 | HR leave administration | done | done | done | [spec](../02-product/modules/leave.md#lev-08--hr-leave-administration) | erp-api#55, #56 (HR preview); erp-web#48, #49 (Kelola, bulk grants, opening import, exports) |
| ATT-12 | Attendance correction request | done | done | done | [spec](../02-product/modules/attendance.md#att-12--attendance-correction-request) | erp-api#53, #56 (HR preview); erp-web#46, #49 (correction requests, HR corrections) |
| ATT-13 | Leave and attendance integration | done | done | done | [spec](../02-product/modules/attendance.md#att-13--leave-and-attendance-integration) | erp-api#51 (calendar port and hook), #52; erp-web#45 |
| PLT-04 | Notifications | done | done | done | [spec](../02-product/modules/platform-services.md#plt-04--notifications) | erp-api#46; erp-web#40 (service worker), #41; ADR 0013; push to a real browser not tried in local runs; erp-web#74 and erp-api#68 rename the settings "Pengaturan notifikasi" (2026-12-09) |

## Phase 4 — Rollout and hardening

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| OPS-04 | Monitoring | done | done | done | [spec](../02-product/modules/operations.md#ops-04--monitoring) | erp-api#60, #63, #64, #65; erp-web#63, #65. Sentry SaaS, off without a DSN ([ADR 0015](../adr/0015-sentry-error-tracking.md)); worker heartbeat and job run records; `/group/system`. Deferred live checks (OPS-01): Sentry projects and DSNs, CSP ingest origin, source maps, uptime alerts, journald retention |
| OPS-05 | Security hardening | done | done | done | [spec](../02-product/modules/operations.md#ops-05--security-hardening) | erp-api#58, #59, #61, #62; erp-web#55, #58, #60, #61. TOTP 2FA, required for admins ([ADR 0016](../adr/0016-totp-2fa-and-qr-library.md)); API headers and the Caddy CSP; permission matrix and [review](../04-engineering/permission-review.md) (F-1, F-2 and F-4 accepted by the owner on 2026-12-09); `/privacy` and `privacy:export`. Deferred (OPS-01): encryption key, NTP, staging CSP report-only, a real authenticator app |
| OPS-06 | User guides and feedback | done | done | done | [spec](../02-product/modules/operations.md#ops-06--user-guides-and-feedback) | erp-api#58 (reserved codes), #66; erp-web#62, #64. "Bantuan" (33 articles, search, page help, offline); "Kirim masukan", "Masukan saya" and `/group/feedback`. HR reviews the articles before rollout |
| OPS-07 | Performance | done | done | done | [spec](../02-product/modules/operations.md#ops-07--performance) | erp-api#67 (slow logs, query-plan test); erp-web#56, #57 (bundle budget 291 KiB, Lighthouse CI, improvements), #66 (per-page gate, owner decision 2026-12-09: performance `/login` ≥ 90, Absensi ≥ 80, Home, Cuti and Persetujuan ≥ 55; CLS ≤ 0.1, or ≤ 0.25 on Cuti and Persetujuan). 90 stays the goal (OPS-08) |
| OPS-08 | Page data preloading | done | — | done | [spec](../02-product/modules/operations.md#ops-08--page-data-preloading) | erp-web#76 (2026-12-11): code with the session, data with the code, no layout shifts, a quarter of the files; gate raised to Home ≥ 71, Cuti ≥ 80, Persetujuan ≥ 79, CLS ≤ 0.1 everywhere |

## Cross-cutting — Brand and experience

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| BRD-01 | BILO visual identity | done | done | done | [spec](../03-design/bilo.md) | erp-api#57 (product name); erp-web#50 (BILO, Navy accent, icons, states, auth pages, `/dev/brand`), #51, #52 (placements, Home greeting), #53 |
| BRD-02 | Friendly professional voice | done | done | done | [spec](../03-design/voice-and-tone.md) | erp-api#57 (notifications, emails); erp-web#51, #52 (every namespace); "kamu" replaces "Anda" |
| PLT-05 | Global search | done | — | done | [spec](../02-product/modules/platform-services.md#plt-05--global-search) | Owner request 2026-12-09: the search field in the content header. Approved 2026-12-10 with every recommendation; erp-web#75 (menus, colleagues and Bantuan; ⌘K / Ctrl+K) |

## Phase 5 — HR extended

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| HRX-01 | Overtime requests | spec | todo | todo | [spec](../02-product/modules/hr-extended.md#hrx-01--overtime-requests) | Owner asked for all eight specs on 2026-12-15; build batches: 01–02, 03–04, 05–06, 07–08 |
| HRX-02 | Reimbursements | spec | todo | todo | [spec](../02-product/modules/hr-extended.md#hrx-02--reimbursements) |  |
| HRX-03 | Employee documents | spec | todo | todo | [spec](../02-product/modules/hr-extended.md#hrx-03--employee-documents) |  |
| HRX-04 | Contracts and expiry reminders | spec | todo | todo | [spec](../02-product/modules/hr-extended.md#hrx-04--contracts-and-expiry-reminders) |  |
| HRX-05 | Announcements | spec | todo | todo | [spec](../02-product/modules/hr-extended.md#hrx-05--announcements) |  |
| HRX-06 | Org chart | spec | todo | todo | [spec](../02-product/modules/hr-extended.md#hrx-06--org-chart) |  |
| HRX-07 | Onboarding and offboarding checklists | spec | todo | todo | [spec](../02-product/modules/hr-extended.md#hrx-07--onboarding-and-offboarding-checklists) |  |
| HRX-08 | Business trips | spec | todo | todo | [spec](../02-product/modules/hr-extended.md#hrx-08--business-trips) |  |

## Backlog — Phase 5+ epics

| Epic | Area | State |
|---|---|---|
| HRX | HR extended | broken down into HRX-01 to HRX-08 (2026-12-15) |
| ATX | Attendance+ and native app | discovery pending |
| PAY | Payroll (Indonesia) | discovery pending |
| FIN | Finance and accounting | discovery pending |
| PRC | Procurement and assets | discovery pending |
| BIZ | Business-line operations | discovery pending |
| GRP | Group intelligence | discovery pending |
| INT | Integrations | discovery pending |
