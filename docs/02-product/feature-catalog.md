# Feature Catalog

Every feature has a stable **feature ID** (`PREFIX-NN`). Use it in specs, `PROGRESS.md`, branch names
(`feat/ATT-04-clock-in`) and commit bodies (`Refs: ATT-04`). Never reuse or renumber an ID. Add new
features at the end of their prefix, and mark retired ones `deferred` in `PROGRESS.md` with a note.

| Prefix | Area | Module spec |
|---|---|---|
| FND | Workspace and engineering foundation | — (engineering docs) |
| IAM | Identity and access | `modules/identity-and-access.md` |
| ORG | Group, companies and organization structure | `modules/organization.md` |
| PPL | People / employees | `modules/people.md` |
| PLT | Platform services (audit, files, email, notifications) | `modules/platform-services.md` |
| ATT | Attendance | `modules/attendance.md` |
| APR | Approvals engine | `modules/approvals.md` |
| LEV | Leave | `modules/leave.md` |
| OPS | Operations, deployment, hardening | `modules/operations.md` (OPS-04 to OPS-08); OPS-01 to OPS-03: engineering docs |
| BRD | Brand and experience (BILO, voice and tone) | — (design docs: `docs/03-design/bilo.md`, `voice-and-tone.md`) |
| HRX | HR extended | `modules/hr-extended.md` |

Module spec files are created from [modules/_template.md](modules/_template.md) when the first feature
of that module is specified.

## Phase 0 — Workspace and engineering foundation

| ID | Feature | Description |
|---|---|---|
| FND-01 | Repositories and bootstrap | Private repos `Duta-Firza/erp`, `erp-api` and `erp-web`; submodule wiring; `scripts/bootstrap.sh`. |
| FND-02 | Documentation skeleton | AGENTS.md, CLAUDE.md, glossary, roadmap, feature catalog, PROGRESS.md, ADRs 0001–0007, devlog template and first entry. |
| FND-03 | Commit guardrails and agent commands | `commit-msg` hook in all repos; Claude attribution disabled; `/start-session`, `/spec`, `/finish-session` commands. |
| FND-04 | Local infrastructure | `infra/docker-compose.dev.yml` with PostgreSQL 18, Redis, Garage (S3) and Mailpit; the DB role init script; `infra/.env.example`; `scripts/services.sh`. |
| FND-05 | API skeleton | NestJS + Fastify, zod config validation, pino logging with request ID, `/health`, problem+json errors, OpenAPI at `/api/docs`, Drizzle and migrations, DB roles (`erp_owner`, `erp_app`), Vitest + Testcontainers, BullMQ worker entrypoint, `.env.example`. |
| FND-06 | Web skeleton | Vite + React + TS, TanStack Router and Query, Tailwind 4 + shadcn/ui, i18n (id/en), PWA manifest and service worker, Biome, Vitest, Playwright, `.env.example`. |
| FND-07 | API contract pipeline | `erp-api` emits `openapi.json`, and `erp-web` generates the typed client and TanStack Query hooks with orval. |
| FND-08 | Design foundation | Design tokens, light and dark themes, responsive app shell (bottom tabs, icon rail, sidebar), core components, and `docs/03-design` filled in. |
| FND-09 | Continuous integration | GitHub Actions per submodule: lint, typecheck, test, build, and the Playwright responsive and overflow guard. |

## Phase 1 — Platform core

| ID | Feature | Description |
|---|---|---|
| IAM-01 | Login and sessions | Email + password login, logout, server-side sessions, rate limiting and lockout. |
| IAM-02 | Password reset and change | Email reset link with a single-use token; change password from the profile. |
| IAM-03 | Invitations | Invite by email to a company. An existing account gets a new employment instead of a duplicate account. |
| IAM-04 | Sessions and devices | List active sessions and revoke them. |
| IAM-05 | Roles and permissions | Permission catalog; system roles (Group Super Admin, Company Admin, HR Admin, Employee); group and company scopes; API guard and UI gating. |
| ORG-01 | Group profile and bootstrap | Group name, logo and defaults; CLI to create the first Group Super Admin. |
| ORG-02 | Company management | Super admin creates, edits and archives companies: code, legal and display name, logo, brand color, default timezone, optional parent company, company admins. |
| ORG-03 | Tenant context | Company switcher, `X-Company-Id`, membership check, RLS policies, cross-tenant isolation test suite. |
| ORG-04 | Work locations | Offices and sites with a map pin, radius and timezone. |
| ORG-05 | Departments | Department tree per company. |
| ORG-06 | Positions and job levels | Job titles and seniority levels per company. |
| ORG-07 | Company settings | Work week, default timezone and locale per company. |
| PPL-01 | Employee records | Employee number, employment type, work arrangement, department, primary and concurrent positions, direct manager, work location, join and end dates, status. |
| PPL-02 | Multi-company person | One account with employments in several companies; a "My companies" view. |
| PPL-03 | Employee directory and profile | Searchable directory (cards on mobile, table on desktop) and an employee profile page. |
| PPL-04 | Bulk employee import | XLSX/CSV import with a validation preview and an error report. |
| PPL-05 | My profile and account settings | Photo, phone, language and password. |
| PLT-01 | Audit log | Record actor, company, entity, before/after values and IP for every mutation; an admin viewer. |
| PLT-02 | File storage | S3-compatible storage service with presigned upload and download URLs. |
| PLT-03 | Transactional email | Templated emails sent through a BullMQ queue. |
| OPS-01 | Staging environment | Staging on the VPS with Docker Compose and Caddy, deployed from CI. |

## Phase 2 — Attendance

| ID | Feature | Description |
|---|---|---|
| ATT-01 | Holiday calendar | National holidays at group level plus company-specific holidays. |
| ATT-02 | Work schedules | Fixed and flexible schedules (working days, hours, grace period) assigned to employees with effective dates. |
| ATT-03 | Attendance policy | Per company: GPS accuracy threshold, location rule (v1 records and flags; enforce later), clock-in window, offline submission. |
| ATT-04 | Clock in / clock out | Mobile-first action on Home. Captures latitude, longitude and accuracy plus an optional note; computes the nearest work location and distance; server time is authoritative; idempotent. |
| ATT-05 | Reverse geocoding | Background job turns coordinates into a readable address. |
| ATT-06 | Offline clock queue | The PWA stores clock events while offline and syncs them later, flagged as offline. |
| ATT-07 | Daily attendance computation | Present, late, early out, absent, holiday, weekend, on leave and worked minutes, computed in the employee's timezone. |
| ATT-08 | My attendance | Today card, history as a calendar and a list, monthly summary. |
| ATT-09 | Team attendance | For managers: who is in, late or not yet clocked in today, and a map of today's clock-ins. |
| ATT-10 | Attendance reports | HR reports with filters, per-employee recap and XLSX/CSV export. |
| ATT-11 | Missing clock-out handling | Reminder notification and an "incomplete" day status. |
| OPS-02 | Production environment | Production separated from staging, with manual promotion in CI/CD. |
| OPS-03 | Backups and restore | Nightly off-site PostgreSQL and object-storage backups, with a documented and rehearsed restore. |

## Phase 3 — Leave and approvals

| ID | Feature | Description |
|---|---|---|
| APR-01 | Approval engine | Generic multi-step approval chains per company and request type (direct manager, manager's manager, role, position or specific user); self-approval skip; approve or reject with a reason; cancel; full history. |
| APR-02 | Approvals inbox | Mobile-first inbox with quick actions; bulk approve on desktop. |
| LEV-01 | Leave types | Per-company leave types seeded from Indonesian labor-law defaults (annual, sick, maternity/paternity, special paid, unpaid) and editable. Values are verified with HR. |
| LEV-02 | Leave policies | Entitlement, eligibility after N months, accrual method, carry-over limit and expiry, half-day, attachment, minimum notice, maximum consecutive days, negative balance. |
| LEV-03 | Leave balance ledger | Append-only ledger (grant, accrual, usage, adjustment, carry-over, expiry) and accrual jobs. |
| LEV-04 | Leave request | Date range with a working-day count (skips weekends and holidays per schedule), half-day, reason, attachment, handover person and a balance preview. |
| LEV-05 | Leave request lifecycle | Pending, approved, rejected and cancelled states. Cancelling approved leave goes through approval and reverses the ledger. |
| LEV-06 | My leave | Balances, requests and history. |
| LEV-07 | Team leave calendar | Who is off, per day and per week. |
| LEV-08 | HR leave administration | Balance overview, adjustments with a reason, bulk entitlement grant, reports and export. |
| ATT-12 | Attendance correction request | Request to fix a missing or wrong clock event, routed through the approval engine. |
| ATT-13 | Leave and attendance integration | Approved leave marks the affected attendance days as "on leave". |
| PLT-04 | Notifications | In-app notification center, email and Web Push for the installed PWA. |
| PLT-05 | Global search | The search field in the content header (⌘K): pages, colleagues and Bantuan articles. |

## Phase 4 — Rollout and hardening

| ID | Feature | Description |
|---|---|---|
| OPS-04 | Monitoring | Error tracking with Sentry, scheduled-job heartbeats, uptime checks, log retention and an in-app system status page. |
| OPS-05 | Security hardening | TOTP 2FA for admins, security headers, dependency audit, permission review and UU PDP notes with an in-app privacy page. |
| OPS-06 | User guides and feedback | In-app user guides per role ("Bantuan"), a PWA install guide and an in-app feedback form. |
| OPS-07 | Performance | Mobile Lighthouse pass and a bundle size budget. |
| OPS-08 | Page data preloading | Start each page's data requests together with its code, so Home, Cuti and Persetujuan show their content in the first paint without late layout shifts, then raise the OPS-07 Lighthouse gate toward 90. Follow-up approved with the OPS-07 gate (2026-12-09). |

## Cross-cutting — Brand and experience

| ID | Feature | Description |
|---|---|---|
| BRD-01 | BILO visual identity | The BILO mascot as an SVG illustration system with a pose registry, the Balanced palette tokens (Navy accent), the brand mark and app icon, the product name "BILO by Duta Firza" in one place, BILO on the auth pages, Home and the empty, error, loading, success and notification states, and the brand guideline page. |
| BRD-02 | Friendly professional voice | The Indonesian copy moves from formal "Anda" to a friendly professional "kamu", in erp-web and in the notifications and emails from erp-api, with English refreshed to match. |

## Phase 5 — HR extended

Broken down from the HRX epic on 2026-12-15, at the owner's request ("lanjut HRX"). The specs were
written together and are built in four batches: HRX-01 and HRX-02, HRX-03 and HRX-04, HRX-05 and
HRX-06, then HRX-07 and HRX-08.

| ID | Feature | Description |
|---|---|---|
| HRX-01 | Overtime requests | Planned or after-the-fact overtime through the approval engine, with PP 35/2021 limits as company settings, a comparison with attendance, HR adjustments and a payroll-ready report with weighted hours. |
| HRX-02 | Reimbursements | Claim types with limits and receipt rules per company; claims of one or more items through the approval engine; Finance marks them paid; the new Finance Admin role; reports and export. |
| HRX-03 | Employee documents | The personnel file per employment: document types, uploads by HR or the employee with verification, expiry reminders, missing-document views and encrypted identity numbers. |
| HRX-04 | Contracts and expiry reminders | Contract history per employment (PKWT, extensions, PKWTT, probation), the current contract driving the employee record, reminders before contract and probation ends, and the PKWT cap warning. |
| HRX-05 | Announcements | Company announcements for everyone or chosen departments and locations, with scheduling, pinning, attachments, an optional read confirmation and a Home card. |
| HRX-06 | Org chart | The reporting tree and the department tree, drilled down on phones and as a collapsible tree from tablet up, with search. |
| HRX-07 | Onboarding and offboarding checklists | Checklist templates that start when an employment starts or ends, with tasks for HR, the manager, the employee or others, due dates, reminders and progress views. |
| HRX-08 | Business trips | Trip requests with per diem and an optional advance through the approval engine, trip days shown in attendance, and settlement through reimbursements. |

## Phase 5+ — Epics (to be refined through discovery)

These are epics, not features yet. Feature IDs are assigned when an epic is broken down.

| Epic | Area | Summary |
|---|---|---|
| HRX | HR extended | Broken down into HRX-01 to HRX-08 (2026-12-15), see [Phase 5 — HR extended](#phase-5--hr-extended). |
| ATX | Attendance+ and native app | Capacitor Android/iOS app, mock-location detection, selfie and face match, enforced geofence, shift rostering, fingerprint machine import. |
| PAY | Payroll (Indonesia) | Salary components, BPJS, PPh 21 (TER), THR and payslips. Consumes attendance, leave and overtime. |
| FIN | Finance and accounting | Chart of accounts per company, journals, AR/AP, invoicing, cash and bank, PPN/e-Faktur, intercompany transactions and group consolidation. |
| PRC | Procurement and assets | Purchase requests and POs through the approval engine, vendors, asset register and assignment. |
| BIZ | Business-line operations | CRM and sales pipeline, projects and timesheets, client contracts. Scoped per business line (DF, DF18, DFT, DSAI, ADIGSI). |
| GRP | Group intelligence | Cross-company dashboards: headcount, attendance rate, leave, and later finance. |
| INT | Integrations | Google Workspace SSO, WhatsApp notifications, calendar sync. |
