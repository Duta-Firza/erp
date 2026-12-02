# People

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

The people module holds **employments**: a user's employee record in one company. A person (`users`,
[identity-and-access.md](identity-and-access.md)) is global and has one login. Each company they work
for has its own employee record with its own number, department, positions, manager and dates. Person
data (name, phone, photo) is never copied per company.

- **Users:** HR Admins and Company Admins manage employees. Managers see their team (PPL-03). Employees
  see their own record (PPL-05).
- **Relations:**
  - an active employment makes the user a **member** of the company, with the implicit `employee` role
    (ORG-03, IAM-05);
  - departments, positions and work locations come from ORG-04 to ORG-06;
  - attendance and leave hang off `employees`.
- Every mutation is audited (PLT-01). Database contexts follow
  [ADR 0009](../../adr/0009-rls-session-contexts.md).

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md). Both tables are tenant-scoped with
forced RLS. Foreign keys inside the company are composite `(company_id, id)` keys.

**`employees`**

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `user_id` | `uuid` | References `users(id)`. A partial unique index on `(company_id, user_id) WHERE status = 'active'` allows one active employment per company, with earlier ended ones kept as history |
| `employee_no` | `text` | 1–30 chars, unique per company among active employments |
| `employment_type` | `text` | `permanent` (PKWTT), `contract` (PKWT), `probation`, `intern`, `freelance` |
| `work_arrangement` | `text` | `office`, `remote`, `hybrid`, `field` |
| `department_id` | `uuid` null | A department of the same company |
| `manager_employee_id` | `uuid` null | An active employee of the same company, not themselves, no cycles |
| `work_location_id` | `uuid` null | A work location of the same company (the default for attendance) |
| `join_date` | `date` | Required |
| `contract_end_date` | `date` null | For `contract`, `probation` and `intern`. Must be on or after `join_date` |
| `end_date` | `date` null | The last working day. Set when the employment ends |
| `end_reason` | `text` null | `resigned`, `terminated`, `contract_ended`, `retired`, `other` |
| `status` | `text` | `active` or `ended` |
| timestamps, actors | | |

RLS: the tenant policy, plus the read-only **self policy** (`user_id = app.user_id`), so `/me` and "My
companies" (PPL-02) can list the user's own employments across companies.

**`employee_positions`**

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `employee_id`, `position_id` | `uuid` | Both in the same company |
| `is_primary` | `boolean` | At most one active primary per employee (partial unique index) |
| `start_date`, `end_date` | `date`, `date` null | Active when `end_date` is null or in the future |

---

## PPL-01 — Employee records

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As an HR Admin, I want to add an employee with their email, name, number, type, arrangement,
  department, positions, manager, location and join date, so that they can use the ERP in our company.
- As an HR Admin, I want to add someone who already works for another group company without creating a
  second account, so that they keep one login.
- As an HR Admin, I want to record when an employment ends, so that the person loses access to our
  company on time and their history is kept.
- As an employee, I want to see my own employment record, so that I can check that my data is right.

### Acceptance criteria
- [ ] Given an HR Admin, when they add an employee with an email that has no account, then a user is
      created (no password, so they cannot sign in until an invitation (IAM-03) or a CLI reset), the
      employee record is created, and both are audited in one transaction.
- [ ] Given an email that already belongs to a user, then the employee record is linked to that user and
      no new account is created. The response says only that an existing account was linked, and never
      reveals the person's other companies.
- [ ] Given a user who already has an **active** employment in this company, then the API returns `409`
      `EMPLOYEE_ALREADY_ACTIVE`.
- [ ] Given a duplicate active employee number in the company, then `422` `EMPLOYEE_NO_TAKEN`.
- [ ] Given a manager who is not an active employee of the company, the employee themselves, or a choice
      that creates a reporting cycle, then `422` `MANAGER_INVALID` or `MANAGER_CYCLE`.
- [ ] Given positions, then an employee has at most one active primary position plus any number of
      concurrent ones, each with a start date. Ending a position sets its end date and keeps history.
- [ ] Given an active employee, when HR ends the employment with an end date and reason:
  - an end date today or earlier makes the status `ended` immediately;
  - a future end date is closed by the daily job on the day after `end_date` in the company timezone;
  - if the employee still has active direct reports, the API returns `409` `EMPLOYEE_HAS_REPORTS` unless
    the request names a new manager for them (`reassignReportsTo`);
  - department-head assignments held by the employee are cleared.
- [ ] Given an ended employment, then the user is no longer a member of the company (unless they hold a
      company role there), the company disappears from their switcher on the next `/me`, and its tenant
      endpoints return `403` for them.
- [ ] Given a person who left and returns, when HR adds them again, then a **new** employee record is
      created for the same user, and the old one stays as history.
- [ ] Given an employee, when they open "My employment" in a company, then they see their own record
      read-only.
- [ ] On mobile, the employee list renders as cards and the form is a full-screen sectioned form with a
      sticky Save, with no horizontal scroll at 360 px.

### Business rules and edge cases
- **Person data ownership.** `full_name`, `phone` and the photo live on `users` and are shared by every
  company:
  - HR can edit them only while the account has **never signed in and has no other active
    employment**;
  - after that, the person manages them (PPL-05), and HR sees them read-only;
  - a Group Super Admin can always edit them (audited).
- Email is the identity key. Changing a user's email is not part of this feature.
- `contract_end_date` is informational now. Reminders for expiring contracts come later.
- Membership seam (ORG-03): an active employee record makes the user a member with the implicit
  `employee` role. Company roles still work without employment (for example an external Company Admin).
- Ending an employment never disables the account. A user with no memberships left signs in to the "no
  company yet" state, and a super admin can disable the account.
- Employee numbers are entered by HR. Automatic numbering is out of scope (see the open questions).
- Development seed: about 12 employees across DF, DF18 and DFT, with departments, positions, managers
  and work locations, and **one person employed in both DF and DF18** (see
  [testing.md](../../04-engineering/testing.md)).

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| List and view employees | `people.employee.read` | company |
| Create, update, change positions, end employment | `people.employee.manage` | company |
| View own employment | authenticated member | self |

Role mapping: `company_admin` and `hr_admin` receive both permissions. ORG-04 to ORG-07 add
`org.work_location.*`, `org.department.*`, `org.position.*` and `org.company_settings.*`:
- `company_admin` gets read and manage on all of them;
- `hr_admin` gets read on all of them, plus `org.position.manage`.

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/employees` | `?query=&status=&departmentId=&employmentType=&limit=&cursor=` |
| POST | `/api/v1/employees` | Create. Body includes `email`, `fullName`, `phone?` and the employment fields. The response includes `linkedExistingAccount` |
| GET | `/api/v1/employees/{id}` | Detail with positions and manager summary |
| PATCH | `/api/v1/employees/{id}` | Update the employment fields (and person fields when allowed) |
| POST | `/api/v1/employees/{id}/positions` | Add a position `{ positionId, isPrimary, startDate }` |
| POST | `/api/v1/employees/{id}/positions/{employeePositionId}/end` | End a position `{ endDate }` |
| POST | `/api/v1/employees/{id}/end` | End the employment `{ endDate, endReason, reassignReportsTo? }` |
| GET | `/api/v1/me/employment` | The current company's own employee record (tenant context) |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Employees (`/$company/people`) | Card list (avatar, name, number, position, status badge), search, filter sheet, sticky "Tambah pegawai" | List/detail split | Table with filters and a side detail panel |
| Employee form | Full-screen with sections (Person, Employment, Placement, Positions), sticky Save; an email lookup shows "akun sudah ada" when it links | Dialog or page | Page or wide side panel |
| Employee detail | Full-screen page with tabs: Employment, Positions | Split | Side panel or page |
| End employment | ConfirmSheet with end date, reason and a new manager for reports when needed | Dialog | Dialog |
| My employment (`/$company/more/employment`) | Read-only card | Same | Same |

### Notifications and jobs
- Daily job `people.employments.close` (per company, at local midnight in the company timezone): sets
  `status = 'ended'` for employments whose `end_date` has passed, and ends their open positions.

### Audit
- `employee` · `create`, `update` (diff), `end`, `close` (by the job, `actor_type = 'system'`).
- `employee_position` · `create`, `end`.
- `user` · `create` (when a new account is made) and `update` (person data edits).

### Tests
- Unit: manager-cycle detection; the person-data edit rule; end-date and status logic in the company
  timezone.
- Integration:
  - create with a new account and with an existing account, in one transaction with audit;
  - one active employment per company; rehire creates a new record;
  - the closing job;
  - the self policy lists own employments across companies;
  - tenant isolation for both tables.
- HTTP: permission matrix (HR Admin and Company Admin manage, Employee gets `403`, `/me/employment` works
  for the employee); every error code above.
- E2E: HR adds an employee who already works in another company and sees "akun sudah ada"; HR ends an
  employment and the person loses the company from their switcher; responsive checks.

### Implementation notes (2026-12-02)
- Built in erp-api #18. The person-data rule uses `users.active_employment_count`, kept by a trigger on `employees` ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)).
- `people.employments.close` runs at 00:00 in each of the three Indonesian timezones, with one tenant transaction per company.
- Extra codes: `EMPLOYEE_ENDED`, `PERSON_DATA_LOCKED`, `PRIMARY_POSITION_EXISTS`, `POSITION_ALREADY_HELD`, `EMPLOYEE_POSITION_ALREADY_ENDED`, `CONTRACT_END_DATE_INVALID`, `EMPLOYEE_END_DATE_INVALID`, `JOIN_DATE_INVALID`, `POSITION_END_DATE_INVALID`.
- Interpretations:
-   - a second active primary position is refused (end the old one first), and ended records are read-only;
-   - a pending end can be resent to change its date or reason, and reports are reassigned when the end is recorded;
-   - linking an existing account ignores the `fullName` and `phone` sent;
-   - phones are stored as E.164 (`08…` becomes `+628…`), and create accepts an optional `positions[]`;
-   - `/me/employment` returns the active record, else the latest ended one.
- There is no email-lookup endpoint yet, so the UI shows "akun sudah ada" after create (from `linkedExistingAccount`), not before submit.
- Seed: 12 employments (DF 5, DF18 4, DFT 3) with managers and department heads. Logins are `<first>.<last>@example.test` with `dev-seed-password`. `rina.wijaya@example.test` is employed in both DF and DF18.
- Web (erp-web #18):
  - the employee detail is a page at every width;
  - a hint under the email field explains that an existing account will be linked, and "Akun sudah ada" appears after saving;
  - reassigning reports to one of the leaving employee's own reports returns `MANAGER_CYCLE`, shown at the field. A `managerEmployeeId` filter on the list API would let the picker leave them out (follow-up).

### Follow-ups approved 2026-12-02 (built with the third batch)
- **Email lookup before saving:** `POST /api/v1/employees/email-lookup { email }` (`people.employee.manage`).
  - It answers `{ status, fullName? }`, where `status` is:
    - `new`: no account;
    - `existing_account`: an account exists, and the form shows "Akun sudah ada" with its name;
    - `already_active`: an active employment already exists in this company.
  - `fullName` is returned only for the last two. Nothing else about the person is returned, and
    never their other companies.
  - The email goes in the body, not in the URL, so it stays out of access logs.
- **`managerEmployeeId` filter** on `GET /api/v1/employees` (direct reports of one employee), so the
  reassign picker can leave out the leaving employee's own reports.
- **`accountStatus`** on the employee list and detail (`not_invited`, `invited`, `expired`, `active`),
  as defined in IAM-03, plus an `accountStatus` filter on the list.

### Open questions
- Resolved 2026-12-02: employee numbers are entered manually by HR in the MVP.
