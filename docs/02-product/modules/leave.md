# Leave

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

The leave module lets employees request time off from their phones, routes each request through the
approval engine, and keeps every balance as an append-only ledger. It owns:
- leave types and their policies, seeded per company from statutory templates (LEV-01, LEV-02);
- each company's leave settings: the leave year, the start date and the warnings (LEV-02);
- the balance ledger and the jobs that grant, accrue, carry over and expire leave (LEV-03);
- leave requests, their counted days and their lifecycle, including the cancellation of approved leave
  (LEV-04, LEV-05);
- the views for employees, managers and HR (LEV-06 to LEV-08).

- **Users:**
  - **Employees** see their balances, request leave and follow their requests.
  - **Managers** see who in their team is off, using the manager tree (PPL-01, PPL-03).
  - **Approvers** decide in the approvals inbox (APR-02). Who approves is the company's flow (APR-01).
  - **HR Admins and Company Admins** configure types and policies, manage balances, record leave for
    employees, and read reports.
- **Relations:**
  - Requests and balances belong to an **employee record** (PPL-01) in one company. Role-only members
    have no leave.
  - **Counting** uses the attendance resolvers: the schedule (ATT-02), the holiday calendar (ATT-01) and
    the employment dates, through the `WorkingCalendar` service defined in ATT-13
    ([attendance.md](attendance.md)).
  - **Approved leave** marks attendance days `on_leave` (ATT-13).
  - **Approvals** use the request types `leave_request` and `leave_cancellation`
    ([approvals.md](approvals.md)). The generic "Pengajuan" list and the inbox belong to APR-02. This
    module owns the forms, the detail pages and "Cuti saya".
  - **Attachments** use PLT-02, **notifications** PLT-04 and the **audit log** PLT-01
    ([platform-services.md](platform-services.md)).
- **Module boundaries** ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)):
  - leave depends on attendance, approvals, people, files and notifications, never the reverse;
  - attendance needs approved leave for its day computation, so it declares the read-only port
    `LeaveDays`, which leave implements (ATT-13);
  - attendance tells leave about calendar changes through the hook `WorkCalendarChanges` (ATT-13).
    People's `EmploymentChanges` and org's `CompanyLifecycle` work the same way;
  - leave registers two handlers with the `ApprovalHandlerRegistry` (LEV-05).
- **Privacy:** a leave type can reveal health information (sick, menstrual, maternity, miscarriage).
  - Attachments are readable only by the employee, the request's approvers and holders of
    `leave.record.read` (LEV-04).
  - Push and email never name the leave type or show balances (PLT-04).
  - Team views show type names to managers and HR only (LEV-07).
- Every mutation is audited (PLT-01). Tenant tables use the tenant context
  ([ADR 0009](../../adr/0009-rls-session-contexts.md)).

**Terms used in every feature:**
- **Leave year.** The 12 months a balance belongs to: the calendar year, or the year that starts on each
  anniversary of the join date (LEV-02). Ledger entries and counted days name their leave year by its
  first day, `period_start`.
- **Counted day.** A date that a request takes from the employee:
  - for `working_days` types, a date the employee is expected to work: a working day in their schedule
    (ATT-02), not an observed holiday (ATT-01), inside the employment;
  - for `calendar_days` types, every date inside the employment.
  
  A half day counts 0.5.
- **Tracked type.** A type with a balance (`tracks_balance`). Other types are limited by their rules
  only, such as a maximum per request.
- **Balance, pending, available.**
  - The **balance** of an employee, type and leave year is the sum of their ledger entries.
  - **Pending** is the counted days of their pending requests.
  - **Available** is the balance minus pending. When a request is checked, it also counts the grants
    still due before the requested days (LEV-04).
- **Eligibility date.** The join date plus the policy's eligibility months.
- **Today.** For an employee: the local date in their attendance timezone (attendance terms). For jobs:
  the company's local date.

### Legal basis (as of 2026-12-03)

**UU 27/2026 tentang Pelindungan Ketenagakerjaan** was promulgated and took effect on 28 October 2026
(Pasal 313).
- It revokes UU 13/2003 (Pasal 311 huruf a) and the labour provisions of UU 6/2023 that it replaces
  (Pasal 311 huruf b).
- Implementing regulations of the old laws, including PP 35/2021, stay in force where they do not
  conflict with it (Pasal 310). New implementing regulations are due within a year (Pasal 312).
- UU 4/2024 on Kesejahteraan Ibu dan Anak still governs maternity and spouse leave, and UU 27/2026
  repeats its rules.

The law is five weeks old. The article numbers below come from the published text and legal
summaries. HR and counsel must verify them before go-live (LEV-01, open question 1).

| Topic | Rule today | Before 28 October 2026 | Effect on the defaults |
|---|---|---|---|
| Annual leave | At least 12 working days after 12 months of continuous work, at full pay. The details are set in the employment agreement, company regulation or PKB (Pasal 118(5),(7), 123(1)) | The same 12 days (UU 13/2003 Pasal 79 as amended by UU 6/2023 Pasal 81 angka 25; PP 35/2021) | `ANNUAL`: 12 days after 12 months. The leave year, proration and carry-over are company choices (LEV-02) |
| Cuti bersama | Applying the government's collective leave does not reduce annual leave (Pasal 118(6)) | SE Menaker allowed deducting it from annual leave | No deduction. This closes the point that ATT-01 left to LEV-02: collective leave is a day off or a working day (ATT-01 observance), never a deduction |
| Long rest (istirahat panjang) | 30 calendar days after every 5 consecutive years of work, at full pay. Whoever takes it has no annual leave in that year (Pasal 118(2)(c),(3),(4)) | Only "certain companies" (UU 13/2003 Pasal 79(5) as amended; PP 35/2021 Pasal 35). MK 168/PUU-XXI/2023 struck the word "dapat" | `LONG_REST` is seeded active, not optional |
| Worship | The employer gives the opportunity for religious obligations, and the absence is paid (Pasal 119, 149(2)(e)) | UU 13/2003 Pasal 80, 93(2)(e) | `PILGRIMAGE`, with a company-set length |
| Menstrual | A woman in pain who tells the employer need not work for up to 2 days, paid (Pasal 120, 149(2)(b)) | UU 13/2003 Pasal 81 | `MENSTRUAL`: 2 days |
| Maternity | At least 3 months, plus up to 3 more with a doctor's letter for special conditions. Full pay for 4 months, 75 % for months 5 and 6 (Pasal 121(1)–(3), 123(2),(3); UU 4/2024 Pasal 4(3)(a), 5) | UU 13/2003 Pasal 82(1): 1.5 months before and 1.5 after the birth | `MATERNITY` and `MATERNITY_EXT` |
| Miscarriage | 1.5 months, or as a doctor, obstetrician or midwife states, at full pay (Pasal 121(4), 123(2); UU 4/2024 Pasal 4(3)(b)) | UU 13/2003 Pasal 82(2) | `MISCARRIAGE` |
| Spouse | 2 days at the birth, plus up to 3 more or as agreed. 2 days at a miscarriage (Pasal 124, 149(4); UU 4/2024 Pasal 6(2)) | UU 13/2003 Pasal 93(4)(e): 2 days | `PATERNITY` (5 days), `SPOUSE_MISCARRIAGE` (2 days) |
| Sickness | Paid: 100 % for months 1–4, 75 % for 5–8, 50 % for 9–12, then 25 %. Proof is set in the PK, PP or PKB (Pasal 149(2)(a),(3),(5)) | UU 13/2003 Pasal 93(2)(a),(3). Its elucidation required a doctor's statement | `SICK`, without a balance; a doctor's note from 2 days |
| Family events | Paid: own marriage 3 days; a child's marriage, circumcision or baptism 2; the death of a spouse, parent, parent-in-law, child or child-in-law 2; of a household member 1 (Pasal 149(2)(c),(4)) | UU 13/2003 Pasal 93(4) | `MARRIAGE`, `CHILD_MARRIAGE`, `CHILD_RITE`, `BEREAVEMENT`, `BEREAVEMENT_HOUSEHOLD` |
| Duty to the state | Paid (Pasal 149(2)(d)) | UU 13/2003 Pasal 93(2)(d) | `STATE_DUTY` |
| Unpaid leave | No work, no pay (Pasal 149(1)). Unpaid leave is company policy | — | `UNPAID` |
| End of employment | Unused, unexpired annual leave is part of the compensation of rights, uang penggantian hak (Pasal 232(4)(a) per secondary sources) | UU 13/2003 Pasal 156(4)(a) | LEV-08 reports the final balance |

Payroll (PAY, later) applies the pay percentages. This module records `paid` on each type for it.

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md).
- Every table below is a tenant table: `company_id`, forced RLS with `tenant_isolation`, and composite
  `(company_id, id)` foreign keys inside the company.
- Leave amounts are `numeric(6,2)` days. Requests use steps of 0.5. Monthly accruals may hold
  hundredths.
- Dates of leave are local calendar dates (`date`). They are never converted between timezones.

**`leave_settings`** (LEV-02): one row per company, created by migration for existing companies and
through `CompanyLifecycle` for new ones. `GET` falls back to the defaults if the row is missing.

| Column | Type | Default | Rules |
|---|---|---|---|
| `leave_year_basis` | `text` | `calendar` | `calendar` or `anniversary`. Locked once any ledger entry exists |
| `leave_start_date` | `date` | Migration date, or the company's local creation date | No grant, accrual or milestone dated earlier is generated. Opening balances are as of this date |
| `expiry_warning_days` | `int` | `30` | 0–90. 0 turns the warning off |
| `cancellation_window_days` | `int` | `30` | 0–90. How long after its end an approved leave can still be cancelled |
| timestamps, actors | | | |

**`leave_types`** (LEV-01)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `code` | `text` | 1–30 chars, `A–Z`, `0–9` and `_`. Unique per company. 30, not 20, because the template code `BEREAVEMENT_HOUSEHOLD` has 21 |
| `name` | `text` | 2–80 chars. Company data, shown as entered in both languages |
| `category` | `text` | `annual`, `sick`, `menstrual`, `maternity`, `miscarriage`, `paternity`, `special`, `long_rest`, `religious`, `unpaid`, `other`. Groups the type picker and reports |
| `description` | `text` null | At most 500 chars. Shown under the type in the request form |
| `color` | `text` | A palette token: `blue`, `green`, `amber`, `red`, `purple`, `teal`, `pink`, `gray` |
| `paid` | `boolean` | Informational, for payroll |
| `template_code` | `text` null | The code template it came from, null for a custom type |
| `reviewed_at`, `reviewed_by` | `timestamptz`, `uuid` null | Set when HR confirms the values (LEV-01) |
| `sort_order` | `int` | |
| `archived_at` | `timestamptz` null | |
| timestamps, actors | | |

**`leave_policies`** (LEV-02): one row per type, unique on `(company_id, leave_type_id)`. Columns and
defaults are in LEV-02.

**`leave_requests`** (LEV-04, LEV-05)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id`, `leave_type_id` | `uuid` | |
| `start_date`, `end_date` | `date` | `end_date >= start_date` |
| `half_day_part` | `text` null | `first_half` or `second_half`. Only when `start_date = end_date` |
| `days_count` | `numeric(6,2)` | The sum of the request's active counted days. Updated by recounts and freed days (LEV-05) |
| `reason` | `text` | 3–500 chars |
| `attachment_file_id` | `uuid` null | A `files` row with the purpose `request_attachment` |
| `handover_employee_id` | `uuid` null | An active employee of the company, not the requester |
| `status` | `text` | `pending`, `approved`, `rejected`, `cancelled` |
| `origin` | `text` | `self` (through approval) or `hr` (recorded by HR, LEV-08) |
| `approval_instance_id` | `uuid` null | Composite foreign key into `approval_instances`. Null for `origin = hr` |
| `decided_at`, `decision_note` | `timestamptz`, `text` null | The decision time, and a copy of the rejection reason |
| `cancelled_at`, `cancel_kind`, `cancel_reason` | `timestamptz`, `text`, `text` null | `cancel_kind`: `withdrawn`, `cancellation_approved`, `hr`, `employment_ended`, `no_days_left` (LEV-05) |
| `idempotency_key`, `request_hash` | `text`, `bytea` | Unique on `(company_id, employee_id, idempotency_key)` |
| timestamps, actors | | |

Indexes: `(company_id, employee_id, start_date)`, `(company_id, status, start_date)`,
`(company_id, leave_type_id, start_date)`.

**`leave_request_days`** (LEV-04): one row per counted day of a request.

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `leave_request_id`, `employee_id` | `uuid` | |
| `date` | `date` | |
| `portion` | `text` | `full`, `first_half`, `second_half` |
| `amount` | `numeric(3,1)` | 1 or 0.5 |
| `period_start` | `date` | The leave year of the date |
| `active` | `boolean` | True while the request is pending or approved and the day has not been freed |
| `freed_reason` | `text` null | `recount` or `employment_ended`, for a day freed while the request stays |

- **No overlaps:** an exclusion constraint (the `btree_gist` extension from ATT-02) on
  `(company_id =, employee_id =, date =, slot &&) WHERE active`. `slot` is a generated `int4range`:
  `[0,2)` for `full`, `[0,1)` for `first_half`, `[1,2)` for `second_half`. A morning and an afternoon
  can be two requests. A full day overlaps both.
- Indexes: `(company_id, date) WHERE active`, for the calendar and ATT-13, and
  `(company_id, leave_request_id)`.

**`leave_cancellations`** (LEV-05): a request to cancel an approved leave.
- Columns:
  - `id`, `company_id`, `leave_request_id`, `employee_id`;
  - `reason` (5–500 chars);
  - `status`: `pending`, `approved`, `rejected`, `cancelled`;
  - `approval_instance_id`;
  - `decided_at`, `decision_note`;
  - timestamps and actors.
- A partial unique index on `(company_id, leave_request_id) WHERE status = 'pending'`.

**`leave_ledger`** (LEV-03, append-only)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id`, `leave_type_id` | `uuid` | The type tracks a balance |
| `period_start`, `period_end` | `date` | The leave year the entry belongs to |
| `entry_type` | `text` | `grant`, `accrual`, `usage`, `adjustment`, `carry_over`, `expiry`, `reversal` |
| `days` | `numeric(6,2)` | Signed and never 0. `CHECK`: `grant`, `accrual` and `reversal` > 0; `usage` and `expiry` < 0; `adjustment` and `carry_over` either sign |
| `effective_date` | `date` | When it takes effect: the grant date, the leave day, the expiry date |
| `expires_on` | `date` null | Only on a `carry_over` with `days > 0`: the last day the carried days can be used |
| `reason_code` | `text` null | `adjustment`: `opening_balance`, `correction`, `extra_grant`, `payout`, `other`. `usage` and `reversal`: `approval`, `cancellation`, `recount`, `employment_ended`, `hr` |
| `note` | `text` null | 10–500 chars, required for `adjustment` |
| `leave_request_id`, `leave_cancellation_id`, `bulk_grant_id`, `balance_import_id` | `uuid` null | What caused the entry |
| `idempotency_key` | `text` | Unique on `(company_id, idempotency_key)`. Jobs and handlers derive it, so a rerun writes nothing (LEV-03) |
| `created_by` | `uuid` null | Null for jobs |
| `created_at` | `timestamptz` | |

- **Grants:** `erp_app` has only `SELECT` and `INSERT` on `leave_ledger`. A wrong entry is fixed by a
  new entry, never by an edit.
- Indexes: `(company_id, employee_id, leave_type_id, period_start)`, `(company_id, leave_request_id)`,
  `(company_id, effective_date)`.
- **Balances are never stored.** They are summed from the ledger on read, so "the balance is the sum"
  holds by construction (LEV-03).

**`leave_bulk_grants`** (LEV-08):
- `id`, `company_id`, `leave_type_id`, `period_start`;
- `mode`: `policy` or `fixed`;
- `days` (null for `policy`), `note`, `employee_count`;
- `idempotency_key`, `created_by`, `created_at`.

**`leave_balance_imports`** and **`leave_balance_import_rows`** (LEV-08) follow the PPL-04 import
tables ([people.md](people.md)): the same statuses, counts, `file_id`, row `data` and `errors` as
`jsonb`, and cleanup after 30 days. A partial unique index allows one `validating` or `importing`
import per company.

**`leave_reconciliation_runs`** (LEV-03):
- `id`, `company_id`, `trigger` (`schedule` or `manual`), `status`;
- `started_at`, `finished_at`, `checked_count`, `issue_count`;
- `issues` (`jsonb`, at most 500 entries of `{ code, employeeId, leaveTypeId, periodStart, detail }`);
- `created_by`.

Runs older than 90 days are deleted.

**Compared with the sketch in [data-model.md](../../01-architecture/data-model.md):**
- `leave_types` has no group template rows (`company_id` is never null). The templates live in code and
  are copied into each company (LEV-01, open question 2). This also changes the "leave type templates"
  row of the [multi-tenancy](../../01-architecture/multi-tenancy.md) classification.
- Policy fields such as `entitlement_days` and `accrual_method` live on `leave_policies`, with more
  fields than the sketch (LEV-02).
- `leave_ledger.period` becomes `period_start` and `period_end`, and `reference` becomes explicit
  foreign keys.
- New tables: `leave_settings`, `leave_request_days`, `leave_cancellations`, `leave_bulk_grants`, the
  import tables and `leave_reconciliation_runs`.

---

## LEV-01 — Leave types

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an HR Admin, I want my company to start with the leave types that Indonesian law requires, already
  set up, so that we can go live quickly.
- As an HR Admin, I want to edit, add, archive and restore leave types, so that they match our company
  regulation (peraturan perusahaan) or collective agreement (PKB).
- As an HR Admin, I want to see which seeded values nobody has checked yet, so that nothing unverified
  goes live.
- As an employee, I want each type to explain itself in the request form, so that I pick the right one.

### Acceptance criteria
- [ ] Given an existing company (by migration) or a new company (through `CompanyLifecycle`), then it
      gets, in one transaction:
  - one leave type and one policy per template in the table below;
  - its `leave_settings` row (LEV-02).
  
  Each type is audited as `leave_type` · `create` with `metadata.templateCode`, with the system as the
  actor for the migration. Running the backfill twice creates nothing new.
- [ ] Given a seeded type, then `reviewed_at` is null:
  - the type shows a "Belum diverifikasi" badge;
  - the settings page shows the banner "Nilai bawaan perlu diverifikasi HR sebelum dipakai" with the
    number of active types still unreviewed.
  
  "Tandai sudah diverifikasi" sets `reviewed_at` and `reviewed_by` and is audited. Editing a type does
  not mark it reviewed.
- [ ] Given an admin, when they create a custom type with a code, name, category, color, `paid` and an
      optional policy, then it is created with the LEV-02 defaults for every policy field not sent.
  - A code already used in the company returns `422` `LEAVE_TYPE_CODE_TAKEN`.
- [ ] Given "Tambah dari template", then the templates whose `template_code` the company does not have
      are offered. Picking one creates the type and policy from the template. A template whose type is
      archived points to "Pulihkan" instead.
- [ ] Given an archived type, then:
  - it disappears from the request form, and accruals and grants for it stop;
  - its pending requests continue, and its approved requests and ledger stay;
  - its balances remain in the history views.
  
  "Pulihkan" brings it back. Archiving or restoring is audited. Archiving an archived type returns
  `409` `LEAVE_TYPE_ALREADY_ARCHIVED`, and restoring an active one `409` `LEAVE_TYPE_NOT_ARCHIVED`.
- [ ] Given a type with pending requests, then archiving asks for confirmation and shows their count.
- [ ] Given `GET /leave-types`, then each type comes with its policy summary, `reviewed`, and the counts
      of pending requests and employees with a balance.
- [ ] Given company A, then company B's types and policies are invisible and unmodifiable (isolation
      suite).
- [ ] At 360 px the type list renders as cards and the form is full screen, with no horizontal scroll.

**Seed templates** (every value is a default that HR verifies, see the open questions):

| Code | Name | Category | Paid | Counting | Balance | Per request / period | Half day | Notice / backdate (days) | Attachment | Who | Legal basis (UU 27/2026 unless stated) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `ANNUAL` | Cuti tahunan | annual | yes | working days | 12 days a leave year, granted upfront, the first grant prorated; carry-over up to 6 days, expiring after 6 months; no negative balance | — | yes | 3 / 0 | none | permanent, contract, probation; after 12 months | Pasal 118(5),(6),(7), 123(1). Before: UU 13/2003 Pasal 79 as amended by UU 6/2023 Pasal 81 angka 25; PP 35/2021 |
| `SICK` | Sakit | sick | yes | working days | none | — | yes | 0 / 14 | optional; required from 2 days (doctor's note) | all | Pasal 149(2)(a),(3),(5). Before: UU 13/2003 Pasal 93(2)(a),(3) and its elucidation |
| `MENSTRUAL` | Cuti haid | menstrual | yes | working days | none | 2 per request, 2 per month | no | 0 / 3 | none (notice is enough) | female | Pasal 120, 149(2)(b). Before: UU 13/2003 Pasal 81 |
| `MATERNITY` | Cuti melahirkan | maternity | yes | calendar days | none | 92 (3 months) | no | 0 / 7 | required (doctor's or midwife's letter with the expected date) | female | Pasal 121(1),(2), 123(2); UU 4/2024 Pasal 4(3)(a). Before: UU 13/2003 Pasal 82(1) |
| `MATERNITY_EXT` | Perpanjangan cuti melahirkan | maternity | yes (month 4 full, months 5–6 at 75 %) | calendar days | none | 92 (3 months) | no | 0 / 7 | required (doctor's letter on the special condition) | female | Pasal 121(2),(3), 123(3); UU 4/2024 Pasal 4(3)(a), 5 |
| `MISCARRIAGE` | Istirahat keguguran | miscarriage | yes | calendar days | none | — (1.5 months, or as the letter states) | no | 0 / 14 | required | female | Pasal 121(4), 123(2); UU 4/2024 Pasal 4(3)(b). Before: UU 13/2003 Pasal 82(2) |
| `PATERNITY` | Pendampingan istri melahirkan | paternity | yes (days 3–5 to verify) | working days | none | 5 | no | 0 / 7 | optional | male | Pasal 124(1), 149(2)(c),(4); UU 4/2024 Pasal 6(2)(a). Before: UU 13/2003 Pasal 93(4)(e) |
| `SPOUSE_MISCARRIAGE` | Pendampingan istri keguguran | paternity | yes | working days | none | 2 | no | 0 / 7 | optional | male | Pasal 124(2), 149(4); UU 4/2024 Pasal 6(2)(b) |
| `MARRIAGE` | Menikah | special | yes | working days | none | 3 | no | 7 / 0 | optional | all | Pasal 149(2)(c),(4). Before: UU 13/2003 Pasal 93(4)(a) |
| `CHILD_MARRIAGE` | Menikahkan anak | special | yes | working days | none | 2 | no | 7 / 0 | optional | all | Pasal 149(4). Before: UU 13/2003 Pasal 93(4)(b) |
| `CHILD_RITE` | Khitanan atau baptis anak | special | yes | working days | none | 2 | no | 3 / 0 (LEV-02 refuses notice and backdating together) | optional | all | Pasal 149(4). Before: UU 13/2003 Pasal 93(4)(c),(d) |
| `BEREAVEMENT` | Duka: suami/istri, orang tua, mertua, anak atau menantu | special | yes | working days | none | 2 | no | 0 / 7 | optional | all | Pasal 149(4). Before: UU 13/2003 Pasal 93(4)(f) |
| `BEREAVEMENT_HOUSEHOLD` | Duka: anggota keluarga serumah | special | yes | working days | none | 1 | no | 0 / 7 | optional | all | Pasal 149(4). Before: UU 13/2003 Pasal 93(4)(g) |
| `LONG_REST` | Istirahat panjang | long_rest | yes | calendar days | 30 days at every 5 years of service (milestone); carry-over without a limit, expiring after 12 months | 30 | no | 30 / 0 | none | permanent, contract, probation | Pasal 118(2)(c),(3),(4). Before: optional, UU 13/2003 Pasal 79(5) as amended; PP 35/2021 Pasal 35; MK 168/PUU-XXI/2023 |
| `PILGRIMAGE` | Ibadah haji | religious | yes | calendar days | none | 50; 50 per employment | no | 30 / 0 | required (departure schedule) | all | Pasal 119, 149(2)(e). Length is company policy |
| `STATE_DUTY` | Kewajiban terhadap negara | other | yes | working days | none | — | yes | 0 / 7 | required (summons or letter) | all | Pasal 149(2)(d). Before: UU 13/2003 Pasal 93(2)(d) |
| `UNPAID` | Cuti di luar tanggungan | unpaid | no | working days | none | — | yes | 7 / 0 | optional | permanent, contract, probation | Company policy. Pasal 149(1): no work, no pay |

Colors: `ANNUAL` blue; `SICK` red; `MENSTRUAL`, `MATERNITY`, `MATERNITY_EXT` and `MISCARRIAGE` pink;
`PATERNITY`, `SPOUSE_MISCARRIAGE` and the special types purple; `LONG_REST` teal; `PILGRIMAGE` green;
`STATE_DUTY` amber; `UNPAID` gray. Every template allows self-service. A type's description repeats its
legal basis in plain Indonesian, for example "Sesuai UU 27/2026 Pasal 149: menikah, dibayar 3 hari."

### Business rules and edge cases
- **Templates live in code** (`leave-type-templates.ts`). Each carries its fields, policy, description
  and legal basis, and is reviewed in pull requests.
  - A template changed later is never pushed to companies' copies. The release note tells HR, who edit
    their types.
  - A unit test checks that every template passes the LEV-02 validation.
- **Names are company data.** They are shown as entered in both languages. Only the category, the rule
  summaries and the system texts go through i18n.
- **Gender** (`eligibleGender`, LEV-02): the person record has no gender yet. Until PPL adds one (open
  question 3), every employee sees every type, and types for one gender carry the hint "Khusus pegawai
  perempuan" or "Khusus pegawai laki-laki". The approver checks.
- **Codes** are stable keys for the opening-balance import (LEV-08). Changing a code is allowed and
  audited. The import then expects the new code.
- **Nothing is deleted.** A type with requests or ledger entries can only be archived. A type with
  neither can also only be archived, so history and audit stay simple.
- **Order:** types are grouped by category in the order of the table above, then by `sort_order`. HR
  moves types up and down within a category.
- **Maternity of 3 months** is set as 92 calendar days, enough for any three calendar months. HR records
  an exact end date in the request.
- **Long rest and annual leave** in the same leave year (Pasal 118(4)): the system does not take the
  annual leave away. A long-rest request shows the approver "Pegawai ini sudah memakai N hari cuti
  tahunan tahun ini", and HR adjusts if the company applies the rule (open question 4).

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| List and view types, policies and templates | `leave.type.read` (new; `company_admin`, `hr_admin`) | company |
| Create, edit, archive, restore and mark reviewed; edit policies and leave settings (LEV-02) | `leave.type.manage` (new; `company_admin`, `hr_admin`) | company |
| See the types they can request | authenticated employee (`/me/leave/types`, LEV-04) | self |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/leave-types` | `?includeArchived=` → types with `policy`, `reviewed`, `pendingRequestCount`, `balanceHolderCount` |
| POST | `/api/v1/leave-types` | `{ templateCode }`, or `{ code, name, category, description?, color, paid, policy? }` → `201` the type with its policy |
| GET | `/api/v1/leave-types/{id}` | The type with its policy and `templateCode` |
| PATCH | `/api/v1/leave-types/{id}` | `{ code?, name?, category?, description?, color?, paid?, sortOrder? }` |
| POST | `/api/v1/leave-types/{id}/archive`, `/restore`, `/mark-reviewed` | Lifecycle → the type |
| GET | `/api/v1/leave-type-templates` | Templates not yet in the company: `[{ templateCode, name, category, summary, archivedTypeId? }]` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Cuti (`/$company/settings/leave`, Administrasi) | The review banner; a "Pengaturan umum" card (leave year, start date) opening the LEV-02 form; type cards grouped by category: color dot, name, code, a rule line ("12 hari/tahun · setelah 12 bulan"), badges "Belum diverifikasi", "Tidak berbayar", "Diarsipkan"; sticky "Tambah jenis cuti" opening a sheet with "Dari template" and "Buat baru" | List/detail split | Table (name, category, rule line, reviewed, status) with a side panel |
| Jenis cuti (`/$company/settings/leave/$leaveTypeId`) | Full-screen form: "Jenis" (name, code, category, color chips, paid switch, description), then the LEV-02 policy sections; "Tandai sudah diverifikasi" under the banner; archive and restore in the overflow menu; sticky "Simpan" | Detail pane | Side panel, or a page when opened by URL |
| Dari template | Bottom sheet listing the missing templates with their rule line | Dialog | Dialog |

### Notifications and jobs
- None.

### Audit
- `leave_type` · `create` (with `templateCode` when seeded), `update` (diff), `archive`, `restore`,
  `review`.

### Tests
- Unit: every template passes the policy validation and has a legal basis and a description; the
  category order.
- Integration:
  - the backfill seeds every existing company once, and a new company gets its types and settings in
    the company's transaction;
  - the code is unique per company;
  - archiving hides the type from `/me/leave/types` and stops the tick, while pending requests can
    still be approved;
  - tenant isolation for both tables.
- HTTP: the permission matrix; the error codes.
- E2E: `df18.admin` reviews `ANNUAL` in DF, changes its carry-over, adds `PILGRIMAGE` back from a
  template after archiving it; responsive checks.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #49, together with LEV-02 (migrations `0047` and `0048`).
  - **Codes** may have up to 30 characters, not 20, because the template code
    `BEREAVEMENT_HOUSEHOLD` has 21.
  - **The backfill** runs in the RLS migration:
    - every existing company gets its settings row, with the migration date in its timezone as the start
      date;
    - every existing company gets one type and policy per template, audited as `leave_type · create`
      with `templateCode` and the system as the actor;
    - running it again creates nothing. A test runs the block twice and compares every value with the
      templates in code.
  - **New companies** get the same through `CompanyLifecycle` (`LeaveSetupService`), in their creation
    transaction.
  - **Usage counts and locks** (`pendingRequestCount`, `balanceHolderCount`, `basisLocked`,
    `startDateLocked`) come from the `LeaveFacts` port. The ledger (LEV-03) and requests (LEV-04) fill it
    in.
- **Web:** built in erp-web #44.
  - **The page title and nav label** are "Pengaturan cuti", so the sidebar never shows two "Cuti"
    entries.
  - **Type pages** are full pages at every width, with no list/detail split.
  - **Hidden fields:** policy fields that do not apply are hidden, so a policy cannot become
    inconsistent.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Statutory values.** Are the seed values right for each company? UU 27/2026 is five weeks old and
   its implementing regulations are pending. Proposed: seed the table above, with each type marked
   "Belum diverifikasi" until HR (and counsel, for the law) confirms it in the app.
2. **Where templates live.** Proposed: in code, copied into each company, with no group rows. The
   alternative is group-managed templates in a mixed table with a Group Super Admin screen, which
   costs more and still needs a per-company copy.
3. **Gender.** Add an optional gender to the person (PPL) so that `eligibleGender` is enforced?
   Proposed: yes, as a PPL follow-up in Phase 3. Until then every type is shown with a hint.
4. **Long rest.** Seed it active as UU 27/2026 Pasal 118(2)(c) reads, rather than as an optional type?
   And should the system remove the year's annual leave when someone takes it (Pasal 118(4))?
   Proposed: seed it active; warn the approver only, and let HR adjust.
5. **Spouse leave.** Are days 3–5 of `PATERNITY` paid? Proposed: one type of up to 5 days marked paid,
   for HR to confirm.
6. **Company-policy types.** Proposed defaults: `UNPAID` with no maximum and 7 days' notice;
   `PILGRIMAGE` once per employment, up to 50 days, with 30 days' notice.
7. **Interns and freelancers.** Proposed: they get the statutory event types; `ANNUAL`, `LONG_REST`
   and `UNPAID` exclude them.

---

## LEV-02 — Leave policies

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an HR Admin, I want to set each type's entitlement, eligibility, accrual, carry-over and request
  rules, so that the system applies our company regulation.
- As an HR Admin, I want to choose whether the leave year is the calendar year or the join anniversary,
  so that balances follow how we already count.
- As an employee, I want the form to tell me the rules before I submit, so that I am not rejected for a
  technicality.

### Acceptance criteria
- [ ] Given a type, then its policy has the fields below. A custom type starts with these defaults.

  | Field | Default | Range | Meaning |
  |---|---|---|---|
  | `counting` | `working_days` | `working_days`, `calendar_days` | Which dates a request takes (module terms) |
  | `tracksBalance` | `false` | — | The type has a ledger balance (LEV-03) |
  | `accrualMethod` | `none` | `upfront`, `monthly`, `milestone`, `none` | How the balance is granted. Anything but `none` needs `tracksBalance` |
  | `entitlementDays` | `null` | 0.5–365 | Days a leave year (`upfront`, `monthly`) or per milestone. Required unless `none` |
  | `eligibilityMonths` | `0` | 0–120 | Months of service before the first grant, and before an untracked type can be used |
  | `milestoneYears` | `null` | 1–20 | `milestone` only: grant at every N years of service |
  | `firstYearProration` | `true` | — | `upfront` with the calendar year only: prorate the first grant |
  | `carryOverMaxDays` | `0` | 0–365, or `null` for no limit | Days moved into the next leave year (LEV-03) |
  | `carryOverExpiryMonths` | `null` | 1–24, or `null` for never | When carried days expire, counted from the start of the new leave year |
  | `negativeLimitDays` | `0` | 0–30 | How far below zero a request may take the balance |
  | `allowHalfDay` | `false` | — | Single-day requests may be a morning or an afternoon |
  | `minNoticeDays` | `0` | 0–90 | A future start must be at least this many calendar days after today |
  | `maxBackdateDays` | `0` | 0–60 | A past start may be at most this many calendar days before today |
  | `maxDaysPerRequest` | `null` | 0.5–366 | The most counted days in one request |
  | `periodLimitDays`, `periodLimitUnit` | `null` | 0.5–366; `month`, `leave_year`, `employment` | The most counted days of pending and approved requests in one calendar month, leave year or employment |
  | `attachmentMode` | `optional` | `none`, `optional`, `required` | Whether an attachment can or must be added |
  | `attachmentRequiredFromDays` | `null` | 1–366 | With `optional`: required when the request counts at least this many days |
  | `eligibleEmploymentTypes` | all five | non-empty subset | The employment types (PPL-01) that may use the type |
  | `eligibleGender` | `any` | `any`, `female`, `male` | Enforced once the person has a gender (LEV-01) |
  | `selfService` | `true` | — | Employees may request it. When off, only HR records it (LEV-08) |

- [ ] Given an inconsistent policy, then `422` `VALIDATION_FAILED` with one `errors[]` entry per field:
  - `entitlement_required` (an accrual method without days);
  - `balance_required` (an accrual, carry-over or negative limit without `tracksBalance`);
  - `milestone_required` (`milestone` without `milestoneYears`);
  - `period_limit_incomplete` (only one of the two period-limit fields);
  - `notice_and_backdate` (both `minNoticeDays` and `maxBackdateDays` above 0);
  - `attachment_threshold_mode` (a threshold without `optional`).
- [ ] Given a type with ledger entries, when `tracksBalance` is turned off, then `409`
      `LEAVE_TYPE_IN_USE`.
- [ ] Given a policy change, then it is saved, audited with a diff, and applies:
  - to requests submitted afterwards;
  - to grants, accruals, carry-over and expiry from the next job run (LEV-03).
  
  Ledger entries already written never change. A pending request keeps its counted days, and only its
  balance and overlaps are checked again when it is approved (LEV-05).
- [ ] Given `GET /leave-settings` and `PATCH /leave-settings`, then admins read and change the fields of
      `leave_settings`. Each change is audited with a diff.
  - Changing `leaveYearBasis` once any ledger entry exists returns `409` `LEAVE_YEAR_BASIS_LOCKED`.
  - Changing `leaveStartDate` once any grant, accrual or opening balance exists returns `409`
    `LEAVE_START_DATE_LOCKED`. A start date more than a year in the past or future returns `422`
    `LEAVE_START_DATE_INVALID`.
- [ ] Given the settings page, then it states "Cuti bersama tidak memotong cuti tahunan (UU 27/2026
      Pasal 118 ayat 6)" and links to "Hari libur" (ATT-01). There is no deduction setting.
- [ ] Given an employee, then the rules they need come with `/me/leave/types` (LEV-04), so they need no
      policy permission.

### Business rules and edge cases
- **Leave year:**
  - `calendar`: 1 January to 31 December.
  - `anniversary`: from each anniversary of the employment's join date. An employment that started on
    29 February has its anniversary on 28 February in other years.
  - The basis is a company setting, so every type and person in the company uses the same one.
  - A rehire is a new employment (PPL-01), with its own join date and leave years.
- **Eligibility date:** the join date plus `eligibilityMonths`, clamped to the month's last day (join
  31 August plus 6 months is 28 or 29 February).
- **First grant with the calendar year** (`upfront`, `firstYearProration` on):
  - on the eligibility date, the grant is `entitlement × days from the eligibility date to 31 December
    (inclusive) / days in that year`, rounded **up** to the next half day;
  - example: join 1 April 2026, eligible 1 April 2027: 275/365 × 12 = 9.04, so 9.5 days on 1 April
    2027, then 12 days on 1 January 2028;
  - with proration off, the full entitlement is granted on the eligibility date.
  
  With the anniversary basis the first grant is the full entitlement on the first anniversary that is
  on or after the eligibility date.
- **Monthly accrual:**
  - the credit is made on the first day of each month of the leave year (the monthly anniversary with
    the anniversary basis), from the month of the eligibility date, which is credited on that date;
  - the total after k months of a leave year is `round(entitlement × k / 12, 2)`, and each entry is the
    difference, so twelve credits always add up to the entitlement.
- **Milestone:** `entitlementDays` is granted on the join date plus N, 2N, 3N… years of service. With
  `LONG_REST` that is 30 days at 5, 10 and 15 years.
- **Carry-over, expiry and negative balances** work as in LEV-03.
- **Half days** apply to single-day requests on a counted day (LEV-04).
- **Notice and backdating** compare the start date with the employee's today. A type has one of the two
  rules or neither: planned events get notice, sudden ones get backdating.
- **The period limit** counts the active days of pending and approved requests of that type: by
  calendar month of each date (`month`), by leave year, or over the employment.
- **Eligibility** uses the employment type at the time of the request. A change of employment type
  later does not touch earlier requests or grants.
- **HR recording** (LEV-08) skips the notice, backdating and attachment rules. It keeps eligibility,
  overlaps, the maximum per request, the period limit and the balance.
- **No cuti bersama deduction** (UU 27/2026 Pasal 118(6)). A company that does not give a collective
  leave day turns its observance off in ATT-01. The day is then a working day, and employees use annual
  leave for it as for any working day.
- **Per-job-level or per-tenure entitlements** are not in the MVP. One policy per type; HR uses
  adjustments for exceptions (open question 9). The separate `leave_policies` table leaves room to add
  criteria later.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read policies and leave settings | `leave.type.read` | company |
| Edit policies and leave settings | `leave.type.manage` | company |
| Read the rules of requestable types | authenticated employee (`/me/leave/types`) | self |

### API
| Method | Path | Purpose |
|---|---|---|
| PATCH | `/api/v1/leave-types/{id}/policy` | Any policy field → the type with its policy |
| GET | `/api/v1/leave-settings` | `{ leaveYearBasis, leaveStartDate, expiryWarningDays, cancellationWindowDays, basisLocked, startDateLocked, updatedAt }` |
| PATCH | `/api/v1/leave-settings` | Any of the four fields |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Policy sections of the type form (LEV-01) | "Saldo" (track balance, accrual method, days, eligibility months, milestone years, proration), "Sisa cuti" (carry-over limit with a "Tanpa batas" switch, expiry with a "Tidak kedaluwarsa" switch), "Pengajuan" (counting, half day, notice or backdating, maximum per request, period limit, negative limit), "Lampiran" (mode and threshold), "Yang berhak" (employment-type chips, gender, self-service); help text under each field; hidden fields when they do not apply | Same | Same, in the side panel or page |
| Pengaturan umum (`/$company/settings/leave/general`) | Form: leave year as a SegmentedControl ("Tahun kalender", "Ulang tahun kerja") with the lock note; "Mulai pakai cuti" date; expiry warning days; cancellation window; the cuti bersama notice with its link; sticky "Simpan" | Same | Settings layout |

Example help text: "Sisa cuti tahun ini yang melebihi batas akan hangus pada awal tahun cuti berikutnya."

### Notifications and jobs
- None. LEV-03 jobs read the policies at each run.

### Audit
- `leave_policy` · `update` (diff).
- `leave_settings` · `create` (by migration or `CompanyLifecycle`) and `update` (diff).

### Tests
- Unit:
  - the validation matrix, one case per error code;
  - the leave year of a date for both bases, including 29 February;
  - the eligibility date with month-end clamping;
  - proration and its rounding, with the 2026 and 2027 examples;
  - the cumulative monthly accrual for 12, 14 and 15 days;
  - milestone dates.
- Integration: the basis and start-date locks; the settings row for existing and new companies;
  tenant isolation.
- HTTP: the permission matrix.
- E2E: an HR Admin switches `SICK` to require a note from 3 days and sees the rule line change;
  responsive checks.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #49, with LEV-01.
  - **`CHILD_RITE`** gets 3 days of notice and no backdating. The table said 3 / 3, but LEV-02 refuses
    both on one type (`notice_and_backdate`), and every template must pass that validation.
  - **Policy validation codes** (`VALIDATION_FAILED`):
    - `entitlement_required`, `balance_required`, `milestone_required`;
    - `period_limit_incomplete`, `notice_and_backdate`, `attachment_threshold_mode`.
- **Web:** built in erp-web #44, with LEV-01.
  - **Form sections:** the policy form has "Saldo", "Sisa cuti", "Pengajuan", "Lampiran" and "Yang
    berhak".
  - **Errors:** the API's policy errors show under their field.
  - **Locks:** the general settings lock the leave year once balances exist, and the start date once
    grants exist.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Leave year.** Proposed: the calendar year, for every company, with the anniversary as an option.
2. **First year.** Proposed: a prorated grant on the eligibility date, rounded up to the half day.
3. **Accrual of annual leave.** Proposed: upfront once a leave year, rather than monthly.
4. **Carry-over.** Proposed: at most 6 days, expiring 6 months into the new leave year.
5. **Negative balance.** Proposed: not allowed (0). Companies may allow up to N days.
6. **Notice for annual leave.** Proposed: 3 calendar days and no backdating. Urgent same-day leave is
   recorded by HR (LEV-08).
7. **Sick leave.** Proposed: a doctor's note from 2 days, and requests up to 14 days after the fact.
8. **Locking the leave-year basis** once balances exist. Proposed: yes. A switch later would be a
   one-off migration with HR.
9. **Different entitlements** by job level, employment type or tenure. Proposed: not in the MVP; HR
   adjusts.
10. **Cuti bersama.** Confirm that no deduction setting exists, as UU 27/2026 Pasal 118(6) reads.
    Proposed: yes.

---

## LEV-03 — Leave balance ledger

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an HR Admin, I want every change to a balance recorded with its cause, so that I can explain any
  balance to an employee.
- As an employee, I want my entitlement to appear by itself on time, so that I do not have to ask HR.
- As the owner, I want every balance to reconcile with the ledger, so that Phase 3 can close (an exit
  criterion in the [roadmap](../../roadmap/ROADMAP.md)).

### Acceptance criteria
- [ ] Given a tracked type, then every change to a balance is one `leave_ledger` row (shared data
      model). `erp_app` cannot update or delete rows, and a test proves it.
- [ ] Given any balance shown or checked anywhere, then it is the sum of the ledger rows of that
      employee, type and leave year, computed on read. No balance is stored.
- [ ] Given the hourly `leave.accrual.tick`, then each run handles the companies whose local hour (in
      the company timezone) is 00. For each active employment and each active tracked type, it
      performs, in this order:
  1. **closes** each leave year that has ended (below);
  2. **expires** carried days whose `expires_on` has passed (below);
  3. **grants** what is due up to today: the upfront grant (with the first-year proration), monthly
     accruals and milestone grants. Each is dated on its own date, and never before
     `leave_start_date`, before the eligibility date, or after the employment's end date.
  
  A missed run is caught up by the next one, and running twice writes nothing new.
- [ ] Given a leave year P that has ended, then the tick closes it. With `remaining` = the balance of P
      minus the pending days in P:
  - if `remaining > 0`:
    - `carry = min(remaining, carryOverMaxDays)`, or all of it when there is no limit;
    - a `carry_over` of `−carry` is written in P and `+carry` in P+1, with
      `expires_on = P+1 start + carryOverExpiryMonths − 1 day`, or null when carried days never
      expire;
    - an `expiry` of `−(remaining − carry)` is written in P when that is above 0;
  - if `remaining < 0`, the debt moves in full: `+|remaining|` in P and `−|remaining|` in P+1, with no
    expiry;
  - if `remaining = 0`, nothing is written.
- [ ] Given a closed leave year whose balance minus its pending days is no longer 0, then the next tick
      closes it again with the same rule. This happens after a request in it is rejected or withdrawn,
      or a leave in it is cancelled. The carry limit counts what was already carried, so a re-close
      carries only the room left and expires the rest.
- [ ] Given carried days with `expires_on`, then on the day after it the tick writes an `expiry` in that
      leave year of `max(0, carried − consumed − already expired)`, where:
  - `carried` is the year's positive `carry_over` rows with that `expires_on`;
  - `consumed` is the counted days of the year's approved and pending requests dated on or before
    `expires_on`.
  
  Carried days are therefore used first.
- [ ] Given an approval, a cancellation, a recount or an employment end (LEV-05), or HR (LEV-08), then
      their `usage`, `reversal` and `adjustment` rows are written in the leave year of each day they
      concern.
- [ ] Given the nightly `leave.reconcile` (companies at local hour 03) or "Jalankan sekarang", then
      every invariant below is checked for every employment and tracked type. The run and its issues
      are stored in `leave_reconciliation_runs` and audited.
  1. Each approved request: the negative sum of its rows in each leave year equals its active counted
     days in that year.
  2. Each pending, rejected or withdrawn request has no rows, and each cancelled request's rows sum
     to 0.
  3. Each closed leave year of an active employment sums to 0, once its pending days are left aside.
  4. Every `usage` and `reversal` row refers to a request, and every `adjustment` has a note.
  5. Every row's leave year matches its type's leave-year basis and the employment's join date.
  6. Warnings, not errors: a balance below `−negativeLimitDays` (possible after a recount or an HR
     adjustment), or a join date changed after grants were written.
- [ ] Given `pnpm cli leave:reconcile [--company <code>]`, then the same check runs and exits non-zero
      when any error exists. The Phase 3 exit criterion is a run with no error for every company.
- [ ] Given `GET /me/leave/ledger`, then the employee reads their own rows for a type and leave year,
      with a running balance. HR reads anyone's through `GET /leave/employees/{id}/ledger`.
- [ ] Given company A, then company B's ledger and runs are invisible (isolation suite).

### Business rules and edge cases
- **Idempotency keys** make every writer safe to repeat. The unique index on
  `(company_id, idempotency_key)` turns a second write into a no-op.

  | Writer | Key |
  |---|---|
  | Upfront grant | `grant:{employeeId}:{leaveTypeId}:{periodStart}` |
  | Monthly accrual | `accrual:{employeeId}:{leaveTypeId}:{accrualDate}` |
  | Milestone | `milestone:{employeeId}:{leaveTypeId}:{n}` |
  | Close and re-close | `close:{employeeId}:{leaveTypeId}:{periodStart}:{n}:{out\|in\|expiry}` |
  | Expiry of carried days | `expiry:{employeeId}:{leaveTypeId}:{periodStart}:{expiresOn}` |
  | Approval | `usage:{requestId}:{periodStart}` |
  | Cancellation | `reversal:{cancellationId or requestId}:{periodStart}` |
  | Recount, employment end | `recount:{recountId}:{requestId}:{periodStart}` |
  | HR adjustment | `adjust:{Idempotency-Key header}` |
  | Bulk grant, import | `bulk:{bulkGrantId}:{employeeId}`, `import:{importId}:{rowNo}` |

  A bulk grant in policy mode reuses the upfront-grant key, so the tick never grants the same year
  twice (LEV-08).
- **No double grants after a join-date change.** The tick grants a leave year only when no `grant` or
  `accrual` row of that employee and type covers an overlapping leave year. A join date edited after
  grants were written is reported as a warning, and HR decides.
- **Ended employments.** Nothing is granted after the end date, and their leave years are not closed or
  expired. The balance at the end date stays as the final balance, for the payout of unused leave
  (LEV-08).
- **Archived types** are skipped by the tick. Their balances stay as they are.
- **Concurrency.** Writers that change one employee's balance lock the employee row
  (`EmployeeReader.lockForUpdate`, as in ATT-04). The tick works in batches of 200 employees per
  company and transaction.
- **Usage rows** are written only when a request is approved, never at submission. Pending requests
  reserve their days by being pending (LEV-04).
- **Labels.** Ledger rows are shown with readable labels built from their type and links, for example
  "Hak cuti 2027", "Akrual Januari 2027", "Cuti 10–12 Des 2026", "Pembatalan cuti 10–12 Des 2026",
  "Penyesuaian HR: <catatan>", "Sisa dibawa ke 2028", "Hangus".

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read own ledger | authenticated employee | self |
| Read anyone's ledger and the reconciliation results | `leave.balance.read` (new; `company_admin`, `hr_admin`) | company |
| Run the reconciliation now | `leave.balance.adjust` (new; `company_admin`, `hr_admin`) | company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/leave/ledger` | `?leaveTypeId=&periodStart=` → `{ period, entries: [{ id, entryType, days, effectiveDate, expiresOn, label, reasonCode, note, leaveRequestId, runningBalance }] }` |
| GET | `/api/v1/leave/employees/{id}/ledger` | The same for an employee of the company |
| GET | `/api/v1/leave/reconciliation` | The latest run: `{ startedAt, finishedAt, status, checkedCount, issueCount, issues[] }` |
| POST | `/api/v1/leave/reconciliation/run` | → `202` `{ runId }` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Ledger list (in LEV-06 and LEV-08) | Leave-year switcher; rows grouped by month: icon for the entry type, label, date, `+12` or `−3` and the running balance | Same | Table: date, label, days, running balance |
| Rekonsiliasi (`/$company/leave/manage/reconciliation`) | Last run time and status, "Jalankan sekarang", issue cards grouped by code (employee, type, leave year, detail) | Same | Table |

### Notifications and jobs
- Queue `leave`:
  - `leave.accrual.tick`: hourly, for the companies whose local hour is 00;
  - `leave.expiry.warn`: hourly, for the companies whose local hour is 08;
  - `leave.reconcile`: hourly, for the companies whose local hour is 03; also on demand.
- **`leave.balance.expiring`** (category `leave`; in-app yes, email on, push off): sent
  `expiryWarningDays` before `expires_on` when carried days would expire. `dedupeKey` is
  `{employeeId}:{leaveTypeId}:{expiresOn}`.
  - Full text: "3 hari sisa Cuti tahunan Anda akan hangus pada 30 Jun 2027."
  - Public text (email): "Sebagian sisa cuti Anda akan hangus pada 30 Jun 2027. Buka aplikasi untuk
    melihat rinciannya." Without the type or the number (PLT-04 privacy).
- No notification for yearly grants. The balance is visible in "Cuti saya".

### Audit
- `leave_ledger` · `accrue`: one entry per company and tick run that wrote something, with counts per
  entry type, and the system as actor.
- `leave_ledger` · `reconcile`: one entry per run, with the trigger and the issue count.
- Rows written by approvals, cancellations and HR actions are listed (`ledgerEntryIds`) in the
  `metadata` of that action's audit entry (LEV-05, LEV-08).

### Tests
- Unit, table-driven:
  - close with and without a limit, with no carry-over, with a debt, and a re-close after a refund;
  - FIFO expiry with approved and pending days before and after `expires_on`;
  - upfront, prorated, monthly and milestone grants across both bases;
  - the start date, the eligibility date and the employment end as boundaries;
  - a property test: random sequences of grants, requests, approvals, cancellations and closes keep
    invariants 1–3.
- Integration:
  - the tick is idempotent and catches up after missed days;
  - only companies at local hour 00 are processed, for `Asia/Jakarta`, `Asia/Makassar` and
    `Asia/Jayapura`;
  - `erp_app` cannot update or delete ledger rows;
  - the reconciliation finds a row forged by the test owner;
  - tenant isolation for the ledger and the runs.
- HTTP: the permission matrix; the CLI exit codes.
- E2E: covered by LEV-06 and LEV-08.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #50 (migrations `0049` and `0050`).
  - **Grants:** `erp_app` has only `SELECT` and `INSERT` on `leave_ledger`.
  - **The accrual tick:**
    - it handles 200 employees per transaction, under the employee lock;
    - a pass repeats until nothing is written, so a missed year is caught up in one run;
    - grants follow the policy's eligible employment types;
    - it is audited once per company and run (`leave_ledger · accrue`).
  - **Reconciliation issues** carry a `severity`, either `error` or `warning`.
    - Grants whose leave year no longer matches the join date are warnings (`join_date_changed`).
    - Every other mismatch is an error.
    - Issues carry IDs only (`employeeId`, `leaveTypeId`), and the web resolves the names.
  - **The CLI** `pnpm cli leave:reconcile [--company <code>]` exits with 1 when any error exists.
  - **Request-side invariants** register with `registerCheck` in LEV-04 and LEV-05.
  - **Seed:** DF employees get annual-leave opening balances (Andi 8, Siti 6, Budi 4, Dewi 9 and
    Rina 10), then the tick runs.
- **Web:** built in erp-web #44.
  - **`LedgerList`** groups entries by month and shows a table on desktop. "Cuti saya" and the HR
    employee page use it.
  - **The reconciliation page** (`/$company/leave/manage/reconciliation`) was linked from "Pengaturan
    cuti" until LEV-08 added the "Kelola" area.
  - **Company switch:** answers from `/me/attendance/*` and `/me/leave/*` are cleared, because they
    depend on `X-Company-Id`.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Monthly accrual timing.** Proposed: credited on the first day of the month, for that month.
2. **Order of use.** Proposed: carried days are used before fresh days (FIFO).
3. **A negative balance at year end.** Proposed: carried in full into the next year as a debt.
4. **Ended employments.** Proposed: the balance is frozen at the end date, without closing or expiry,
   and reported for the payout.
5. **Expiry warning.** Proposed: 30 days before, in the app and by email, without numbers in the email.
6. **Exit criterion.** Proposed: the nightly reconciliation plus the CLI; Phase 3 closes when every
   company has a run with no error.

---

## LEV-04 — Leave request

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an employee, I want to request leave from my phone, and see at once how many days it takes and
  what will be left, so that I do not have to ask HR.
- As an employee, I want to take half a day, so that a short absence costs 0.5.
- As an employee, I want to attach a doctor's note from my camera, so that my sick leave is complete.
- As an employee, I want to name a colleague who covers for me, so that my approver knows the work
  continues.
- As an approver, I want each request to show its days, the balance after it and any warning, so that I
  can decide quickly.

### Acceptance criteria
- [ ] Given "Ajukan cuti" (`/$company/leave/requests/new`, also the "Cuti" entry of APR-02's "Ajukan"
      sheet), then the type picker lists the types from `GET /me/leave/types`, grouped by category,
      each with its description and a rule line ("Maks. 3 hari · Lampiran opsional"). The listed types
      are active, self-service and allowed for the employee's employment type.
  - A type the employee is not yet eligible for shows "Berhak mulai 1 Apr 2027" and cannot be picked.
- [ ] Given a type and dates (and the half-day choice), then the form calls
      `POST /leave-requests/preview` (debounced 300 ms) and shows:
  - the counted days, with every date in the range and why it does or does not count: a weekend or day
    off, a holiday with its name, outside the employment;
  - the balance of each leave year the request touches: available before and after, marked "perkiraan"
    when it includes grants not yet written;
  - whether an attachment is required;
  - warnings that do not block;
  - errors that do, which disable "Kirim pengajuan".
- [ ] Given "Kirim pengajuan" with an `Idempotency-Key`, then in one tenant transaction, under the
      employee lock:
  1. every rule below is checked again;
  2. the request is inserted as `pending`, with its counted days as active `leave_request_days`;
  3. `ApprovalEngine.submit({ requestType: 'leave_request', requestId, requesterEmployeeId })` is
     called;
  4. `approval_instance_id` is stored.
  
  The API answers `201` with the request. If every approval step was skipped, `submit` has already run
  `onApproved` (LEV-05), so the request comes back `approved`, with its usage written.
- [ ] Given the same key and payload again, then `200` with the original request and nothing new. The
      same key with another payload returns `409` `IDEMPOTENCY_KEY_REUSED`, and a missing key `422`
      `IDEMPOTENCY_KEY_REQUIRED`.
- [ ] Given a rule that fails, then the API answers with its code. Problem extension members are in
      brackets.

  | Code | Status | When |
  |---|---|---|
  | `NOT_AN_EMPLOYEE` | 403 | No active employment in the company (as in ATT-04) |
  | `LEAVE_TYPE_UNAVAILABLE` | 422 | The type is archived, not self-service, or not for this employment type or gender |
  | `LEAVE_NOT_ELIGIBLE` | 422 | An untracked type before the eligibility date (`eligibleFrom`) |
  | `LEAVE_RANGE_INVALID` | 422 | The end is before the start |
  | `LEAVE_RANGE_TOO_LONG` | 422 | More than 366 days, or a start more than 365 days ahead |
  | `LEAVE_OUTSIDE_EMPLOYMENT` | 422 | A date before the join date or after the end date (`joinDate`, `endDate`) |
  | `LEAVE_BEFORE_START_DATE` | 422 | A date before `leave_start_date` (`leaveStartDate`) |
  | `LEAVE_HALF_DAY_NOT_ALLOWED` | 422 | A half day on a type without it, or on a range of several days |
  | `LEAVE_NO_WORKING_DAYS` | 422 | No counted day in the range |
  | `LEAVE_NOTICE_TOO_SHORT` | 422 | Against `minNoticeDays` (`earliestStartDate`) |
  | `LEAVE_BACKDATE_TOO_FAR` | 422 | Against `maxBackdateDays` (`earliestStartDate`) |
  | `LEAVE_MAX_DAYS_EXCEEDED` | 422 | Against `maxDaysPerRequest` (`maxDays`) |
  | `LEAVE_PERIOD_LIMIT_EXCEEDED` | 422 | Against the period limit (`limitDays`, `usedDays`, `unit`) |
  | `LEAVE_ATTACHMENT_REQUIRED` | 422 | A required attachment is missing |
  | `LEAVE_ATTACHMENT_NOT_ALLOWED` | 422 | An attachment on a type with `attachmentMode = none` |
  | `ATTACHMENT_INVALID` | 422 | Not the requester's own completed `request_attachment` file, or already used by another request |
  | `HANDOVER_INVALID` | 422 | Not an active employee of the company, or the requester |
  | `LEAVE_BALANCE_INSUFFICIENT` | 422 | The request would take a leave year below `−negativeLimitDays` (`periodStart`, `available`, `requested`) |
  | `LEAVE_OVERLAP` | 409 | A counted day overlaps an active day of another request (`conflicts: [{ requestId, date }]`) |
- [ ] Given a date with clock events (ATT-04), then the request is allowed, with the warning
      `attendance_recorded` and its dates. The approver sees it as a fact (LEV-05).
- [ ] Given an attachment, then the app uploads it through PLT-02 with the purpose
      `request_attachment`, then sends `attachmentFileId`. While the request is pending, the requester
      can replace or remove it (`PUT /leave-requests/{id}/attachment`). Removing a required one returns
      `LEAVE_ATTACHMENT_REQUIRED`.
- [ ] Given a download, then `GET /leave-requests/{id}/attachment` returns a presigned URL valid for
      5 minutes to the requester, the request's approvers (current and past) and holders of
      `leave.record.read`. Everyone else gets `404`.
- [ ] Given company A, then company B's requests and days are invisible (isolation suite).
- [ ] At 360 px the form is full screen with a sticky "Kirim pengajuan", and the per-day list wraps,
      with no horizontal scroll.

### Business rules and edge cases
- **Counting** is one pure function shared by the preview, the submission, approvals and recounts:
  - it takes the type's `counting`, the range, the half-day part, the employment dates,
    `leave_start_date` and the working calendar;
  - the working calendar comes from attendance's `WorkingCalendar` (ATT-13), which combines the
    schedule in force on each date (ATT-02) with the observed holidays (ATT-01);
  - `working_days`: a date counts when its schedule entry is a working day and it is not an observed
    holiday. Collective leave days that the company observes are holidays, so they do not count;
  - `calendar_days`: every date counts;
  - flexible schedules count a working day as 1. Leave in hours is not in the MVP.
- **Half days:** a single date that counts, on a type with `allowHalfDay`. `first_half` is the morning
  ("Pagi") and `second_half` the afternoon ("Siang"). It counts 0.5.
- **Ranges across holidays:** holidays and days off inside the range are skipped and listed as "tidak
  dihitung". The start and end may fall on such days, as long as one day counts.
- **Several leave years:** the days are split by leave year (`period_start`), and each year is checked
  on its own.
- **Available balance** for a leave year P, during a preview, a submission or an approval:
  - the balance of P;
  - plus the grants, accruals and milestones of P that the policy will write after today and on or
    before the last requested day in P;
  - plus, when P has not started, the projected carry-in from the current year, computed with the
    LEV-03 close rule from the current year's available balance;
  - minus the pending days in P (other than this request's own days during an approval).
  
  A request may take P down to `−negativeLimitDays` and no further. The 365-day limit keeps every
  request within the current or the next leave year.
- **Overlaps:** two active requests of one employee never share a counted slot. The exclusion
  constraint on `leave_request_days` is the last guard. Of two concurrent requests, one gets `409`
  `LEAVE_OVERLAP`.
- **Concurrency:** submission locks the employee row before checking (`EmployeeReader.lockForUpdate`),
  then creates the approval instance, which is new, so it waits on no other lock.
- **Clock events on a leave day** are allowed. ATT-13 decides how the day shows. Pending attendance
  corrections are unaffected.
- **Attachments:**
  - The new PLT-02 purpose `request_attachment` accepts PDF, PNG or JPEG of at most 10 MB, with the
    company scope. Uploading needs an active employment in the company, or `leave.request.manage`.
  - Downloads go only through the module's endpoint, which checks who may see the request. The generic
    `GET /files/{id}/url` refuses this purpose (a PLT-02 change).
  - Attachments are kept as long as their request. There is no automatic purge in the MVP.
- **The reason** (3–500 characters) is required for every type. It is shown to approvers and HR. For
  sick, menstrual, maternity and miscarriage types it is left out of cards for admins (LEV-05).
- **Handover:** optional. The person must be an active employee of the company. When their own leave
  overlaps, the form warns (`handover_on_leave`) without blocking. They are told when the request is
  approved (LEV-05).
- **One person in two companies** requests leave in each company separately. Requests in one company
  never check the other.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Preview and submit own requests, upload an attachment, replace it while pending | `leave.request.create` (new; `employee`) | self |
| Read own requests and types | authenticated employee | self |
| Download an attachment | the requester, the request's approvers, or `leave.record.read` | self / assigned / company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/leave/types` | `[{ id, code, name, category, color, description, paid, eligible, eligibleFrom, rules: { counting, tracksBalance, allowHalfDay, minNoticeDays, maxBackdateDays, maxDaysPerRequest, periodLimitDays, periodLimitUnit, attachmentMode, attachmentRequiredFromDays, eligibleGender } }]` |
| POST | `/api/v1/leave-requests/preview` | `{ leaveTypeId, startDate, endDate, halfDayPart? }` → `{ days: [{ date, counted, amount, reason, holidayName, periodStart, attendanceRecorded }], daysCount, periods: [{ periodStart, periodEnd, available, requested, after, projected }], attachment, warnings: [{ code, dates? }], errors: [{ code, …members }] }` |
| POST | `/api/v1/leave-requests` | Header `Idempotency-Key`. `{ leaveTypeId, startDate, endDate, halfDayPart?, reason, attachmentFileId?, handoverEmployeeId? }` → `201` the request (`200` on a replay) |
| PUT | `/api/v1/leave-requests/{id}/attachment` | `{ fileId \| null }` → the request. Requester only, while pending |
| GET | `/api/v1/leave-requests/{id}/attachment` | → `{ url, expiresAt, fileName, mimeType }` |

`reason` in a preview day is `counted`, `day_off`, `holiday`, `outside_employment` or
`before_start_date`.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Ajukan cuti (`/$company/leave/requests/new?type=`) | Full-screen form: type field opening a sheet (grouped list: color dot, name, rule line); "Mulai" and "Selesai" dates; a "Setengah hari" switch with "Pagi"/"Siang" when one date is picked; a summary card ("3 hari kerja · Sab, Min dan 25 Des (Natal) tidak dihitung", with the per-day list expandable); a balance card ("Tersedia 7 hari → sisa 4 hari"); "Alasan"; the attachment field (camera or files, progress, preview); "Pengganti selama cuti" (employee picker); warnings; sticky "Kirim pengajuan" | One centered column | Two columns: the form on the left, the summary and balance cards sticky on the right |

Example texts:
- Success toast: "Pengajuan cuti terkirim. Menunggu persetujuan Andi Pratama."
- Balance error: "Saldo Cuti tahunan 2026 tidak cukup: tersedia 2 hari, diajukan 3 hari."
- Warning: "Anda tercatat absen masuk pada 2 Des. Atasan Anda akan melihat catatan ini."

### Notifications and jobs
- None of its own. The engine sends `approval.requested` (APR-01).

### Audit
- `leave_request` · `create`, with the type, dates, counted days, origin and the approval instance.
- `leave_request` · `update` when the attachment is replaced or removed.

### Tests
- Unit:
  - counting, table-driven: weekends, holidays, collective leave observed and excluded, a day off in a
    flexible schedule, a schedule change inside the range, the employment boundaries, the start date,
    calendar-day types, half days;
  - the available balance with projected grants, proration and carry-in;
  - every rule and its code.
- Integration:
  - preview and submission give the same days;
  - two concurrent overlapping requests: exactly one `409`;
  - idempotent replay and a reused key;
  - a request whose every approval step is skipped comes back `approved` with its usage;
  - attachment ownership and the download rule;
  - tenant isolation.
- HTTP: the permission matrix; every error code.
- E2E (typed mock API):
  - Budi requests 3 days across a weekend and a holiday and sees the counted days and balance;
  - a half day;
  - sick leave of 2 days with a photo;
  - an overlap error;
  - responsive and axe checks.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #51, together with LEV-05 (migrations `0051` and `0052`).
  - **Attendance pieces from ATT-13** are built here:
    - `WorkingCalendar.days(companyId, employeeId, from, to)`;
    - `WorkCalendarChanges.changed({ companyId, employeeIds | 'all', from, to })`, fired in the same
      transaction by holiday changes, schedule assignments and edits of a schedule's days.
  - **Overlaps:** a generated `slot int4range` and a `btree_gist` exclusion on
    `(company_id, employee_id, date, slot) WHERE active` stop them. The answer is `409` `LEAVE_OVERLAP`
    with `conflicts`.
  - **Attachments:**
    - `files_purpose` gains `request_attachment`;
    - uploads need an active employment or `leave.request.manage`;
    - `GET /files/{id}/url` refuses the purpose, so the file is reachable only through the request's
      attachment endpoint.
  - **Submissions** are idempotent with `Idempotency-Key` and a request hash. A replay answers `200`.
- **Web:** built in erp-web #44.
  - **The handover colleague** is picked from the directory (`people.directory.read`), because employees
    lack `people.employee.read`.
  - **Wide screens:** from 1024 px the form has two columns, with the summary sticky.
  - **Retries:** one `Idempotency-Key` is used across retries of the same submission.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Half days.** Proposed: single-day requests only. A half day at the start or end of a longer
   request is not in the MVP.
2. **Leave in hours.** Proposed: not in the MVP.
3. **Leave on a day with clock events.** Proposed: allowed with a warning that the approver sees.
4. **Attachments.** Proposed: one per request (a multi-page PDF or one photo).
5. **Handover.** Proposed: optional; the person is told when the request is approved.
6. **Reason.** Proposed: required for every type.
7. **How far ahead.** Proposed: a start at most 365 days ahead.

---

## LEV-05 — Leave request lifecycle

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an employee, I want to withdraw a pending request, so that I can change my plans.
- As an employee, I want to cancel an approved leave I no longer need, with my approver's agreement, so
  that my days come back.
- As an approver, I want my decision to update the balance and the attendance at once, so that
  nobody fixes them by hand.
- As an HR Admin, I want leave to follow holiday changes, schedule changes and employment ends, so that
  balances stay right.

### Acceptance criteria
- [ ] Given startup, then the module registers two handlers with the `ApprovalHandlerRegistry`:
      `leave_request` and `leave_cancellation` ([approvals.md](approvals.md)).
- [ ] Given `onApproved(ctx, requestId)` for a `leave_request`, then, in the decision's transaction:
  1. the employee row is locked, and the request is read by its own ID, never by the instance ID;
  2. if it is already `approved`, nothing happens (idempotent). If it is not `pending`, the handler
     throws `409` `LEAVE_REQUEST_NOT_PENDING`;
  3. overlaps and each leave year's available balance are checked again (LEV-04). On failure it throws
     `409` `LEAVE_BALANCE_INSUFFICIENT`, the whole decision rolls back, and the approver reads "Saldo
     tidak cukup lagi. Tolak pengajuan ini, atau minta HR menyesuaikan saldo.";
  4. for a tracked type, one `usage` row per leave year is written (`reason_code = approval`);
  5. the status becomes `approved` with `decided_at`;
  6. ATT-13 recomputes the affected attendance days after the commit;
  7. the handover person gets `leave.handover.assigned`.
- [ ] Given `onRejected(ctx, requestId, reason)`, then the request becomes `rejected`, `decision_note`
      keeps the reason, and its days become inactive. A request that is already `rejected` is left as
      it is.
- [ ] Given `onCancelled(ctx, requestId)`, then the request becomes `cancelled` and its days inactive.
      `cancel_kind` comes from `ctx.cancelReason`:
  - `withdrawn` → `withdrawn`;
  - `expired` → `no_days_left` (the system, after a recount, below);
  - `admin` → `hr`;
  - `requester_left` → `employment_ended`.
  
  It runs whoever started the cancellation: this module, APR-02's generic withdraw, or the system. A
  request that is already `cancelled` is left as it is.
- [ ] Given the requester and a pending request, when they choose "Batalkan pengajuan"
      (`POST /leave-requests/{id}/withdraw`), then the module checks that the caller is the requester
      and calls `ApprovalEngine.cancel({ instanceId, actor: { type: 'user', userId } })`. Anyone else
      gets `403` `FORBIDDEN`, or `404` when they cannot see the request.
- [ ] Given the requester and an approved request, when they choose "Ajukan pembatalan" with a reason
      (`POST /leave-requests/{id}/cancellations`), then:
  - a `leave_cancellations` row is inserted as `pending`;
  - `ApprovalEngine.submit({ requestType: 'leave_cancellation', … })` is called, and its instance ID
    is stored;
  - the leave stays `approved` and shows "Pembatalan menunggu persetujuan".
  
  The checks:
  - a second pending cancellation returns `409` `LEAVE_CANCELLATION_PENDING`;
  - a request that is not approved returns `409` `LEAVE_REQUEST_NOT_APPROVED`;
  - after `end_date + cancellation_window_days` (the employee's today), it returns `422`
    `LEAVE_CANCELLATION_TOO_LATE` (`lastDate`).
- [ ] Given `onApproved` for a `leave_cancellation`, then, under the employee lock:
  - one `reversal` row per leave year returns exactly the request's net usage
    (`reason_code = cancellation`);
  - the request's days become inactive, and the request becomes `cancelled` with
    `cancel_kind = cancellation_approved`;
  - the cancellation becomes `approved`;
  - ATT-13 recomputes the days.
  
  A refund in a closed leave year is closed again by the next tick (LEV-03).
- [ ] Given `onRejected` or `onCancelled` for a `leave_cancellation`, then the cancellation becomes
      `rejected` or `cancelled`, and the leave stays approved. The requester withdraws a pending
      cancellation with `POST /leave-cancellations/{id}/withdraw`.
- [ ] Given a `WorkCalendarChanges` event (ATT-13) for an employee or the whole company and a range of
      dates, then the job `leave.requests.recount` recounts the pending and approved requests that
      cover those dates. For each request whose counted days change:
  - removed days become inactive (`freed_reason = recount`);
  - added days become active, unless another request already holds them. That day is then skipped and
    noted in the audit entry;
  - `days_count` is updated;
  - for an approved request of a tracked type, the difference is written per leave year as a
    `reversal` or a `usage` (`reason_code = recount`), even when the balance goes below the negative
    limit (a reconciliation warning);
  - a request left with no counted day is cancelled with `cancel_kind = no_days_left`. A pending one
    goes through `ApprovalEngine.cancel` with the system as actor and `expired`;
  - the employee gets `leave.request.recounted`.
- [ ] Given an employment whose end date is set or moved earlier (people's `EmploymentChanges`), then
      the days after the end date are freed the same way (`freed_reason = employment_ended`,
      `reason_code = employment_ended`). A request left with no day:
  - pending: is cancelled through the engine with `requester_left`;
  - approved: becomes `cancelled` with `cancel_kind = employment_ended`.
  
  When the employment becomes `ended`, APR-01 cancels the remaining pending instances itself, and
  `onCancelled` handles them.
- [ ] Given `GET /leave-requests/{id}`, then the request comes back with:
  - its counted days;
  - its effect on each leave year;
  - the attachment's name;
  - the handover person;
  - the approval summary from `ApprovalEngine.summaries`;
  - its latest cancellation;
  - `can: { withdraw, requestCancellation, withdrawCancellation, replaceAttachment, hrCancel }`.
  
  Only the requester, the current and past approvers of its instances, and holders of
  `leave.record.read` may read it. Everyone else gets `404`. The page embeds APR-02's ApprovalTimeline
  for the instance.
- [ ] At 360 px the detail is a full-screen page with its actions in a sticky bar, and the confirmations
      are bottom sheets.

### Business rules and edge cases
- **Statuses:**

  | From | To | Through |
  |---|---|---|
  | `pending` | `approved` | `onApproved` (also inside `submit` when every step is skipped) |
  | `pending` | `rejected` | `onRejected` |
  | `pending` | `cancelled` | `onCancelled`: withdrawn, HR, employment ended, or no days left |
  | `approved` | `cancelled` | an approved `leave_cancellation`, an HR cancellation (LEV-08), an employment end, or no days left |
  
  `rejected` and `cancelled` are final. A changed plan is a new request.
- **Handlers are idempotent.** Each first reads the request's own status. The ledger's idempotency keys
  make a repeated write a no-op.
- **Lock order:** the approval instance first, then the employee row.
  - The engine locks the instance before it calls a handler, and the handler then locks the employee.
  - This module's endpoints that end an instance call `ApprovalEngine.cancel` before they take the
    employee lock.
  - Submission takes the employee lock and then creates a new instance, which no one else holds.
- **No partial cancellation** in the MVP. The whole leave is cancelled. Someone back early asks HR, who
  cancels it and records the days actually taken (LEV-08). "Persingkat cuti" is the first follow-up
  (open question 2).
- **A leave that has started or ended** can still be cancelled within the window, for example when the
  person worked instead. The approver sees how much has passed and any clock events on its days.
- **Cards** (`describe`, strings in `ctx.locale`; the type name is company data and is not
  translated):
  - `leave_request`:
    - title: the type name;
    - subtitle: "3 hari kerja", "½ hari (pagi)" or "92 hari kalender";
    - the period, and the link `leave/requests/{id}`;
    - facts, at most 6:
      - "Sisa saldo setelah cuti" (tracked types);
      - "Pengganti";
      - "Lampiran" (Ada / Tidak ada);
      - "Alasan": left out for sick, menstrual, maternity and miscarriage types when the relation is
        `admin`;
      - "Absen tercatat pada 1 hari", when clock events exist;
      - "Anggota tim yang juga cuti: 2", for `approver` only;
    - `requestStatus`: `cancellation_pending` or `cancelled` when it differs from the outcome.
  - `leave_cancellation`:
    - title: "Pembatalan <type>";
    - subtitle: "Mengembalikan 3 hari";
    - the period, and the link `leave/requests/{requestId}`;
    - facts: "Alasan pembatalan", "Sudah berjalan: 2 dari 5 hari", "Absen tercatat pada 2 hari".
  
  A card is returned for every ID. A request that cannot be found gets a card titled "Pengajuan tidak
  tersedia".
- **The decision message** for a refused approval is the problem's `detail`, translated with the
  approver's language (`Accept-Language`).

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Withdraw, request a cancellation, withdraw a cancellation | `leave.request.create`, and the caller is the requester | self |
| View a request | the requester, its approvers, or `leave.record.read` (new; `company_admin`, `hr_admin`) | self / assigned / company |
| Approve or reject | the approval engine's assignees (APR-01) | assigned |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/leave-requests/{id}` | The detail described above |
| POST | `/api/v1/leave-requests/{id}/withdraw` | → the request (`cancelled`) |
| POST | `/api/v1/leave-requests/{id}/cancellations` | Header `Idempotency-Key`. `{ reason }` → `201` the cancellation |
| POST | `/api/v1/leave-cancellations/{id}/withdraw` | → the cancellation |

Decisions use APR-01's endpoints (`/approvals/{id}/approve`, `/reject`).

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Detail cuti (`/$company/leave/requests/$requestId`) | Full-screen page: header (color dot, type, StatusBadge, dates, "Dicatat oleh HR" when HR recorded it); counted days (collapsible); "Saldo: −3 hari dari Cuti tahunan 2026"; reason; attachment row ("Lihat lampiran"); handover; a cancellation block when one exists; ApprovalTimeline; StickyActionBar with "Batalkan pengajuan", "Ajukan pembatalan" or "Tarik permintaan pembatalan" | Page with a side column for the balance and timeline | Same as tablet |
| Batalkan pengajuan | ConfirmSheet: "Pengajuan cuti 10–12 Des akan dibatalkan." | Alert dialog | Alert dialog |
| Ajukan pembatalan | Bottom sheet: what comes back ("3 hari dikembalikan ke saldo"), "Alasan" (required, with a counter), "Kirim" | Dialog | Dialog |

### Notifications and jobs
- The engine sends `approval.requested`, `approval.decided` and `approval.cancelled`.
- Types of this module (category `leave`):

  | Type | To | In-app | Email | Push | Public text (push and email) |
  |---|---|---|---|---|---|
  | `leave.handover.assigned` | The handover person | yes | off | off | "Anda ditunjuk sebagai pengganti Budi Santoso pada 10–12 Des 2026." |
  | `leave.request.recounted` | The requester | yes | off | off | "Jumlah hari cuti Anda pada 24–26 Des 2026 berubah karena perubahan hari libur atau jadwal." |

  Full texts may name the type and the days, for example "Cuti tahunan Anda pada 24–26 Des 2026 kini
  2 hari, bukan 3. 1 hari dikembalikan ke saldo." Payloads hold IDs, dates and numbers, and the
  renderer builds the text.
- Job `leave.requests.recount` on the `leave` queue, enqueued after the commit of the change that
  triggered it.

### Audit
- `leave_request` · `approve`, `reject`, `withdraw`, `cancel`, `recount`, `free_days`, with the approval
  instance, `cancelReason` and `ledgerEntryIds` in `metadata`. The actor is `ctx.actor`, or the system.
- `leave_cancellation` · `create`, `approve`, `reject`, `withdraw`.

### Tests
- Unit: the status machine; the mapping of cancel reasons; the recount diff; the card facts by relation.
- Integration (with the real engine):
  - submit, then approve: usage rows, status, recompute queued;
  - an approval refused for the balance rolls back the decision;
  - withdrawal from this module and from APR-02's generic endpoint end in the same state;
  - a cancellation approved after the leave year closed: the refund is closed again by the next tick;
  - adding a holiday inside an approved leave refunds a day and notifies;
  - an end date set inside an approved leave frees the later days;
  - every handler is idempotent when called twice;
  - tenant isolation for `leave_cancellations`.
- HTTP: the permission matrix (requester, approver, HR, other employee); every error code.
- E2E:
  - Budi withdraws a pending request;
  - Budi asks to cancel an approved leave and Andi approves it in the inbox, after which the balance
    comes back;
  - responsive checks.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #51, with LEV-04.
  - **Handlers:**
    - `leave_request` re-checks the balance with the stored days, writes usage per leave year, queues
      the attendance recompute after commit and sends `leave.handover.assigned`;
    - `leave_cancellation` writes the net reversal per leave year.
  - **Lock order:** the engine's instance lock first, then the employee row.
  - **A refused approval** answers `409` `LEAVE_BALANCE_INSUFFICIENT`, with the detail in the
    approver's language. The decision is rolled back.
  - **`leave.requests.recount`** runs on the `leave` queue. It is queued after the commit of a calendar
    change or an employment date change.
  - **Notification types:** `leave.handover.assigned` and `leave.request.recounted`. Both are in-app,
    with push and email off.
  - **Seed (DF):**
    - Dewi's pending 2 days;
    - Budi's approved day (Siti, then HR);
    - Siti's rejected request;
    - Rina's withdrawn request;
    - Andi's approved leave with a pending cancellation.
- **Web:** built in erp-web #44, with LEV-04.
  - **The leave detail** (`/$company/leave/requests/$requestId`) uses the shared `ApprovalTimeline`.
  - **"Pengajuan"** opens leave rows on their leave page.
- **Full-stack check (2026-12-04):**
  - Dewi asked for 2 days of annual leave on a phone, and the live preview showed "2 hari kerja";
  - Andi approved step 1 from his inbox card, and `df18.admin` approved step 2 on desktop;
  - Dewi saw the leave under "Cuti mendatang", and her available days went from 7 to 5;
  - her attendance calendar showed "Cuti" on that day, and Andi saw her as "Cuti" in the team attendance
    and the team leave calendar;
  - "Persetujuan baru" and "Pengajuan disetujui" arrived in Mailpit.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **A refused approval.** When the balance no longer covers a pending request at approval, should the
   approval be refused (proposed), or approved into a negative balance?
2. **Partial cancellation.** Proposed: not in the MVP; "Persingkat cuti" (end the leave early) is the
   first follow-up.
3. **Cancellation window.** Proposed: up to 30 days after the leave ends.
4. **Recounts.** Proposed: when a holiday or schedule change touches a pending or approved leave, it is
   recounted automatically, the difference is refunded or charged, and the employee is told.
5. **Employment end.** Proposed: days after a new end date are freed from pending and approved leave.

---

## LEV-06 — My leave

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an employee, I want to see what is left of each leave type, including what expires soon, so that I
  can plan.
- As an employee, I want my leave requests and their history in one place, including leave HR recorded
  for me, so that I can check my record.
- As an employee, I want to see each change to my balance, so that I understand the number.

### Acceptance criteria
- [ ] Given "Cuti" (`/$company/leave`), then it is a layout with the sub-tabs:
  - **Saya** (this feature);
  - **Tim** (LEV-07), for managers and holders of `leave.record.read`;
  - **Kelola** (LEV-08), for holders of `leave.balance.read` or `leave.record.read`.
- [ ] Given "Saya", then it shows, top to bottom:
  - **balance cards**, one per active tracked type that the employee is eligible for or has rows in;
  - **"Cuti mendatang":** approved leave from today on;
  - **"Pengajuan cuti":** all of the employee's leave requests in this company, newest first;
  - **"Jenis cuti lainnya":** the untracked types, with their rules and the days used this year.
- [ ] Given a balance card, then it shows:
  - the available days in large type ("7 hari tersedia");
  - "Saldo 9 · Menunggu 2";
  - the leave year's entitlement and carry-over ("Hak 2026: 12 hari · Terbawa 3 hari s.d. 30 Jun");
  - a warning when carried days expire within `expiryWarningDays` ("3 hari hangus pada 30 Jun 2027");
  - the next grant ("Hak 2027: 12 hari pada 1 Jan 2027");
  - "Berhak mulai 1 Apr 2027" before the eligibility date.
  
  Tapping it opens the balance detail.
- [ ] Given the balance detail (`/$company/leave/balances/$leaveTypeId`), then it shows:
  - a leave-year switcher;
  - the summary: Hak, Terbawa, Terpakai, Terjadwal, Menunggu, Penyesuaian, Hangus, Saldo;
  - the LEV-03 ledger list.
- [ ] Given "Pengajuan cuti", then:
  - it can be filtered by status (Semua, Menunggu, Disetujui, Ditolak, Dibatalkan) and year;
  - each card shows the type, dates, counted days and StatusBadge;
  - while pending, it shows "Menunggu persetujuan Andi Pratama (langkah 1 dari 2)" from
    `ApprovalEngine.summaries`;
  - leave recorded by HR shows "Dicatat oleh HR".
  
  A card opens the LEV-05 detail.
- [ ] Given the sticky "Ajukan cuti", then it opens the LEV-04 form.
- [ ] Given a member without an employment in the active company, then the tab shows "Anda belum
      terdaftar sebagai pegawai di perusahaan ini." and no form.
- [ ] Given another employee's balances or requests, then they are never returned. These endpoints are
      self-only.
- [ ] Given the device is offline, then the last loaded data shows with the offline notice, and "Ajukan
      cuti" is disabled with "Pengajuan cuti memerlukan koneksi internet."
- [ ] At 360 px the balance cards stack in one column (two from 768 px), the lists render as cards,
      and nothing scrolls horizontally.

### Business rules and edge cases
- **Navigation:**
  - tablet and desktop: "Cuti" sits in the sidebar's main group for members with an active employment
    and for holders of the leave read permissions;
  - phones: the bottom tab bar is full (Home, Absensi, Pengajuan, Persetujuan, Lainnya). "Cuti" is
    reached from a leave card on Home (the main tracked type's available days, "Ajukan cuti", "Lihat
    cuti saya"), from "Lainnya", and from a link on APR-02's "Pengajuan" page (open question 1).
- **Leave years shown:** the current one, with "Tahun depan: 3 hari sudah dijadwalkan" when approved
  leave already sits in the next one.
- **The numbers** come from LEV-03 and LEV-04:
  - Terpakai: the year's usage dated up to today;
  - Terjadwal: approved usage dated after today;
  - Menunggu: pending days;
  - Tersedia: the balance minus pending.
  
  They are always computed from the ledger.
- **Untracked types** show the days used in the current leave year ("Sakit: 3 hari tahun ini"), from the
  approved requests' active days.
- **Only the active company's** leave is shown. A person in two companies sees each company's leave
  under its own prefix.
- **Ended employments:** the person loses access to the company (PPL-01), so they no longer see its
  leave. HR keeps the history (LEV-08).

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read own balances, requests and ledger | authenticated employee | self |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/leave/balances` | `[{ leaveType, period: { start, end }, entitled, carriedIn, carriedExpiresOn, expiringDays, used, scheduled, pending, adjusted, expired, balance, available, eligibleFrom, nextGrant: { date, days } \| null, nextPeriodScheduled }]` |
| GET | `/api/v1/me/leave/requests` | `?status=&year=&leaveTypeId=&from=&limit=&cursor=` → own requests with their approval summary |
| GET | `/api/v1/me/leave/usage` | `?year=` → days used per untracked type |
| GET | `/api/v1/me/leave/ledger` | LEV-03 |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Cuti · Saya (`/$company/leave`) | SubNav (Saya, Tim, Kelola); stacked balance cards; "Cuti mendatang" cards; "Pengajuan cuti" with a status SegmentedControl and a year chip; "Jenis cuti lainnya" as a list opening a rule sheet; sticky "Ajukan cuti" | Balance cards in two columns; lists below | Balance cards in a row of up to three; requests as a table (type, dates, days, status, waiting for); "Ajukan cuti" in the PageHeader |
| Detail saldo (`/$company/leave/balances/$leaveTypeId`) | Leave-year switcher, summary tiles in two columns, ledger list | Same | Summary tiles in one row, ledger as a table |
| Home leave card | Available days of the main tracked type, "Ajukan cuti", "Lihat cuti saya" | Card in the dashboard grid | Card in the dashboard grid |

### Notifications and jobs
- None.

### Audit
- Reads only. Nothing to audit.

### Tests
- Unit, web: the balance card states (eligible later, expiring, next grant, negative); the waiting-for
  line.
- Integration: the balance numbers against a seeded ledger with carry-over, pending and future leave;
  self-only access; tenant isolation.
- E2E:
  - Dewi sees 7 days available with 2 pending and opens the ledger;
  - a role-only member sees the empty state;
  - offline state;
  - responsive and axe checks at 360, 768 and 1280 px.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #54, together with LEV-07. It has no migrations.
  - **Additions to the spec:**
    - `carriedOut` on the balance;
    - the `periodStart` parameter on `GET /me/leave/balances`;
    - `scope` in the calendar response.
  - **`carriedIn` is signed,** so a debt carried in shows as a negative number.
  - **`used` and `scheduled`** are split by the request's approved active days, not by the date of the
    ledger row.
  - **`GET /me/leave/usage?year=Y`** means the leave year that starts in Y.
  - **"Cuti mendatang"** uses `GET /me/leave/requests?status=approved&from=<today>`, sorted by
    `startDate` on the client.
  - **`AttendanceDayLeave.leaveTypeColor`** is now the `LeaveColor` enum.
- **Web:** built in erp-web #47, together with LEV-07.
  - **Navigation:** "Cuti" is a layout with the sub-tabs Saya and Tim, and Kelola arrives with LEV-08.
    - It sits in the sidebar's main group on tablet and desktop.
    - On phones it is reached from a Home card, an entry in "Lainnya", and the "Saldo dan riwayat cuti"
      link on "Pengajuan".
  - **"Ajukan cuti"** sits in the layout's header from 1024 px, and is disabled offline.
  - **The next-year arrow** is enabled only once the year has ended or leave is already scheduled in the
    next one.
  - **The balance detail** is `/$company/leave/balances/$leaveTypeId`. It has a leave-year switcher, the
    summary tiles and the ledger.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Reaching "Cuti" on phones.** Proposed: a leave card on Home, an entry in "Lainnya", and a "Saldo
   dan riwayat cuti" link at the top of APR-02's "Pengajuan" page.
2. **Untracked usage.** Show employees how many sick or special days they used this year? Proposed:
   yes, in "Jenis cuti lainnya".
3. **Export.** Proposed: employees cannot export their own leave, as in ATT-08.

---

## LEV-07 — Team leave calendar

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As a manager, I want to see who in my team is off each day of the week, so that I can plan work and
  decide on new requests.
- As a manager, I want to see pending requests next to approved ones, so that I know what is coming.
- As an HR Admin, I want the same view for the whole company, filtered by department, so that I can see
  absences across teams.

### Acceptance criteria
- [ ] Given "Tim" (`/$company/leave/team`), then it shows for managers (`GET /me/team` returns at
      least one report) and for holders of `leave.record.read`.
- [ ] Given the week view (default: this week, Monday first), then each day shows:
  - its date and any holiday name;
  - the count of people off;
  - the people off: photo, name, position, type name with its color, "½ pagi" or "½ siang", and a
    "Menunggu" outline for pending requests.
- [ ] Given the month view, then each day of a Monday-first grid shows a count badge and up to two
      avatars. Tapping a day opens its list.
- [ ] Given the scope, then:
  - a manager sees their direct reports;
  - "Termasuk tidak langsung" adds the indirect reports, up to 10 levels (PPL-03);
  - holders of `leave.record.read` see the whole company, with a department filter, and can switch to
    "Tim saya".
- [ ] Given the filters, then they cover the type and "Tampilkan yang menunggu" (on by default).
- [ ] Given a person in the list, then tapping them opens the LEV-05 detail when the viewer may read it
      (an approver of that request or HR). Otherwise a sheet shows the name, type, dates and status,
      without the reason or the attachment.
- [ ] Given someone outside the viewer's scope, then they never appear, and `scope=company` without
      the permission returns `403` `FORBIDDEN`.
- [ ] Given company A, then nothing from company B appears (isolation suite).
- [ ] At 360 px the week view is a strip of seven day chips (44 px) with counts and the selected day's
      list below. Nothing scrolls horizontally.

### Business rules and edge cases
- **Data:** the active `leave_request_days` of pending and approved requests in the range, with their
  types. Recounted or freed days disappear at once.
- **The team** is resolved when the request is made, through the PPL-03 query in the people lookup
  port (`DirectoryReader`), as in ATT-09. A manager stops seeing a person who moves to another manager.
- **Type names are shown** to managers and HR, the same audience as team attendance (ATT-09). Showing
  the calendar to colleagues is not in the MVP (open question 1).
- **Ended employments** appear for the dates they were active.
- **Range:** at most 42 days per call, enough for a six-week month grid.
- **Days with no leave** are not returned, so the response stays small.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Calendar of own reports | implicit for managers | team |
| Calendar of the whole company | `leave.record.read` | company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/leave/calendar` | `?from=&to=&scope=direct\|all\|company&departmentId=&leaveTypeId=&includePending=` → `{ from, to, holidays: [{ date, name }], days: [{ date, entries: [{ employee: { id, fullName, avatarUrl, positionTitle }, leaveType: { id, name, color }, portion, status, requestId }] }] }` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Cuti · Tim (`/$company/leave/team`) | "Minggu"/"Bulan" SegmentedControl; week switcher; scope chips; a filter sheet; the day strip with counts; person cards for the selected day; the month grid with count badges | Week grid: one row per person who is off that week, seven day columns, colored bars; the month grid | Week grid with the selected request in a side panel; month grid with names on hover and focus |

### Notifications and jobs
- None.

### Audit
- Reads only. Nothing to audit.

### Tests
- Unit: building the week and month structures; scope resolution.
- Integration: the scope follows the manager tree; `scope=company` needs the permission; pending
  entries are hidden when asked; tenant isolation.
- E2E:
  - Andi sees Budi's approved leave and Siti's pending half day this week, then switches to the month;
  - an HR Admin filters by department;
  - responsive checks.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #54, with LEV-06.
  - **Manager scopes** drop reports whose employment has ended.
  - **A viewer who is neither a manager nor holds `leave.record.read`** gets `scope: direct` with empty
    days.
  - **`scope=company`** without `leave.record.read` is refused with `403`.
  - **Ranges:** a range longer than 42 days is refused with `DATE_RANGE_TOO_LONG`.
  - **`canOpen`** was added to calendar entries in erp-api #56. It is true for the requester, a
    participant in the request's approval or in one of its cancellations, or a holder of
    `leave.record.read`. `LeaveRequestViews.relations()` decides it, and also decides who may read
    `GET /leave-requests/{id}`, so the two cannot disagree. Participants are read through the engine's
    `participantIn`, so leave never queries approval tables.
- **Web:** built in erp-web #47, with LEV-06.
  - **Views:**
    - phones: a week strip of day chips;
    - from 768 px: a grid of people by day;
    - a month view at every width.
  - **Entries** open in a sheet at every width.
  - **Filters:**
    - they sit inline;
    - the type filter is built from the loaded entries.
  - **"Lihat pengajuan"** shows in the entry sheet when `canOpen` is true (erp-web #49). Otherwise the
    sheet shows the name, type, dates and status only.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Colleagues.** Should employees see their own team's leave, for example to plan theirs? Proposed:
   not in the MVP; later with the type hidden ("Cuti").
2. **Pending requests.** Proposed: shown to managers by default, marked "Menunggu".
3. **Type names.** Proposed: managers see the type names of their reports' leave, including sick
   leave, as in team attendance.

---

## LEV-08 — HR leave administration

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an HR Admin, I want an overview of every employee's balance, so that I can answer questions and
  spot problems.
- As an HR Admin, I want to adjust a balance with a reason, so that I can fix mistakes and record
  agreed exceptions.
- As an HR Admin starting with the ERP, I want to import each employee's remaining leave from a
  spreadsheet, so that balances are right from day one.
- As an HR Admin, I want to grant an entitlement to many employees at once, so that one-off grants take
  minutes.
- As an HR Admin, I want to record leave for an employee who cannot do it, and cancel leave when needed,
  so that the record matches reality.
- As an HR Admin, I want leave reports in XLSX or CSV, so that payroll and management get the numbers.

### Acceptance criteria
- [ ] Given "Kelola" (`/$company/leave/manage`), then it has three views, each with filters and
      "Ekspor":
  - **Saldo:** one row per employment for one tracked type (default `ANNUAL`) and one leave year
    (default the current one), with Hak, Terbawa, Terpakai, Terjadwal, Menunggu, Penyesuaian, Hangus,
    Saldo and Tersedia. The filters are department, work location, employment type, employment status
    (active or ended) and search. An ended employment shows its final balance, labelled "Saldo
    akhir".
  - **Pengajuan:** every leave request in a period of up to 12 months. The filters are status, type,
    department, origin and search. Rows open the LEV-05 detail.
  - **Mutasi:** the ledger rows of a period of up to 12 months. The filters are entry type, leave type,
    department and search.
- [ ] Given an employee in the list, then their page (`/$company/leave/manage/employees/$employeeId`)
      shows the LEV-06 balance cards and ledgers, their requests, and the actions below.
- [ ] Given "Sesuaikan saldo" with:
  - a tracked type;
  - the leave year (the employee's current or next one);
  - days (± in steps of 0.5, not 0, at most 365);
  - a reason code (`correction`, `extra_grant`, `payout`, `other`);
  - a note of 10–500 characters;
  
  and an `Idempotency-Key`, then one `adjustment` row is written and audited, and the employee gets
  `leave.balance.adjusted`.
  - A balance that would fall below `−negativeLimitDays` asks for a confirmation ("Saldo akan menjadi
    −2 hari") and is allowed.
  - A closed leave year returns `409` `LEAVE_PERIOD_CLOSED`.
  - For an ended employment, only the leave year of its end date is allowed, with the reason codes
    `payout` and `correction`.
- [ ] Given "Beri hak cuti massal", then a wizard asks for:
  - a tracked type and a leave year;
  - the mode: "Sesuai kebijakan" (the policy's grant, prorated as the tick would) or "Jumlah tetap"
    (days);
  - the employees: all eligible, a department, or a picker;
  - a note.
  
  `POST /leave/bulk-grants/preview` lists each employee with their days, or a skip reason:
  `not_eligible`, `already_granted`, `employment_ended`, `before_start_date`.
  
  Confirming writes, in one transaction, for at most 1,000 employees:
  - `grant` rows with the tick's keys in policy mode, so the tick never grants that year again;
  - `adjustment` rows with `extra_grant` in fixed mode.
  
  It records `leave_bulk_grants` and is audited.
- [ ] Given "Impor saldo awal", then it follows the PPL-04 steps (template, upload, background
      validation, preview, confirm, background commit, result with an error report) with:
  - the template columns `nomor_pegawai`, `kode_cuti`, `saldo`, `saldo_terbawa` (optional),
    `terbawa_berlaku_sampai` (optional) and `catatan` (optional);
  - files of at most 5 MB and 5,000 rows;
  - row checks:
    - an active employee number in the company;
    - an active tracked type code;
    - `saldo` from −365 to 365 in steps of 0.5;
    - `saldo_terbawa` from 0 to `saldo`;
    - a carry-over expiry on or after `leave_start_date`;
    - no duplicate employee and type in the file;
    - no opening balance already recorded for that employee and type (`OPENING_BALANCE_EXISTS`);
  - for each valid row, in the leave year that contains `leave_start_date`: an `adjustment` of
    `saldo − saldo_terbawa` (`opening_balance`), and a `carry_over` of `+saldo_terbawa` with its
    `expires_on`.
- [ ] Given "Catat cuti pegawai" (`leave.request.manage`), then the LEV-04 form opens with an employee
      picker and a required "Catatan HR". Saving:
  - creates an `approved` request with `origin = hr` and no approval instance;
  - writes its usage, and ATT-13 recomputes the days;
  - sends the employee `leave.request.recorded`.
  
  It skips the notice, backdating and attachment rules, and keeps the others (LEV-02).
- [ ] Given "Batalkan cuti" (`leave.request.manage`) on a pending or approved request, with a reason of
      5–500 characters (`POST /leave-requests/{id}/hr-cancel`), then:
  - a pending one is cancelled through `ApprovalEngine.cancel` with the HR user as actor and `admin`;
  - an approved one is cancelled directly: a full reversal, inactive days, `cancel_kind = hr`. Its
    pending cancellation, if any, is cancelled through the engine first.
  
  The employee gets `leave.request.cancelled_by_hr`.
- [ ] Given "Ekspor" on any view, then the current view and filters download as XLSX or CSV:
  - headers in the downloader's language;
  - CSV cells that look like formulas prefixed with `'`, and XLSX cells as typed strings, as in ATT-10;
  - more than 100,000 rows returns `422` `EXPORT_TOO_LARGE` (`rowCount`, `maxRows`);
  - file names such as `cuti-saldo-DF-2026.xlsx`, `cuti-pengajuan-DF-2026-12.csv` and
    `cuti-mutasi-DF-2026-12.xlsx`.
  
  Each export is audited with its view, filters, format and row count.
- [ ] Given "Rekonsiliasi", then the LEV-03 screen opens.
- [ ] Given company A, then nothing from company B appears in any view, import or export (isolation
      suite).
- [ ] On phones the views render as cards with a filter sheet. Wide tables start at 1024 px.

### Business rules and edge cases
- **Opening balances.** The company starts the ERP on `leave_start_date` (LEV-02).
  - The import records each employee's remaining days as of that date. A small company can instead
    enter them one by one with "Sesuaikan saldo" and the reason code `opening_balance`.
  - The Kelola page shows "Saldo awal belum diisi" while no opening balance exists and the start date
    is less than 60 days old.
- **Payout at the end of an employment.** The "Saldo" view with "Berakhir" lists the final balances.
  When payroll pays unused leave (uang penggantian hak), HR zeroes the balance with a `payout`
  adjustment. The payment itself is outside this module.
- **HR-recorded leave** never goes through approval, so APR-02's "Pengajuan" list does not show it. It
  shows in "Cuti saya" with "Dicatat oleh HR".
- **One import at a time** per company: `409` `IMPORT_IN_PROGRESS`, as in PPL-04. Imports and their
  files are deleted after 30 days. The ledger rows stay.
- **Exports** reuse `write-excel-file` and the CSV writer
  ([ADR 0011](../../adr/0011-spreadsheet-import-libraries.md)), so there is no new dependency.
- **Health information.** Exports name leave types, so they need `leave.report.export` and are
  audited, as personal-data exports are ([security](../../04-engineering/security.md)).
- **Pagination:** the views use cursor pagination with 50 rows per page. Exports are not paginated.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Saldo and Mutasi views, employee pages, ledgers | `leave.balance.read` | company |
| Pengajuan view, any request's detail | `leave.record.read` | company |
| Adjust, bulk grant, import opening balances, run the reconciliation | `leave.balance.adjust` | company |
| Record leave for an employee, cancel any request | `leave.request.manage` (new; `company_admin`, `hr_admin`) | company |
| Export | `leave.report.export` (new; `company_admin`, `hr_admin`) | company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/leave/balances` | `?leaveTypeId=&periodStart=&departmentId=&workLocationId=&employmentType=&employmentStatus=&q=&limit=&cursor=` → rows |
| GET | `/api/v1/leave-requests` | `?status=&from=&to=&leaveTypeId=&departmentId=&origin=&employeeId=&q=&limit=&cursor=` → rows |
| GET | `/api/v1/leave/ledger` | `?from=&to=&entryType=&leaveTypeId=&departmentId=&q=&limit=&cursor=` → rows |
| GET | `/api/v1/leave/employees/{id}/balances` | The LEV-06 balance shape for one employee |
| POST | `/api/v1/leave/employees/{id}/adjustments` | Header `Idempotency-Key`. `{ leaveTypeId, periodStart, days, reasonCode, note }` → `201` the row and the new balance |
| POST | `/api/v1/leave/employees/{id}/leave-requests` | Header `Idempotency-Key`. The LEV-04 body plus `hrNote` → `201` an approved request |
| POST | `/api/v1/leave-requests/{id}/hr-cancel` | `{ reason }` → the request |
| POST | `/api/v1/leave/bulk-grants/preview` | `{ leaveTypeId, periodStart, mode, days?, employeeIds? \| departmentId? }` → `{ items: [{ employeeId, days \| null, skipReason }] }` |
| POST | `/api/v1/leave/bulk-grants` | Header `Idempotency-Key`. Same body plus `note` → `201` `{ id, granted, skipped }` |
| GET | `/api/v1/leave-balance-imports/template` | `?format=xlsx\|csv` → the template |
| POST | `/api/v1/leave-balance-imports` | `{ fileId }` → `{ id, status }` |
| GET | `/api/v1/leave-balance-imports/{id}`, `/rows` | Status and counts; rows `?status=&limit=&cursor=` |
| POST | `/api/v1/leave-balance-imports/{id}/confirm`, `/cancel` | Start the commit, or cancel before it |
| GET | `/api/v1/leave-balance-imports/{id}/error-report` | CSV of invalid and skipped rows with errors |
| GET | `/api/v1/leave/reports/{view}/export` | `view` is `balances`, `requests` or `ledger`; the view's filters plus `format=xlsx\|csv` → file download |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Cuti · Kelola (`/$company/leave/manage`) | SegmentedControl "Saldo", "Pengajuan", "Mutasi"; type and year chips; "Filter" sheet; employee cards with key numbers; "Ekspor" in the top bar; overflow menu: "Beri hak cuti massal", "Impor saldo awal", "Catat cuti pegawai", "Rekonsiliasi" | Two-column cards | Tables with sticky headers, filters in a toolbar, the actions as toolbar buttons |
| Pegawai (`/$company/leave/manage/employees/$employeeId`) | Balance cards, requests, ledger; "Sesuaikan saldo" and "Catat cuti" in a StickyActionBar | Same | Page with balances on the left and the ledger on the right |
| Sesuaikan saldo | Bottom sheet: type, leave year, a "Tambah"/"Kurangi" SegmentedControl, days, reason code, note, the balance after, "Simpan" | Dialog | Dialog |
| Beri hak cuti massal (`/$company/leave/manage/bulk-grant`) | Steps: 1 type, year and mode; 2 employees; 3 preview (counts and cards with skip reasons); 4 confirm sheet; 5 result | Same | Steps with a table preview |
| Impor saldo awal (`/$company/leave/manage/opening-import`) | The PPL-04 steps and components | Same | Same |
| Catat cuti pegawai (`/$company/leave/manage/record`) | The LEV-04 form with an employee picker first and "Catatan HR" | Same | Same |

### Notifications and jobs
- Types (category `leave`):

  | Type | To | In-app | Email | Push | Public text |
  |---|---|---|---|---|---|
  | `leave.balance.adjusted` | The employee | yes | on | off | "Saldo cuti Anda diperbarui oleh HR." |
  | `leave.request.recorded` | The employee | yes | on | on | "HR mencatat cuti untuk Anda pada 10–12 Des 2026." |
  | `leave.request.cancelled_by_hr` | The employee | yes | on | on | "HR membatalkan cuti Anda pada 10–12 Des 2026." |

  Bulk grants in fixed mode send `leave.balance.adjusted` in the app only. Policy-mode grants and
  imports send nothing.
- Jobs: `leave.imports.validate` and `leave.imports.commit` on the `leave` queue, which retry when they
  run before their request commits. A daily cleanup removes imports older than 30 days.

### Audit
- `leave_ledger_entry` · `create` for each adjustment, with the reason code and note.
- `leave_bulk_grant` · `create`, with the counts. Each employee's row is listed in `metadata`.
- `leave_balance_import` · `create`, `validate`, `confirm`, `cancel`, `complete`, `fail`, `purge`, as in
  PPL-04.
- `leave_request` · `record` (HR) and `hr_cancel`, with the HR note or reason.
- `leave_report` · `export`, with the view, filters, format and row count.

### Tests
- Unit: the export columns in `id` and `en`; formula escaping; the import parsing (numbers with a comma
  or a dot, half days, dates); the bulk preview's skip reasons.
- Integration:
  - an adjustment beyond the negative limit, a closed leave year, an ended employment;
  - a policy-mode bulk grant followed by the tick writes nothing twice;
  - the import validates and commits against a seeded company and produces the error report;
  - HR-recorded leave is approved with usage and no instance;
  - an HR cancellation of pending and approved leave, including one with a pending cancellation;
  - `EXPORT_TOO_LARGE`;
  - tenant isolation for the bulk grants and the import tables.
- HTTP: the permission matrix; the download headers.
- E2E:
  - `df18.admin` imports opening balances for DF with one bad row;
  - adjusts Budi's balance;
  - records sick leave for Siti;
  - exports the Saldo view as XLSX;
  - responsive checks.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #55 (migrations `0056` and `0057`).
  - **`leave_bulk_grants`** gains `skipped_count`, and `request_hash` for idempotent replays.
    - `erp_app` has only `SELECT` and `INSERT` on it.
    - The import tables keep `UPDATE` and `DELETE` for the jobs and the cleanup.
  - **`leave_ledger.balance_import_id`** has no foreign key, because imports are purged after 30 days and
    their ledger rows stay.
  - **`periodStart`** accepts any date in the leave year, meaning each employee's leave year that
    contains it. Bulk grants and the views then also work with the join-date anniversary basis.
  - **Policy-mode bulk grants** write exactly what the accrual tick would, with the tick's idempotency
    keys, so the tick never grants twice.
    - Upfront and milestone policies get grant rows.
    - Monthly policies get every month's accrual rows for the year at once.
  - **Adjustments below the negative limit** are always accepted. The API has no confirmation flag: the
    web asks before saving, and the reconciliation reports the result as a warning.
  - **Note lengths:**
    - a bulk grant needs a note of 10 to 500 characters in both modes;
    - `hrNote` is 3 to 500.
  - **Opening balances** for people hired later go into the leave year of the later of the leave start
    date and the join date.
  - **The requests export** leaves out the free-text reason, because it may contain health information.
  - **Import files** (purpose `import`) can be uploaded and downloaded with `people.employee.manage` or
    `leave.balance.adjust`.
  - **Jobs** on the `leave` queue:
    - `leave.imports.validate` and `leave.imports.commit`, queued as the last step of the request's
      transaction;
    - `leave.imports.cleanup`, daily at 03:30 WIB, which removes imports after 30 days.
  - **HR's leave preview,** `POST /leave/employees/{id}/leave-requests/preview` (`leave.request.manage`),
    was added in erp-api #56. It applies the rules of the HR submission and returns the LEV-04 preview.
    With HR rules there is no notice, backdating or attachment rule, so `attachment.required` is always
    false.
  - **`GET /leave-settings`** gains `openingBalanceRecorded`. The web shows the missing opening balance
    warning while it is false and the leave start date is less than 60 days ago.
- **Web:** built in erp-web #48.
  - **Kelola** (`/$company/leave/manage`) has the views "Saldo", "Pengajuan" and "Mutasi".
    - Each view has filters and an XLSX or CSV export.
    - From 1024 px the filters sit inline. On phones the actions are in an overflow menu.
  - **The employee page** is `/$company/leave/manage/employees/$employeeId`. Its balance cards choose
    which ledger is shown.
  - **The adjustment sheet** asks for confirmation before a balance goes below the negative limit.
  - **The bulk grant** (`/leave/manage/bulk-grant`) takes its note on the preview step.
  - **The opening-balance import** (`/leave/manage/opening-import`) follows the PPL-04 steps.
  - **"Catat cuti pegawai"** (`/leave/manage/record`) uses the LEV-04 form with an employee picker and
    "Catatan HR". Its live preview uses HR's preview endpoint (erp-web #49).
  - **HR "Batalkan cuti"** is on the leave detail.
  - **The reconciliation page** links back to Kelola.
- **Full-stack check (2026-12-04):**
  - HR recorded sick leave for Rina, with the preview showing "1 hari kerja", and it showed "Dicatat oleh
    HR";
  - HR adjusted her balance by +1;
  - HR ran a bulk grant preview and exported the "Saldo" view (`cuti-saldo-DF-2026.xlsx`);
  - Rina got "HR mencatat cuti Anda" and "Saldo cuti diperbarui" by email and in the bell;
  - her Today card read "Hari ini Anda cuti (Sakit). Absen tetap dicatat.".

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Opening balances.** Proposed: the import, with manual adjustments as the alternative for small
   companies.
2. **HR-recorded leave.** Proposed: approved at once, without the approval flow, and the employee is
   told.
3. **HR cancellation.** Proposed: HR can cancel approved leave directly, with a reason.
4. **Adjustments below the negative limit.** Proposed: allowed for HR, after a confirmation.
5. **Bulk grants.** Proposed: synchronous, up to 1,000 employees at a time.
6. **Who administers leave.** Proposed: Company Admins and HR Admins hold every `leave.*` admin
   permission.
