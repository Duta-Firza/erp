# Progress Board

Live status of every feature. Update it at the end of every session. Statuses:
`todo` · `spec` · `in-progress` · `review` · `done` · `deferred`
(see [workflow](../04-engineering/workflow.md)). The **API** and **Web** columns show the status per
submodule, or `—` when the submodule is not involved.

**Current phase:** Phase 0 — Workspace and engineering foundation
**Last updated:** 2026-12-01

## Summary

| Phase | Features | Done | State |
|---|---|---|---|
| 0 — Foundation | 9 | 4 | in progress |
| 1 — Platform core | 21 | 0 | not started |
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
| FND-05 | API skeleton | todo | todo | — | — | |
| FND-06 | Web skeleton | todo | — | todo | — | |
| FND-07 | API contract pipeline | todo | todo | todo | — | |
| FND-08 | Design foundation | todo | — | todo | — | Tone confirmed: formal "Anda", never "kamu" |
| FND-09 | Continuous integration | todo | todo | todo | — | |

## Phase 1 — Platform core

| ID | Feature | Status | API | Web | Spec | Notes |
|---|---|---|---|---|---|---|
| IAM-01 | Login and sessions | spec | todo | todo | [spec](../02-product/modules/identity-and-access.md#iam-01--login-and-sessions) | |
| IAM-02 | Password reset and change | todo | todo | todo | — | |
| IAM-03 | Invitations | todo | todo | todo | — | |
| IAM-04 | Sessions and devices | todo | todo | todo | — | |
| IAM-05 | Roles and permissions | spec | todo | todo | [spec](../02-product/modules/identity-and-access.md#iam-05--roles-and-permissions) | |
| ORG-01 | Group profile and bootstrap | spec | todo | todo | [spec](../02-product/modules/organization.md#org-01--group-profile-and-bootstrap) | |
| ORG-02 | Company management | spec | todo | todo | [spec](../02-product/modules/organization.md#org-02--company-management) | Confirm company codes and legal names |
| ORG-03 | Tenant context | spec | todo | todo | [spec](../02-product/modules/organization.md#org-03--tenant-context) | |
| ORG-04 | Work locations | todo | todo | todo | — | |
| ORG-05 | Departments | todo | todo | todo | — | |
| ORG-06 | Positions and job levels | todo | todo | todo | — | |
| ORG-07 | Company settings | todo | todo | todo | — | |
| PPL-01 | Employee records | todo | todo | todo | — | |
| PPL-02 | Multi-company person | todo | todo | todo | — | |
| PPL-03 | Employee directory and profile | todo | todo | todo | — | |
| PPL-04 | Bulk employee import | todo | todo | todo | — | |
| PPL-05 | My profile and account settings | todo | todo | todo | — | |
| PLT-01 | Audit log | spec | todo | todo | [spec](../02-product/modules/platform-services.md#plt-01--audit-log) | |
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
