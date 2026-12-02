# Progress Board

Live status of every feature. Update it at the end of every session. Statuses:
`todo` · `spec` · `in-progress` · `review` · `done` · `deferred`
(see [workflow](../04-engineering/workflow.md)). The **API** and **Web** columns show the status per
submodule, or `—` when the submodule is not involved.

**Current phase:** Phase 1 — Platform core
**Last updated:** 2026-12-02

## Summary

| Phase | Features | Done | State |
|---|---|---|---|
| 0 — Foundation | 9 | 9 | done |
| 1 — Platform core | 21 | 0 | in progress |
| 2 — Attendance | 13 | 0 | not started |
| 3 — Leave & approvals | 13 | 0 | not started |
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
| FND-08 | Design foundation | done | — | done | — | erp-web#2: tokens (accent blue-600), themes, app shell, core components, axe AA clean |
| FND-09 | Continuous integration | done | done | done | — | erp-api#3/#4, erp-web#3/#5: CI + Dependabot; branch protection unavailable on the GitHub plan |

## Phase 1 — Platform core

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| IAM-01 | Login and sessions | in-progress | done | in-progress | [spec](../02-product/modules/identity-and-access.md#iam-01--login-and-sessions) | API erp-api#6; web login erp-web#6 |
| IAM-02 | Password reset and change | todo | todo | todo | — | |
| IAM-03 | Invitations | todo | todo | todo | — | |
| IAM-04 | Sessions and devices | todo | todo | todo | — | |
| IAM-05 | Roles and permissions | in-progress | done | in-progress | [spec](../02-product/modules/identity-and-access.md#iam-05--roles-and-permissions) | API erp-api#7, #10; web group admins erp-web#8, company access in progress |
| ORG-01 | Group profile and bootstrap | in-progress | done | in-progress | [spec](../02-product/modules/organization.md#org-01--group-profile-and-bootstrap) | API erp-api#8 (CLI bootstrap, seed); web erp-web#7 |
| ORG-02 | Company management | in-progress | done | in-progress | [spec](../02-product/modules/organization.md#org-02--company-management) | API erp-api#9; web in progress. Real company names still needed |
| ORG-03 | Tenant context | in-progress | done | in-progress | [spec](../02-product/modules/organization.md#org-03--tenant-context) | API erp-api#10; web in progress |
| ORG-04 | Work locations | spec | todo | todo | [spec](../02-product/modules/organization.md#org-04--work-locations) | |
| ORG-05 | Departments | spec | todo | todo | [spec](../02-product/modules/organization.md#org-05--departments) | |
| ORG-06 | Positions and job levels | spec | todo | todo | [spec](../02-product/modules/organization.md#org-06--positions-and-job-levels) | |
| ORG-07 | Company settings | spec | todo | todo | [spec](../02-product/modules/organization.md#org-07--company-settings) | |
| PPL-01 | Employee records | spec | todo | todo | [spec](../02-product/modules/people.md#ppl-01--employee-records) | |
| PPL-02 | Multi-company person | todo | todo | todo | — | |
| PPL-03 | Employee directory and profile | todo | todo | todo | — | |
| PPL-04 | Bulk employee import | todo | todo | todo | — | |
| PPL-05 | My profile and account settings | todo | todo | todo | — | |
| PLT-01 | Audit log | in-progress | done | in-progress | [spec](../02-product/modules/platform-services.md#plt-01--audit-log) | API erp-api#5, #11 (service, viewers); web viewer in progress |
| PLT-02 | File storage | todo | todo | — | — | |
| PLT-03 | Transactional email | todo | todo | — | — | Choose SMTP provider |
| OPS-01 | Staging environment | todo | todo | todo | — | Needs VPS and domain |

## Phase 2 — Attendance

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| ATT-01 | Holiday calendar | todo | todo | todo | — | |
| ATT-02 | Work schedules | todo | todo | todo | — | |
| ATT-03 | Attendance policy | todo | todo | todo | — | |
| ATT-04 | Clock in / clock out | todo | todo | todo | — | |
| ATT-05 | Reverse geocoding | todo | todo | — | — | Choose geocoding provider |
| ATT-06 | Offline clock queue | todo | todo | todo | — | |
| ATT-07 | Daily attendance computation | todo | todo | — | — | |
| ATT-08 | My attendance | todo | todo | todo | — | |
| ATT-09 | Team attendance | todo | todo | todo | — | |
| ATT-10 | Attendance reports | todo | todo | todo | — | |
| ATT-11 | Missing clock-out handling | todo | todo | todo | — | |
| OPS-02 | Production environment | todo | todo | todo | — | |
| OPS-03 | Backups and restore | todo | — | — | — | |

## Phase 3 — Leave and approvals

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| APR-01 | Approval engine | todo | todo | — | — | |
| APR-02 | Approvals inbox | todo | todo | todo | — | |
| LEV-01 | Leave types | todo | todo | todo | — | Verify statutory defaults with HR |
| LEV-02 | Leave policies | todo | todo | todo | — | |
| LEV-03 | Leave balance ledger | todo | todo | — | — | |
| LEV-04 | Leave request | todo | todo | todo | — | |
| LEV-05 | Leave request lifecycle | todo | todo | todo | — | |
| LEV-06 | My leave | todo | todo | todo | — | |
| LEV-07 | Team leave calendar | todo | todo | todo | — | |
| LEV-08 | HR leave administration | todo | todo | todo | — | |
| ATT-12 | Attendance correction request | todo | todo | todo | — | |
| ATT-13 | Leave and attendance integration | todo | todo | — | — | |
| PLT-04 | Notifications | todo | todo | todo | — | |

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
