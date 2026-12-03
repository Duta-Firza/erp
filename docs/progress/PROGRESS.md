# Progress Board

Live status of every feature. Update it at the end of every session. Statuses:
`todo` · `spec` · `in-progress` · `review` · `done` · `deferred`
(see [workflow](../04-engineering/workflow.md)). The **API** and **Web** columns show the status per
submodule, or `—` when the submodule is not involved.

**Current phase:** Phase 3 — Leave and approvals (specs approved 2026-12-03, build in progress). Phase 2 attendance is done; OPS-01 to OPS-03 are deferred while the project is in local development
**Last updated:** 2026-12-04

## Summary

| Phase | Features | Done | State |
|---|---|---|---|
| 0 — Foundation | 9 | 9 | done |
| 1 — Platform core | 21 | 20 | done except OPS-01 (deferred) |
| 2 — Attendance | 13 | 11 | done except OPS-02 and OPS-03 (deferred) |
| 3 — Leave & approvals | 13 | 0 | in progress |
| 4 — Rollout & hardening | 4 | 0 | not started |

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
| FND-08 | Design foundation | done | — | done | — | erp-web#2: tokens (accent blue-600), themes, app shell, core components, axe AA clean; erp-web#13 softer dark theme (#1e1e21 background, off-white text) |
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
| PPL-05 | My profile and account settings | done | done | done | [spec](../02-product/modules/people.md#ppl-05--my-profile-and-account-settings) | erp-api#25; erp-web#23 (`/account` with photo, phone, language and theme) |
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
| APR-01 | Approval engine | in-progress | done | done | [spec](../02-product/modules/approvals.md#apr-01--approval-engine) | Spec approved 2026-12-03; erp-api#47; erp-web#42 (flows, "Coba alur", approval detail) |
| APR-02 | Approvals inbox | in-progress | done | done | [spec](../02-product/modules/approvals.md#apr-02--approvals-inbox) | Spec approved 2026-12-03; erp-api#48; erp-web#43 (inbox, bulk approval, "Pengajuan") |
| LEV-01 | Leave types | in-progress | done | done | [spec](../02-product/modules/leave.md#lev-01--leave-types) | Spec approved 2026-12-03; erp-api#49; erp-web#44; statutory defaults from UU 27/2026, to be verified with HR |
| LEV-02 | Leave policies | in-progress | done | done | [spec](../02-product/modules/leave.md#lev-02--leave-policies) | Spec approved 2026-12-03; erp-api#49; erp-web#44 |
| LEV-03 | Leave balance ledger | in-progress | done | done | [spec](../02-product/modules/leave.md#lev-03--leave-balance-ledger) | Spec approved 2026-12-03; erp-api#50; erp-web#44 (ledger list, reconciliation page) |
| LEV-04 | Leave request | in-progress | done | done | [spec](../02-product/modules/leave.md#lev-04--leave-request) | Spec approved 2026-12-03; erp-api#51; erp-web#44 |
| LEV-05 | Leave request lifecycle | in-progress | done | done | [spec](../02-product/modules/leave.md#lev-05--leave-request-lifecycle) | Spec approved 2026-12-03; erp-api#51; erp-web#44 |
| LEV-06 | My leave | in-progress | in-progress | in-progress | [spec](../02-product/modules/leave.md#lev-06--my-leave) | Spec approved 2026-12-03 |
| LEV-07 | Team leave calendar | in-progress | in-progress | in-progress | [spec](../02-product/modules/leave.md#lev-07--team-leave-calendar) | Spec approved 2026-12-03 |
| LEV-08 | HR leave administration | in-progress | in-progress | in-progress | [spec](../02-product/modules/leave.md#lev-08--hr-leave-administration) | Spec approved 2026-12-03 |
| ATT-12 | Attendance correction request | in-progress | done | in-progress | [spec](../02-product/modules/attendance.md#att-12--attendance-correction-request) | Spec approved 2026-12-03; erp-api#53 |
| ATT-13 | Leave and attendance integration | in-progress | done | done | [spec](../02-product/modules/attendance.md#att-13--leave-and-attendance-integration) | Spec approved 2026-12-03; erp-api#51 (calendar port and hook), #52; erp-web#45 |
| PLT-04 | Notifications | in-progress | done | done | [spec](../02-product/modules/platform-services.md#plt-04--notifications) | Spec approved 2026-12-03; erp-api#46; erp-web#40 (service worker), #41; ADR 0013 |

## Phase 4 — Rollout and hardening

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| OPS-04 | Monitoring | todo | todo | todo | — | |
| OPS-05 | Security hardening | todo | todo | todo | — | |
| OPS-06 | User guides and feedback | todo | — | todo | — | |
| OPS-07 | Performance | todo | — | todo | — | |

## Backlog — Phase 5+ epics

| Epic | Area | State |
|---|---|---|
| HRX | HR extended | discovery pending |
| ATX | Attendance+ and native app | discovery pending |
| PAY | Payroll (Indonesia) | discovery pending |
| FIN | Finance and accounting | discovery pending |
| PRC | Procurement and assets | discovery pending |
| BIZ | Business-line operations | discovery pending |
| GRP | Group intelligence | discovery pending |
| INT | Integrations | discovery pending |
