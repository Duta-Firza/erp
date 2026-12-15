# Roadmap

Feature details are in the [feature catalog](../02-product/feature-catalog.md), and live status is in
[PROGRESS.md](../progress/PROGRESS.md). Durations are rough estimates for one developer working with AI
agents.

```
Phase 0 Foundation ─▶ Phase 1 Platform core ─▶ Phase 2 Attendance ─▶ Phase 3 Leave & approvals ─▶ Phase 4 Rollout
   1–2 wks               3–4 wks                 2–3 wks (+pilot)       3–4 wks                       1–2 wks
                                                                                       ─▶ Phase 5+ Business modules
```

## Phase 0 — Workspace and engineering foundation (~1–2 weeks)

**Goal:** a reproducible workspace with rules, docs, skeleton apps, a design foundation and CI, so
feature work can start safely.

Features: FND-01, FND-02, FND-03, FND-04, FND-05, FND-06, FND-07, FND-08, FND-09

**Exit criteria**
- `git clone --recurse-submodules` plus `scripts/bootstrap.sh` gets a fresh machine running both apps
  against local services.
- The app shell renders correctly at 360, 768 and 1280 px, and the overflow guard passes.
- CI is green in `erp-api` and `erp-web`, and the OpenAPI → client pipeline works end to end.

## Phase 1 — Platform core: identity, tenancy, organization (~3–4 weeks)

**Goal:** the group can set up companies, and companies can set up their structure and people.

Features: IAM-01, IAM-02, IAM-03, IAM-04, IAM-05, ORG-01, ORG-02, ORG-03, ORG-04, ORG-05, ORG-06,
ORG-07, PPL-01, PPL-02, PPL-03, PPL-04, PPL-05, PLT-01, PLT-02, PLT-03, OPS-01

Suggested order: FND done → ORG-03 (database context helpers) + PLT-01 (audit service) → IAM-05 →
ORG-01 → IAM-01 → ORG-02 → ORG-03 (guard, switcher, isolation suite) → ORG-04..07 → PPL-01 → PLT-02 →
PLT-03 → IAM-02 → IAM-03 → PPL-02..05 → IAM-04 → OPS-01. The audit log moves to the front because
every mutation must write an audit entry ([ADR 0009](../adr/0009-rls-session-contexts.md) defines the
database contexts it needs).

**Exit criteria**
- The super admin creates companies and assigns company admins.
- Company admins set up locations, departments and positions, then import and invite employees.
- A person employed by two companies logs in once and switches between them.
- Tenant-isolation tests pass for every tenant table, and staging is live.

## Phase 2 — Attendance (MVP priority 1) (~2–3 weeks, then pilot)

**Goal:** employees, including remote and field staff, clock in and out with GPS from their phones.
Managers and HR see the results.

Features: ATT-01, ATT-02, ATT-03, ATT-04, ATT-05, ATT-06, ATT-07, ATT-08, ATT-09, ATT-10, ATT-11,
OPS-02, OPS-03

**Exit criteria**
- One pilot company uses attendance in production for two weeks.
- No data-isolation or data-loss incidents, and a restore drill has been rehearsed.

## Phase 3 — Leave and approvals (MVP priority 2) (~3–4 weeks)

**Goal:** employees request leave, approvers decide from their phones, and balances stay correct. The
approval engine is reusable by future modules.

Features: APR-01, APR-02, LEV-01, LEV-02, LEV-03, LEV-04, LEV-05, LEV-06, LEV-07, LEV-08, ATT-12,
ATT-13, PLT-04

**Exit criteria**
- Attendance and leave are rolled out to all companies.
- Leave balances reconcile with the ledger for every employee.

## Phase 4 — Rollout and hardening (~1–2 weeks, can overlap with Phase 3)

Features: OPS-04, OPS-05, OPS-06, OPS-07, OPS-08 (the performance follow-up, added 2026-12-09)

**Exit criteria**
- Monitoring and alerting are live, admins use 2FA, and the user guides are published.

## Cross-cutting — Brand and experience (started 2026-12-08)

**Goal:** the platform feels friendly, modern and recognisable while staying professional. BILO, the
mascot and work buddy, appears where it helps, and the copy speaks like a helpful colleague.

Features: BRD-01, BRD-02, PLT-05 (global search, done 2026-12-10)

**Exit criteria**
- Every page-level empty, error, offline and no-access state, the auth pages and Home use BILO, and the
  brand guideline page exists.
- No formal "Anda" is left in the Indonesian UI, notifications or emails.

## Phase 5 — HR extended (specified 2026-12-15)

**Goal:** the HR work around attendance and leave runs in BILO too: overtime, reimbursements and
business trips go through the approval engine, HR keeps the personnel file and contracts, and the
company talks to its people through announcements, the org chart and onboarding checklists.

Features ([hr-extended.md](../02-product/modules/hr-extended.md)), built in four batches:
1. HRX-01 (overtime) and HRX-02 (reimbursements);
2. HRX-03 (employee documents) and HRX-04 (contracts);
3. HRX-05 (announcements) and HRX-06 (org chart);
4. HRX-07 (checklists) and HRX-08 (business trips).

**Exit criteria**
- An employee can request overtime, a reimbursement and a business trip from a phone, and each is
  decided in the approvals inbox.
- Finance can pay approved reimbursements and trip advances, and HR can export overtime and claims for
  payroll.
- HR is reminded before contracts, probations and documents expire.
- HR reviews the statutory defaults (PP 35/2021) before rollout.

## Phase 5+ — Core business modules

These epics are refined through discovery with each business line before they get feature IDs: ATX
(Attendance+ and native app), PAY (Payroll), FIN (Finance and accounting), PRC (Procurement and
assets), BIZ (Business-line operations), GRP (Group intelligence), INT (Integrations).
See the [feature catalog](../02-product/feature-catalog.md#phase-5--epics-to-be-refined-through-discovery).

HRX was broken down first (Phase 5 above). Recommended next: **ATX**, then **PAY**, which consumes
HRX's overtime and reimbursements.
