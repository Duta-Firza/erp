# HR Extended

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

HR extended (HRX) is the first Phase 5 epic. It adds the HR work that sits around attendance and
leave:
- requests that go through the approval engine: overtime (HRX-01), reimbursements (HRX-02) and
  business trips (HRX-08);
- the personnel file: employee documents (HRX-03) and employment contracts with expiry reminders
  (HRX-04);
- company communication and structure: announcements (HRX-05) and the org chart (HRX-06);
- onboarding and offboarding checklists (HRX-07).

The owner asked for all eight specs at once on 2026-12-15, to be built in four batches:
1. HRX-01 and HRX-02;
2. HRX-03 and HRX-04;
3. HRX-05 and HRX-06;
4. HRX-07 and HRX-08. HRX-08 settles its costs through HRX-02.

The rules below are shared by every HRX feature. Each feature then owns its tables, listed in its own
"Data model" section.

- **Users:**
  - **Employees** request overtime, reimbursements and business trips, keep their own documents, read
    announcements, browse the org chart and complete their checklist tasks.
  - **Managers and other approvers** decide in the approvals inbox (APR-02), as for leave.
  - **HR Admins and Company Admins** configure the policies and types, keep the personnel file,
    publish announcements and run the checklists.
  - **Finance Admins** (`finance_admin`, a new assignable company role in HRX-02, with 2FA required like
    the other admin roles) pay approved reimbursements and trip advances.
- **Code modules** (erp-api `src/<module>/`, erp-web `src/modules/<module>/`):

  | Feature | Module | Permission prefix |
  |---|---|---|
  | HRX-01 Overtime | `overtime` | `overtime.` |
  | HRX-02 Reimbursements | `expenses` | `expenses.` |
  | HRX-03 Employee documents | `documents` | `documents.` |
  | HRX-04 Contracts | `people` (the employment record already lives there) | `people.contract.` |
  | HRX-05 Announcements | `announcements` | `announcements.` |
  | HRX-06 Org chart | `people` (read-only, no tables) | `people.directory.read` (existing) |
  | HRX-07 Checklists | `checklists` | `checklists.` |
  | HRX-08 Business trips | `travel` | `travel.` |

  `PERMISSION_MODULES` gains `overtime`, `expenses`, `documents`, `announcements`, `checklists` and
  `travel`.
- **Module boundaries** ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)).
  Dependencies point one way. When a lower module needs data from a higher one, it declares a
  read-only port and the higher module implements it, as attendance does with `LeaveDays` (ATT-13).
  When a lower module must react to a higher one, it exports a hook the higher module registers with,
  as people does with `EmploymentChanges`.
  - `overtime` depends on attendance, approvals, people, org (job levels), files and notifications, and
    listens to `EmploymentChanges` and `WorkCalendarChanges`. Attendance declares the port
    `OvertimeEntries`, which overtime implements;
  - `expenses` depends on approvals, people, files and notifications. It declares the port
    `ExpenseClaimLinks` and the hook `ExpenseClaimEvents`, which travel implements and registers with;
  - `travel` depends on expenses, attendance, approvals, people, org (job levels), files and
    notifications, and listens to `EmploymentChanges`. It reads attendance's `LeaveDays` and asks
    attendance to recompute trip days. Attendance declares the port `TripDays`, which travel implements;
  - `documents` depends on people, files and notifications, and listens to `EmploymentChanges`. It
    exports the hook `DocumentChanges` (`documentsChanged`, `requirementsChanged`) and the read-only
    check `missingRequired(companyId, employeeId)`;
  - `announcements` depends on org, people, files and notifications;
  - `checklists` depends on people, documents, iam, org (department filters) and notifications, and
    listens to `EmploymentChanges` and `DocumentChanges`;
  - `people` (contracts and the org chart) uses files and notifications, never an HRX module.
- **Approval request types:** `overtime_request` (HRX-01), `expense_claim` (HRX-02) and
  `business_trip` (HRX-08) join the engine's `ApprovalRequestType`, the database check and the OpenAPI
  enum. Each registers a handler, following the engine contract in [approvals.md](approvals.md).
  - Each maps the engine's cancel reasons (`withdrawn`, `admin`, `requester_left`, `expired`) to its
    own cancel kind in one table, as LEV-05 does;
  - cards keep to the contract's six facts at most.
  - A company without its own flow for a type uses the engine's `DEFAULT_FLOW` (the direct manager),
    so nothing is seeded. "Alur persetujuan" lists the new types, and APR-01's role step can name
    `finance_admin`.
  - APR-02's "Ajukan" sheet gains "Lembur", "Reimbursement" and "Perjalanan dinas". Their requests
    appear on "Pengajuan" and in the inbox with no engine change.
- **Money** ([ADR 0018](../../adr/0018-money-as-integer-rupiah.md)):
  - amounts are whole rupiah, stored as `bigint` in columns named `*_amount`, with a `currency`
    column fixed to `IDR` by a check constraint, so other currencies can come later without a rename;
  - the API sends integers, never strings or decimals;
  - the web formats them with `Intl.NumberFormat` (`Rp 150.000`), and money inputs accept only
    digits, with the thousands separator shown while typing.
- **Personal data** (UU PDP, [privacy.md](../../04-engineering/privacy.md)):
  - documents, contracts, receipts and claims are personal data. Each feature adds its row to the data
    inventory and its records to `privacy:export`;
  - push and email never carry amounts, receipts, reasons, document numbers or document types that
    can reveal health information. The in-app text, behind the sign-in, may show more;
  - identity numbers (NIK, KK, NPWP, BPJS, passport, SIM, bank account) are encrypted at rest under
    their own key, and shown masked (`•••• 1234`) unless the reader may see them in full (HRX-03,
    [ADR 0019](../../adr/0019-field-encryption-for-identity-numbers.md));
  - the personnel file keeps copies only: an employer may not hold a worker's original ijazah or
    personal documents (UU 27/2026 Pasal 78).
- **Files:** each feature names its `files.purpose` values: `expense_receipt` (HRX-02),
  `employee_document` (HRX-03), `employment_contract` (HRX-04), and `announcement_attachment` with the
  group-scoped `broadcast_attachment` (HRX-05). HRX-01 and HRX-08 reuse `request_attachment`. They follow
  PLT-02's upload flow, are downloaded only through their feature's endpoints, and their access rules
  are added to `file-access.ts`.
- **Notifications** (PLT-04):
  - the new categories are `hr` ("Kepegawaian": documents, contracts and checklists) and
    `announcements` ("Pengumuman");
  - overtime uses `attendance`, and reimbursements and trips use `requests`;
  - every new type states its in-app, email and push defaults and its public text;
  - "HR" as an audience (reminders, digests, task pools) means the holders of the company roles
    `hr_admin` and `company_admin` in that company (`CompanyRoleAssignmentsService.holderUserIds`, as
    APR-01's role steps), plus `finance_admin` where a feature says so. It is never "every holder of a
    permission", because a Group Super Admin holds every permission in every company.
- **Statutory defaults** follow UU 27/2026 tentang Pelindungan Ketenagakerjaan, in force since
  28 October 2026, and PP 35/2021 where it does not conflict (see the legal basis in
  [leave.md](leave.md#legal-basis-as-of-2026-12-03)). Only some articles could be read in the published
  text; the rest come from legal summaries. Every value is a per-company setting with that default, and
  HR and counsel check them against the official text before rollout, as LEV-01 did.
- **Navigation** (`erp-web/src/app/navigation.ts`). The bottom tab bar is unchanged; on phones the new
  pages are reached from "Lainnya", the "Ajukan" sheet and Home cards.

  | Entry | Path | Tablet and desktop | Phones |
  |---|---|---|---|
  | Pengumuman (HRX-05) | `/$company/announcements` | `main`, after "Beranda", with the unread badge | "Lainnya", Home card |
  | Reimbursement (HRX-02) | `/$company/expenses` | `main`, with the to-pay count for payers | "Lainnya", "Ajukan" |
  | Perjalanan dinas (HRX-08) | `/$company/trips` | `main`, with the advances-to-pay count for payers | "Lainnya", "Ajukan" |
  | Tugas (HRX-07) | `/$company/tasks` | `main`, with the overdue badge, for people who have or had tasks | "Lainnya", Home card |
  | Lembur (HRX-01) | `/$company/attendance/overtime` | A sub-tab of "Absensi" | The same, and "Ajukan" |
  | Struktur organisasi (HRX-06) | `/$company/org-chart` | `main`, after "Direktori" | "Lainnya", the directory |
  | Dokumen saya (HRX-03) | `/$company/more/documents` | The More page ("Lainnya", in the `account` group), next to "Data kepegawaian saya" | The same |
  | Kelengkapan dokumen, Kontrak berakhir, Onboarding & offboarding (HRX-03, HRX-04, HRX-07) | `/$company/people/documents`, `/contracts`, `/checklists` | Links from "Pegawai" | The same |
  | Settings: lembur, reimbursement, perjalanan dinas, jenis dokumen, kontrak, template checklist | `/$company/settings/overtime`, `/expenses`, `/travel`, `/documents`, `/contracts`, `/checklists` | `company`, `desktopOnly`, like the existing settings pages | "Lainnya" |
  | Pengumuman grup (HRX-05) | `/group/announcements` | `group` | `/group/more` |

  HR's views of one employee become the tabs "Dokumen", "Kontrak" and "Checklist" of PPL-01's employee
  detail (`/$company/people/$employeeId?tab=documents|contracts|checklists`, next to the existing
  `positions` and `schedule`). The directory profile (PPL-03) shows none of them.
- **Home** follows OPS-08:
  - a new Home card either loads with the Home loader inside its layout wait, or sits below the
    existing content, so the first paint never shifts;
  - the cards from the top: the Today card, the leave card, "Tugas kamu" (HRX-07), "Pengumuman"
    (HRX-05), the push prompt, then HR's "Kontrak segera berakhir" (HRX-04);
  - "Tugas kamu" and "Pengumuman" join the layout wait. "Kontrak segera berakhir" sits at the end and
    hides at zero. The Today card gains the overtime hint and the trip line (HRX-01, HRX-08) from data
    it already loads;
  - the Lighthouse gate (ADR 0017) must still pass.
- **Every page** handles the loading, empty, error, offline and no-access states with BILO (BRD-01),
  speaks in the friendly professional voice (BRD-02), has a Bantuan article (OPS-06), and is listed in
  `e2e/routes.ts`.
- Every mutation is audited (PLT-01). Every tenant table has `company_id` and forced RLS
  ([ADR 0009](../../adr/0009-rls-session-contexts.md)), and joins the isolation suite.

## Shared data model

HRX has no table shared by several features. Each feature lists its tables in its "Data model"
section. The changes to other modules are:
- **approvals:**
  - `approval_instances.request_type` and `approval_flows.request_type` accept the three new request
    types, each added by its feature's migration (HRX-01, HRX-02, HRX-08);
  - the request nouns of APR-01's notifications gain "lembur", "reimbursement" and "perjalanan dinas";
  - the role step (`StepResolver.role` and its zod enum) accepts `finance_admin`;
- **iam:** the role `finance_admin` (HRX-02) joins `SYSTEM_ROLES`, `ASSIGNABLE_COMPANY_ROLE_CODES` and the
  2FA-required roles (`iam/mfa/mfa-requirement.ts`); `PERMISSION_MODULES` gains the six new modules;
- **people:**
  - `employees.employment_type` and `employees.contract_end_date` become derived from the current
    contract, and PPL-01's PATCH refuses them with `CONTRACT_MANAGED` (HRX-04);
  - `EmploymentChangeListener` gains `employmentCreated`, `employmentEndRecorded` and
    `employmentTypeChanged`, and `reportingChanged` gains the affected `employeeIds` (HRX-03, HRX-04,
    HRX-07);
- **attendance:** `attendance_days.status` gains `business_trip`, with a `business_trip_id` (HRX-08);
  the ports `OvertimeEntries` (HRX-01) and `TripDays` (HRX-08) feed the day, Today, the team view and
  the ATT-10 recap;
- **platform:**
  - `files.purpose` accepts the purposes listed above;
  - `notifications.category` accepts `hr` and `announcements`;
  - the OPS-05 secret box moves from `src/iam/mfa/` to `src/common/crypto/`, with its additional-data
    argument renamed to `aad` and MFA's behaviour unchanged, so HRX-03 reuses it with
    `PII_ENCRYPTION_KEY`;
  - `privacy:export` adds documents (metadata and masked numbers only), contracts, checklist tasks,
    claims, trips, overtime and announcement receipts;
- **org:** `CompanyLifecycle` creates each new company's HRX settings and seeded types;
- **group-scoped:** `announcement_broadcasts` (HRX-05) has no `company_id` and no RLS, like
  `feedback`. A broadcast writes one announcement per company, each in its own tenant transaction.

---

## HRX-01 — Overtime requests

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As an employee, I want to request overtime from my phone, before or after I work it, and see at once
  how long it counts and how much of the daily and weekly limit is left, so that I do not have to fill
  in a paper form.
- As an approver, I want each overtime request to show the schedule, the clock-out and the week's
  overtime so far, so that I can judge it quickly.
- As an HR Admin, I want overtime to follow the company's rules and the legal limits, so that we stay
  within the law.
- As an HR Admin, I want to correct the approved minutes with a reason, and to record overtime that was
  ordered on paper, so that the record matches what really happened.
- As an HR Admin, I want a period recap with the hours split by day kind and the statutory weighted
  hours, so that payroll (PAY, later) can pay overtime without recounting.

### Data model
**`overtime_policies`** (tenant, one row per company, created with the company through
`CompanyLifecycle` and by the migration for existing companies)

| Column | Type | Rules |
|---|---|---|
| `company_id` | `uuid` | Primary key |
| `enabled` | `boolean` | Default `true`. When `false`, "Lembur" is hidden and submissions return `OVERTIME_DISABLED` |
| `timing` | `text` | `before`, `after` or `either` (default) |
| `max_backdate_days` | `int` | 0–60, default 7. How many days after the work date an after-the-fact request may be sent |
| `max_advance_days` | `int` | 0–90, default 30 |
| `min_minutes` | `int` | 15–240, default 30 |
| `rounding_minutes` | `int` | 1, 15, 30 or 60, default 15. Requested minutes are rounded **down** |
| `workday_limit_minutes` | `int` | 60–720, default 240 (UU 27/2026 Pasal 116: 4 hours a day) |
| `week_limit_minutes` | `int` | 60–3600, default 1080 (18 hours a week, workdays only) |
| `rest_day_limit_minutes` | `int` null | 60–1440. `null` (default) uses the statutory maximum of the day (below) |
| `enforce_limits` | `boolean` | Default `true`: a limit blocks. `false`: a limit only warns |
| `cap_to_attendance` | `boolean` | Default `false`. When `true`, payable minutes never exceed the minutes the attendance supports |
| `attachment_mode` | `text` | `none`, `optional` (default) or `required` |
| `excluded_employment_types` | `text[]` | Default `{}`. Values of `employees.employment_type` |
| `excluded_job_level_ids` | `uuid[]` | Default `{}`. Job levels (ORG-06) without overtime: the "jabatan tertentu" of PP 35/2021 Pasal 27, and the jobs UU 27/2026 Pasal 116(4) exempts |
| `updated_at`, `updated_by` | | |

**`overtime_requests`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id` | `uuid` | |
| `work_date` | `date` | The attendance day the overtime belongs to (as ATT-04's `local_date`) |
| `timezone` | `text` | The employee's attendance timezone on that date |
| `start_time`, `end_time` | `text` | `HH:mm` |
| `end_next_day` | `boolean` | The end falls on the next date. The span is at most 24 hours |
| `start_at`, `end_at` | `timestamptz` | Derived from the date, times and timezone |
| `day_kind` | `text` | `workday`, `rest_day` or `holiday` (below) |
| `week_days` | `smallint` | 5 or 6: the working days a week of the schedule in force (ATT-02); 7-day or shorter schedules count as 5 |
| `short_day` | `boolean` | A holiday that falls on the shortest working day of a 6-day schedule |
| `requested_minutes` | `int` | After rounding |
| `approved_minutes` | `int` null | Set on approval; lowered by HR adjustments |
| `reason` | `text` | 10–500 chars |
| `attachment_file_id` | `uuid` null | A `request_attachment` file (PLT-02), as in LEV-04 |
| `status` | `text` | `pending`, `approved`, `rejected`, `cancelled` |
| `origin` | `text` | `self` (through approval) or `hr` (recorded directly) |
| `approval_instance_id` | `uuid` null | Composite foreign key into `approval_instances`. Null for `origin = hr` |
| `cancel_kind` | `text` null | `withdrawn`, `expired`, `requester`, `hr`, `employment_ended` (below) |
| `decided_at`, `decided_by`, `decision_note`, `cancelled_at` | | `decision_note` keeps the rejection reason or the HR note |
| `idempotency_key`, `request_hash` | `text`, `bytea` | Unique on `(company_id, employee_id, idempotency_key)` |
| timestamps, actors | | |

- A `btree_gist` exclusion on `(company_id, employee_id, tstzrange(start_at, end_at))` where the
  status is `pending` or `approved`: two active requests never overlap.
- Indexes: `(company_id, status, work_date)`, `(company_id, employee_id, work_date)`.
- `erp_app` has no `DELETE`.

**`overtime_adjustments`** (tenant, append-only): `id`, `company_id`, `request_id`, `from_minutes`,
`to_minutes`, `reason` (10–500), `created_by`, `created_at`. `erp_app` has only `SELECT` and `INSERT`.

**Ports** ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)): attendance
declares the read-only port **`OvertimeEntries`**, and overtime implements and registers it, as leave
does with `LeaveDays`. It has two methods:
- `entries({ companyId, employeeIds, from, to, statuses })` →
  `[{ employeeId, workDate, requestId, status, startAt, endAt, minutes }]`, where `minutes` is the
  approved minutes for `approved` and the requested minutes for `pending`;
- `offer({ companyId, employeeId, date })` → `{ canRequest, minMinutes }`. `canRequest` is true when
  the policy is on, the employee is eligible, and the date is inside the request window for its
  timing. Attendance uses it for `canRequestOvertime` and the Today hint, so those never read the
  policy themselves.

Without a source, attendance sees no overtime and offers none.

**Dependencies:** overtime reads job levels (org, through the primary position), the schedule,
calendar and clock pairs (attendance), the employment (people), and listens to attendance's
`WorkCalendarChanges` and people's `EmploymentChanges`.

### Acceptance criteria
- [ ] Given startup, then the module registers the `overtime_request` handler with the
      `ApprovalHandlerRegistry`, and the `OvertimeEntries` source with attendance.
- [ ] Given "Ajukan lembur" (`/$company/attendance/overtime/new?date=`), opened from APR-02's "Ajukan"
      sheet ("Lembur"), the "Lembur" sub-tab of Absensi, or the ATT-08 day detail, then the form asks for
      the date, the start and end times ("Selesai besok" when it crosses midnight), the reason and the
      attachment as the policy says. `GET /me/overtime/rules` gives the policy, the eligibility and the
      earliest and latest dates.
  - An employee who is not eligible does not see "Lembur" in the sheet, and the form says why ("Level
    jabatanmu tidak mendapat lembur. Tanya HR kalau ini keliru.").
- [ ] Given a date and times, then the form calls `POST /overtime/requests/preview` (debounced 300 ms)
      and shows:
  - the day kind ("Hari kerja", "Hari libur mingguan", "Libur nasional: Natal") and the schedule
    ("Jadwal 08:00–17:00");
  - the counted minutes after rounding ("2 j 45 m → 2 j 45 m", or "dibulatkan ke 2 j 30 m");
  - the day's and the week's overtime so far, with the limit ("Minggu ini: 9 j dari 18 j");
  - for a date that has started: the attendance of that day ("Absen pulang 21:10") and the minutes it
    supports ("Didukung absensi: 2 j 45 m");
  - the weighted hours ("Setara 4 j 30 m upah lembur"), labelled as an estimate for payroll;
  - warnings that do not block, and errors that disable "Kirim pengajuan".
- [ ] Given "Kirim pengajuan" with an `Idempotency-Key`, then in one tenant transaction, under the
      employee lock:
  1. every rule below is checked again;
  2. the request is inserted as `pending`;
  3. `ApprovalEngine.submit({ requestType: 'overtime_request', requestId, requesterEmployeeId })` is
     called;
  4. `approval_instance_id` is stored.

  The API answers `201`. When every step was skipped, the request comes back `approved`. Replays and
  reused keys behave as in LEV-04.
- [ ] Given a rule that fails, then:

  | Code | Status | When |
  |---|---|---|
  | `NOT_AN_EMPLOYEE` | 403 | As in ATT-04 |
  | `OVERTIME_DISABLED` | 422 | The policy is off |
  | `OVERTIME_NOT_ELIGIBLE` | 422 | The employment type or the primary position's job level is excluded (`reason`) |
  | `OVERTIME_RANGE_INVALID` | 422 | The end is not after the start, or the span is over 24 hours |
  | `OVERTIME_TOO_SHORT` | 422 | Under `min_minutes` after rounding (`minMinutes`) |
  | `OVERTIME_TIMING_NOT_ALLOWED` | 422 | `before` and the start has passed, or `after` and the end is still ahead (`timing`) |
  | `OVERTIME_BACKDATE_TOO_FAR` | 422 | Against `max_backdate_days` (`earliestDate`) |
  | `OVERTIME_TOO_FAR_AHEAD` | 422 | Against `max_advance_days` (`latestDate`) |
  | `OVERTIME_OUTSIDE_EMPLOYMENT` | 422 | The work date is outside the employment (`joinDate`, `endDate`) |
  | `OVERTIME_OVERLAPS_SCHEDULE` | 422 | On a workday of a fixed schedule, the span overlaps the scheduled hours (`scheduleStart`, `scheduleEnd`) |
  | `OVERTIME_DAILY_LIMIT` | 422 | A workday's active overtime would pass `workday_limit_minutes` (`limitMinutes`, `usedMinutes`) |
  | `OVERTIME_WEEKLY_LIMIT` | 422 | The week's active workday overtime would pass `week_limit_minutes` (`limitMinutes`, `usedMinutes`, `weekStart`) |
  | `OVERTIME_REST_DAY_LIMIT` | 422 | A rest day's or holiday's active overtime would pass its limit (`limitMinutes`, `usedMinutes`) |
  | `OVERTIME_ATTACHMENT_REQUIRED` | 422 | `attachment_mode = required` without a file |
  | `ATTACHMENT_INVALID` | 422 | As in LEV-04 |
  | `OVERTIME_OVERLAP` | 409 | Another active request of the employee overlaps (`conflicts: [{ requestId, workDate }]`) |

  With `enforce_limits = false`, the three limit codes become the warnings `daily_limit`,
  `weekly_limit` and `rest_day_limit`, with the same members.
- [ ] Given warnings, then the request is allowed and the approver sees them in one "Catatan" fact:
  - `attendance_not_covering`: the date has started and the attendance supports less than the request;
  - `no_clock_out`: the day has no closed clock-out yet;
  - `on_leave`: an approved leave covers the date (ATT-13);
  - `daily_limit`, `weekly_limit`, `rest_day_limit`: a limit passed while limits only warn.
- [ ] Given `onApproved(ctx, requestId)`, then, in the decision's transaction, after the engine's
      instance lock:
  1. the employee row is locked and the request read by its own ID. An `approved` request is left as
     it is; one that is not `pending` makes the handler throw `409` `OVERTIME_REQUEST_NOT_PENDING`;
  2. with `enforce_limits`, the daily, weekly and rest-day limits are checked again against the other
     approved requests. On failure the handler throws `409` `OVERTIME_LIMIT_EXCEEDED`, the decision
     rolls back, and the approver reads "Lembur minggu ini sudah melewati batas. Tolak pengajuan ini.";
  3. `approved_minutes` = `requested_minutes`, and the status becomes `approved` with `decided_at`;
  4. the ATT-11 reminder and the ATT-08 views read it through `OvertimeEntries` from then on.
- [ ] Given `onRejected`, then the request becomes `rejected` and keeps the reason. Given
      `onCancelled`, then it becomes `cancelled`, with `cancel_kind` mapped from the engine's
      `ctx.cancelReason`:

  | `ctx.cancelReason` | `cancel_kind` | When |
  |---|---|---|
  | `withdrawn` | `withdrawn` | The requester withdrew it (this module or APR-02) |
  | `admin` | `hr` | An admin cancelled the instance (APR-02) |
  | `requester_left` | `employment_ended` | APR-01 ended the requester's pending instances |
  | `expired` | `expired` | The system ended it |

  Cancellations that do not go through the engine set `cancel_kind` themselves: `requester` and `hr`
  for an approved request (below), and `employment_ended` from `EmploymentChanges`. Both handlers are
  idempotent. The requester withdraws a pending request with `POST /overtime/requests/{id}/withdraw`.
- [ ] Given the requester and an approved request whose work date is today or later, when they choose
      "Batalkan lembur" (`POST /overtime/requests/{id}/cancel`), then it becomes `cancelled`
      (`cancel_kind = requester`) without a new approval, and the approvers who approved it get
      `overtime.request.cancelled`. After the work date the requester gets `409`
      `OVERTIME_CANCEL_TOO_LATE` (`lastDate`), and only HR may cancel it, with a note
      (`cancel_kind = hr`). Cancelling a request that is not approved returns `409`
      `OVERTIME_REQUEST_NOT_APPROVED`.
- [ ] Given the detail (`/$company/attendance/overtime/$requestId`), then it shows the date, the span,
      the day kind, the requested, approved and supported minutes, the weighted hours, the reason, the
      attachment, the adjustments and APR-02's ApprovalTimeline, with
      `can: { withdraw, cancel, replaceAttachment, adjust, hrCancel }`. Only the requester, the
      instance's current and past approvers, and holders of `overtime.record.read` may read it. Everyone
      else gets `404`.
- [ ] Given "Lembur" in Absensi (`/$company/attendance/overtime`), then an employee sees their own
      requests by month (`?view=mine`, the default), with a summary ("Desember: 6 j 30 m disetujui ·
      1 menunggu"). Holders of `overtime.record.read` also get "Semua karyawan" (`?view=all`): every
      request, filtered by status, a period of up to 3 months, department and search; and "Rekap"
      (`?view=recap`). Other filters are search parameters too, so a filtered view can be shared.
- [ ] Given an HR Admin with `overtime.request.manage` on an approved request, when they choose
      "Sesuaikan menit" with new minutes (0 to the requested minutes) and a reason, then an
      `overtime_adjustments` row is written, `approved_minutes` changes, and the employee gets
      `overtime.request.adjusted`. Minutes outside that range return `422`
      `OVERTIME_ADJUSTMENT_INVALID` (`maxMinutes`); a request that is not approved returns `409`
      `OVERTIME_REQUEST_NOT_APPROVED`.
- [ ] Given an HR Admin with `overtime.request.manage`, when they choose "Catat lembur" for an employee
      (from the "Semua karyawan" list or the ATT-09 member day) with a "Catatan HR" of at least
      10 characters and an optional attachment (for example the signed paper order), then the request
      is saved `approved` with `origin = hr` and no instance, the same rules apply except timing and
      the backdate window, and the employee gets `overtime.request.recorded`.
- [ ] Given the recap (`GET /overtime/reports/recap`, `overtime.record.read`), then each employee row
      for the period has:
  - the approved requests and the payable minutes split by day kind;
  - the weighted hours per multiplier (×1.5, ×2, ×3, ×4) and their total;
  - the minutes supported by attendance, and the requests without support.

  "Ekspor" (`overtime.report.export`) downloads the recap or the request list as XLSX or CSV, as ATT-10
  does, with headers in the downloader's language and the `'` prefix for formula-like cells.
- [ ] Given attendance (through `OvertimeEntries`), then:
  - the ATT-08 day detail lists the day's overtime with its status and links to it, and offers "Ajukan
    lembur" when `offer(…).canRequest` is true for the date;
  - the Today card shows "Pulang lebih lambat dari jadwal? Ajukan lembur" after a clock-out at least
    `offer(…).minMinutes` past the scheduled end, when `canRequest` is true and no request covers it;
  - ATT-11's expected end is the later of the day's usual expected end (the scheduled end, or the
    day-off rule's first clock-in plus 9 hours, which also applies on HRX-08 trip days) and the end of
    the day's approved overtime. Overtime before the shift never moves the reminder earlier, and
    nobody is reminded to clock out while working approved overtime;
  - the ATT-10 recap gains `overtimeMinutes` (approved), and the daily view gains `overtime`.

  The ATT-07 status and minutes do not change.
- [ ] Given company A, then company B's requests, adjustments and policy are invisible (isolation
      suite), and `erp_app` cannot change or delete an adjustment.
- [ ] At 360 px the form is full screen with a sticky "Kirim pengajuan", the time pickers are bottom
      sheets, and nothing scrolls horizontally.

### Business rules and edge cases
- **The day kind** comes from attendance's `WorkingCalendar` (ATT-13) for the work date:
  - `holiday`: an observed holiday (ATT-01), whatever the schedule says;
  - `rest_day`: not a working day in the schedule in force;
  - `workday`: otherwise.

  A `WorkCalendarChanges` event re-derives `day_kind`, `week_days` and `short_day` of the pending and
  approved requests in its range, in the job `overtime.requests.reclassify`. The change is audited;
  the request is not checked again.
- **Overtime is time outside the schedule.** On a workday of a fixed schedule the span must end at or
  before the scheduled start, or start at or after the scheduled end. Flexible schedules have no such
  check: their overtime is the span requested.
- **Legal basis.** UU 27/2026 tentang Pelindungan Ketenagakerjaan governs overtime since 28 October
  2026 ([leave.md](leave.md#legal-basis-as-of-2026-12-03)). According to legal summaries, its Pasal 116
  keeps the 4 hours a day and 18 hours a week, the employee's consent with a written or digital order,
  ×1.5 for the first hour and ×2 after it on a workday, and the hourly wage of 1/173 of the monthly
  wage. PP 35/2021 stays in force where it does not conflict, so its rest-day and holiday table is the
  default until Pasal 125 is checked. HR and counsel verify every value against the official text
  before rollout.
- **Limits** count the active (`pending` and `approved`) requests of the employee:
  - per workday: `workday_limit_minutes`;
  - per week (Monday to Sunday of the work date): `week_limit_minutes`, workdays only (PP 35/2021
    Pasal 26: rest-day and holiday overtime do not count);
  - per rest day or holiday: `rest_day_limit_minutes`, or the statutory maximum: 12 hours on a 5-day
    week, 11 hours on a 6-day week, and 9 hours on a short day.
- **Weighted hours** (workdays: UU 27/2026 Pasal 116; rest days and holidays: PP 35/2021 Pasal 31. PAY
  applies the hourly wage of 1/173 of the monthly wage). One pure function turns the payable minutes into minutes per multiplier:

  | Day kind | Week | ×1.5 | ×2 | ×3 | ×4 |
  |---|---|---|---|---|---|
  | Workday | any | first 60 min | the rest | — | — |
  | Rest day or holiday | 5 days | — | first 8 h | 9th hour | 10th–12th hours |
  | Rest day or holiday | 6 days | — | first 7 h | 8th hour | 9th–11th hours |
  | Holiday on the short day | 6 days | — | first 5 h | 6th hour | 7th–9th hours |

  The multipliers are statutory and the same for every company. HR checks them before rollout.
- **Payable minutes** are `approved_minutes`, or, with `cap_to_attendance`, the smaller of
  `approved_minutes` and the supported minutes once the day is no longer `open`.
- **Supported minutes** are the overlap of the requested span with the day's closed clock pairs
  (`attendance_events_active`, ATT-12). They are computed when read, never stored, so a later
  correction updates them.
- **Timing:** `before` needs the start in the future at submission; `after` needs the end in the past;
  `either` allows both. A pending request waiting past its date stays valid.
- **Eligibility** uses the employment type and the job level of the primary position on the day of
  submission. A change later does not touch existing requests.
- **The order and the consent** (UU 27/2026 Pasal 116, PP 35/2021 Pasal 28): the employee's request is
  the consent, and the approval record (or HR's note for `origin = hr`) is the digital order. The detail
  shows both with their times.
- **Leave:** overtime on a day with approved leave is allowed with the `on_leave` warning.
- **Employment end:** pending requests are cancelled by APR-01 (`requester_left`). People's
  `EmploymentChanges` makes the module cancel approved requests whose work date is after the new end
  date (`cancel_kind = employment_ended`).
- **One person in two companies** requests overtime in each company. Limits never add up across
  companies.
- **Cards** (`describe`, in `ctx.locale`):
  - title: "Lembur";
  - subtitle: "2 j 45 m · Hari kerja", "8 j · Libur nasional";
  - period: the work date; link: `attendance/overtime/{id}`;
  - facts, at most 6: "Waktu: 18:00–20:45", "Absensi: pulang 21:10" (or "Belum absen pulang"),
    "Minggu ini: 9 j dari 18 j", "Alasan", "Lampiran", and "Catatan", which joins every warning in
    one line ("Belum didukung absensi · Sedang cuti"). "Catatan" is left out when there is no
    warning.
- **Push and email** use the engine's noun "lembur" with the date. They never carry the reason or the
  minutes.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read the rules, preview, request, withdraw and cancel own overtime, upload an attachment | `overtime.request.create` (new; `employee`) | self |
| Read own requests | authenticated employee | self |
| List and read every request, read the recap | `overtime.record.read` (new; `company_admin`, `hr_admin`) | company |
| Record overtime, adjust minutes, cancel any request | `overtime.request.manage` (new; `company_admin`, `hr_admin`) | company |
| Export | `overtime.report.export` (new; `company_admin`, `hr_admin`) | company |
| Read and change the policy | `overtime.policy.update` (new; `company_admin`, `hr_admin`) | company |
| Approve or reject | the approval engine's assignees (APR-01) | assigned |

The `request_attachment` upload rule gains `overtime.request.manage` next to `leave.request.manage`,
for the attachment of "Catat lembur".

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/overtime/rules` | `{ enabled, eligible, ineligibleReason, timing, earliestDate, latestDate, minMinutes, roundingMinutes, attachmentMode, limits: { workday, week, restDay }, enforceLimits }` |
| POST | `/api/v1/overtime/requests/preview` | `{ workDate, startTime, endTime, endNextDay }` → `{ dayKind, holidayName, schedule, weekDays, shortDay, minutes, roundedMinutes, used: { day, week }, attendance: { firstIn, lastOut, supportedMinutes, open }, weighted: { x1_5, x2, x3, x4, totalWeightedMinutes }, warnings[], errors[] }` |
| POST | `/api/v1/overtime/requests` | Header `Idempotency-Key`. `{ workDate, startTime, endTime, endNextDay, reason, attachmentFileId? }` → `201` the request (`200` on a replay) |
| GET | `/api/v1/overtime/requests/{id}` | The detail with the approval summary, adjustments, supported and payable minutes, and `can` |
| POST | `/api/v1/overtime/requests/{id}/withdraw` | → the request |
| POST | `/api/v1/overtime/requests/{id}/cancel` | `{ note? }` (required for HR) → the request |
| PUT | `/api/v1/overtime/requests/{id}/attachment` | `{ fileId \| null }`. Requester only, while pending |
| GET | `/api/v1/overtime/requests/{id}/attachment` | → `{ url, expiresAt, fileName, mimeType }` |
| POST | `/api/v1/overtime/requests/{id}/adjustments` | `{ approvedMinutes, reason }` → the request |
| GET | `/api/v1/me/overtime/requests` | `?status=&month=&limit=&cursor=` → own requests and the month summary |
| GET | `/api/v1/overtime/requests` | `?status=&from=&to=&departmentId=&q=&limit=&cursor=` → every request (HR) |
| POST | `/api/v1/overtime/employees/{id}/requests` | Header `Idempotency-Key`. `{ workDate, startTime, endTime, endNextDay, hrNote, attachmentFileId? }` → `201` an approved request |
| GET | `/api/v1/overtime/reports/recap` | `?from=&to=&departmentId=&q=&limit=&cursor=` → rows |
| GET | `/api/v1/overtime/reports/export` | `?view=recap\|requests&format=xlsx\|csv&…filters` → the file |
| GET, PATCH | `/api/v1/overtime-policy` | The policy |
| GET | `/api/v1/me/attendance/today`, `/me/attendance/days/{date}` | Gain `overtime: [{ requestId, status, startAt, endAt, minutes }]` and `canRequestOvertime` |
| GET | `/api/v1/attendance/reports/recap`, `/daily` | Recap rows gain `overtimeMinutes`; daily rows gain `overtime` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Ajukan lembur (`/$company/attendance/overtime/new?date=`) | Full-screen form: "Tanggal"; "Mulai" and "Selesai" (time sheets) with a "Selesai besok" switch; a summary card (day kind, schedule, counted minutes, "Minggu ini: 9 j dari 18 j", "Didukung absensi"); "Alasan"; the attachment field; warnings; sticky "Kirim pengajuan" | One centered column | Two columns: the form on the left, the summary card sticky on the right |
| Detail lembur (`/$company/attendance/overtime/$requestId`) | Full-screen page: date, span, StatusBadge, the minutes block (requested, approved, supported, weighted), reason, attachment, adjustments, ApprovalTimeline; sticky "Batalkan pengajuan" or "Batalkan lembur"; HR's "Sesuaikan menit" in a bottom sheet | Page with a side column for the timeline | Same as tablet, or a side panel from the HR list |
| Absensi · Lembur (`/$company/attendance/overtime?view=mine\|all\|recap`) | Month chips and the summary tile; cards (date, span, minutes, StatusBadge); sticky "Ajukan lembur"; HR: a "Saya / Semua karyawan / Rekap" segment, a filter sheet, "Catat lembur" and "Ekspor"; recap rows are cards (person, payable hours, weighted total) | Two-column cards | "Semua karyawan" table: person, date, span, minutes, status; day kind, supported and waiting for join from 1280 px. "Rekap" table: person, department, payable hours, weighted total, unsupported requests; a row opens a side sheet with the split by day kind and multiplier. The export carries every column, so no table needs horizontal scrolling |
| Pengaturan lembur (`/$company/settings/overtime`, sidebar group `company`, desktop only; "Lainnya" on phones) | Sections: "Aktif", "Waktu pengajuan", "Durasi" (minimum, rounding), "Batas" (day, week, rest day, enforce), "Absensi" (cap), "Lampiran", "Yang tidak mendapat lembur" (employment types and job levels, multi-select sheets); sticky "Simpan" | Same, one column | Section menu and form |

Example texts:
- Success toast: "Pengajuan lembur terkirim. Menunggu persetujuan Andi Pratama."
- Limit error: "Lembur minggu ini sudah 16 j. Batasnya 18 j, jadi kamu masih bisa mengajukan 2 j."
- Warning: "Absensi kamu hari itu hanya mendukung 1 j 30 m dari 3 j yang diajukan. Atasanmu akan
  melihat catatan ini."

### Notifications and jobs
- The engine sends `approval.requested`, `approval.decided` and `approval.cancelled`. APR-01's request
  nouns gain `overtime_request`: "lembur" / "overtime".
- Types of this module (category `attendance`):

  | Type | To | In-app | Email | Push | Public text (push and email) |
  |---|---|---|---|---|---|
  | `overtime.request.adjusted` | The requester | yes | off | off | "HR menyesuaikan lembur kamu pada 12 Des 2026." |
  | `overtime.request.recorded` | The employee | yes | off | off | "HR mencatat lembur kamu pada 12 Des 2026." |
  | `overtime.request.cancelled` | The approvers who approved it | yes | off | off | "Budi Santoso membatalkan lembur 12 Des 2026." |

  Full texts may add the minutes, for example "Lembur kamu pada 12 Des 2026 disesuaikan dari 3 j
  menjadi 2 j 30 m."
- Job `overtime.requests.reclassify` on the new `overtime` queue, enqueued after the commit of a
  `WorkCalendarChanges` event.

### Audit
- `overtime_request` · `create`, `approve`, `reject`, `withdraw`, `cancel`, `record` (HR), `adjust`,
  `reclassify`, `update` (the attachment replaced or removed), with the span, minutes, day kind and
  the approval instance in `metadata`.
- `overtime_policy` · `update`, with the before and after values.
- `overtime_report` · `export`, with the view, filters and row count.

### Tests
- Unit:
  - the day kind, `week_days` and `short_day` from the calendar;
  - rounding, the minimum, crossing midnight;
  - the schedule-overlap rule for fixed and flexible schedules;
  - the daily, weekly and rest-day limits, table-driven;
  - the weighted-hours function for every row of the table, including spans past the statutory
    maximum;
  - supported minutes against clock pairs, including voided events.
- Integration:
  - submit, approve: status and approved minutes; an approval refused for the weekly limit rolls back;
  - two concurrent overlapping requests: exactly one `409`;
  - idempotent replay and a reused key;
  - HR record and adjustment; the adjustment table is append-only for `erp_app`;
  - a holiday added after submission reclassifies the request;
  - an employment end cancels approved future overtime;
  - `OvertimeEntries` feeds the Today card, the day detail, the reminder and the recap; overtime
    before the shift does not move the reminder earlier;
  - tenant isolation for the three tables.
- HTTP: the permission matrix (requester, approver, HR, other employee); every error code; the
  cancel-reason mapping.
- E2E:
  - Budi asks for 3 hours after his shift, sees the weekly total, and Andi approves it in the inbox;
  - a limit error;
  - HR adjusts the minutes and exports the recap;
  - responsive and axe checks.

### Open questions
1. **Who starts overtime.** The law speaks of an order from the employer, written or digital.
   Recommended: the employee requests and the approval is the order; a manager's "Tugaskan lembur" to a
   team member who confirms it is a follow-up.
2. **Timing.** Recommended: `either` by default, with after-the-fact requests up to 7 days after the
   work date.
3. **Minimum and rounding.** Recommended: at least 30 minutes, rounded down to 15 minutes. HR confirms
   the company practice.
4. **Limits.** Recommended: the legal limits (4 hours a day and 18 hours a week under UU 27/2026, rest
   days by PP 35/2021's table) block by default; a company may switch them to warnings.
5. **Attendance check.** Recommended: overtime that attendance does not support is allowed with a
   warning, and payable minutes are not capped unless the company turns on "Batasi dengan absensi".
6. **Eligibility.** Recommended: exclusion by job level and employment type only; per-person
   exceptions are a follow-up.
7. **Weighted hours.** Recommended: statutory multipliers only, the same for every company; a company's
   more generous rates belong to PAY.
8. **Cancelling approved overtime.** Recommended: the requester may cancel it without approval up to the
   work date; after that only HR may.
9. **Overtime pay.** Recommended: HRX-01 records minutes and weighted hours only; money is computed by
   PAY.

---

## HRX-02 — Reimbursements

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As an employee, I want to photograph my receipts and claim them from my phone, gathering several
  items in one claim, so that I get my money back without paper forms.
- As an employee, I want to see how much of each limit I have used this month or year, so that I know
  what I can still claim.
- As an approver, I want each claim to show its items, receipts and the limits they use, so that I can
  decide quickly.
- As a Finance Admin, I want a list of approved claims to pay, and to mark several paid at once with
  the transfer date and reference, so that payment is fast and traceable.
- As an HR Admin, I want to define our claim types with their limits, eligibility and receipt rules, so
  that the policy is applied the same way for everyone.
- As an HR or Finance Admin, I want a report and an export of claims by period, type and department,
  so that we can budget and reconcile.

### Data model
**`expense_settings`** (tenant, one row per company, created with the company through
`CompanyLifecycle` and by the migration for existing companies): `company_id` (primary key),
`enabled` (default `true`), `max_claim_age_days` (1–365, default 90: the oldest expense date a claim
may hold), `claim_no_prefix` (2–6 capital letters, default `RB`), `updated_at`, `updated_by`.

**`expense_types`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `code` | `text` null | The seed code, unique per company when set |
| `name` | `text` | 2–60 chars, unique per company (case-insensitive). Company data, not translated |
| `description` | `text` null | Up to 200 chars, shown under the name in the picker |
| `category` | `text` | `medical`, `optical`, `transport`, `meals`, `communication`, `travel`, `other`: the icon and the report grouping |
| `receipt_mode` | `text` | `required` (default) or `optional` |
| `currency` | `text` | `IDR` (check constraint, ADR 0018) |
| `item_max_amount` | `bigint` null | The largest single item |
| `limit_amount` | `bigint` null | The most an employee may claim in one limit period |
| `limit_period` | `text` null | `month` or `year` (calendar, company timezone). Required when `limit_amount` or `max_items_per_period` is set |
| `max_items_per_period` | `int` null | 1–100, for example one pair of glasses a year |
| `eligible_employment_types` | `text[]` | Default all five types of `employees.employment_type` |
| `min_service_months` | `int` | 0–120, default 0: months after the join date before the type can be claimed |
| `trip_only` | `boolean` | Default `false`. Only for claims linked to a business trip (HRX-08) |
| `system_code` | `text` null | `per_diem` (below). A system type is never offered in the picker, never edited, archived or claimed by hand: those calls return `409` `EXPENSE_TYPE_SYSTEM` |
| `sort_order`, `archived_at` | | |
| timestamps, actors | | |

**Seed** per company (HR sets the amounts; every seeded limit is empty until then):

| Code | Name | Category | Receipt | Notes |
|---|---|---|---|---|
| `medical` | Rawat jalan | medical | required | Limit per year suggested |
| `optical` | Kacamata | optical | required | `max_items_per_period` 1, year |
| `transport` | Transportasi | transport | optional | |
| `meals` | Makan | meals | optional | |
| `communication` | Pulsa dan internet | communication | required | Limit per month suggested |
| `other` | Lainnya | other | required | |
| `trip_ticket` | Tiket perjalanan dinas | travel | required | `trip_only` |
| `trip_lodging` | Penginapan dinas | travel | required | `trip_only` |
| `trip_local_transport` | Transportasi lokal dinas | travel | optional | `trip_only` |
| `per_diem` | Uang harian | travel | optional | `trip_only`, `system_code = per_diem`, no limits |

**The `per_diem` system line** is added to a linked claim by the module itself, from travel's check
(HRX-08): one item of the `per_diem` type with `is_system = true`, the amount travel computed, the
description "Uang harian · 3 hari", no receipt, and the trip's end date as its `expense_date`. When the
amount is 0, the line is left out. The employee cannot edit or remove it, and a claim that sends it
by hand gets `EXPENSE_TYPE_UNAVAILABLE`.

**`expense_claims`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id` | `uuid` | |
| `claim_no` | `text` null | Set at submission (`RB-2026-00012`), unique per company |
| `title` | `text` null | Up to 100 chars ("Kunjungan klien Bekasi") |
| `status` | `text` | `draft`, `pending`, `approved`, `paid`, `rejected`, `cancelled` |
| `currency` | `text` | `IDR` |
| `total_amount` | `bigint` | The sum of the items, kept by the service |
| `link_kind`, `link_id` | `text`, `uuid` null | `business_trip` and the trip (HRX-08). Both or neither. No foreign key: the link goes through a port |
| `advance_offset_amount` | `bigint` | Default 0. For a linked claim, the trip advance already paid, set at approval |
| `net_amount` | `bigint` null | `total_amount − advance_offset_amount`, set at approval. Negative: the employee returns money |
| `approval_instance_id` | `uuid` null | Composite foreign key into `approval_instances` |
| `submitted_at`, `decided_at`, `decided_by`, `decision_note`, `cancelled_at` | | |
| `cancel_kind` | `text` null | `discarded` (a draft), `withdrawn`, `expired`, `hr`, `employment_ended` (from the engine, below), `revoked` (an approved claim cancelled by an admin) |
| `payment_id` | `uuid` null | The payment that settled it |
| `idempotency_key`, `request_hash` | | Unique on `(company_id, employee_id, idempotency_key)` |
| timestamps, actors | | |

- A partial unique index on `(company_id, link_kind, link_id)` where the status is `draft`,
  `pending`, `approved` or `paid`: one active claim per trip.
- Indexes: `(company_id, status, submitted_at)`, `(company_id, employee_id, status)`.

**`expense_claim_items`** (tenant): `id`, `company_id`, `claim_id`, `expense_type_id`,
`expense_date`, `amount` (`bigint`, 1 to 999,999,999,999), `currency` (`IDR`), `description` (3–200),
`receipt_file_id`
(`uuid` null, an `expense_receipt` file), `is_system` (the per diem line), `position`, and
`claim_active` (kept by the service: the claim is `draft`, `pending`, `approved` or `paid`).
A partial unique index on `(company_id, receipt_file_id) WHERE claim_active AND receipt_file_id IS NOT
NULL`: one receipt backs one active item.

**`expense_payments`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `kind` | `text` | `payout` (the company pays) or `refund` (the employee returns an advance surplus) |
| `paid_on` | `date` | Not in the future |
| `method` | `text` | `transfer`, `cash` or `payroll` (paid with the salary) |
| `reference` | `text` null | Up to 100 chars (the transfer reference) |
| `note` | `text` null | Up to 500 chars |
| `total_amount`, `claim_count` | `bigint`, `int` | |
| `currency` | `text` | `IDR` |
| `voided_at`, `voided_by`, `void_reason` | | A wrong payment is voided, never deleted |
| `created_at`, `created_by` | | |

**`expense_claim_counters`** (tenant): `(company_id, year)` primary key, `last_no`.

`erp_app` has no `DELETE` on any of these tables.

**Ports** ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)). Expenses never
imports travel. It declares two seams, which travel (HRX-08) fills:
- **`ExpenseClaimLinks`** (read-only, one source per `link_kind`):
  - `check({ companyId, employeeId, linkId })` →
    `{ problem: string | null, label, period, advancePaidAmount, perDiem: { days, dailyAmount, amount } | null }`;
  - `describe({ companyId, linkIds, locale })` → a label per link ("Surabaya, 10–12 Des 2026").
- **`ExpenseClaimEvents`** (a hook): `claimChanged({ companyId, claimId, linkKind, linkId, status,
  netAmount })`, run in the same transaction whenever a linked claim changes status.

Without a source, `link_kind` is refused with `EXPENSE_LINK_INVALID`.

### Acceptance criteria
- [ ] Given startup, then the module registers the `expense_claim` handler with the
      `ApprovalHandlerRegistry`.
- [ ] Given "Ajukan reimbursement" (`/$company/expenses/new`, also the "Reimbursement" entry of APR-02's
      "Ajukan" sheet), then the form has an optional "Judul", the item list and the total. "Tambah item"
      opens a sheet with the type (from `GET /me/expenses/types`, grouped by category, each with its
      rule line, for example "Maks. Rp 1.000.000 per tahun · Struk wajib"), the date, the amount, the
      description and the receipt (camera or files).
  - A type the employee cannot use yet shows "Bisa diklaim mulai 1 Apr 2027" and cannot be picked.
  - The route takes the search parameter `trip` (`/$company/expenses/new?trip=<tripId>`, HRX-08): the
    claim is then linked to that trip, shows its label, advance and per diem line, and offers the
    trip-only types.
- [ ] Given the items, then the form calls `POST /expense-claims/preview` (debounced 300 ms) and shows,
      per item, its problems, and per limited type, the usage after this claim ("Kacamata 2026:
      Rp 750.000 dari Rp 1.000.000"). Errors disable "Kirim pengajuan".
- [ ] Given "Simpan draf", then the claim is saved as `draft` with its items (the rules are not
      enforced yet), and the employee can come back to add receipts. A draft has no number and no
      approval. "Hapus draf" marks it `cancelled` with `cancel_kind = discarded` and hides it.
- [ ] Given "Kirim pengajuan" (`POST /expense-claims` with `submit: true`, or
      `POST /expense-claims/{id}/submit` for a draft) with an `Idempotency-Key`, then in one tenant
      transaction, under the employee lock:
  1. every rule below is checked;
  2. the claim gets its number from `expense_claim_counters` and becomes `pending`;
  3. `ApprovalEngine.submit({ requestType: 'expense_claim', requestId, requesterEmployeeId })` is
     called and its instance stored.

  The API answers `201` (or `200` for a draft). When every step was skipped, the claim comes back
  `approved`.
- [ ] Given a rule that fails, then the API answers with its code. Item problems carry `itemIndex`.

  | Code | Status | When |
  |---|---|---|
  | `NOT_AN_EMPLOYEE` | 403 | As in ATT-04 |
  | `EXPENSES_DISABLED` | 422 | The company turned reimbursements off. Claims linked to a trip are exempt |
  | `EXPENSE_CLAIM_EMPTY` | 422 | No item, or more than 30 |
  | `EXPENSE_TYPE_UNAVAILABLE` | 422 | Archived, a system type, trip-only on an unlinked claim, or not for the employment type |
  | `EXPENSE_NOT_ELIGIBLE` | 422 | Before `min_service_months` (`eligibleFrom`) |
  | `EXPENSE_DATE_INVALID` | 422 | In the future, older than `max_claim_age_days` (unlinked claims only), or outside the employment (`earliestDate`) |
  | `EXPENSE_ITEM_MAX_EXCEEDED` | 422 | Above `item_max_amount` (`maxAmount`) |
  | `EXPENSE_LIMIT_EXCEEDED` | 422 | A type's period total would pass `limit_amount` (`typeId`, `periodStart`, `limitAmount`, `usedAmount`, `requestedAmount`) |
  | `EXPENSE_COUNT_LIMIT_EXCEEDED` | 422 | A type's period count would pass `max_items_per_period` (`maxItems`, `usedItems`) |
  | `EXPENSE_RECEIPT_REQUIRED` | 422 | A `required` type without a receipt |
  | `RECEIPT_INVALID` | 422 | Not the requester's own completed `expense_receipt` file, or it backs another active item |
  | `EXPENSE_LINK_INVALID` | 422 | The linked trip fails travel's check (`reason`) |
  | `EXPENSE_LINK_TAKEN` | 409 | The trip already has an active claim (`claimId`) |
  | `EXPENSE_CLAIM_NOT_DRAFT` | 409 | Editing or submitting a claim that is no longer a draft |
- [ ] Given the warning `possible_duplicate` (an active item of the employee with the same type, date
      and amount), then the claim is allowed and the approver sees "Mungkin duplikat dari RB-2026-00009".
- [ ] Given `onApproved(ctx, claimId)`, then, under the employee lock:
  1. an `approved` claim is left as it is; one that is not `pending` makes the handler throw `409`
     `EXPENSE_CLAIM_NOT_PENDING`;
  2. the limits are checked again. On failure the handler throws `409` `EXPENSE_LIMIT_EXCEEDED`, the
     decision rolls back, and the approver reads "Batas Kacamata tahun ini sudah terpakai. Tolak
     pengajuan ini.";
  3. for a linked claim, the per diem line is recomputed from travel's check, and
     `advance_offset_amount` and `net_amount` are stored. For an unlinked claim `net_amount` equals the
     total;
  4. the status becomes `approved`. A linked claim with `net_amount = 0` becomes `paid` at once,
     without a payment row, and shows "Lunas dengan uang muka";
  5. `ExpenseClaimEvents.claimChanged` runs.
- [ ] Given `onRejected`, then the claim becomes `rejected` and keeps the reason. Given `onCancelled`,
      then it becomes `cancelled`, with `cancel_kind` mapped from the engine's `ctx.cancelReason`, as in
      HRX-01:

  | `ctx.cancelReason` | `cancel_kind` |
  |---|---|
  | `withdrawn` | `withdrawn` |
  | `admin` | `hr` |
  | `requester_left` | `employment_ended` |
  | `expired` | `expired` |

  In both cases the items release their receipts (`claim_active = false`) and `claimChanged` runs.
  The requester withdraws with `POST /expense-claims/{id}/withdraw`. `discarded` and `revoked` are set
  by this module, never by the engine.
- [ ] Given a rejected or cancelled claim, when the requester chooses "Salin jadi draf", then a new
      draft is created with the same items and receipts.
- [ ] Given a holder of `expenses.claim.pay` and approved claims with a positive `net_amount`, when they
      choose "Tandai dibayar" for one claim (mobile) or several (desktop checkboxes) with the date, the
      method and an optional reference, then in one transaction an `expense_payments` row of kind
      `payout` is written, every claim becomes `paid` with its `payment_id`, `claimChanged` runs, and
      each employee gets `expenses.claim.paid`. Any claim that is not payable makes the whole call fail
      with `409` `EXPENSE_CLAIM_NOT_PAYABLE` (`claimIds`).
- [ ] Given an approved linked claim with a negative `net_amount`, then it shows "Menunggu
      pengembalian Rp 250.000", and "Catat pengembalian" writes a `refund` payment for it alone and
      marks it `paid`.
- [ ] Given a payment made by mistake, when a holder of `expenses.claim.pay` chooses "Batalkan
      pembayaran" with a reason within 30 days of `paid_on`, then the payment is voided, its claims
      return to `approved`, and `claimChanged` runs. Later, it returns `409`
      `EXPENSE_PAYMENT_VOID_TOO_LATE` (`lastDate`); a payment already voided returns `409`
      `EXPENSE_PAYMENT_VOIDED`.
- [ ] Given a holder of `expenses.claim.manage` and an approved claim that is not paid, when they choose
      "Batalkan klaim" with a note, then it becomes `cancelled` (`cancel_kind = revoked`, the actor in
      the audit entry), its receipts are released, `claimChanged` runs, and the employee gets
      `expenses.claim.cancelled`. A claim that is not `approved` returns `409`
      `EXPENSE_CLAIM_NOT_CANCELLABLE`.
- [ ] Given the detail (`/$company/expenses/$claimId`), then it shows the number, the status, the items
      with their receipts, the usage of each limited type, the trip link with the advance and the net,
      the payment, and APR-02's ApprovalTimeline, with
      `can: { edit, submit, withdraw, copy, pay, recordRefund, cancel }`. Only the requester, the
      instance's current and past approvers, and holders of `expenses.claim.read` may read it. Everyone
      else gets `404`. Receipts download through `GET /expense-claims/{id}/items/{itemId}/receipt` with
      the same rule.
- [ ] Given "Reimbursement" (`/$company/expenses`), then "Saya" (`?view=mine`, the default) shows the
      usage of each limited type ("Pulsa dan internet Desember: Rp 150.000 dari Rp 200.000"), the drafts
      and the claims. Holders of `expenses.claim.read` also get "Kelola" (`?view=manage`): every claim,
      filtered by status ("Siap dibayar" first for payers), a period of up to 12 months, type,
      department and search; and holders of `expenses.report.export` "Laporan" (`?view=report`). The
      filters are search parameters too.
- [ ] Given "Laporan" and "Ekspor" (`expenses.report.export`), then the items or the recap (employee ×
      type) for a period by expense date or payment date download as XLSX or CSV, as ATT-10 does.
- [ ] Given the navigation, then "Reimbursement" carries the count of claims waiting for payment for
      holders of `expenses.claim.pay` (`GET /expense-claims/summary`).
- [ ] Given company A, then company B's types, claims, items and payments are invisible (isolation
      suite).
- [ ] At 360 px the form is full screen with a sticky total and "Kirim pengajuan", the item editor is a
      bottom sheet, and nothing scrolls horizontally.

### Business rules and edge cases
- **Claims linked to a trip** (HRX-08) are exempt from `enabled` and `max_claim_age_days`, so a trip can
  always be settled. Their item dates must still be today or earlier and inside the employment. When
  reimbursements are off, the "Reimbursement" menu shows only those claims, and "Ajukan
  reimbursement" opens only from a trip.
- **Limits** are per employee, type and calendar period of the item's `expense_date`, in the company
  timezone. They count the items of the employee's `pending`, `approved` and `paid` claims, plus this
  claim's items. A claim may touch several periods, and each is checked on its own.
- **No partial approval.** An approver approves or rejects the whole claim. To drop one item, they
  reject with a reason, and the employee uses "Salin jadi draf".
- **Receipts** use the new PLT-02 purpose `expense_receipt`: PDF, PNG or JPEG of at most 10 MB, company
  scope, uploaded by the employee. Photos larger than 2,000 px are scaled down in the browser before
  upload, with no new dependency. Downloads go only through the claim endpoint; the generic
  `GET /files/{id}/url` refuses the purpose. Receipts are kept as long as their claim.
- **Amounts** are whole rupiah (ADR 0018). The amount field accepts digits only and shows "Rp 150.000"
  while typing.
- **Payment** is recorded, not executed: the app never moves money. Bank accounts are not stored
  (PAY adds them). The "Siap dibayar" export lists the employee number, name, department, claim numbers
  and net amount.
- **`payroll`** means the claim is paid with the next salary. PAY will read these payments later.
- **Employment end:** APR-01 cancels pending claims (`requester_left`). Approved claims stay payable,
  and "Kelola" marks them "Sudah keluar". Drafts can no longer be submitted.
- **Changing a type** never changes submitted claims; the limits are checked against the type as it is
  when a claim is submitted or approved. Archiving a type hides it from new items only.
- **One person in two companies** claims in each company. Limits never add up across companies.
- **Cards** (`describe`, in `ctx.locale`):
  - title: "Reimbursement";
  - subtitle: "Rp 450.000 · 3 item" (in the app only; the engine's push text uses the noun);
  - period: the first to the last expense date; link: `expenses/{id}`;
  - facts, at most 6:
    - "Jenis: Transportasi, Makan";
    - "Struk: 3 dari 3";
    - "Batas terpakai": the limited type closest to its limit ("Kacamata 2026: Rp 750.000 dari
      Rp 1.000.000"), with "+1 lainnya" when several are limited;
    - "Perjalanan dinas": the trip, the advance and the net in one line ("Surabaya, 10–12 Des ·
      uang muka Rp 2.000.000 · sisa dibayar Rp 350.000");
    - "Mungkin duplikat", only when the warning applies.
- **Push and email** use the engine's noun "reimbursement" with the period, and the claim number in
  this module's types. They never carry amounts, items or receipts.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read the types and usage, create drafts, preview, submit, withdraw, copy, upload receipts | `expenses.claim.create` (new; `employee`) | self |
| Read own claims | authenticated employee | self |
| List and read every claim, read the summary | `expenses.claim.read` (new; `company_admin`, `hr_admin`, `finance_admin`) | company |
| Mark paid, record a refund, void a payment | `expenses.claim.pay` (new; `company_admin`, `finance_admin`) | company |
| Cancel an approved unpaid claim | `expenses.claim.manage` (new; `company_admin`, `hr_admin`, `finance_admin`) | company |
| Manage types and settings | `expenses.type.manage` (new; `company_admin`, `hr_admin`) | company |
| Reports and export | `expenses.report.export` (new; `company_admin`, `hr_admin`, `finance_admin`) | company |
| Approve or reject | the approval engine's assignees (APR-01) | assigned |

**The new company role `finance_admin`** ("Admin Keuangan", IAM-05) is assignable like `hr_admin`:
- it holds `org.company.read`, `org.company_settings.read`, `org.department.read`, the
  `expenses.claim.read`, `.pay`, `.manage` and `expenses.report.export` codes, and HRX-08's
  `travel.trip.read`, `travel.advance.pay` and `travel.report.export`;
- it must use two-step verification, like the other admin roles (OPS-05);
- APR-01's `role` step gains `finance_admin`, so a flow can add a "Verifikasi keuangan" step.

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/expenses/types` | `[{ id, name, description, category, receiptMode, itemMaxAmount, limitAmount, limitPeriod, maxItemsPerPeriod, tripOnly, eligible, eligibleFrom }]` |
| GET | `/api/v1/me/expenses/usage` | `?date=` → `[{ typeId, name, limitPeriod, period: { from, to }, limitAmount, usedAmount, pendingAmount, remainingAmount, maxItems, usedItems }]` |
| POST | `/api/v1/expense-claims/preview` | `{ claimId?, items, linkKind?, linkId? }` → `{ items: [{ index, errors[], warnings[] }], usage[], perDiem, totalAmount, advancePaidAmount, netAmount, errors[] }` |
| POST | `/api/v1/expense-claims` | Header `Idempotency-Key`. `{ title?, items, linkKind?, linkId?, submit }` → `201` the claim |
| PATCH | `/api/v1/expense-claims/{id}` | `{ title?, items }` → the draft |
| POST | `/api/v1/expense-claims/{id}/submit` | Header `Idempotency-Key` → the claim |
| POST | `/api/v1/expense-claims/{id}/discard`, `/withdraw`, `/copy` | → the claim (`copy`: `201` the new draft) |
| POST | `/api/v1/expense-claims/{id}/cancel` | `{ note }` → the claim (`expenses.claim.manage`) |
| GET | `/api/v1/expense-claims/{id}` | The detail with items, usage, link, payment, approval summary and `can` |
| GET | `/api/v1/expense-claims/{id}/items/{itemId}/receipt` | → `{ url, expiresAt, fileName, mimeType }` |
| GET | `/api/v1/me/expense-claims` | `?status=&year=&limit=&cursor=` → own claims |
| GET | `/api/v1/expense-claims` | `?status=&from=&to=&typeId=&departmentId=&q=&limit=&cursor=` → every claim |
| GET | `/api/v1/expense-claims/summary` | → `{ toPayCount, toPayAmount, refundsDueCount }` |
| POST | `/api/v1/expense-payments` | Header `Idempotency-Key`. `{ kind, claimIds, paidOn, method, reference?, note? }` → `201` the payment |
| POST | `/api/v1/expense-payments/{id}/void` | `{ reason }` → the payment |
| GET | `/api/v1/expenses/reports/items`, `/recap` | `?from=&to=&dateBasis=expense\|paid&typeId=&status=&departmentId=&q=&limit=&cursor=` |
| GET | `/api/v1/expenses/reports/export` | `?view=items\|recap\|to_pay&format=xlsx\|csv&…filters` → the file |
| GET, POST, PATCH | `/api/v1/expense-types`, `/expense-types/{id}` | Types; `POST /expense-types/{id}/archive`, `/restore` |
| GET, PATCH | `/api/v1/expense-settings` | The settings |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Reimbursement · Saya (`/$company/expenses?view=mine`) | Usage cards (type, a bar, "Rp 150.000 dari Rp 200.000"); "Draf" then claims as cards (number, title, total, StatusBadge, date); sticky "Ajukan reimbursement" | Two-column cards | Usage cards in a row, then a table: number, title, items, total, status, submitted |
| Ajukan reimbursement (`/new?trip=`, `/$claimId/edit`) | Full-screen form: "Judul"; item cards (type icon, description, date, amount, receipt thumbnail, problems); "Tambah item" opening a bottom sheet (type sheet, "Tanggal", "Jumlah", "Keterangan", "Struk" with camera or files); usage notes; sticky bar with the total, "Simpan draf" and "Kirim pengajuan" | One centered column; the item editor is a dialog | Two columns: the items on the left; the total, usage and actions sticky on the right |
| Detail reimbursement (`/$company/expenses/$claimId`) | Full-screen page: number, StatusBadge, total; items with receipts (tap to view); usage; trip block (advance, net); payment block; ApprovalTimeline; sticky actions by `can` | Page with a side column for the timeline | Same as tablet, or a side panel from "Kelola" |
| Reimbursement · Kelola and Laporan (`?view=manage`, `?view=report`) | Status chips ("Siap dibayar", "Menunggu", "Dibayar", …), filter sheet; cards with "Tandai dibayar" | Two-column cards | Table with a checkbox column, bulk "Tandai dibayar" in a toolbar, and "Laporan" with "Ekspor" |
| Tandai dibayar | Bottom sheet: the count and total, "Tanggal bayar", "Metode" (Transfer, Tunai, Bersama gaji), "Referensi", "Catatan", "Simpan" | Dialog | Dialog |
| Pengaturan reimbursement (`/$company/settings/expenses`, sidebar group `company`, desktop only; "Lainnya" on phones) | "Umum" (on/off, claim age, number prefix), then the types as cards with "Tambah jenis"; the type form is a full-screen sheet (name, description, category, receipt, item max, limit and period, items per period, employment types, service months, trip only) | Same | Section menu; types as a table |

Example texts:
- Success toast: "Reimbursement RB-2026-00012 terkirim. Menunggu persetujuan Andi Pratama."
- Limit error: "Batas Pulsa dan internet Desember tinggal Rp 50.000, sedangkan yang kamu ajukan
  Rp 120.000."
- Paid (in-app): "Reimbursement RB-2026-00012 sebesar Rp 450.000 sudah dibayar lewat transfer pada
  12 Des 2026."

### Notifications and jobs
- The engine sends `approval.requested`, `approval.decided` and `approval.cancelled`. APR-01's request
  nouns gain `expense_claim`: "reimbursement" / "a reimbursement".
- Types of this module (category `requests`):

  | Type | To | In-app | Email | Push | Public text (push and email) |
  |---|---|---|---|---|---|
  | `expenses.claim.paid` | The requester | yes | on | on | "Reimbursement RB-2026-00012 sudah dibayar." (a refund: "Pengembalian untuk RB-2026-00012 sudah dicatat.") |
  | `expenses.claim.cancelled` | The requester | yes | on | off | "Reimbursement RB-2026-00012 dibatalkan. Buka {{appName}} untuk melihat alasannya." |

- No jobs. Finance sees new work through the navigation count, not a notification.

### Audit
- `expense_claim` · `create`, `update` (draft), `discard`, `submit`, `approve`, `reject`, `withdraw`,
  `copy`, `cancel`, `revoke`, `pay`, `refund`, with the number, total, net and payment in `metadata`.
- `expense_payment` · `create`, `void`.
- `expense_type` · `create`, `update`, `archive`, `restore`; `expense_settings` · `update`.
- `expense_report` · `export`.

### Tests
- Unit:
  - the limit check across months and years, with pending, approved and paid items, table-driven;
  - eligibility by employment type and service months;
  - the duplicate warning;
  - the net amount and the zero-net settlement;
  - the claim number per company and year.
- Integration:
  - draft, edit, submit, approve, pay in bulk: statuses, payment, notifications;
  - an approval refused for a lowered limit rolls back;
  - a receipt cannot back two active items; a rejected claim releases it and "Salin jadi draf" reuses
    it;
  - a voided payment returns its claims to `approved`;
  - a linked claim through a test `ExpenseClaimLinks` source: per diem line dated on the trip's end,
    left out at 0, advance offset, negative net and refund; linked claims pass with reimbursements off
    and with old receipts;
  - idempotent submission and payment;
  - tenant isolation for every table.
- HTTP: the permission matrix (requester, approver, HR, Finance, other employee); every error code;
  the cancel-reason mapping; a system type cannot be edited, archived or claimed by hand.
- E2E:
  - Rina claims two receipts from her phone camera and Andi approves them;
  - a Finance Admin marks three claims paid at once on desktop, and Rina sees "Dibayar";
  - a limit error with the usage card;
  - responsive and axe checks.

### Open questions
1. **Finance role.** Recommended: add the company role `finance_admin` ("Admin Keuangan") now, which
   pays claims and trip advances; HR Admins read claims and manage types but do not pay.
2. **Drafts.** Recommended: yes, so receipts can be collected over days before submitting.
3. **Partial approval.** Recommended: no; reject with a reason and let the employee copy the claim.
4. **Limit periods.** Recommended: calendar month or calendar year, by expense date; a two-year cycle
   (for glasses) is a follow-up.
5. **Claim age.** Recommended: expenses up to 90 days old.
6. **Co-payment** (for example 80% of medical costs). Recommended: not in HRX-02.
7. **Amount-based routing** (a director step above a threshold). Recommended: not in HRX-02; the
   approval engine has no conditions yet, and a flow can add a fixed Finance step.
8. **Bank accounts and transfers.** Recommended: record payments only; bank accounts come with PAY.
9. **Notifying Finance.** Recommended: a count on the "Reimbursement" menu, without push or email.

---

## HRX-03 — Employee documents

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As an employee, I want to upload my KTP, NPWP and other documents from my phone, so that HR has my
  file without paper copies.
- As an employee, I want to see which documents are still missing or were rejected, and why, so that I
  can fix them.
- As an HR Admin, I want to verify uploaded documents and see who is missing a required document, so
  that every personnel file is complete.
- As an HR Admin, I want to be reminded before a SIM, passport or certificate expires, so that field
  staff never work with an expired licence.
- As an HR Admin, I want identity numbers to be protected and shown masked, so that a glance at a screen
  never leaks a NIK.

### Data model
**`document_types`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `code` | `text` | `^[A-Z][A-Z0-9_]{1,29}$`, unique per company |
| `name` | `text` | 2–60 chars, unique per company among active types. Seeded names are data, as for leave types |
| `category` | `text` | `identity`, `tax_social_security`, `education`, `certification`, `banking`, `health`, `employment`, `other` |
| `is_required` | `boolean` | Counts toward completeness (below) |
| `required_for` | `text[]` null | The employment types (PPL-01) it is required for. `null` means all |
| `number_format` | `text` null | `null` (no number), `nik`, `kk`, `npwp`, `bpjs_kesehatan`, `bpjs_ketenagakerjaan`, `passport`, `digits`, `free` |
| `has_issue_date`, `has_expiry` | `boolean` | Whether the form asks for them. `has_expiry` makes the expiry date required |
| `expiry_reminder_days` | `int` | 0–180, default 30. 0 turns the early reminder off |
| `allow_multiple` | `boolean` | Several current documents of the type (SIM A and C, certificates) |
| `employee_can_upload` | `boolean` | `false`: only HR uploads it (for example an SK) |
| `visible_to_employee` | `boolean` | `false`: the employee does not see it in "Dokumen saya". Requires `employee_can_upload = false` |
| `is_sensitive` | `boolean` | Specific personal data (UU 27/2022 Pasal 4(2)): health, financial, criminal record, child data |
| `sort_order` | `int` | |
| `archived_at` | `timestamptz` null | Archived types take no new documents and drop out of completeness |
| timestamps, actors | | |

**`employee_documents`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id`, `document_type_id` | `uuid` | Composite foreign keys inside the company |
| `status` | `text` | `pending`, `verified`, `rejected`, `superseded`, `withdrawn`, `removed` |
| `origin` | `text` | `employee` or `hr` |
| `file_id` | `uuid` | A completed `employee_document` file (PLT-02), used by one document only |
| `number_sealed` | `bytea` null | The identity number, sealed with AES-256-GCM (below) |
| `number_key_id` | `text` null | The ID of the key that sealed it |
| `number_last4` | `text` null | The last four characters, in clear, for the masked display |
| `issued_on`, `expires_on` | `date` null | `expires_on ≥ issued_on` |
| `employee_note` | `text` null | ≤ 300 chars |
| `replaces_id` | `uuid` null | The document this one replaces (same employee and type) |
| `verified_at`, `verified_by` | | Set on verification, and for HR uploads |
| `rejection_reason` | `text` null | 10–500 chars |
| `removal_kind` | `text` null | `hr` (removed by HR) or `retention` (purged by the retention job) |
| `removal_reason` | `text` null | 10–500 chars, required when `removal_kind = hr`, `null` for `retention` |
| `reminded` | `jsonb` | The expiry reminders sent, keyed `window`, `7` and `expired`, each with its time, for example `{ "window": "2026-12-11T01:00:00Z" }`. Each fires once per document |
| `idempotency_key`, `request_hash` | `text`, `bytea` | Unique on `(company_id, employee_id, idempotency_key)` |
| timestamps, actors | | |

- A partial unique index on `(company_id, employee_id, document_type_id) WHERE status = 'pending'` for
  types without `allow_multiple`, enforced in the service for the others per `replaces_id`.
- Indexes: `(company_id, employee_id, document_type_id, status)`, `(company_id, status, created_at)`,
  `(company_id, expires_on) WHERE status = 'verified'`.
- `erp_app` has no `DELETE` on either table.

**`document_settings`** (tenant, one row per company, created with the company through
`CompanyLifecycle` and by the migration for existing companies)

| Column | Type | Rules |
|---|---|---|
| `company_id` | `uuid` | Primary key, references `companies` |
| `retention_months_after_end` | `int` | Default 24, 0–120. 0 keeps files until HR removes them |
| timestamps, actors | | |

All three tables have forced RLS with the `tenant_isolation` policy.

**Changes elsewhere:**
- `files.purpose` gains `employee_document` (PDF, PNG or JPEG, at most 10 MB, `company` scope). Like
  `request_attachment`, it is downloadable only through the documents endpoints.
- The secret box moves from `src/iam/mfa/secret-box.ts` to `src/common/crypto/secret-box.ts`, and its
  additional-data argument is renamed from `userId` to `aad`. MFA keeps passing the user ID.

### Acceptance criteria
- [ ] Given a new company or the migration, then the types below are seeded per company. HR can edit,
      add, reorder and archive them under "Jenis dokumen".

  | Code | Name | Category | Required | Number | Expiry | Multiple | Sensitive |
  |---|---|---|---|---|---|---|---|
  | `KTP` | KTP | identity | yes | `nik` | no | no | no |
  | `KK` | Kartu Keluarga | identity | yes | `kk` | no | no | yes (child data) |
  | `NPWP` | NPWP | tax_social_security | yes | `npwp` | no | no | no |
  | `BPJS_KES` | Kartu BPJS Kesehatan | tax_social_security | no | `bpjs_kesehatan` | no | no | no |
  | `BPJS_TK` | Kartu BPJS Ketenagakerjaan | tax_social_security | no | `bpjs_ketenagakerjaan` | no | no | no |
  | `BANK_BOOK` | Buku tabungan | banking | yes | `digits` | no | no | yes (financial) |
  | `EDUCATION` | Ijazah terakhir | education | yes | — | no | yes | no |
  | `CV` | CV | employment | no | — | no | no | no |
  | `PHOTO` | Pas foto | identity | no | — | no | no | no |
  | `SIM` | SIM | identity | no | `digits` | yes | yes | no |
  | `PASSPORT` | Paspor | identity | no | `passport` | yes | no | no |
  | `SKCK` | SKCK | other | no | — | yes | no | yes (criminal record) |
  | `HEALTH` | Surat keterangan sehat atau hasil MCU | health | no | — | no | yes | yes (health) |
  | `CERTIFICATE` | Sertifikat atau lisensi | certification | no | — | yes | yes | no |
  | `MARRIAGE` | Buku nikah | identity | no | — | no | no | no |
  | `OTHER` | Dokumen lainnya | other | no | — | no | yes | no |

  Required means for every employment type except `intern` and `freelance`. HR checks the list before
  rollout.
- [ ] Given "Dokumen saya" (`/$company/more/documents`), then the employee sees every active type that is
      visible to them, required ones first, each with its state:
  - `Belum diunggah` (required types show "Wajib");
  - `Menunggu verifikasi`;
  - `Perlu diunggah ulang`, with HR's reason;
  - `Terverifikasi`, with the masked number and the expiry date;
  - `Segera habis` (within the type's reminder days) or `Sudah habis`.
- [ ] Given "Unggah" on a type the employee may upload, then a form asks for the file (camera or files),
      and the number, the issue date and the expiry date when the type has them, plus an optional note.
      `POST /me/documents` with an `Idempotency-Key` creates a `pending` document and answers `201`.
      Replays behave as in ATT-04.
- [ ] Given a type without `allow_multiple` that already has a verified document, then the new upload is a
      **replacement** (`replaces_id`). The verified one stays current until the new one is verified, then
      it becomes `superseded`. A second pending upload of the same type answers `409`
      `DOCUMENT_PENDING_EXISTS` (`documentId`). The employee may withdraw a pending upload.
- [ ] Given HR verifying a pending document, then HR sees the file next to the entered values, may correct
      the number and dates (the diff is audited), and verifies it, or rejects it with a reason. The
      employee gets `documents.reviewed`.
- [ ] Given HR uploading for an employee (PPL-01's employee detail,
      `/$company/people/$employeeId?tab=documents`), then the document is `verified` at once, with
      `origin = hr`. HR may upload every type, including those employees cannot upload.
- [ ] Given HR removing a document with a reason, then it becomes `removed` with `removal_kind = hr`, its
      file is soft-deleted (PLT-02 purges it after 30 days), and its sealed number is wiped.
- [ ] Given a number, then the server validates it by format (below). It is stored sealed, with its last
      four characters in clear. Every response shows `•••• 1234`. "Lihat nomor" calls
      `POST /employee-documents/{id}/reveal-number`, which the owner and holders of
      `documents.record.manage` may call. Each reveal is audited, and the number is never cached by the
      web app beyond the open sheet.
- [ ] Given "Kelengkapan dokumen" (`/$company/people/documents`, HR), then HR sees one row per active
      employee with counts of missing, pending, rejected and expiring documents. Filters: status
      (`missing`, `pending`, `rejected`, `expiring`, `expired`), type, department, employment type and
      search. A row opens the employee's "Dokumen" tab. The export (XLSX or CSV) lists the same rows and
      never contains numbers or files.
- [ ] Given a verified document with an expiry date, then the employee and HR are reminded (see
      Notifications and jobs).
- [ ] Given a sensitive type, then:
  - its documents are readable only by the employee and holders of `documents.record.manage`, not
    `documents.record.read`;
  - push and email name it "dokumen" without the type.
- [ ] Given an ended employment, then its documents stay readable to HR (read-only: no uploads, no
      verification, no reminders). After `retention_months_after_end`, the daily job purges their files
      and wipes their numbers, keeping the rows with `status = removed` and `removal_kind = retention`.
- [ ] Given company A, then company B's types, documents and settings are invisible (isolation suite).
- [ ] At 360 px the form is full screen with a sticky "Kirim", the file picker offers the camera, and
      nothing scrolls horizontally.

### Business rules and edge cases
- **Copies, never originals.** UU 27/2026 Pasal 78(1) forbids an employer to require or hold a
  worker's ijazah or personal documents as security. The personnel file holds scans only. The "Ijazah"
  type and the upload sheet say so ("Cukup unggah salinannya. Dokumen asli tetap kamu simpan."), and
  nothing in BILO records that HR keeps an original.
- **Documents belong to the employment.** A personnel file is the company's record of its employee,
  so documents live in the company's tenant, on the employee record. A person employed in DF and DF18
  keeps two files: each company asks for, verifies and keeps its own copy, and neither sees the other's.
  A rehire starts a new employee record (PPL-01) and so an empty file. HR can read the earlier record's
  documents while they are kept.
- **Current document.** For a type without `allow_multiple`, the current document is the latest
  `verified` one. For a type with it, every `verified` document that was not replaced is current.
- **Completeness.** One read-only service, exported for HRX-07 and used by "Dokumen saya" and
  "Kelengkapan dokumen", decides it:
  - `missingRequired(companyId, employeeId)` returns the active types that are required for the
    employee's current employment type (`required_for` is `null` or contains it) and have no current
    document;
  - a `pending` or `rejected` upload does not count: only a `verified` current document completes a
    type, so HR's check stays the gate;
  - an expired current document counts as `expired`, not as missing, so it does not reopen
    completeness;
  - an ended employment has nothing missing.

  The required set therefore changes with the types (`is_required`, `required_for`, archiving) and with
  the employee's employment type (HRX-04), not only with uploads.
- **Number formats** (HR verifies them):
  - `nik` and `kk`: 16 digits;
  - `npwp`: 15 digits (the old format) or 16 digits (a NIK used as NPWP). Dots and dashes are stripped;
  - `bpjs_kesehatan`: 13 digits; `bpjs_ketenagakerjaan`: 11 digits;
  - `passport`: 6–9 letters and digits, upper-cased;
  - `digits`: 6–20 digits (SIM, bank account); `free`: 1–50 characters.
- **Encryption** ([ADR 0019](../../adr/0019-field-encryption-for-identity-numbers.md)):
  - AES-256-GCM with a random 12-byte IV, through the shared secret box. The additional data is
    `employee_document:<id>`, so a sealed value copied to another row does not open;
  - the key is `PII_ENCRYPTION_KEY` (32 bytes in base64), with `PII_ENCRYPTION_KEY_PREVIOUS` during a
    rotation. `pnpm cli pii:rotate-key` re-seals every number with the current key, and reports rows that
    neither key opens;
  - development and test use a fixed development key. Production refuses to start without the key;
  - numbers are never logged, never sent to Sentry, and never written to the audit log.
- **No search by number.** The masked last four digits are only for display. Finding duplicates by
  number is not in HRX-03.
- **Replacement history.** Superseded, rejected, withdrawn and removed documents stay listed under
  "Riwayat" on the HR tab. The employee sees their own history, without removed files.
- **Expiry** is a date. A document is `expiring` from `expires_on − expiry_reminder_days` and `expired`
  from the day after `expires_on`, in the company timezone.
- **Uploads before the join date** are allowed once the person can sign in, so a new hire can complete
  the file during onboarding (HRX-07).
- **Who uploads:** the employee for `employee_can_upload` types, HR for every type. Managers have no
  access to their team's documents.
- **Archiving a type** keeps its documents readable. Unarchiving brings it back into completeness.
- **The HRX-07 hook.** Documents exports `DocumentChanges`, a listener registry like people's
  `EmploymentChanges`. Its listeners run in the same tenant transaction. Documents never imports
  checklists.
  - `documentsChanged(companyId, employeeId)` after anything that can change one employee's
    completeness: an employee upload, an HR upload, a verification, a rejection, a withdrawal, a removal,
    a replacement becoming current;
  - `requirementsChanged(companyId)` after a type is created, archived or unarchived, or its
    `is_required` or `required_for` changes, since that can change every employee's completeness.
    Listeners re-check their open items for the company;
  - an employment-type change from HRX-04 reaches documents through people's `EmploymentChanges`
    (`employmentTypeChanged`, added by HRX-04), and documents forwards it as `documentsChanged` for that
    employee. HRX-07 uses these to complete its "Lengkapi dokumen wajib" tasks.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| List own documents, upload, replace and withdraw own uploads, reveal own numbers | `documents.document.upload` (new; `employee`) | self |
| List and read employees' non-sensitive documents, completeness, export | `documents.record.read` (new) | company |
| Upload for employees, verify, reject, remove, read sensitive documents, reveal numbers | `documents.record.manage` (new) | company |
| Manage document types and settings | `documents.type.manage` (new) | company |

Role mapping: `company_admin` and `hr_admin` get `documents.record.read`, `documents.record.manage` and
`documents.type.manage`. The implicit `employee` role gets `documents.document.upload`.

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/documents` | The visible types with their state and current documents, plus `missingRequired` |
| POST | `/api/v1/me/documents` | Header `Idempotency-Key`. `{ documentTypeId, fileId, number?, issuedOn?, expiresOn?, note?, replacesId? }` → `201` |
| POST | `/api/v1/me/documents/{id}/withdraw` | Withdraw a pending upload |
| GET | `/api/v1/employee-documents/{id}` | Detail with the masked number, the history and `can` |
| GET | `/api/v1/employee-documents/{id}/file` | → `{ url, expiresAt, fileName, mimeType }` |
| POST | `/api/v1/employee-documents/{id}/reveal-number` | → `{ number }` (audited) |
| GET | `/api/v1/employees/{id}/documents` | HR: every type with its state, current documents and history |
| POST | `/api/v1/employees/{id}/documents` | HR upload, verified at once. Header `Idempotency-Key` |
| POST | `/api/v1/employee-documents/{id}/verify` | `{ number?, issuedOn?, expiresOn? }` (corrections) |
| POST | `/api/v1/employee-documents/{id}/reject` | `{ reason }` |
| POST | `/api/v1/employee-documents/{id}/remove` | `{ reason }` |
| GET | `/api/v1/document-compliance` | `?status=&documentTypeId=&departmentId=&employmentType=&q=&limit=&cursor=` → rows and totals |
| GET | `/api/v1/document-compliance/export` | `?format=xlsx\|csv` and the same filters |
| GET, POST | `/api/v1/document-types` | List (with archived on request) and create |
| PATCH | `/api/v1/document-types/{id}` | Update. `code` is fixed |
| POST | `/api/v1/document-types/{id}/archive`, `/unarchive` | |
| GET, PATCH | `/api/v1/document-settings` | The retention setting |

Problem codes:

| Code | Status | When |
|---|---|---|
| `DOCUMENT_TYPE_UNAVAILABLE` | 422 | Archived, not uploadable by the employee, or not visible to them |
| `DOCUMENT_PENDING_EXISTS` | 409 | A pending upload of the type exists (`documentId`) |
| `DOCUMENT_NUMBER_INVALID` | 422 | The number breaks the type's format, or is missing when the type has one |
| `DOCUMENT_DATES_INVALID` | 422 | The expiry is missing when required, or before the issue date |
| `DOCUMENT_FILE_INVALID` | 422 | Not the uploader's completed `employee_document` file, or already used |
| `DOCUMENT_NOT_PENDING` | 409 | Verify, reject or withdraw on a document that is not pending |
| `DOCUMENT_REPLACES_INVALID` | 422 | `replacesId` is not a current document of the same employee and type |
| `EMPLOYEE_ENDED` | 409 | A change to an ended employment's file |
| `DOCUMENT_TYPE_CODE_TAKEN`, `DOCUMENT_TYPE_NAME_TAKEN` | 422 | Type form |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Dokumen saya (`/$company/more/documents`; an entry on the More page, "Lainnya", next to "Data kepegawaian saya". "Lainnya" is in the sidebar's `account` group at every width; "Dokumen saya" is not a sidebar item) | A progress line ("4 dari 6 dokumen wajib lengkap"), then cards per type with a StatusBadge and "Unggah", "Ganti" or "Lihat"; BILO `empty` when no type is visible | Two-column cards | Same, max width 960 px |
| Unggah dokumen | Full-screen form: file (camera or files, preview), number, dates, note; sticky "Kirim" | Dialog | Dialog |
| Detail dokumen | Bottom sheet: preview or file link, masked number with "Lihat nomor", dates, status, HR's reason, history | Dialog | Side panel |
| PPL-01's employee detail, tab "Dokumen" (`?tab=documents`, HR) | Cards per type with state; "Unggah" and per-document actions (Verifikasi, Tolak, Hapus); a "Riwayat" toggle | Same | A table per type with the actions in a row menu, and the verification view as a side panel with the file beside the values |
| Kelengkapan dokumen (`/$company/people/documents`, HR; also a link from "Pegawai") | Status chips with counts ("Menunggu verifikasi 5"), a filter sheet and cards per employee | Two-column cards | Table: person, department, missing, pending, rejected, expiring, with export |
| Jenis dokumen (`/$company/settings/documents`; sidebar group `company`, desktopOnly, and reached from "Lainnya" on phones, like the other settings) | List of types with "Tambah"; a full-screen form with the flags as switches; the retention setting at the end | Same | Table and a side-panel form |

### Notifications and jobs
- `documents.reviewed` (category `hr`; in-app yes, email on, push on), to the employee when HR verifies
  or rejects their upload. Public text: "Dokumen KTP kamu sudah diverifikasi" or "Dokumen KTP kamu perlu
  diunggah ulang", with "dokumen" in place of the type for sensitive types. The reason appears only in
  the app.
- `documents.expiring` (category `hr`; in-app yes, email on, push on; reminder TTL), to the employee:
  on the first day of the reminder window (`window`), 7 days before the expiry (`7`) and the day after
  it (`expired`), each recorded in `reminded`. A replacement that becomes current stops them. Public
  text: "SIM kamu habis masa berlakunya pada 10 Jan 2027. Yuk, unggah yang baru."
- `documents.review_digest` (category `hr`; in-app yes, email on, push off; audience: HR, the holders
  of the company roles `hr_admin` and `company_admin` in the company, from
  `CompanyRoleAssignmentsService.holderUserIds`), daily at 08:00 company time when something needs HR:
  pending uploads, documents that became expiring or expired. One per person per company and day.
  Public text: "Ada 5 dokumen karyawan yang perlu kamu cek."
- Job `documents.daily` (hourly, for the companies whose local hour is 08): expiry reminders and the
  digest. Job `documents.retention` (hourly, local 03:00): purges files of employments ended longer
  than the retention period.

### Audit
- `document_type` · `create`, `update`, `archive`, `unarchive`.
- `document_settings` · `update`.
- `employee_document` · `create` (with `origin`), `verify` (with corrected fields named, never their
  values for numbers), `reject`, `withdraw`, `remove`, `purge` (by the job, `actor_type = system`),
  `reveal_number`.
- Numbers never appear in `changes` or `metadata`: a number change is recorded as
  `{ number: 'changed' }`.

### Tests
- Unit:
  - number formats, table-driven, with stripping of separators;
  - the completeness and expiry states;
  - the secret box with row-bound additional data: a value moved to another row does not open; rotation.
- Integration:
  - upload, verify, replace: the old document becomes `superseded` only when the new one is verified;
  - one pending upload per type; withdraw;
  - sensitive documents hidden from `documents.record.read`;
  - the reveal endpoint audits and returns the number; `pii:rotate-key` re-seals;
  - the retention job purges files and wipes numbers;
  - `missingRequired` and `DocumentChanges`: an HR upload, a verification, a type made required or
    archived, and an employment-type change each fire the hook with the right completeness;
  - `erp_app` cannot delete; tenant isolation for the three tables.
- HTTP: the permission matrix; every error code; file downloads only through the documents endpoint.
- E2E:
  - Rina uploads her KTP from a phone, HR rejects it with a reason, Rina uploads again and HR verifies it;
  - HR filters "Kelengkapan dokumen" by missing NPWP;
  - responsive checks.

### Open questions
1. **Default retention after an employment ends.** Recommended: 24 months, then files are purged and
   numbers wiped. Counsel confirms; tax bookkeeping keeps its own records under UU KUP.
2. **Copying a verified document to another group company** for a person employed in both. Recommended:
   not in HRX-03. Each company keeps its own file, and a person-initiated copy comes later if HR asks.
3. **Managers seeing their team's documents.** Recommended: no access. HR shares what a manager needs.
4. **Search and duplicate checks by NIK or NPWP.** Recommended: not now. They need a keyed blind index;
   revisit with PAY.
5. **Verification can be turned off per company** (employee uploads count as verified). Recommended: no.
   Verification stays on everywhere, since the file feeds payroll and BPJS later.
6. **Seeded required types** (KTP, KK, NPWP, buku tabungan, ijazah, for all but interns and freelancers).
   Recommended: as listed, and HR adjusts them per company.

---

## HRX-04 — Contracts and expiry reminders

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As an HR Admin, I want every employment's contracts recorded with their numbers, dates and signed
  copies, so that the personnel file shows the whole contract history.
- As an HR Admin, I want to be reminded before a PKWT or a probation ends, so that I extend, convert or
  end it on time instead of finding out afterwards.
- As an HR Admin, I want a warning when a PKWT would break the legal limits (a first term of 2 years,
  two extensions of 1 year each), so that we stay within the law.
- As a manager, I want to know when someone in my team reaches the end of a contract or a probation, so
  that I can give HR my recommendation in time.
- As an employee, I want to see my own contracts and download the signed copies, so that I know my terms.

### Data model
**`employment_contracts`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id` | `uuid` | Composite foreign keys inside the company |
| `kind` | `text` | `pkwt`, `pkwtt`, `internship`, `freelance` |
| `pkwt_basis` | `text` null | For `pkwt` only: `period` (jangka waktu) or `completion` (selesainya pekerjaan tertentu) |
| `relation` | `text` | `initial`, `extension` (the same terms continue), `renewal` (new terms), `conversion` (to PKWTT) |
| `contract_no` | `text` null | 1–60 chars, unique per company among non-void contracts |
| `start_date` | `date` | |
| `end_date` | `date` null | Required for `pkwt` and `internship` (for `completion`, the estimated end). `null` for `pkwtt`. Optional for `freelance` |
| `probation_end_date` | `date` null | For `pkwtt` only, at most 3 months after `start_date` |
| `signed_on` | `date` null | |
| `extension_notified_on` | `date` null | For `relation = extension` only: when HR told the employee in writing that the PKWT is extended (UU 27/2026 Pasal 82(3)) |
| `file_id` | `uuid` null | A completed `employment_contract` file (PLT-02) |
| `notes` | `text` null | ≤ 1000 chars |
| `source` | `text` | `manual`, `employee_form` (PPL-01 create), `import` (PPL-04), `migrated` |
| `status` | `text` | `active` or `void` (entered by mistake). Void contracts are kept and ignored everywhere |
| `void_reason` | `text` null | 10–500 chars |
| `reminded` | `jsonb` | The reminders sent, for example `{ "30": "2026-12-01T01:00:00Z" }` |
| `migration_issue` | `text` null | Set only by the migration: `end_missing`, `probation_end_missing` or `probation_too_long`. Cleared when HR fixes the contract or a following contract starts |
| `idempotency_key`, `request_hash` | `text`, `bytea` | Unique on `(company_id, employee_id, idempotency_key)` |
| timestamps, actors | | |

- An exclusion constraint keeps non-void contracts of one employee from overlapping
  (`daterange(start_date, end_date, '[]')`, using `btree_gist`).
- Indexes: `(company_id, employee_id, start_date)`, `(company_id, end_date) WHERE status = 'active'`,
  `(company_id, probation_end_date) WHERE status = 'active'`.
- `erp_app` has no `DELETE`.

**`contract_settings`** (tenant, one row per company, created with the company through
`CompanyLifecycle` and by the migration for existing companies; forced RLS with `tenant_isolation`)

| Column | Type | Default | Rules |
|---|---|---|---|
| `company_id` | `uuid` | — | Primary key, references `companies` |
| `contract_reminder_days` | `int[]` | `{30, 14}` | 0–3 distinct values in 8–90, so every reminder comes before the 7-day extension notice is due. Empty turns the reminders off |
| `probation_reminder_days` | `int[]` | `{14}` | 0–3 distinct values in 1–60 |
| `notify_manager` | `boolean` | `true` | The direct manager also gets the reminders |
| `pkwt_initial_max_months` | `int` | `24` | 1–60. The longest first PKWT term (UU 27/2026 Pasal 82(2): 2 years) |
| `pkwt_extension_max_months` | `int` | `12` | 1–60. The longest single extension (Pasal 82(2): 1 year) |
| `pkwt_max_extensions` | `int` | `2` | 0–5. How many extensions a PKWT may have (Pasal 82(2): twice) |
| `pkwt_max_months` | `int` | `48` | 12–60. The total of a PKWT and its extensions (2 + 1 + 1 years) |
| `extension_notice_days` | `int` | `7` | 0–30. The written notice of an extension, in days before the end (Pasal 82(3)) |

**Changes to `employees`** (PPL-01): `employment_type` and `contract_end_date` become **derived** from the
current contract. Only the contracts service writes them, in the same transaction as the contract change
or in the daily roll job.

**`files.purpose`** gains `employment_contract` (PDF, PNG or JPEG, at most 10 MB, `company` scope),
downloadable only through the contract endpoints.

### Acceptance criteria
- [ ] Given the migration, then each employee gets one `initial` contract with `source = migrated`,
      starting on the join date:

  | `employment_type` | Contract |
  |---|---|
  | `permanent` | `pkwtt` |
  | `probation` | `pkwtt` with `probation_end_date = contract_end_date` (see below for a missing or long one) |
  | `contract` | `pkwt`, `period`, ending on `contract_end_date` |
  | `intern` | `internship`, ending on `contract_end_date` |
  | `freelance` | `freelance`, ending on `contract_end_date` when set |

  The migration never guesses a date and never changes anyone's status. Rows it cannot map cleanly keep
  the employee's current employment type, skip the validation that would refuse them (only while
  `source = migrated` and `migration_issue` is set), and are listed in "Kontrak berakhir" under "Perlu
  dicek":
  - a `contract` or `intern` with no `contract_end_date`: the contract has no end, with
    `migration_issue = end_missing`;
  - a `probation` with no `contract_end_date`: a `pkwtt` with no `probation_end_date` and
    `migration_issue = probation_end_missing`. The employee stays `probation`: the derived rule and the
    roll job treat this contract as an open probation, so they never flip it to `permanent`;
  - a `probation` whose `contract_end_date` is more than 3 months after the join date: a `pkwtt` that
    keeps that date, with `migration_issue = probation_too_long`. The employee stays `probation` until
    HR acts; the roll job does not flip it at that date either.

  HR resolves a row by editing the contract, which then must pass the normal rules (for example a
  probation of at most 3 months, or "Angkat jadi karyawan tetap" now), or by adding a following contract.
  Either clears `migration_issue`. Reminders skip rows with `end_missing` or `probation_end_missing`,
  which have no date to count to.
- [ ] Given the PPL-01 create form, then "Status kepegawaian" and "Tanggal akhir kontrak" create the
      first contract (`source = employee_form`), with "Nomor kontrak" as a new optional field. On the edit
      form both fields are read-only, with "Ubah lewat tab Kontrak". `PATCH /employees/{id}` with
      `employmentType` or `contractEndDate` answers `422` `CONTRACT_MANAGED`.
- [ ] Given a PPL-04 import, then each created employee gets its first contract the same way
      (`source = import`), and the template gains the optional column `nomor_kontrak`.
- [ ] Given the tab "Kontrak" on PPL-01's employee detail (`/$company/people/$employeeId?tab=contracts`,
      HR), then HR sees the contracts newest first, each with
      its kind, number, period, probation end, signed copy and relation, plus a summary:
  - the current contract and its end;
  - the PKWT total so far against `pkwt_max_months`, and the extensions used ("PKWT: 3 tahun 2 bulan
    dari 4 tahun · 1 dari 2 perpanjangan");
  - for a current PKWT, the last day to give the written extension notice ("Beri tahu perpanjangan
    paling lambat 24 Des 2026");
  - warnings (below).
- [ ] Given "Tambah kontrak", then HR enters the fields above and may attach the signed copy.
      `POST /employees/{id}/contracts/preview` returns the warnings and the employment type that will
      follow. `POST /employees/{id}/contracts` with an `Idempotency-Key` saves it and answers `201`.
- [ ] Given the current contract is a `pkwt` or an `internship`, then its card offers:
  - **"Perpanjang"**: a new contract of the same kind and terms, starting the day after the end, with
    `relation = extension`;
  - **"Perbarui"**: the same, with `relation = renewal` and editable terms;
  - **"Angkat jadi karyawan tetap"**: a `pkwtt` with `relation = conversion`, starting the day after the
    end by default, with no probation;
  - **"Akhiri hubungan kerja"**: PPL-01's end dialog, with the end date set to the contract's end and
    the reason `contract_ended`.

  A `pkwtt` on probation offers "Akhiri hubungan kerja" during the probation, with the reason
  `terminated`.
- [ ] Given a saved contract, then in the same transaction the employee's derived fields are set from the
      contract that is current today:
  - `pkwt` → `contract`; `internship` → `intern`; `freelance` → `freelance`;
  - `pkwtt` → `probation` up to and including `probation_end_date`, then `permanent`. A migrated
    `pkwtt` with `migration_issue` `probation_end_missing` or `probation_too_long` stays `probation`
    until HR resolves it;
  - `contract_end_date` is the end of a current `pkwt` or `internship`, or the probation end while on
    probation, else `null`. That keeps PPL-01's check, which allows it only for `contract`, `probation`
    and `intern`. A freelance contract's end shows on the "Kontrak" tab only.

  A diff is audited on `employee` with `source: contract`. When `employment_type` changes, people calls
  the new `EmploymentChanges` event `employmentTypeChanged(companyId, employeeId, from, to)` in the same
  transaction (HRX-03 listens to it for completeness).
- [ ] Given the daily roll (00:00 company time), then employees whose current contract changed overnight
      (a future contract started, or a probation ended) get their derived fields updated.
- [ ] Given a contract that ends, or a probation that ends, within a reminder window, then HR (and the
      direct manager when `notify_manager` is on) are reminded, as below. No reminder goes out for a
      contract that already has a following contract starting on or before the day after its end, or for
      an employment with an end date recorded.
- [ ] Given a `pkwt` or `internship` whose end has passed with no following contract and no end of
      employment recorded, then it is **lapsed**:
  - the tab and the profile show "Kontrak sudah lewat tanggal berakhir", with the actions above;
  - HR gets `people.contract_lapsed` the day after the end and every 7 days until it is resolved.
- [ ] Given "Kontrak berakhir" (`/$company/people/contracts`, HR), then HR sees active employees whose
      contract or probation needs attention, in tabs:
  - "Segera berakhir" (within a window of 30, 60 or 90 days, default 30);
  - "Masa percobaan";
  - "Lewat tanggal";
  - "Perlu dicek" (migrated contracts with a `migration_issue`).

  Filters: kind, department, work location and search. Each row shows the person, the contract, the end,
  the days left and the PKWT total, and opens the "Kontrak" tab.
- [ ] Given an employee, then "Data kepegawaian saya" (PPL-01) gains a "Riwayat kontrak" section with
      their own non-void contracts and the signed copies to download.
- [ ] Given HR voiding a contract with a reason, then it is ignored from then on and the derived fields are
      recomputed. The only non-void contract of an employment cannot be voided (`409`
      `CONTRACT_LAST_ACTIVE`).
- [ ] Given an employment end being recorded (PPL-01), then contracts that would start after the end date
      are voided with the reason `employment_ended`, and reminders stop.
- [ ] Given company A, then company B's contracts and settings are invisible (isolation suite).
- [ ] At 360 px the contract form is full screen with a sticky "Simpan", and nothing scrolls
      horizontally.

### Business rules and edge cases
- **Statutory defaults.** UU 27/2026 tentang Pelindungan Ketenagakerjaan governs contracts since
  28 October 2026 ([leave.md](leave.md#legal-basis-as-of-2026-12-03)). Pasal 82(2) and 82(3) were read
  in the published text; the other article numbers come from legal summaries, and HR and counsel verify
  all of them before rollout:
  - a PKWT for a period (`pkwt_basis = period`) lasts at most 2 years, and may be extended at most twice,
    by at most 1 year each, so at most 4 years in total (Pasal 82(2));
  - the employer tells the employee in writing at least 7 days before the PKWT ends that it will be
    extended (Pasal 82(3));
  - a PKWT has no probation, and a probation clause in one is void (Pasal 86(1)), so the form refuses
    it;
  - a PKWTT probation lasts at most 3 months (Pasal 92);
  - a PKWTT that follows a PKWT in the same employment gets no new probation;
  - at the end of a PKWT the employer owes uang kompensasi. PAY computes it from these contracts and the
    wage; HRX-04 only records the data.
- **Validation:**
  - a contract lies within the employment: `start_date ≥ join_date`, and before or on `end_date` when
    an end is recorded;
  - non-void contracts of one employee do not overlap;
  - a gap between contracts is allowed, with the warning `gap`;
  - the first contract should start on the join date, else the warning `starts_after_join`.
- **Warnings** come from the preview and are repeated on save. Saving with warnings needs
  `acknowledgeWarnings: true`; nothing is blocked. A PKWT that breaks the law may become a PKWTT by law
  (Pasal 87), so each PKWT warning says so ("Kontrak ini bisa dianggap PKWTT menurut UU 27/2026"):
  - `pkwt_initial_too_long`: an `initial` `period` PKWT longer than `pkwt_initial_max_months`;
  - `pkwt_extension_too_long`: an `extension` longer than `pkwt_extension_max_months`;
  - `pkwt_extensions_exceeded`: more than `pkwt_max_extensions` extensions in the employment;
  - `pkwt_total_exceeded`: the PKWT contracts of the employment would add up to more than
    `pkwt_max_months`;
  - `extension_notice_late`: an extension whose `extension_notified_on` is missing or later than
    `extension_notice_days` before the previous contract's end;
  - `gap` and `starts_after_join`;
  - `pkwt_for_permanent_work` never appears: the law's distinction between permanent and temporary work
    is HR's judgment.
- **The PKWT total** adds up the days of the employment's non-void `pkwt` contracts, extensions and
  renewals included, and shows them in years and months. Earlier employments in the same company (a
  rehire) are shown as a note, not added.
- **The current contract** of an employee is the latest non-void contract whose start is on or before
  today. When all of them start later, it is the earliest. A lapsed contract stays current until another
  starts or the employment ends.
- **Renewal** (`relation = renewal`, new terms after the end) is kept for the contracts HR already has.
  UU 27/2026 names only extensions; its time counts toward the PKWT total, and its rules are part of
  counsel's check (open question 1).
- **Reminder days** are counted to the contract's end (or the probation end) in the company timezone.
  Each value fires once per contract. A contract saved inside a window gets the reminders still ahead,
  not the ones already passed.
- **Probation ends without a decision:** the employee becomes `permanent` the next day, as the law
  presumes. The reminder gives HR time to act before.
- **Changing the join date** (PPL-01): the first contract moves with it when it started on the old join
  date. Otherwise the change is refused with `422` `CONTRACT_OUTSIDE_EMPLOYMENT`.
- **Correcting a contract:** HR may edit every field of a non-void contract with a reason (10–500
  chars). The diff is audited, and the derived fields are recomputed.
- **Freelance** (pekerja harian lepas) contracts may be open-ended. HR reviews the PP 35/2021 rule on
  fewer than 21 days a month for three consecutive months.
- **Managers** see the current kind and end in the directory (PPL-03), as today, but not the contract
  history or the signed copies.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read contracts and signed copies, "Kontrak berakhir" | `people.contract.read` (new) | company |
| Add, edit, void contracts; contract settings | `people.contract.manage` (new) | company |
| Read own contracts and download their signed copies | authenticated employee | self |
| Upload a signed copy (`employment_contract` file) | `people.contract.manage` | company |

Role mapping: `company_admin` and `hr_admin` get both. PPL-01's create and PPL-04's import create the
first contract under `people.employee.manage`, with no extra permission.

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/employees/{id}/contracts` | → `{ data: [contract], summary: { currentContractId, pkwtTotalDays, pkwtMaxMonths, extensionsUsed, extensionNoticeBy, lapsed, warnings[] } }` |
| POST | `/api/v1/employees/{id}/contracts/preview` | The contract body → `{ warnings[], employmentTypeAfter, contractEndDateAfter }` |
| POST | `/api/v1/employees/{id}/contracts` | Header `Idempotency-Key`. `{ kind, pkwtBasis?, relation, contractNo?, startDate, endDate?, probationEndDate?, signedOn?, extensionNotifiedOn?, fileId?, notes?, acknowledgeWarnings? }` → `201` |
| GET | `/api/v1/employment-contracts/{id}` | Detail with `can` |
| PATCH | `/api/v1/employment-contracts/{id}` | Fields plus `reason` |
| POST | `/api/v1/employment-contracts/{id}/void` | `{ reason }` |
| GET | `/api/v1/employment-contracts/{id}/file` | → `{ url, expiresAt, fileName, mimeType }` (HR, or the employee for their own) |
| GET | `/api/v1/employment-contracts/summary` | `people.contract.read`. → `{ ending, probationEnding, lapsed, needsReview }`: contracts and probations ending within 30 days, lapsed contracts, and migrated rows to check. HR's Home card reads it |
| GET | `/api/v1/employment-contracts` | `?view=ending\|probation\|lapsed\|needs_review&withinDays=&kind=&departmentId=&workLocationId=&q=&limit=&cursor=` |
| GET | `/api/v1/me/contracts` | Own non-void contracts in the active company |
| GET, PATCH | `/api/v1/contract-settings` | |
| PATCH | `/api/v1/employees/{id}` | Refuses `employmentType` and `contractEndDate` (`CONTRACT_MANAGED`) |
| POST | `/api/v1/employees` | Gains an optional `contractNo` |

Problem codes:

| Code | Status | When |
|---|---|---|
| `CONTRACT_OVERLAP` | 409 | It overlaps another non-void contract (`contractId`) |
| `CONTRACT_OUTSIDE_EMPLOYMENT` | 422 | Before the join date or after the recorded end |
| `CONTRACT_END_REQUIRED` | 422 | A `pkwt` or `internship` without an end, or an end before the start |
| `CONTRACT_PROBATION_INVALID` | 422 | Probation on a non-PKWTT, longer than 3 months, or after a PKWT |
| `CONTRACT_NO_TAKEN` | 422 | The number is used by another contract of the company |
| `CONTRACT_FILE_INVALID` | 422 | Not a completed `employment_contract` file, or already used |
| `CONTRACT_WARNINGS` | 409 | Warnings not acknowledged (`warnings[]`) |
| `CONTRACT_VOID` | 409 | Editing a void contract |
| `CONTRACT_LAST_ACTIVE` | 409 | Voiding the only non-void contract |
| `CONTRACT_MANAGED` | 422 | PPL-01's PATCH of a derived field |
| `EMPLOYEE_ENDED` | 409 | A change to an ended employment |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| PPL-01's employee detail, tab "Kontrak" (`?tab=contracts`, HR) | A summary card (current contract, end, PKWT total, warnings), then contract cards newest first with the actions; "Tambah kontrak" as a sticky action | Same | Summary on top, a table of contracts, actions in the row menu and the current card |
| Contract form | Full-screen: kind, PKWT basis, number, dates, probation end (PKWTT only), signed date, "Tanggal pemberitahuan perpanjangan" (extensions only), signed copy, notes; a warnings card from the preview with "Saya mengerti" to acknowledge; sticky "Simpan" | Dialog | Wide dialog |
| Kontrak berakhir (`/$company/people/contracts`, HR; a link from "Pegawai" and a Home card for HR) | Tabs as chips, a filter sheet, cards (person, contract, end, "12 hari lagi" or "Lewat 3 hari") | Two-column cards | Table with filters |
| Data kepegawaian saya (PPL-01), section "Riwayat kontrak" | Contract cards with "Unduh" | Same | Same |
| Pengaturan kontrak (`/$company/settings/contracts`; sidebar group `company`, desktopOnly, and reached from "Lainnya" on phones, like the other settings) | Reminder days as chips with "Tambah", the manager switch, the PKWT limits (first term, extension length, number of extensions, total) and the notice days | Same | Same |

The HR Home card "Kontrak segera berakhir" shows the counts from `GET /employment-contracts/summary`
for holders of `people.contract.read`. It is the last card on Home, after the Today card, the leave card,
"Tugas kamu" (HRX-07), "Pengumuman" (HRX-05) and the push prompt. It loads after the first paint, outside
the Home loader's layout wait, which is safe at the end of the page (OPS-08), and hides at zero.

### Notifications and jobs
All in category `hr`. The public variants name the person and the date, never the contract kind or
terms.
- **HR** means the holders of the company roles `hr_admin` and `company_admin` in the company
  (`CompanyRoleAssignmentsService.holderUserIds`), never the holders of a permission: a Group Super
  Admin holds every permission in every company.
- `people.contract_ending` (in-app yes, email on, push on; reminder TTL), to HR and the direct manager: "Kontrak Rina Wijaya berakhir pada 31 Des 2026
  (30 hari lagi). Beri tahu perpanjangan paling lambat 24 Des 2026." HR's link opens the "Kontrak"
  tab (`/$company/people/$employeeId?tab=contracts`), the manager's the directory profile (PPL-03).
- `people.probation_ending` (same defaults and recipients): "Masa percobaan Budi Santoso berakhir pada
  15 Jan 2027 (14 hari lagi)."
- `people.contract_lapsed` (in-app yes, email on, push off), to HR only: "Kontrak Rina Wijaya sudah lewat
  tanggal berakhir. Perpanjang, angkat jadi karyawan tetap, atau akhiri hubungan kerjanya."
- Job `people.contracts.roll` at 00:00 company time, with `people.employments.close`: updates the derived
  fields.
- Job `people.contracts.remind` (hourly, for the companies whose local hour is 08): the three reminders.

### Audit
- `employment_contract` · `create` (with `source` and `relation`), `update` (diff and reason), `void`.
- `employee` · `update` with `metadata.source = contract` when the derived fields change, by the user or
  by the roll job (`actor_type = system`).
- `contract_settings` · `update`.

### Tests
- Unit:
  - the current contract and the derived fields, table-driven: probation, a future extension, a lapsed
    PKWT, a conversion, voids;
  - the PKWT total and the warnings;
  - the reminder windows, including a contract saved inside a window and one with a successor.
- Integration:
  - the migration backfill for every employment type;
  - PPL-01 create and PPL-04 import create the first contract; PPL-01's PATCH is refused;
  - the exclusion constraint against overlaps;
  - the roll job flips probation to permanent and starts a future contract, and leaves migrated open or
    long probations alone;
  - the migration's three `migration_issue` cases, and their resolution by an edit or a following
    contract;
  - `employmentTypeChanged` fires on a save, a void and the roll, and only when the type changes;
  - the summary counts;
  - reminders fire once per value, skip contracts with a successor, and repeat for lapsed ones weekly;
  - ending an employment voids later contracts;
  - tenant isolation for both tables; `erp_app` cannot delete.
- HTTP: the permission matrix; the employee reads only their own contracts; every error code.
- E2E:
  - HR extends Rina's PKWT from the reminder and sees the new end on her profile;
  - HR converts a PKWT to PKWTT and the status becomes "Tetap (PKWTT)";
  - an extension past the limits shows the warnings and needs acknowledgement;
  - responsive checks.

### Open questions
1. **The PKWT rules of UU 27/2026.** The published text of Pasal 82(2) and (3) gives a first term of at
   most 2 years, at most two extensions of at most 1 year each, and a written notice at least 7 days
   before the end. That replaces PP 35/2021's 5-year total. The ban on probation in a PKWT (Pasal 86),
   the 3-month PKWTT probation (Pasal 92), renewals and the compensation (Pasal 88, its amount in a new
   PP due by October 2027) come from legal summaries. Recommended: build with these values as
   settings, and HR and counsel confirm them against the official text before rollout, as for leave.
2. **Exceeding the PKWT limit.** Recommended: warn and require acknowledgement, never block, since a
   `completion` PKWT and counsel's advice can justify exceptions.
3. **Probation ends without a decision.** Recommended: the employee becomes permanent automatically the
   next day, with the reminder 14 days before.
4. **Telling the employee before their contract ends.** Recommended: no automatic notice. HR talks to
   them, and the employee can always see their contracts.
5. **Counting PKWT time across rehires in the same company.** Recommended: show earlier employments as a
   note, and count only the current employment.
6. **Recording the PKWT's registration with the Ministry of Manpower.** Recommended: not now. HR can note
   it in `notes`; a field comes if HR needs a report.

---

## HRX-05 — Announcements

**Status:** spec · **Owner approval:** pending · **Approved on:** —

HR and Company Admins publish announcements to the whole company or to some departments and work
locations. Employees read them in "Pengumuman" and on Home, and confirm the ones marked "Wajib dibaca".
Group Super Admins can send one announcement to several companies at once.

### User stories
- As an HR Admin, I want to post an announcement to everyone, or only to some departments or work
  locations, so that people get the news that concerns them.
- As an HR Admin, I want to ask people to confirm that they read a policy, see who has not, remind them
  and export the list, so that I have a record for audits.
- As an HR Admin, I want to schedule an announcement, pin it and let it end on a date, so that the
  right news shows at the right time.
- As an employee, I want new announcements on my phone and on Home, with the ones I must confirm
  first, so that I never miss what matters.
- As a Group Super Admin, I want to send one announcement to several group companies, so that
  group-wide news reaches everyone without posting it in each company.

### Data model
**`announcements`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `title` | `text` | 3–120 chars. Shown in push and email (see the business rules) |
| `body` | `text` | 1–5,000 chars, in the text format below. CRLF is stored as LF; control characters other than LF and tab are refused |
| `status` | `text` | `draft`, `scheduled`, `published`, `archived` |
| `audience_kind` | `text` | `company` (every active employee) or `segments` (the targets below) |
| `requires_acknowledgement` | `boolean` | "Wajib dibaca". Fixed once published |
| `acknowledge_by` | `date` null | Only with `requires_acknowledgement`. The company-local day of the automatic reminder |
| `pinned_at` | `timestamptz` null | At most 3 live pinned announcements per company |
| `publish_at` | `timestamptz` null | Set while `scheduled` |
| `published_at`, `archived_at`, `edited_at` | `timestamptz` null | `edited_at`: the last edit after publishing |
| `expires_on` | `date` null | The last company-local day it shows on Home and as pinned |
| `notify` | `boolean` | Push and email at publishing (default on). In-app is always sent |
| `source` | `text` | `company` or `group` (a copy of a group broadcast) |
| `broadcast_id` | `uuid` null | The group broadcast it was copied from. Unique on `(company_id, broadcast_id)` |
| `last_reminded_at` | `timestamptz` null | The last manual reminder |
| `deleted_at` | `timestamptz` null | Drafts only (soft delete) |
| timestamps, actors | | `created_by` is the author |

- Indexes: `(company_id, status, published_at DESC, id DESC)`, `(company_id, pinned_at) WHERE pinned_at
  IS NOT NULL`, `(company_id, publish_at) WHERE status = 'scheduled'`.
- Checks: `acknowledge_by` only with `requires_acknowledgement`; `publish_at` only when `scheduled`.

**`announcement_targets`** (tenant): `id`, `company_id`, `announcement_id`, `department_id` (`uuid`
null), `include_subdepartments` (`boolean`, default true), `work_location_id` (`uuid` null). Exactly one
of `department_id` and `work_location_id` is set. Composite foreign keys into the company's departments
and work locations. Rows exist only for `audience_kind = segments`.

**`announcement_attachments`** (tenant): `company_id`, `announcement_id`, `file_id`, `position` (0–4),
`removed_at` (`timestamptz` null), `removed_by` (`uuid` null).
- Primary key `(company_id, announcement_id, file_id)`.
- The file has the purpose `announcement_attachment` and is used by one announcement only.
- Removing an attachment, from a draft or from a published announcement, is a soft delete: it sets
  `removed_at` and `removed_by`, and soft-deletes the `files` row (PLT-02 purges it after 30 days).
- Only rows without `removed_at` are shown and count toward the limit of 5.

**`announcement_recipients`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `company_id`, `announcement_id`, `employee_id` | `uuid` | Primary key on the three |
| `user_id` | `uuid` | The employee's user, for notifications |
| `added_at` | `timestamptz` | |
| `added_late` | `boolean` | Added by the daily sync after publishing (a new hire or a transfer) |
| `read_at`, `acknowledged_at` | `timestamptz` null | Set once, never cleared |
| `reminded_at` | `timestamptz` null | The last reminder this person got |

- Indexes: `(company_id, employee_id, read_at)`, `(company_id, announcement_id, acknowledged_at)`.
- `erp_app` has no `DELETE` on recipients and attachments. Attachments are removed with `removed_at`.

**`announcement_broadcasts`** (group-scoped, no `company_id`, no RLS, like `companies`): `id`, the same
content fields as `announcements` (`title`, `body`, `requires_acknowledgement`, `acknowledge_by`,
`pinned`, `expires_on`, `notify`, `publish_at`), `attachment_file_ids`, `targets` (`jsonb`: `[{
companyId, announcementId, status: 'created' | 'failed', errorCode }]`), `archived_at`,
`created_by`, `created_at`. It is read and written only behind `announcements.broadcast.manage`.

### Acceptance criteria
- [ ] Given a holder of `announcements.post.manage`, when they create an announcement, then it is saved
      as a `draft` with its title, body, attachments (at most 5), audience and options, and audited.
- [ ] Given the audience "Pilih departemen dan lokasi", then `POST /announcements/audience-preview`
      answers the number of active employees it reaches, shown as "Akan dikirim ke 42 orang". A person
      matches when they are in one of the chosen departments (with their sub-departments unless that
      switch is off), **and** at one of the chosen work locations. A dimension with nothing chosen
      matches everyone.
- [ ] Given "Terbitkan", then in one tenant transaction:
  1. the audience is resolved into `announcement_recipients` rows (`422` `ANNOUNCEMENT_AUDIENCE_EMPTY`
     when it reaches nobody);
  2. the status becomes `published` with `published_at`;
  3. each recipient gets `announcement.published`, or `announcement.acknowledgement_requested` when
     the announcement is "Wajib dibaca", through `notifyMany` in batches of 500. With `notify` off,
     only the in-app entry is stored (`channels: ['in_app']`).
- [ ] Given "Jadwalkan" with a time from 5 minutes to 90 days ahead (`422`
      `ANNOUNCEMENT_PUBLISH_AT_INVALID` otherwise), then the status is `scheduled`. The job
      `announcements.publish-due` publishes it within 5 minutes of `publish_at`, as above. "Batalkan
      jadwal" turns it back into a draft.
- [ ] Given an employee, when they open "Pengumuman" (`/$company/announcements`), then they see the
      announcements they receive, pinned first and then newest first, in two tabs:
  - "Aktif": published and not past `expires_on`;
  - "Lama": past `expires_on`.
  
  Each card shows the title, a two-line excerpt, the author and date, an unread dot, "Wajib dibaca" or
  "Sudah dikonfirmasi", and the attachment count. The chips "Belum dibaca" and "Perlu konfirmasi"
  filter the list.
- [ ] Given the detail, when it renders for a recipient, then `POST /announcements/{id}/read` sets
      `read_at` once. A "Wajib dibaca" announcement shows a sticky bar "Saya sudah membaca" (with
      "Konfirmasi paling lambat 18 Des" when `acknowledge_by` is set). Tapping it sets
      `acknowledged_at` and `read_at`, and the bar becomes "Kamu sudah konfirmasi pada 16 Des, 09.12".
      A confirmation is final.
- [ ] Given a member who is not a recipient and lacks `announcements.post.manage`, then the detail and
      its attachments answer `404`.
- [ ] Given Home (OPS-08), then an employee with something to see gets a "Pengumuman" card with at most
      3 items: unconfirmed "Wajib dibaca" first, then pinned unread, then the newest unread, and "Lihat
      semua". With nothing unread or unconfirmed, the card is not shown.
- [ ] Given the navigation, then "Pengumuman" carries the unread count (unread plus unconfirmed, "9+"
      above nine): in the sidebar from 768 px and on the "Lainnya" entry on phones.
- [ ] Given a published announcement, when its manager edits it, then:
  - the title, body, attachments, pin and `expires_on` may change, and the detail shows "Diperbarui
    16 Des, 10.30"; nobody is notified again and confirmations stay;
  - the audience may only grow. The server resolves the new audience and accepts it only when the
    result is a superset of the current audience resolved today. Otherwise it answers `422`
    `ANNOUNCEMENT_AUDIENCE_NARROWED` with `excludedCount`, the current matches it would leave out.
    Recipients already stored are never removed. For example, adding a first work location to an
    audience of departments narrows it and is refused, while adding a department or switching to
    "Semua karyawan" grows it;
  - `audience-preview` with `announcementId` also answers `excludedCount`, so the composer warns before
    saving ("Perubahan ini mengurangi 5 penerima. Penerima hanya bisa ditambah.");
  - new recipients are notified as at publishing;
  - `requires_acknowledgement` cannot change (`409` `ANNOUNCEMENT_ACK_LOCKED`). The form explains:
    "Untuk perubahan besar, arsipkan pengumuman ini dan buat yang baru."
- [ ] Given "Sematkan", then the announcement is pinned. A fourth live pinned announcement answers `422`
      `ANNOUNCEMENT_PIN_LIMIT` (`limit: 3`). Pins past `expires_on` no longer count.
- [ ] Given "Arsipkan", then employees no longer see it anywhere, and managers find it under
      "Diarsipkan" with its read report. "Pulihkan" publishes it again without notifications. Only
      drafts can be deleted (`409` `ANNOUNCEMENT_NOT_DRAFT`).
- [ ] Given "Laporan baca" (`/$company/announcements/$announcementId/recipients`), then managers see:
  - the totals: recipients, read and confirmed;
  - each recipient with their department, work location, read time and confirmation time;
  - the filters "Belum dibaca", "Sudah dibaca", "Sudah konfirmasi" and "Belum konfirmasi", the
    department and a name search;
  - "Ekspor" to XLSX or CSV with the same filters.
- [ ] Given a "Wajib dibaca" announcement:
  - on its `acknowledge_by` day at 09:00 company time, `announcement.reminder` goes to every recipient
    who has not confirmed;
  - "Kirim pengingat" sends the same reminder at once, at most once every 24 hours (`429`
    `ANNOUNCEMENT_REMINDER_TOO_SOON` with `retryAfter`).
- [ ] Given an employee who joins, or moves into a targeted department or location, while an
      announcement is live, then the daily sync adds them as a recipient (`added_late`). They are
      notified only for "Wajib dibaca" announcements. Nobody is ever removed.
- [ ] Given a Group Super Admin on "Pengumuman grup" (`/group/announcements/new`), when they send an
      announcement to chosen companies (all active companies by default), then:
  - each company gets its own `announcements` row with `source = group`, whole-company audience and
    copies of the attachments, created in that company's own tenant transaction, and published or
    scheduled there as above;
  - the broadcast lists each company with "Terkirim" or "Gagal" and the reason; "Coba lagi" retries the
    failed ones, idempotently through `(company_id, broadcast_id)`;
  - "Arsipkan semua" archives every copy;
  - company roles may pin, unpin and archive a group copy in their company, but not edit it (`409`
    `ANNOUNCEMENT_NOT_EDITABLE`). The author line reads "Duta Firza Group" (the group name).
- [ ] Given company A, then company B's announcements, targets, attachments and recipients are
      invisible (isolation suite).
- [ ] At 360 px the composer is a full-screen form with a sticky "Terbitkan", the pickers are bottom
      sheets, and nothing scrolls horizontally at 360, 768 or 1280 px.

### Business rules and edge cases
- **The text format.** The body is plain text with a small set of markers. Nothing else is
  interpreted:
  - a blank line starts a paragraph, and a single line break is kept;
  - `**bold**`;
  - lines starting with `- ` make a bullet list, and lines starting with `1. ` a numbered list;
  - `http://` and `https://` URLs become links. Trailing punctuation is left out of the link, and other
    schemes (`javascript:`, `data:`, `mailto:`) stay plain text. There are no `[text](url)` links, so a
    link always shows where it goes.
- **Safe rendering.** HTML in the body is shown as typed.
  - erp-web turns the body into React elements with one pure function in
    `src/modules/announcements/format/`, never with `dangerouslySetInnerHTML`.
  - Links open in a new tab with `rel="noopener noreferrer nofollow"`.
  - The composer's "Pratinjau" uses the same function.
  - erp-api never renders the body. It stores it, checks its length and characters, and builds the
    list `excerpt` (markers removed, 160 characters).
  - No new dependency.
- **The composer toolbar** ("Tebal", "Daftar", "Daftar bernomor") only inserts the markers into the
  text area.
- **Push and email** carry the title, never the body or the attachments. Under the title field, the
  composer says "Judul akan tampil di notifikasi push dan email." Each type's public text is in
  "Notifications and jobs".
- **Attachments:**
  - up to 5 per announcement, as PDF, PNG, JPEG or WebP of at most 10 MB each;
  - images show as square thumbnails of a fixed size (no layout shift) that open a full-screen viewer,
    and PDFs as file rows with "Buka";
  - the detail returns a short-lived URL for each one, and `GET
    /announcements/{id}/attachments/{fileId}` renews it. The generic `GET /files/{id}/url` answers
    `404` for this purpose, as for `request_attachment`.
- **Audience:**
  - only active employees of the company are recipients. Role-only members, such as an external
    Company Admin, read announcements through `announcements.post.manage` only;
  - the recipients are fixed at publishing, and grow through the daily sync and audience growth (see
    the acceptance criteria: the new audience must resolve to a superset of the current one);
  - a person who moves out of the audience keeps the announcement;
  - an archived department or location cannot be chosen (`422` `ANNOUNCEMENT_TARGET_INVALID`);
  - group broadcasts always go to the whole company, because departments and locations differ per
    company.
- **Group broadcasts and tenant isolation:**
  - The group endpoint runs behind `announcements.broadcast.manage`. It writes each company's copy in
    a separate `withTenant` transaction, as a per-company job does, and audits it under that company.
  - Business tables never get a group policy (ADR 0009). `announcement_broadcasts` holds only the
    broadcast's own content and the IDs of its copies, so the group context never reads a company's
    recipients.
  - The group page links to each copy's read report inside the company.
  - Broadcast files are uploaded with the purpose `broadcast_attachment` (group scope, readable only by
    the uploader) and copied server-side into each company as `announcement_attachment` files.
- **Status rules:**
  - `draft` → `scheduled` → `published` → `archived`;
  - `draft` → `published`;
  - `scheduled` → `draft`;
  - `archived` → `published` ("Pulihkan").
  
  A scheduled announcement is edited like a draft.
- **Expiry** is read-time only. Past `expires_on`, an announcement leaves Home and the pins, moves to
  "Lama", and is no longer reminded or synced.
- **The author line** is the author's name and primary position, or the group name for a group copy.
- **Times** are stored in UTC and shown in the company's timezone. `acknowledge_by` and `expires_on`
  are company-local dates.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read own announcements, mark read, confirm | `announcements.post.read` (new; `employee`, `company_admin`, `hr_admin`) | self (recipient) |
| Create, edit, schedule, publish, pin, archive, delete drafts, remind | `announcements.post.manage` (new; `company_admin`, `hr_admin`) | company |
| Read every announcement, the read report and the export | `announcements.post.manage` | company |
| Send and archive group broadcasts | `announcements.broadcast.manage` (new, group; `group_super_admin`) | group |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/announcements` | `?tab=active\|past&filter=unread\|needs_acknowledgement&limit=&cursor=` → cards |
| GET | `/api/v1/me/announcements/summary` | `{ unreadCount, acknowledgementCount, highlights }` (at most 3) for Home and the badge |
| POST | `/api/v1/me/announcements/read-all` | `{ upTo }` → `{ updated }`. Never confirms |
| GET | `/api/v1/announcements/{id}` | The detail with `myReceipt`, attachments with URLs, and `can: { edit, publish, pin, archive, remind, viewReport }` |
| POST | `/api/v1/announcements/{id}/read` | → `204`, also when already read |
| POST | `/api/v1/announcements/{id}/acknowledge` | → `{ acknowledgedAt }`. `409` `ANNOUNCEMENT_ACK_NOT_REQUIRED` |
| GET | `/api/v1/announcements/{id}/attachments/{fileId}` | → `{ url, expiresAt, fileName, mimeType }` |
| GET | `/api/v1/announcements` | Managers: `?status=&q=&limit=&cursor=` → cards with the read and confirmation counts |
| POST | `/api/v1/announcements` | Header `Idempotency-Key`. A new draft |
| PATCH | `/api/v1/announcements/{id}` | Update, by the status rules |
| DELETE | `/api/v1/announcements/{id}` | Delete a draft → `204` |
| POST | `/api/v1/announcements/{id}/publish` | `{ publishAt? }`: now, or scheduled |
| POST | `/api/v1/announcements/{id}/unschedule` | Back to draft |
| POST | `/api/v1/announcements/{id}/pin`, `/unpin` | |
| POST | `/api/v1/announcements/{id}/archive`, `/restore` | |
| POST | `/api/v1/announcements/{id}/remind` | → `{ sent }` |
| POST | `/api/v1/announcements/audience-preview` | `{ audienceKind, targets, announcementId? }` → `{ count, excludedCount }`. `excludedCount` is 0 without `announcementId` |
| GET | `/api/v1/announcements/{id}/recipients` | `?status=&departmentId=&q=&limit=&cursor=` → rows and `totals` |
| GET | `/api/v1/announcements/{id}/recipients/export` | The same filters plus `format=xlsx\|csv` → file |
| GET | `/api/v1/group/announcements` | Broadcasts with their companies' status |
| POST | `/api/v1/group/announcements` | Header `Idempotency-Key`. `{ companyIds, …content }` → the broadcast with each company's result |
| POST | `/api/v1/group/announcements/{id}/retry` | Retries the failed companies |
| POST | `/api/v1/group/announcements/{id}/archive` | Archives every copy |

Error codes: `ANNOUNCEMENT_AUDIENCE_EMPTY`, `ANNOUNCEMENT_AUDIENCE_NARROWED`,
`ANNOUNCEMENT_TARGET_INVALID`, `ANNOUNCEMENT_PUBLISH_AT_INVALID`, `ANNOUNCEMENT_PIN_LIMIT`,
`ANNOUNCEMENT_ATTACHMENT_INVALID` (not the author's completed file, more than 5, or used elsewhere)
(all `422`); `ANNOUNCEMENT_ACK_LOCKED`, `ANNOUNCEMENT_ACK_NOT_REQUIRED`, `ANNOUNCEMENT_NOT_EDITABLE`,
`ANNOUNCEMENT_NOT_DRAFT` (all `409`); `ANNOUNCEMENT_REMINDER_TOO_SOON` (`429`).

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Pengumuman (`/$company/announcements`) | "Aktif"/"Lama" SegmentedControl, chips "Belum dibaca" and "Perlu konfirmasi", cards; "Kelola" in the top bar for managers; BILO `notification` empty state "Belum ada pengumuman." | List/detail split | List/detail split, the detail in a side panel |
| Detail (`/$company/announcements/$announcementId`) | Full-screen page: title, author, date, "Diperbarui", the formatted body, thumbnails and PDF rows; a sticky "Saya sudah membaca" bar when confirmation is due | Split | Side panel, or a page when opened by link |
| Kelola pengumuman (`/$company/announcements/manage`) | Chips Draf, Terjadwal, Terbit and Diarsipkan; cards with "Dibaca 80/120 · Konfirmasi 60/120"; sticky "Buat pengumuman" | Two-column cards | Table: title, status, audience, read, confirmed, published |
| Composer (`/$company/announcements/new`, `…/$announcementId/edit`) | Full-screen form: Judul, Isi with the toolbar and "Tulis"/"Pratinjau", Lampiran, Penerima ("Semua karyawan" or departments and locations in bottom sheets, with the count), Opsi (Wajib dibaca and its date, Sematkan, Tampil sampai, Kirim notifikasi push dan email); sticky "Terbitkan" with "Jadwalkan" and "Simpan draf" | One centered column | Form on the left, a sticky preview card on the right |
| Laporan baca (`…/$announcementId/recipients`) | Totals tiles, status chips, search, filter sheet, cards; "Kirim pengingat" and "Ekspor" in the menu | Same | Table |
| Home card | "Pengumuman" card with up to 3 items and "Lihat semua" | Grid cell | Grid cell |
| Pengumuman grup (`/group/announcements`, `/new`) | Cards with company chips and their status; the composer with "Perusahaan" instead of "Penerima" | Same | Table |

- **Home:** `GET /me/announcements/summary` is prefetched by the Home loader for employees and joins
  its layout wait (OPS-08). Home's cards, from the top, are:
  1. the Today card;
  2. the leave card;
  3. "Tugas kamu" (HRX-07);
  4. "Pengumuman" (this feature);
  5. the push prompt;
  6. HR's contracts card (HRX-04).

  The Lighthouse gate (ADR 0017) must still pass.
- **Navigation:** "Pengumuman" in the sidebar's `main` group after "Beranda" (desktop and tablet, with
  the badge), and in "Lainnya" on phones. "Pengumuman grup" in the group navigation, and in
  `/group/more` on phones.
- **Bantuan:** "Membaca pengumuman" for employees and "Membuat pengumuman" for HR.

### Notifications and jobs
| Type | Category | To | In-app | Push | Email | Public text (`id`) |
|---|---|---|---|---|---|---|
| `announcement.published` | `announcements` | Recipients of an announcement without confirmation | yes | on | off | Title "Pengumuman baru · DF", text "Jadwal libur Natal dan Tahun Baru" |
| `announcement.acknowledgement_requested` | `announcements` | Recipients of a "Wajib dibaca" announcement, including late ones | yes | on | on | Title "Pengumuman wajib dibaca · DF", text "Kebijakan kerja jarak jauh. Konfirmasi paling lambat 18 Des 2026." (the date only when `acknowledge_by` is set) |
| `announcement.reminder` | `announcements` | Recipients who have not confirmed | no | on | on | Title "Pengingat pengumuman · DF", text "Kamu belum konfirmasi: Kebijakan kerja jarak jauh." |

- The text is the announcement's title (and the confirmation date). The body, attachments and author
  never appear in push or email. The full variant in the app uses the same text.
- Group copies use the company code of the copy, like every other copy.

- The tag is the announcement ID, so a reminder replaces the earlier push. The reminder's
  time-to-live is 4 hours.
- Each push links to `announcements/<id>`.
- Queue `announcements`, with heartbeats (OPS-04):
  - `announcements.publish-due`: every 5 minutes;
  - `announcements.remind`: daily at 09:00 company time, with a `dedupeKey` per announcement and day;
  - `announcements.recipients-sync`: daily at 01:00 company time, for live announcements only.

### Audit
- `announcement` · `create`, `update` (diff, including audience growth), `publish`, `schedule`,
  `unschedule`, `pin`, `unpin`, `archive`, `restore`, `delete`, `remind` (with the count).
- `announcement_attachment` · `create` and `remove` (the file ID, name and type), in drafts and in
  published announcements.
- `announcement_acknowledgement` · `create`: a confirmation is a compliance record.
- `announcement_broadcast` · `create`, `retry`, `archive` at group level. Each copy is audited as
  `announcement` · `create` under its company.
- Not audited: reading, as with notifications (PLT-04).

### Tests
- Unit:
  - the text format: paragraphs, breaks, bold, both lists, links with trailing punctuation, refused
    schemes, HTML shown as typed, very long words;
  - the excerpt;
  - the audience rule (departments with and without sub-departments, AND across locations);
  - audience growth: a superset is accepted, and a first location added to departments is refused with
    `excludedCount`;
  - the status transitions, the pin limit and the reminder throttle.
- Integration:
  - publishing stores recipients and notifications in one transaction, and a rollback stores neither;
  - the scheduled publish job;
  - the sync adds new hires and transfers, and notifies only for "Wajib dibaca";
  - confirmation is idempotent, and a non-recipient gets `404`;
  - a broadcast creates one copy per company in separate transactions, reports a failed company, and
    retries without duplicates; attachments are copied per company;
  - `erp_app` cannot delete recipients or attachments; removing an attachment sets `removed_at` and
    soft-deletes its file;
  - tenant isolation for every table.
- HTTP: the permission matrix; every error code; the export columns.
- E2E:
  - HR publishes a "Wajib dibaca" announcement to one department;
  - an employee there sees it on Home and in the list with the badge, and confirms it;
  - an employee outside the department does not see it;
  - the read report shows the confirmation;
  - responsive and axe checks.

### Open questions
1. What may push and email show? Recommended: the title only, with the hint in the composer, because
   push payloads are encrypted and the title is what makes the notice useful.
2. May managers post to their own team? Recommended: not in HRX-05; add team announcements later if
   HR asks.
3. Comments or reactions? Recommended: none; announcements stay one-way.
4. Read totals across companies for a group broadcast? Recommended: link to each company's report now,
   and total them later in GRP.
5. How long are announcements and receipts kept? Recommended: as long as the company exists, with the
   retention reviewed with counsel in [privacy.md](../../04-engineering/privacy.md).
6. Is a daily recipient sync soon enough for new hires? Recommended: yes, at 01:00 company time.

---

## HRX-06 — Org chart

**Status:** spec · **Owner approval:** pending · **Approved on:** —

A read-only view of who reports to whom, built from the manager tree (PPL-01), and of the department
tree (ORG-05) with its people. It shows only what the directory (PPL-03) already shows, and never
scrolls sideways.

### User stories
- As an employee, I want to see who leads my team, who they report to and who works in other teams,
  so that I understand the company.
- As a new hire, I want to browse the departments and their people, so that I know who does what.
- As a manager, I want to see my whole team, level by level, so that I know its shape and size.
- As an HR Admin, I want to spot employees with no manager, so that I can fix the reporting lines.

### Data model
No new tables. HRX-06 reads `employees` (`manager_employee_id`, `department_id`, `status`),
`employee_positions` with `positions` and `job_levels` (ORG-06), and `departments` (ORG-05), through
the people module's directory reader. The existing indexes are enough:
- `employees_company_manager_idx`;
- `employees_company_department_idx`;
- `employees_company_status_idx`;
- `departments_company_parent_idx`.

### Acceptance criteria
- [ ] Given a member with `people.directory.read`, when they open "Struktur organisasi"
      (`/$company/org-chart`), then they see the "Per atasan" view:
  - **"Pimpinan":** the leaders, meaning active employees with no active manager and at least one
    direct report;
  - **"Belum punya atasan (n)":** a collapsed group of active employees with neither a manager nor
    reports. HR holders of `people.employee.manage` also see "Atur atasan di data karyawan".
- [ ] Given a person in the chart, then their node shows only directory card fields:
  - photo or initials, full name, primary position, department;
  - "+1 jabatan lain" when they hold concurrent positions;
  - the number of direct reports ("5 orang").

  The API returns nothing else: no employee number, employment type, dates, email or phone.
- [ ] Given a manager's direct reports, then they are ordered by the job level rank of their primary
      position (highest first, none last), then by name. They load 50 at a time, with "Tampilkan
      lainnya (n)".
- [ ] Given a phone (< 768 px), then the chart is one level at a time:
  - the level of a person (`?focus=<employeeId>`) shows a breadcrumb of their managers, a card for
    the person (with "Lihat profil" and "Tim: 12 orang"), and their direct reports as a list;
  - tapping a report opens that person's level, and Back returns to the previous one;
  - nothing scrolls sideways.
- [ ] Given a tablet or desktop (≥ 768 px), then the chart is an indented tree:
  - each row has a 44 px expand button and the person;
  - selecting a person opens their profile in a bottom sheet on tablets and in a side panel from
    1024 px;
  - indentation stops after 4 levels, and deeper rows show "di bawah Andi Pratama › Siti Rahma", as the
    department tree does (ORG-05);
  - long names and titles are truncated, and the tree never scrolls sideways at 768 or 1280 px.
- [ ] Given the search field, when the member picks a person (from `GET /directory?query=`), then:
  - on phones, that person's level opens;
  - on wider screens, the tree expands along their managers and scrolls to them. Their row is
    highlighted and focused, even when it lies past the first 50 reports of their manager.
- [ ] Given "Per departemen" (`?view=departments`), then the active departments show as a tree.
  - Each department shows its name, its head (when set), its own member count and the total with
    sub-departments.
  - Opening a department lists its sub-departments, then its members: the head first, then by job
    level and name, 50 at a time.
  - Employees without a department are grouped under "Tanpa departemen".
- [ ] Given a directory profile (PPL-03), then it has "Lihat di struktur", which opens the chart at that
      person (`?focus=`). "Tim saya" has "Lihat struktur", which opens it at the viewer.
- [ ] Given an ended employee, a role-only member, or an employee of another company, then they never
      appear, and `GET /org-chart/people/{id}` answers `404` for them.
- [ ] Given a company with no employees, then BILO's `empty` state shows "Belum ada karyawan di
      struktur." (with "Tambah karyawan" for holders of `people.employee.manage`). Given employees but
      no reporting lines, then "Belum ada atasan yang diatur." shows above "Belum punya atasan".
- [ ] Given company A, then nothing of company B shows (isolation suite).

### Business rules and edge cases
- **Reporting lines come only from `manager_employee_id`.** A department head is not a manager unless
  the employee record says so. The department view shows heads, and the people view shows managers.
- **A root** is an active employee whose manager is missing or is not an active employee of the
  company. PPL-01 normally reassigns reports before an employment ends, so the second case only
  protects the chart.
- **Several roots** are normal: each leader is a top-level row, ordered like reports.
- **Cycles** cannot exist (PPL-01 refuses them). The path query still stops after 50 levels and then
  starts the breadcrumb with "…".
- **Concurrent positions** do not add reporting lines. A person appears once, under their manager. The
  profile lists every position.
- **Team size** ("Tim: 12 orang") is counted only for the focused or selected person, down the manager
  tree, up to 10 levels as in PPL-03.
- **Performance:**
  - one query per level, never the whole company tree at once;
  - a level is one keyset-paged query of 50 rows, with the direct report counts from one grouped
    subquery;
  - the department tree is small (ORG-05), so each request returns all children of one department, up
    to 200.
- **Breadcrumbs** on phones show the root, an "…" menu with the levels in between, and the last two
  levels. Each item is a link.
- **The tree's accessibility** follows the WAI-ARIA tree pattern from 768 px:
  - `role="tree"` and `treeitem`, with `aria-expanded`, `aria-level`, `aria-setsize` and
    `aria-posinset`;
  - Up and Down move, Right expands or enters, Left collapses or goes to the parent, Home and End jump,
    and Enter opens the profile.

  Phones use plain lists of links.
- **The URL holds the state** (`view`, `focus`, `department`), so a link to a person or a department
  can be shared.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Browse the chart, both views | `people.directory.read` (existing; `employee`, `company_admin`, `hr_admin`) | company |
| See "Atur atasan di data karyawan" | `people.employee.manage` | company |

### API
`OrgChartNode` = `{ employeeId, fullName, avatarUrl, primaryPosition, department, otherPositionCount,
directReportCount }`. Every route takes `X-Company-Id` and needs `people.directory.read`.

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/org-chart/leaders` | `?limit=&cursor=` → `{ data: OrgChartNode[], nextCursor, unassignedCount, noDepartmentCount }` |
| GET | `/api/v1/org-chart/unassigned` | `?limit=&cursor=` → people with neither a manager nor reports |
| GET | `/api/v1/org-chart/people/{employeeId}` | `{ node, path: OrgChartNode[], teamSize }`. `path` runs from the root to the manager |
| GET | `/api/v1/org-chart/people/{employeeId}/reports` | `?limit=&cursor=` → direct reports |
| GET | `/api/v1/org-chart/departments` | `?parentId=` → `{ data: [{ id, name, head: OrgChartNode \| null, memberCount, totalMemberCount, childCount }] }`, the root departments when `parentId` is absent |
| GET | `/api/v1/org-chart/departments/{departmentId}` | `{ department, path: [{ id, name }], head }` |
| GET | `/api/v1/org-chart/departments/{departmentId}/members` | `?limit=&cursor=` → the department's own members, the head first |
| GET | `/api/v1/org-chart/no-department` | `?limit=&cursor=` → employees without a department |

- An unknown, ended or other company's employee or department answers `404` `NOT_FOUND`.
- The cursor is opaque and encodes the sort key (rank, name, ID).

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Struktur organisasi (`/$company/org-chart`) | "Per atasan"/"Per departemen" SegmentedControl and a search field. Root level: "Pimpinan" cards and the collapsed "Belum punya atasan (n)". A person's level: the breadcrumb, the person's card, then "Anggota tim langsung (n)" as cards with a chevron | The indented tree at full width; the profile in a bottom sheet | The tree on the left and the profile in a 360 px side panel ("Lihat profil lengkap") |
| Per departemen | Department cards (name, head, "12 orang · 3 subdepartemen"); a department's level shows its breadcrumb, head card, sub-departments, then members | Indented tree of departments that expand into sub-departments, then members | Same, with the side panel |

- **Navigation:** "Struktur organisasi" in the sidebar's `main` group after "Direktori" (desktop only,
  as "Direktori" is). On phones it is in "Lainnya", and the directory page links to it.
- **Loading:** skeleton rows per level. **Errors:** `ErrorState` (compact inside the tree). **Offline:**
  `OfflineState`.
- **Bantuan:** "Melihat struktur organisasi".

### Notifications and jobs
- None.

### Audit
- None (read-only).

### Tests
- Unit:
  - the ordering (rank, none last, name);
  - the breadcrumb collapsing;
  - the indentation cap and the "di bawah" line;
  - the tree's keyboard handling.
- Integration:
  - leaders, unassigned and reports with paging;
  - a manager who is not active makes a root;
  - the path and the team size;
  - department counts with sub-departments, archived departments left out, "Tanpa departemen";
  - ended employees and role-only members left out;
  - the node holds the directory card fields only;
  - tenant isolation.
- HTTP: `people.directory.read` is required; `404` for ended, unknown and other companies' IDs.
- E2E:
  - on a phone, an employee goes from Andi to Siti to Budi and back;
  - on desktop, searching "Budi" opens the tree at Andi › Siti › Budi and focuses Budi;
  - the department view;
  - "Lihat di struktur" from a profile;
  - no horizontal overflow at 360, 768 and 1280 px; axe in both themes.

### Open questions
1. Export the chart to PDF or an image for printing? Recommended: later, as a follow-up, not in HRX-06.
2. Show vacant positions? Recommended: no; the chart shows people only.
3. Show dotted lines for concurrent positions under other managers? Recommended: no; show "+n jabatan
   lain" and list them on the profile.
4. A chart across group companies? Recommended: later, in GRP.

---

## HRX-07 — Onboarding and offboarding checklists

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As an HR Admin, I want a checklist to start by itself when someone joins or leaves, so that nothing is
  forgotten: the contract, the account, BPJS, the laptop, the paklaring.
- As an HR Admin, I want templates per company, and some only for one department or employment type, so
  that a field engineer and an office intern get the steps that fit them.
- As a manager, I want to see the tasks I own for my new team member, so that their first week is ready.
- As a new employee, I want to see what to do in my first days, such as uploading my documents, so that
  I start without guessing.
- As an HR Admin, I want to see every onboarding and offboarding in progress and what is overdue, so that
  I can follow up.

### Data model
**`checklist_templates`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `kind` | `text` | `onboarding` or `offboarding` |
| `name` | `text` | 3–80 chars, unique per company and kind among non-archived templates |
| `description` | `text` null | ≤ 500 chars |
| `department_ids` | `uuid[]` null | Applies to employees of these departments (subdepartments included). `null`: all |
| `employment_types` | `text[]` null | Applies to these employment types (PPL-01). `null`: all |
| `is_active` | `boolean` | Only active templates start by themselves |
| `archived_at` | `timestamptz` null | |
| timestamps, actors | | |

**`checklist_template_tasks`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `template_id` | `uuid` | |
| `position` | `int` | The order in the template |
| `title` | `text` | 3–120 chars |
| `description` | `text` null | ≤ 1000 chars, plain text with line breaks |
| `assignee_kind` | `text` | `hr`, `manager`, `employee`, `role`, `user` |
| `assignee_role` | `text` null | For `role`: an assignable company role (`company_admin`, `hr_admin`, and later roles) |
| `assignee_user_id` | `uuid` null | For `user`: a member of the company |
| `due_offset_days` | `int` | −60 to 90, relative to the join date (onboarding) or the end date (offboarding) |
| `action` | `text` | `none` or `documents_complete` (HRX-03) |
| `requires_note` | `boolean` | Completing it asks for a note (for example the asset number returned) |
| `visible_to_employee` | `boolean` | Whether the subject sees it in their own checklist. Always true for `employee` tasks |

A template has 1–40 tasks.

**`checklist_runs`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id` | `uuid` | The subject |
| `template_id` | `uuid` | |
| `kind`, `name` | `text` | Copied from the template at start |
| `anchor_date` | `date` | The join date or the end date |
| `status` | `text` | `active`, `completed`, `cancelled` |
| `started_by` | `uuid` null | `null` when started by the system |
| `completed_at`, `cancelled_at`, `cancel_reason` | | `cancel_reason`: `employment_ended`, `end_withdrawn`, or HR's text (10–500 chars) |
| timestamps | | |

A partial unique index on `(company_id, employee_id, template_id) WHERE status = 'active'`.

**`checklist_tasks`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `run_id`, `employee_id` | `uuid` | `employee_id` is the subject, for filtering |
| `position`, `title`, `description`, `action`, `requires_note`, `visible_to_employee` | | Copied from the template task, or entered for an ad-hoc task |
| `due_offset_days` | `int` null | `null` for an ad-hoc task or a due date set by hand |
| `due_date` | `date` | The anchor plus the offset, in the company calendar |
| `assignee_user_id` | `uuid` null | One person (`manager`, `employee`, `user`) |
| `assignee_pool` | `text` null | `hr` or `role:<code>`: anyone in the pool may act |
| `assignee_fallback` | `boolean` | The planned person was missing, so the task went to the HR pool |
| `status` | `text` | `open`, `done`, `skipped`, `cancelled` |
| `done_at`, `done_by`, `note`, `skip_reason` | | `note` ≤ 500 chars; `skip_reason` 10–500 chars |
| `reminded_on` | `date` null | |
| timestamps, actors | | |

- A check: exactly one of `assignee_user_id` and `assignee_pool` is set.
- Indexes: `(company_id, assignee_user_id, status, due_date)`, `(company_id, assignee_pool, status,
  due_date)`, `(company_id, run_id, position)`.
- `erp_app` has no `DELETE` on runs and tasks.

### Acceptance criteria
- [ ] Given a company, then one onboarding and one offboarding template are seeded **inactive**, so HR
      reviews them before they start by themselves:

  | Kind | Task | Assignee | Due |
  |---|---|---|---|
  | onboarding | Siapkan kontrak kerja dan minta tanda tangan | HR | −7 |
  | onboarding | Kirim undangan akun BILO | HR | −3 |
  | onboarding | Siapkan perangkat kerja dan jadwal minggu pertama | manager | −1 |
  | onboarding | Perkenalkan ke tim | manager | +1 |
  | onboarding | Lengkapi dokumen wajib (`documents_complete`) | employee | +7 |
  | onboarding | Daftarkan ke BPJS Kesehatan dan BPJS Ketenagakerjaan | HR | +14 |
  | offboarding | Konfirmasi tanggal terakhir dan alasan berhenti | HR | −14 |
  | offboarding | Serah terima pekerjaan | manager | −3 |
  | offboarding | Ikuti exit interview | employee | −3 |
  | offboarding | Kembalikan aset perusahaan (note required) | manager | 0 |
  | offboarding | Cabut akses sistem dan email selain BILO | HR | 0 |
  | offboarding | Siapkan surat keterangan kerja (paklaring) | HR | +3 |
  | offboarding | Hitung hak akhir: sisa cuti dan uang kompensasi atau pesangon | HR | +7 |
  | offboarding | Nonaktifkan kepesertaan BPJS | HR | +7 |

  The titles are seeded per company in Indonesian, as data. The seed takes the product name from
  erp-api's `PRODUCT_NAME`, never a literal. HR checks the titles before rollout.
- [ ] Given an employee created through PPL-01, then the form shows "Mulai checklist onboarding". It is
      on by default when the join date is no more than 30 days ago, and off otherwise. When on, every
      active onboarding template that matches the employee starts a run. PPL-04's confirm step gains the
      same option, off by default, since imports are usually existing staff.
- [ ] Given an employment end recorded through PPL-01 (immediate or future), then every active matching
      offboarding template starts a run anchored on the end date. A changed end date moves the anchor and
      the due dates of open tasks that have an offset.
- [ ] Given a run starting, then each task is resolved:
  - `hr`: the pool `hr`, the holders of the company roles `hr_admin` and `company_admin` in the company
    (`CompanyRoleAssignmentsService.holderUserIds`). Never the holders of a permission: a Group Super
    Admin holds every permission in every company and is not in the pool;
  - `role`: the pool `role:<code>`, the holders of that company role, from the same service;
  - `manager`: the direct manager's user at start;
  - `employee`: the subject's user;
  - `user`: the named user.

  A missing person (no manager, a named user who is no longer a member, or an `employee` task while the
  subject has already lost access) goes to the HR pool with `assignee_fallback`, shown as "Dialihkan ke
  HR".
- [ ] Given "Tugas" (`/$company/tasks`), then a member sees their open tasks and those of their pools,
      grouped "Terlambat", "Hari ini", "Minggu ini" and "Nanti". Each shows the title, the subject (photo
      and name), the kind ("Onboarding" or "Offboarding") and the due date. A tab "Selesai" lists the
      last 90 days.
- [ ] Given a task, then its assignee (or anyone in its pool) and holders of `checklists.run.manage` can:
  - **"Selesai"**, with a note when `requires_note`;
  - **"Lewati"**, with a reason;
  - **"Buka lagi"** on a done or skipped task, while the run is active.

  Holders of `checklists.run.manage` can also reassign it to a member or a pool, and change its due date.
- [ ] Given a `documents_complete` task, then it completes by itself (`done_by` null, note "Selesai
      otomatis") when HRX-03's `missingRequired(companyId, employeeId)` returns nothing for the subject
      (only verified documents count, so a pending upload keeps the task open). It is checked when the run
      starts, on `documentsChanged` for the subject, and on `requirementsChanged` for the company, which
      re-checks every open `documents_complete` task there. A task completed this way does not reopen
      when the requirements grow later. Its card links to "Dokumen saya".
- [ ] Given every task of a run done, skipped or cancelled, then the run becomes `completed`. Reopening a
      task makes it `active` again.
- [ ] Given a subject with an active run, then "Tugas" shows a "Checklist kamu" section on top with the
      progress and the tasks visible to them (`/$company/tasks/runs/$runId`). For onboarding it greets them
      with BILO `welcome`: "Selamat bergabung! Ini langkah-langkah awalmu."
- [ ] Given the run detail (`/$company/tasks/runs/$runId`), then HR, the subject (visible tasks only) and
      anyone assigned a task in the run can open it. It shows the tasks in order with their assignee,
      due date, status, note and who completed them. Everyone else gets `404`.
- [ ] Given "Onboarding & offboarding" (`/$company/people/checklists`, HR), then HR sees active runs with
      the subject, kind, anchor date, progress ("5/8") and overdue count. Filters: kind, status,
      department, "Ada yang terlambat" and search. HR can start a run by hand from a template, add an
      ad-hoc task to a run, and cancel a run with a reason.
- [ ] Given the tab "Checklist" on PPL-01's employee detail (`/$company/people/$employeeId?tab=checklists`,
      HR), then it lists the employee's runs, newest first,
      with the same actions.
- [ ] Given the employment becoming `ended`, then:
  - an active onboarding run is cancelled (`employment_ended`), with its open tasks `cancelled`;
  - an offboarding run stays active, so HR can finish it after the last day;
  - open tasks assigned to the leaving person, in any run, go to the HR pool with `assignee_fallback`.
- [ ] Given the manager of a subject changing (PPL-01, including reports reassigned when their manager
      leaves), then the open `manager` tasks of the subject's active runs move to the new manager, or to
      the HR pool with `assignee_fallback` when the subject has no manager now. The subjects come from the
      extended `reportingChanged` event (below).
- [ ] Given company A, then company B's templates, runs and tasks are invisible (isolation suite).
- [ ] At 360 px task actions open bottom sheets, cards keep 44 px targets, and nothing scrolls
      horizontally.

### Business rules and edge cases
- **Several templates can match.** Every active template whose department and employment-type filters
  match starts its own run, so a company-wide template and a department one combine. A template with no
  filter matches everyone.
- **Snapshots.** A run copies its tasks when it starts. Editing or archiving a template never changes a
  run in progress.
- **Due dates** are local dates in the company timezone. A due date may fall before the join date
  (preparation) or after the end date (final pay, paklaring).
- **Pools.** A pool task is open to everyone in the pool, and whoever acts is recorded. Pool members get
  the daily digest, not a notification per task.
- **Employees before their join date** can open "Tugas" once they can sign in (they are members from the
  employee record, PPL-01). No task asks for personal data in a note: documents go through HRX-03.
- **An end withdrawn or moved to the past.** If an end date is cleared (when PPL-01 allows it), the
  offboarding runs are cancelled with `end_withdrawn`. A rehire is a new employment and starts a new
  onboarding.
- **Visibility.** The subject sees their own `employee` tasks and the tasks marked `visible_to_employee`,
  which is on by default for onboarding templates and off for offboarding HR tasks.
- **Hooks** ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)):
  - `EmploymentChangeListener` gains `employmentCreated(companyId, employeeId, { startOnboarding })`
    and `employmentEndRecorded(companyId, employeeId, endDate | null)`. People calls them from PPL-01's
    create (and PPL-04's import), and from the end flow. Checklists registers;
  - `employmentDatesChanged` moves the onboarding anchor when the join date moves;
  - `employmentEnded` drives the rules above;
  - `reportingChanged(companyId, change)` has no employee today, so it gains a third argument,
    `employeeIds: readonly string[]`: for `manager_changed`, the employees whose manager changed (one
    on a PPL-01 edit, the reassigned reports when a manager leaves); empty for the other changes.
    Existing listeners (approvals) ignore it. Checklists re-resolves the `manager` tasks of those
    subjects;
  - HRX-03 exports `DocumentChanges` (`documentsChanged(companyId, employeeId)` and
    `requirementsChanged(companyId)`) and the read-only `missingRequired(companyId, employeeId)`, which
    checklists uses. So checklists depends on documents, and on IAM for the pools.
- **Limits:** at most 40 tasks per template, 60 per run with ad-hoc tasks, and 50 active templates per
  company.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Manage templates | `checklists.template.manage` (new) | company |
| List and read every run and task | `checklists.run.read` (new) | company |
| Start, cancel, add tasks, reassign, change due dates, act on any task | `checklists.run.manage` (new) | company |
| See and act on own tasks and pool tasks | authenticated member | assigned |
| See own checklist as the subject | authenticated employee | self |

Role mapping: `company_admin` and `hr_admin` get all three. Pools resolve through IAM's company role
assignments, as APR-01's role steps do.

### API
| Method | Path | Purpose |
|---|---|---|
| GET, POST | `/api/v1/checklist-templates` | `?kind=&archived=` list; create with its tasks |
| GET, PATCH | `/api/v1/checklist-templates/{id}` | Detail; update, with the whole task list replaced in order |
| POST | `/api/v1/checklist-templates/{id}/archive`, `/unarchive` | |
| GET | `/api/v1/me/tasks` | `?status=open\|done&limit=&cursor=` → own and pool tasks with their subject |
| GET | `/api/v1/me/tasks/summary` | → `{ open, overdue, dueThisWeek, hasAnyTask, ownRun: { id, kind, done, total } \| null }`. `hasAnyTask`: the person was ever given a task in this company (directly or through a pool) or is the subject of a run; it decides whether "Tugas" shows in the navigation |
| GET | `/api/v1/checklist-runs` | `?kind=&status=&departmentId=&overdue=&q=&limit=&cursor=` (HR) |
| GET | `/api/v1/checklist-runs/{id}` | Detail, filtered by who reads it, with `can` |
| POST | `/api/v1/employees/{id}/checklist-runs` | `{ templateId }` → `201` a run started by hand |
| GET | `/api/v1/employees/{id}/checklist-runs` | PPL-01's employee detail, tab "Checklist" |
| POST | `/api/v1/checklist-runs/{id}/cancel` | `{ reason }` |
| POST | `/api/v1/checklist-runs/{id}/tasks` | `{ title, description?, assignee, dueDate, requiresNote? }` → an ad-hoc task |
| POST | `/api/v1/checklist-tasks/{id}/complete` | `{ note? }` |
| POST | `/api/v1/checklist-tasks/{id}/skip` | `{ reason }` |
| POST | `/api/v1/checklist-tasks/{id}/reopen` | |
| POST | `/api/v1/checklist-tasks/{id}/reassign` | `{ assignee: { userId } \| { pool } }` |
| PATCH | `/api/v1/checklist-tasks/{id}` | `{ dueDate }` |
| POST | `/api/v1/employees` | Gains `startOnboarding` (default as above) |
| POST | `/api/v1/employee-imports/{id}/confirm` | Gains `startOnboarding` (default `false`) |

Problem codes:

| Code | Status | When |
|---|---|---|
| `CHECKLIST_TEMPLATE_INVALID` | 422 | No task, more than 40, a role or user assignee that does not fit, an offset out of range (`errors[]`) |
| `CHECKLIST_TEMPLATE_NAME_TAKEN` | 422 | |
| `CHECKLIST_RUN_EXISTS` | 409 | The template already has an active run for the employee (`runId`) |
| `CHECKLIST_RUN_NOT_ACTIVE` | 409 | A change to a completed or cancelled run |
| `CHECKLIST_TASK_NOT_OPEN` | 409 | Completing or skipping a task that is not open; reopening one that is open |
| `CHECKLIST_NOTE_REQUIRED` | 422 | |
| `CHECKLIST_ASSIGNEE_INVALID` | 422 | Not a member of the company with an active account, or an unknown pool |
| `CHECKLIST_TASK_LIMIT` | 422 | A run would pass 60 tasks |
| `EMPLOYEE_ENDED` | 409 | A manual start for an ended employment |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Tugas (`/$company/tasks`; entry in "Lainnya" and the sidebar's `main` group, with the overdue count as a badge, shown when `hasAnyTask` is true) | "Checklist kamu" section on top when they are a subject; tabs "Terbuka" and "Selesai"; grouped cards; a task opens a bottom sheet with the description, the run link and "Selesai", "Lewati"; BILO `happy` "Semua tugas beres!" when empty | List/detail split | Table (task, subject, kind, due, assignee) with a side panel |
| Run detail (`/$company/tasks/runs/$runId`) | Header with the subject, kind, anchor date and a progress bar; tasks in order with status and assignee; HR's actions in an overflow menu | Page | Page, or a side panel from the HR list |
| Onboarding & offboarding (`/$company/people/checklists`, HR; a link from "Pegawai") | Kind chips, a filter sheet, cards with progress and the overdue count; sticky "Mulai checklist" | Two-column cards | Table with filters |
| PPL-01's employee detail, tab "Checklist" (`?tab=checklists`, HR) | Run cards with progress | Same | Same |
| Template checklist (`/$company/settings/checklists`, and `/$templateId`; sidebar group `company`, desktopOnly, and reached from "Lainnya" on phones, like the other settings) | List grouped by kind with "Aktif" switches; a full-screen editor: name, filters, then tasks as reorderable cards (title, assignee, "H−7" or "H+3", options), each edited in a bottom sheet; sticky "Simpan" | Same | List and an editor page with the tasks as a table |

**Home:** one employee card, "Tugas kamu". It shows the open and overdue counts ("3 tugas, 1
terlambat"), and for the subject of an active run also its progress ("Onboarding kamu: 2 dari 5
selesai"), linking to "Tugas". It is the third card, after the Today card and the leave card, and before
"Pengumuman" (HRX-05), the push prompt and HR's "Kontrak segera berakhir" (HRX-04). Because cards follow
it, `GET /me/tasks/summary` loads in the Home loader inside its layout wait (OPS-08). It hides when
nothing is open and the person is not the subject of an active run.

### Notifications and jobs
All in category `hr`. Public variants name the subject and the count, never notes or skip reasons.
- `checklists.task_assigned` (in-app yes, email off, push on), to a person given a task when a run
  starts or a task is reassigned to them. One notification per run and person: "Ada 2 tugas onboarding
  untuk Rina Wijaya yang perlu kamu siapkan."
- `checklists.tasks_due` (in-app yes, email on, push on; reminder TTL), a daily digest at 08:00 company
  time to each person with open tasks (their own and their pools'). It is sent on a day when a task
  becomes due or overdue, and on Mondays while overdue tasks remain: "Kamu punya 3 tugas checklist, 1
  sudah lewat tenggat."
- Job `checklists.daily` (hourly, for the companies whose local hour is 08): the digest.
- No other job: runs start in the request's transaction, through the hooks.

### Audit
- `checklist_template` · `create`, `update` (with the task list diff), `archive`, `unarchive`,
  `activate`, `deactivate`.
- `checklist_run` · `start` (with `startedBy` or `actor_type = system`), `complete`, `cancel`.
- `checklist_task` · `create` (ad hoc), `complete` (or `auto_complete`, by the system), `skip`,
  `reopen`, `reassign`, `update` (due date).

### Tests
- Unit:
  - template matching by department (with subdepartments) and employment type;
  - assignee resolution and the fallbacks;
  - due dates from offsets, and re-anchoring;
  - the digest rule (new due or overdue items, Mondays).
- Integration:
  - PPL-01 create with `startOnboarding` starts the matching runs in the same transaction; PPL-04 with it
    off starts none;
  - an end recorded starts offboarding; a moved end re-anchors; the employment ending cancels onboarding
    and moves the leaver's tasks to HR;
  - a manager change, and reports reassigned when a manager leaves, move the manager tasks through the
    extended `reportingChanged`;
  - the `hr` pool is the `hr_admin` and `company_admin` role holders, without Group Super Admins;
  - `documents_complete` stays open while an upload is pending, and completes on
    `requirementsChanged` when a type stops being required;
  - `hasAnyTask` for a person with only completed tasks, and for a subject;
  - `documents_complete` completes through `DocumentChanges`;
  - pool members can act, others get `404`;
  - tenant isolation for the four tables; `erp_app` cannot delete runs or tasks.
- HTTP: the permission matrix; the subject sees only visible tasks; every error code.
- E2E:
  - HR activates the seeded onboarding template and adds an employee; Andi (the manager) completes his
    task from "Tugas"; the new employee sees "Checklist kamu" and the progress on the "Tugas kamu" card;
  - HR ends an employment and the offboarding run appears with the asset task needing a note;
  - responsive checks.

### Open questions
1. **Seeded templates start inactive.** Recommended: yes. HR reviews and activates them, so no surprise
   tasks appear for employees added before HR is ready.
2. **"Mulai checklist onboarding" default** for employees created by hand. Recommended: on when the join
   date is at most 30 days ago, off for older joins and for imports.
3. **Several matching templates.** Recommended: all of them start, each as its own run.
4. **Subjects seeing HR's onboarding tasks.** Recommended: yes for onboarding (it shows what is being
   prepared for them), no for offboarding HR tasks, both per task.
5. **Tasks for systems outside BILO** (email accounts, assets): plain manual tasks. Recommended:
   yes until PRC (assets) and INT (Google Workspace) can complete them by themselves.
6. **Exit interview answers.** Recommended: not stored here. The task only records that it happened; a
   form comes later if HR asks.

---

## HRX-08 — Business trips

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As an employee, I want to request a business trip with its destination, dates, transport and an
  estimate of the costs, and ask for an advance, so that the trip is approved and funded before I
  leave.
- As an approver, I want each trip to show its purpose, its dates, the per diem and the advance, so
  that I can decide quickly.
- As a Finance Admin, I want a list of approved advances to pay, and to see every trip's settlement,
  so that no advance stays open.
- As an employee back from a trip, I want to settle it with my receipts in one reimbursement, netted
  against the advance, so that I either get the rest or know what to return.
- As a manager or HR Admin, I want attendance to show "Dinas" on trip days, not "Tidak hadir", so that
  the record and the team view are right.
- As an HR Admin, I want to set the per diem by job level and destination zone, so that every trip is
  priced the same way.

### Data model
**`travel_settings`** (tenant, one row per company, created through `CompanyLifecycle` and by the
migration for existing companies)

| Column | Type | Rules |
|---|---|---|
| `company_id` | `uuid` | Primary key |
| `enabled` | `boolean` | Default `true` |
| `max_trip_days` | `int` | 1–90, default 30 |
| `max_backdate_days` | `int` | 0–30, default 7: how many days after the start a trip may still be requested |
| `max_advance_days` | `int` | 1–365, default 180 |
| `per_diem_enabled` | `boolean` | Default `true` |
| `advance_enabled` | `boolean` | Default `true` |
| `advance_max_percent` | `int` | 1–100, default 100. The largest advance is the estimated total times this percent, rounded down to the whole rupiah |
| `settlement_due_days` | `int` | 1–60, default 7: days after the end before the settlement reminder |
| `trip_no_prefix` | `text` | 2–6 capital letters, default `PD` |
| `updated_at`, `updated_by` | | |

**`travel_per_diem_rates`** (tenant): `id`, `company_id`, `job_level_id` (`uuid` null: the rate for
every level without its own), `zone` (`local`, `domestic`, `international`), `daily_amount`
(`bigint` ≥ 0), `lodging_cap_amount` (`bigint` null: a guide per night), `currency` (`IDR`),
timestamps and actors. Unique on `(company_id, job_level_id, zone)` with nulls not distinct.

**`business_trips`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id` | `uuid` | |
| `trip_no` | `text` | Set at submission (`PD-2026-0007`), unique per company |
| `purpose` | `text` | 10–500 chars |
| `zone` | `text` | `local` ("Dalam kota"), `domestic` ("Luar kota"), `international` ("Luar negeri") |
| `origin_city` | `text` | 2–80 chars |
| `destinations` | `jsonb` | 1–5 items `{ "city": "Surabaya", "country": "Indonesia" }` (2–80 and 2–60 chars) |
| `start_date`, `end_date` | `date` | `end_date ≥ start_date` |
| `transport_modes` | `text[]` | At least one of `flight`, `train`, `bus`, `ship`, `office_car`, `private_vehicle`, `other` |
| `lodging_needed` | `boolean` | |
| `estimates` | `jsonb` | 0–10 lines `{ "category": "transport" \| "lodging" \| "local_transport" \| "other", "description", "amount" }` |
| `per_diem_daily_amount`, `per_diem_days`, `per_diem_amount` | `bigint`, `int`, `bigint` | The rate snapshot at submission and the days of the current dates |
| `estimated_total_amount` | `bigint` | The estimate lines plus the per diem |
| `currency` | `text` | `IDR` |
| `advance_amount` | `bigint` | Default 0 (no advance) |
| `advance_status` | `text` | `none`, `requested`, `paid` |
| `advance_paid_on`, `advance_method`, `advance_reference`, `advance_paid_by`, `advance_paid_at` | | `advance_method`: `transfer` or `cash` |
| `attachment_file_id` | `uuid` null | A `request_attachment` file, for example an invitation letter |
| `status` | `text` | `pending`, `approved`, `rejected`, `cancelled` |
| `origin` | `text` | `self` or `hr` |
| `settlement_status` | `text` | `none`, `not_needed`, `open`, `in_progress`, `awaiting_payment`, `settled`, `waived` |
| `settlement_claim_id` | `uuid` null | The linked reimbursement (HRX-02), kept by the claim events |
| `direct_settlement_kind` | `text` null | `refund_received`, `final_pay_deduction` or `written_off`: Finance settled the advance without a claim (below) |
| `direct_settlement_amount`, `direct_settlement_on`, `direct_settlement_reference`, `direct_settlement_note`, `direct_settled_by`, `direct_settled_at` | | Amount in rupiah (0 to the paid advance), the date, an optional reference (up to 100 chars) and a required note (10–500) |
| `approval_instance_id` | `uuid` null | Composite foreign key into `approval_instances`. Null for `origin = hr` |
| `cancel_kind` | `text` null | `withdrawn`, `expired`, `requester`, `hr`, `employment_ended` (below) |
| `decided_at`, `decided_by`, `decision_note`, `cancelled_at` | | |
| `idempotency_key`, `request_hash` | | Unique on `(company_id, employee_id, idempotency_key)` |
| timestamps, actors | | |

- A `btree_gist` exclusion on `(company_id, employee_id, daterange(start_date, end_date, '[]'))` where
  the status is `pending` or `approved`.
- Indexes: `(company_id, status, start_date)`, `(company_id, settlement_status)`,
  `(company_id, advance_status)`.
- `erp_app` has no `DELETE`. A counter table `business_trip_counters (company_id, year, last_no)` gives
  the numbers.

**Changes to other modules:**
- `attendance_days` gains `business_trip_id` (`uuid` null). The status check gains `business_trip`
  ("Dinas").
- The per diem line of a settlement uses HRX-02's seeded system type `per_diem`. Travel only computes
  its amount.

**Ports** ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)). Travel depends on
expenses and attendance, never the reverse:
- attendance declares **`TripDays`** (read-only), which travel implements:
  `approvedDays({ companyId, employeeIds, from, to })` →
  `[{ employeeId, date, tripId, label }]`, every date of approved trips (`label`: "Surabaya");
- travel implements expenses' **`ExpenseClaimLinks`** for `link_kind = business_trip`, and registers
  with **`ExpenseClaimEvents`** to follow the settlement claim (HRX-02).

**Dependencies:** travel reads job levels (org, through the primary position), the employment
(people), approved leave through attendance's exported `LeaveDays`, and calls
`AttendanceDays.recompute`. It listens to people's `EmploymentChanges`, not to `WorkCalendarChanges`:
per diem days are calendar days, so holidays never change them.

### Acceptance criteria
- [ ] Given startup, then the module registers the `business_trip` handler with the
      `ApprovalHandlerRegistry`, the `TripDays` source with attendance, and its link source and claim
      listener with expenses.
- [ ] Given "Ajukan perjalanan dinas" (`/$company/trips/new`, also the "Perjalanan dinas" entry of
      APR-02's "Ajukan" sheet), then the form asks for the purpose, the zone, the origin, one to five
      destinations, the dates, the transport, lodging, the estimate lines, the advance and an optional
      attachment.
- [ ] Given dates and a zone, then the form calls `POST /business-trips/preview` (debounced 300 ms) and
      shows:
  - the days ("3 hari, 10–12 Des 2026");
  - the per diem ("Uang harian: 3 × Rp 300.000 = Rp 900.000"), from the rate of the employee's job
    level for the zone, and the lodging guide ("Penginapan maks. Rp 600.000 per malam");
  - the estimated total, and the largest advance allowed;
  - warnings (`leave_overlap` with an approved leave, `weekend_included`) and errors.
- [ ] Given "Kirim pengajuan" with an `Idempotency-Key`, then in one tenant transaction, under the
      employee lock, the rules are checked, the trip gets its number and is inserted as `pending` with
      `advance_status = requested` when it asks for one, and
      `ApprovalEngine.submit({ requestType: 'business_trip', … })` is called. The API answers `201`.
- [ ] Given a rule that fails, then:

  | Code | Status | When |
  |---|---|---|
  | `NOT_AN_EMPLOYEE` | 403 | As in ATT-04 |
  | `TRAVEL_DISABLED` | 422 | The company turned business trips off |
  | `TRIP_RANGE_INVALID` | 422 | The end is before the start, or the trip is longer than `max_trip_days` (`maxDays`) |
  | `TRIP_BACKDATE_TOO_FAR` | 422 | The start is older than `max_backdate_days` (`earliestDate`) |
  | `TRIP_TOO_FAR_AHEAD` | 422 | The start is more than `max_advance_days` ahead (`latestDate`) |
  | `TRIP_OUTSIDE_EMPLOYMENT` | 422 | A date outside the employment (`joinDate`, `endDate`) |
  | `TRIP_DESTINATION_INVALID` | 422 | No destination, more than five, or a name of the wrong length |
  | `TRIP_ADVANCE_NOT_ALLOWED` | 422 | An advance when `advance_enabled` is off |
  | `TRIP_ADVANCE_TOO_HIGH` | 422 | Above `advance_max_percent` of the estimated total (`maxAmount`) |
  | `ATTACHMENT_INVALID` | 422 | As in LEV-04 |
  | `TRIP_OVERLAP` | 409 | Another active trip of the employee overlaps (`conflicts: [{ tripId, startDate, endDate }]`) |
- [ ] Given `onApproved(ctx, tripId)`, then, under the employee lock: an `approved` trip is left as it
      is, and one that is not `pending` makes the handler throw `409` `TRIP_NOT_PENDING`. Otherwise the
      trip becomes `approved`, its `settlement_status` becomes `open` when it has a per diem or an
      advance, or `not_needed` otherwise, and its past and today's dates are recomputed by attendance
      after the commit.
- [ ] Given `onRejected`, then the trip becomes `rejected` and keeps the reason. Given `onCancelled`,
      then it becomes `cancelled`, with `cancel_kind` mapped from the engine's `ctx.cancelReason`, as in
      HRX-01:

  | `ctx.cancelReason` | `cancel_kind` |
  |---|---|
  | `withdrawn` | `withdrawn` |
  | `admin` | `hr` |
  | `requester_left` | `employment_ended` |
  | `expired` | `expired` |

  In both cases its advance request is dropped. `requester`, `hr` (for an approved trip) and
  `employment_ended` (from `EmploymentChanges`) are set by this module, never read from the engine.
  The requester withdraws with `POST /business-trips/{id}/withdraw`.
- [ ] Given a holder of `travel.advance.pay` and an approved trip with `advance_status = requested`,
      when they choose "Bayar uang muka" with the date, the method and an optional reference, then the
      advance becomes `paid` and the employee gets `travel.advance.paid`. "Batalkan pembayaran" with a
      reason, within 30 days of the payment date and while the trip has no settlement claim, returns it
      to `requested`.
- [ ] Given the requester and an approved trip:
  - before its start, "Batalkan perjalanan" cancels it (`cancel_kind = requester`) without a new
    approval. From the start date on, the requester gets `409` `TRIP_CANCEL_TOO_LATE` and asks HR;
  - from its start until its end, "Persingkat perjalanan" moves the end to an earlier date, from today
    or later. Any other date returns `422` `TRIP_SHORTEN_INVALID` (`earliestDate`, `latestDate`);

  In both cases the per diem is recomputed, attendance recomputes the affected dates, and the
  approvers who approved it get `travel.trip.changed`. After the end, only HR may change the dates.
- [ ] Given a cancelled trip whose advance was paid, then `settlement_status` stays `open`: the advance
      must come back, less any cost that could not be refunded, through a settlement with no per diem.
- [ ] Given an approved trip whose start has passed, or a cancelled trip with a paid advance, and a
      `settlement_status` of `open` or `not_needed`, when the employee chooses "Selesaikan biaya
      perjalanan" (or "Klaim biaya perjalanan" when nothing is due), then HRX-02's form opens linked to
      the trip (`/$company/expenses/new?trip=<tripId>`):
  - the per diem is HRX-02's system line ("Uang harian · 3 hari"), computed by travel, dated on the
    trip's end date, and left out when it is 0;
  - the trip-only types (tickets, lodging, local transport) are offered with the others;
  - the advance and the net show live ("Uang muka Rp 2.000.000 · Kamu menerima Rp 350.000" or "Kamu
    mengembalikan Rp 250.000").

  Settlement claims work even when reimbursements are off, and their receipts are exempt from the
  claim age (HRX-02).
- [ ] Given the settlement claim's events, then the trip's `settlement_status` follows it:
  - `draft` or `pending` → `in_progress`;
  - `approved` with a non-zero net → `awaiting_payment`;
  - `paid` → `settled`;
  - `rejected` or `cancelled` → `open` when the trip has a per diem or a paid advance, else
    `not_needed`.
- [ ] Given a holder of `travel.trip.manage`, then they can:
  - record a trip for an employee ("Catat perjalanan dinas", with a "Catatan HR" and an optional
    attachment), saved `approved` with `origin = hr` and no instance;
  - change the dates of an approved trip, with a note, while its settlement is `none`, `not_needed` or
    `open`. With a settlement claim in progress, the change returns `409` `TRIP_SETTLEMENT_ACTIVE`;
    once it is `awaiting_payment`, `settled` or `waived`, it returns `409` `TRIP_SETTLEMENT_CLOSED`.
    The settlement is not reopened: Finance first revokes the claim or voids its payment (HRX-02),
    which brings it back to `open`;
  - cancel any trip, with a note (`cancel_kind = hr`);
  - waive an `open` settlement when no advance was paid (the employee gives up the per diem), with a
    note (`waived`). With a paid advance, waiving returns `409` `TRIP_SETTLEMENT_NOT_WAIVABLE`, and
    Finance settles it directly (below).
- [ ] Given a holder of `travel.advance.pay` and a trip whose advance was paid, whose settlement is
      `open`, and whose employee no longer has an active employment in the company, when they choose
      "Catat penyelesaian" with the kind ("Uang muka dikembalikan", "Dipotong dari gaji terakhir" or
      "Dihapuskan"), the amount (0 to the advance), the date, an optional reference and a note, then
      the direct settlement is stored, and the trip becomes `settled` (`refund_received`,
      `final_pay_deduction`) or `waived` (`written_off`). Any other trip returns `409`
      `TRIP_DIRECT_SETTLEMENT_NOT_ALLOWED`. HRX-02's settlement claim stays the way for employees who
      are still employed.
- [ ] Given attendance (through `TripDays`), then on an expected working day inside an approved trip:
  - the day's status is `business_trip`, with `expected = false` and no late, early-out or short
    minutes; a full-day approved leave takes precedence;
  - clock events are still stored and counted in the minutes. Each event keeps the `outside_location`
    flag it got at clock-in (the events view still shows it), but the ATT-07 day computation leaves
    `outside_location` out of the flags of a `business_trip` day, so the day is not marked;
  - days off and holidays inside the trip keep their status;
  - the Today card says "Hari ini kamu dinas ke Surabaya. Absen tetap bisa dicatat.";
  - ATT-08 shows a "Dinas" dot and links the day to the trip; ATT-09 counts `onTrip` ("Dinas") and
    does not list them as "Belum absen"; the ATT-10 recap gains `businessTripDays`;
  - ATT-11 uses the day-off rule's expected end (the first clock-in plus 9 hours), or the end of the
    day's approved overtime (HRX-01) when that is later.
- [ ] Given the detail (`/$company/trips/$tripId`), then it shows the number, the status, the
      destinations and dates, the purpose, transport and lodging, the estimate and per diem, the
      advance, the settlement block and APR-02's ApprovalTimeline, with
      `can: { withdraw, cancel, shorten, settle, payAdvance, voidAdvance, changeDates, waive, settleDirectly }`. Only the
      requester, the instance's approvers, and holders of `travel.trip.read` may read it.
- [ ] Given "Perjalanan dinas" (`/$company/trips`), then "Saya" (`?view=mine`, the default) lists the
      employee's trips (upcoming, ongoing, to settle, past). Holders of `travel.trip.read` also get
      "Kelola" (`?view=manage`): every trip, filtered by status, advance ("Uang muka belum dibayar"),
      settlement ("Belum diselesaikan"), a period, department and search, with "Ekspor" for holders of
      `travel.report.export`. The filters are search parameters too.
- [ ] Given a lifecycle action that does not apply, then:

  | Code | Status | When |
  |---|---|---|
  | `TRIP_NOT_PENDING` | 409 | The handler or a withdrawal finds the trip no longer `pending` |
  | `TRIP_NOT_APPROVED` | 409 | Cancelling, shortening, changing dates or paying an advance on a trip that is not `approved` |
  | `TRIP_CANCEL_TOO_LATE` | 409 | The requester cancels on or after the start date (`startDate`) |
  | `TRIP_SHORTEN_INVALID` | 422 | The new end is before today, before the start, or not earlier than the current end (`earliestDate`, `latestDate`) |
  | `TRIP_SETTLEMENT_ACTIVE` | 409 | A settlement claim is `draft` or `pending` (`claimId`) |
  | `TRIP_SETTLEMENT_CLOSED` | 409 | HR changes the dates of a trip whose settlement is `awaiting_payment`, `settled` or `waived` |
  | `TRIP_SETTLEMENT_NOT_WAIVABLE` | 409 | Waiving a settlement that is not `open`, or whose advance was paid |
  | `TRIP_DIRECT_SETTLEMENT_NOT_ALLOWED` | 409 | A direct settlement for a trip without a paid advance, without an `open` settlement, or whose employee is still employed |
  | `TRIP_ADVANCE_NOT_PAYABLE` | 409 | Paying an advance that is not `requested` |
  | `TRIP_ADVANCE_VOID_TOO_LATE` | 409 | Voiding more than 30 days after the payment date (`lastDate`) |
  | `TRIP_ADVANCE_IN_SETTLEMENT` | 409 | Voiding while the trip has a settlement claim or a direct settlement |
- [ ] Given company A, then company B's trips, rates and settings are invisible (isolation suite).
- [ ] At 360 px the form is full screen with a sticky "Kirim pengajuan", the destinations are a list
      with "Tambah tujuan", and nothing scrolls horizontally.

### Business rules and edge cases
- **Per diem days** are the calendar days of the trip, both ends included. A cancelled trip has none.
  The rate is the one for the job level of the primary position on the day of submission and the
  trip's zone, else the rate without a level for the zone, else zero. It is kept on the trip, so a
  later rate change never changes a submitted trip.
- **The lodging guide** is shown on the trip and on the settlement claim as a fact. It does not block a
  claim.
- **The advance** is at most `advance_max_percent` of the estimated total, rounded down to the whole
  rupiah. It is paid once and is netted through the settlement claim, or settled directly by Finance
  when the employee has left.
- **The settlement** is one active HRX-02 claim per trip. Its net is the claim total (per diem
  included) minus the paid advance. Finance pays a positive net or records the refund of a negative
  one in HRX-02.
- **Extending a trip** is a new trip for the extra days, which may start the day after the first ends.
- **Several destinations** share one trip and one zone. The zone with the highest rate applies when
  they differ, and the employee picks it.
- **Employment end:** APR-01 cancels pending trips. People's `EmploymentChanges` shortens approved trips
  to the new end date, or cancels those that start after it (`cancel_kind = employment_ended`). An
  open settlement with a paid advance is closed by Finance's direct settlement.
- **Attendance** never imports travel. Approvals, cancellations and date changes call
  `AttendanceDays.recompute` for the affected dates that are today or earlier; later dates get their
  status when their rows are created.
- **One person in two companies** travels in each company separately.
- **Cards** (`describe`, in `ctx.locale`):
  - title: "Perjalanan dinas";
  - subtitle: "Surabaya, Malang · 3 hari";
  - period: the dates; link: `trips/{id}`;
  - facts, at most 6: "Keperluan", "Transportasi: Pesawat", "Perkiraan biaya: Rp 5.400.000", "Uang
    harian: 3 × Rp 300.000", "Uang muka: Rp 2.000.000", and "Catatan", which joins the warnings in one
    line ("Ada cuti disetujui pada 11 Des") and is left out without them.
- **Push and email** use the engine's noun "perjalanan dinas" with the dates, and the trip number in
  this module's types. They never carry amounts, destinations or the purpose.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Preview, request, withdraw, cancel before the start, shorten, settle own trips | `travel.trip.create` (new; `employee`) | self |
| Read own trips | authenticated employee | self |
| List and read every trip | `travel.trip.read` (new; `company_admin`, `hr_admin`, `finance_admin`) | company |
| Record, change dates, cancel any trip, waive a settlement | `travel.trip.manage` (new; `company_admin`, `hr_admin`) | company |
| Pay or void an advance, record a direct settlement | `travel.advance.pay` (new; `company_admin`, `finance_admin`) | company |
| Settings and per diem rates | `travel.settings.manage` (new; `company_admin`, `hr_admin`) | company |
| Export | `travel.report.export` (new; `company_admin`, `hr_admin`, `finance_admin`) | company |
| Approve or reject | the approval engine's assignees (APR-01) | assigned |

The `request_attachment` upload rule gains `travel.trip.manage` next to `leave.request.manage`, for
the attachment of "Catat perjalanan dinas".

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/travel/rules` | `{ enabled, perDiemEnabled, advanceEnabled, advanceMaxPercent, maxTripDays, earliestStartDate, latestStartDate, rates: [{ zone, dailyAmount, lodgingCapAmount }] }` for the employee's level |
| POST | `/api/v1/business-trips/preview` | `{ zone, startDate, endDate, estimates, advanceAmount }` → `{ days, perDiem: { dailyAmount, days, amount }, lodgingCapAmount, estimatedTotalAmount, maxAdvanceAmount, warnings[], errors[] }` |
| POST | `/api/v1/business-trips` | Header `Idempotency-Key`. The form → `201` the trip |
| GET | `/api/v1/business-trips/{id}` | The detail with the approval summary, the settlement claim and `can` |
| POST | `/api/v1/business-trips/{id}/withdraw`, `/cancel`, `/shorten` | `cancel`: `{ note? }`; `shorten`: `{ endDate }` → the trip |
| PATCH | `/api/v1/business-trips/{id}/dates` | `{ startDate, endDate, note }` (HR) → the trip |
| POST | `/api/v1/business-trips/{id}/waive-settlement` | `{ note }` (HR) → the trip |
| POST | `/api/v1/business-trips/{id}/advance-payment` | Header `Idempotency-Key`. `{ paidOn, method, reference? }` → the trip |
| POST | `/api/v1/business-trips/{id}/advance-payment/void` | `{ reason }` → the trip |
| POST | `/api/v1/business-trips/{id}/direct-settlement` | Header `Idempotency-Key`. `{ kind, amount, settledOn, reference?, note }` → the trip |
| PUT, GET | `/api/v1/business-trips/{id}/attachment` | As in LEV-04 |
| GET | `/api/v1/me/business-trips` | `?view=upcoming\|ongoing\|to_settle\|past&limit=&cursor=` |
| GET | `/api/v1/business-trips` | `?status=&advance=&settlement=&from=&to=&departmentId=&q=&limit=&cursor=` |
| GET | `/api/v1/business-trips/summary` | → `{ advancesToPayCount, settlementsOpenCount }` |
| POST | `/api/v1/travel/employees/{id}/trips` | Header `Idempotency-Key`. The form (with `attachmentFileId?`) plus `hrNote` → `201` an approved trip |
| GET | `/api/v1/travel/reports/export` | `?format=xlsx\|csv&…filters` → the trips with their per diem, advance and settlement |
| GET, PATCH | `/api/v1/travel-settings` | The settings |
| GET, PUT | `/api/v1/travel-per-diem-rates` | The whole rate table (job level × zone) |
| GET | `/api/v1/me/attendance/today`, `/me/attendance/days/{date}` | Gain `trip: { tripId, label } \| null` |
| GET | `/api/v1/attendance/team` | Counts gain `onTrip`; members on a trip carry `trip` |
| GET | `/api/v1/attendance/reports/recap`, `/daily` | Recap rows gain `businessTripDays`; daily rows gain `trip` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Perjalanan dinas · Saya (`/$company/trips?view=mine`) | Segments "Mendatang", "Berjalan", "Perlu diselesaikan", "Selesai"; cards (number, destinations, dates, StatusBadge, settlement badge); sticky "Ajukan perjalanan dinas" | Two-column cards | Table: number, destinations, dates, status, advance, settlement |
| Ajukan perjalanan dinas (`/$company/trips/new`) | Full-screen form in sections: "Tujuan" (purpose, zone, origin, destinations with "Tambah tujuan"), "Tanggal", "Transportasi" (chips), "Penginapan" (switch), "Perkiraan biaya" (lines with "Tambah biaya"), the per diem card, "Uang muka" (amount with the maximum), attachment; sticky "Kirim pengajuan" | One centered column | Two columns: the form on the left, the per diem and total card sticky on the right |
| Detail perjalanan (`/$company/trips/$tripId`) | Full-screen page: header (number, StatusBadge, destinations, dates); purpose, transport, lodging; costs (estimate, per diem, advance); settlement block with "Selesaikan biaya perjalanan"; ApprovalTimeline; sticky actions by `can` | Page with a side column | Same as tablet, or a side panel from "Kelola" |
| Perjalanan dinas · Kelola (`/$company/trips?view=manage`) | Status chips, "Uang muka belum dibayar" and "Belum diselesaikan" filters, filter sheet; cards with "Bayar uang muka" | Two-column cards | Table (number, person, dates, status, advance, settlement) with "Ekspor"; actions in the row's menu |
| Catat penyelesaian | Bottom sheet: the advance paid, "Jenis penyelesaian", "Jumlah", "Tanggal", "Referensi", "Catatan", "Simpan" | Dialog | Dialog |
| Bayar uang muka | Bottom sheet: amount, "Tanggal bayar", "Metode", "Referensi", "Simpan" | Dialog | Dialog |
| Pengaturan perjalanan dinas (`/$company/settings/travel`, sidebar group `company`, desktop only; "Lainnya" on phones) | Sections "Umum", "Uang muka", "Penyelesaian", and "Uang harian": one card per job level with the three zones and the lodging guide | Same | Section menu; the rates as a table (job level × zone) |

Example texts:
- Success toast: "Pengajuan perjalanan dinas PD-2026-0007 terkirim. Menunggu persetujuan Andi Pratama."
- Settlement prompt: "Perjalanan ke Surabaya sudah selesai. Selesaikan biayanya supaya uang mukamu
  tercatat lunas."

### Notifications and jobs
- The engine sends `approval.requested`, `approval.decided` and `approval.cancelled`. APR-01's request
  nouns gain `business_trip`: "perjalanan dinas" / "a business trip".
- Types of this module (category `requests`):

  | Type | To | In-app | Email | Push | Public text (push and email) |
  |---|---|---|---|---|---|
  | `travel.advance.paid` | The requester | yes | on | on | "Uang muka perjalanan dinas PD-2026-0007 sudah dibayar." |
  | `travel.settlement.reminder` | The requester | yes | on | on | "Jangan lupa selesaikan biaya perjalanan dinas PD-2026-0007." |
  | `travel.trip.changed` | The approvers who approved it | yes | off | off | "Budi Santoso mempersingkat perjalanan dinas PD-2026-0007." (or "membatalkan") |
  | `travel.trip.recorded` | The employee | yes | off | off | "HR mencatat perjalanan dinas PD-2026-0007 untukmu." |

  The reminder uses the 4-hour push lifetime of reminders.
- Job `travel.settlement.reminders` on the new `travel` queue, daily at 08:00 in each company's
  timezone: a trip whose settlement is `open` for `settlement_due_days` after its end (or its
  cancellation) gets one reminder, and a second one 7 days later. "Kelola" lists it as overdue after
  that.

### Audit
- `business_trip` · `create`, `approve`, `reject`, `withdraw`, `cancel`, `shorten`, `change_dates`,
  `record` (HR), `waive_settlement`, `direct_settlement`, `settlement_status`, `update` (the
  attachment replaced or removed), with the dates, zone, per diem and advance in `metadata`.
- `business_trip_advance` · `pay`, `void`.
- `travel_settings` · `update`; `travel_per_diem_rates` · `update` with the before and after table.
- `travel_report` · `export`.

### Tests
- Unit:
  - per diem days and rate selection (level rate, level-less rate, none);
  - the advance maximum, rounded down;
  - the settlement status from claim events, including a `not_needed` trip with a claim for tickets;
  - shortening rules and the cancelled-with-advance case.
- Integration:
  - submit, approve, pay the advance, settle through a real HRX-02 claim with a positive and a negative
    net;
  - two overlapping trips: exactly one `409`;
  - attendance: `business_trip` days, leave precedence, no `outside_location` flag, team counts and the
    recap;
  - an employment end shortens an approved trip, and Finance settles its paid advance directly;
  - HR cannot change the dates of a trip whose settlement is `awaiting_payment` or `settled`;
  - the reminder job is idempotent per trip and day;
  - tenant isolation for every table.
- HTTP: the permission matrix (requester, approver, HR, Finance, other employee); every error code;
  the cancel-reason mapping.
- E2E:
  - Budi requests a 3-day trip with an advance, Andi approves it, and Finance pays the advance;
  - Budi's attendance shows "Dinas";
  - Budi settles with two receipts and the per diem, and sees what he receives;
  - responsive and axe checks.

### Open questions
1. **Zones.** Recommended: three fixed zones (in town, out of town, abroad), with rates in rupiah; other
   currencies come later.
2. **Per diem days.** Recommended: calendar days, both ends included, at the full daily rate.
3. **Per diem payment.** Recommended: paid in the settlement claim, netted with the advance, rather than
   with the advance before the trip.
4. **Advance.** Recommended: optional, up to 100% of the estimated total, paid by Finance.
5. **Attendance on trip days.** Recommended: a new day status "Dinas" on working days, which never
   becomes "Tidak hadir", with clock-ins still recorded.
6. **Changing a trip.** Recommended: the employee may cancel before the start and shorten while it runs;
   an extension is a new trip; HR may change any dates.
7. **Assignment letter** ("surat tugas"). Recommended: not in HRX-08; a printable letter is a
   follow-up.
8. **Group trips.** Recommended: each traveller requests their own trip; a shared trip for several people
   is a follow-up.
