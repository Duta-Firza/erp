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
- Built in erp-api #21 (lookup and filter) and #22 (account status). An ended employment in this
  company counts as `existing_account` in the lookup.
- Web in erp-web #20 and #21:
  - the lookup runs 500 ms after typing stops, or on blur, and aborts stale requests;
  - `existing_account` disables the name and phone fields;
  - the reassign picker leaves out the leaving employee's own reports;
  - on mobile cards the employment badge shows only when the employment has ended or is ending;
  - the desktop table merges position and department into one column to fit the account status.

### Open questions
- Resolved 2026-12-02: employee numbers are entered manually by HR in the MVP.

---

## PPL-02 — Multi-company person

**Status:** spec · **Owner approval:** pending · **Approved on:** —

PPL-01 and ORG-03 already give one login with employments in several companies and a company switcher.
This feature adds the person's own overview of those companies and a default company.

### User stories
- As a person who works for two group companies, I want one page that lists my companies with my
  position and status in each, so that I know where I belong.
- As that person, I want to choose my main company, so that a new device opens it first.

### Acceptance criteria
- [ ] Given a signed-in user, when they open "Perusahaan saya", then they see every company they can
      open, each with its logo or initials, display name, code, and either their employment summary
      (employee number, primary position, department, join date, status) or, for role-only members,
      their role names.
- [ ] Given an employment that ended, then it is shown in a collapsed "Riwayat" section with its end
      date, for as long as the user can still see it (self policy). Ended employments never make the
      company openable again.
- [ ] Given "Jadikan perusahaan utama", then `users.default_company_id` is set, and `/` opens that
      company on a device that has no last-used company (ORG-03 order: last used on this device, then
      the default company, then the only company, then the picker).
- [ ] Given a default company the user can no longer open, then it is ignored and cleared on the next
      `/me`.
- [ ] The page lists nothing about the person in companies they cannot open.

### Business rules and edge cases
- The employment summary is read **per company in that company's tenant context**, one transaction per
  company the user is a member of. The self context alone cannot read department or position names,
  which only have the tenant policy. There are few companies per person, so this stays cheap.
- Person data (name, phone, photo, language) stays on `users` and is the same everywhere (PPL-05).
- Clocking in when employed by two companies is decided in ATT-04 (the active company is the default).

### Data model
- `users.default_company_id` (`uuid` null, references `companies(id)`). The column refers to a company
  but carries no tenant data, so the table stays group-scoped.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View own companies, set the default | authenticated | self |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/companies` | `[{ company: { id, code, displayName, brandColor, logoUrl }, roles[], employment \| null, endedEmployments[] }]` |
| PUT | `/api/v1/me/default-company` | `{ companyId \| null }` → `204`. `422` `COMPANY_NOT_AVAILABLE` if the user cannot open it |
| GET | `/api/v1/me` | Adds `defaultCompanyId` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Perusahaan saya (`/account/companies`, from More, the user menu and the switcher) | Cards per company with a "Utama" badge, "Buka" and an overflow action "Jadikan perusahaan utama"; "Riwayat" collapsed below | Same, two columns | Settings layout with cards |

### Notifications and jobs
- None.

### Audit
- `user` · `update` for the default company (field `defaultCompanyId`).

### Tests
- Unit: the `/` resolution order with a default company.
- Integration: the per-company summary only for companies the user belongs to; a default company the
  user lost is ignored and cleared.
- E2E: Rina Wijaya (DF and DF18) sees both companies, sets DF18 as default, and a fresh browser opens
  DF18; responsive checks.

### Open questions
- None.

---

## PPL-03 — Employee directory and profile

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As an employee, I want to find a colleague by name, position or department, so that I know who to
  contact.
- As a manager, I want to see my team and their employment details, so that I can lead them.
- As an employee, I want to see a colleague's profile with their position, department and manager, so
  that I understand the organization.

### Acceptance criteria
- [ ] Given a member of a company, when they open "Direktori", then they see active employees of that
      company only, searchable by name, position and department, filterable by department and work
      location, as cards on mobile and a table on desktop.
- [ ] Given a profile, then every member sees the **public fields**: photo, full name, primary and
      concurrent positions, department (with its path), manager, direct reports, work location and work
      email. The phone is shown only if the person allowed it (PPL-05).
- [ ] Given the viewer is the person, their manager (direct or indirect), or holds
      `people.employee.read`, then the profile also shows the **employment fields**: employee number,
      employment type, work arrangement, join date and contract end date.
- [ ] Given a manager, when they open "Tim saya", then they see their direct reports, with a toggle to
      include indirect reports.
- [ ] Given an ended employee or a role-only member (no employment), then they are not in the directory,
      and their profile URL returns `404` for members without `people.employee.read`.
- [ ] Given the API, then hidden fields are absent from the response, not just hidden in the UI.

### Business rules and edge cases
- The team scope comes from `manager_employee_id`, walked with a recursive query (at most 10 levels),
  inside the tenant context.
- Members include role-only members such as an external Company Admin. They can browse the directory
  but are not listed in it.
- Search is case-insensitive on name, position title and department name. A trigram index is added only
  if the seed scale shows a need.
- The directory is per company. Colleagues in other group companies are not shown.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Browse the directory, view public profiles | `people.directory.read` (new) | company |
| View employment fields | `people.employee.read`, or self, or manager | company / team / self |
| View own team | authenticated member with reports | team |

Role mapping: the implicit `employee` role, `company_admin` and `hr_admin` get `people.directory.read`.

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/directory` | `?query=&departmentId=&workLocationId=&limit=&cursor=` → public cards |
| GET | `/api/v1/directory/{employeeId}` | Profile, with employment fields only when allowed (`employment` is `null` otherwise) |
| GET | `/api/v1/me/team` | `?include=direct\|all` → the caller's reports in the active company |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Direktori (`/$company/directory`, a bottom-tab or More entry) | Search bar, filter sheet, card list (avatar, name, position, department) | List/detail split | Table with a side profile panel |
| Profile (`/$company/directory/$employeeId`) | Full-screen: header with photo and name, contact actions (mail, phone if shown), sections Jabatan, Atasan & tim, Kepegawaian (when allowed) | Split | Side panel or page |
| Tim saya (`/$company/team`) | Card list with a "Termasuk tidak langsung" toggle | Same | Table |

### Notifications and jobs
- None.

### Audit
- None (read-only).

### Tests
- Unit: the field-visibility rule (self, manager chain, HR, others).
- Integration: the recursive team query, including cycles that cannot exist and the depth limit; tenant
  isolation; ended employees left out.
- HTTP: an employee sees no employment fields of a peer; the manager does; HR does.
- E2E: an employee searches and opens a colleague; a manager opens "Tim saya"; responsive checks.

### Open questions
- Should the phone number be visible in the directory by default? Default: hidden until the person
  turns it on (PPL-05).
- Should employees see the directory at all, or only HR and managers? Default: every member sees the
  public fields.

---

## PPL-04 — Bulk employee import

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As an HR Admin starting with the ERP, I want to import all our employees from a spreadsheet, so that I
  don't type them one by one.
- As an HR Admin, I want to see every problem before anything is saved, so that I can fix the file and
  try again.

### Acceptance criteria
- [ ] Given HR, when they download the template, then they get an XLSX file (and a CSV variant) with the
      columns below, a header row in Indonesian, and an example row.
- [ ] Given an uploaded XLSX or CSV file (at most 5 MB and 1,000 rows), then the API validates every row
      in a background job and shows a preview: counts of valid, invalid and linked-account rows, and each
      row's errors in Indonesian.
- [ ] Given validation, then each row gets the same checks as PPL-01 (email, employee number unique in
      the company and in the file, codes that exist and are not archived, manager, dates, contract end),
      and the email lookup tells "new account" from "existing account".
- [ ] Given a manager column that refers to another row in the same file, then it is resolved after all
      rows are created.
- [ ] Given HR confirms, then only valid rows are imported in a background job, each employee is
      created and audited as in PPL-01, and the result shows created and skipped counts with an error
      report to download (the original columns plus an error column).
- [ ] Given "Kirim undangan ke akun baru" is ticked, then invitations are sent (IAM-03) to new accounts
      after the import.
- [ ] Given a file with errors only, then confirm is disabled.

### Business rules and edge cases
- **Columns:** `email`, `nama_lengkap`, `telepon`, `nomor_pegawai`, `jenis_kepegawaian`, `pengaturan_kerja`,
  `kode_departemen`, `kode_jabatan` (primary), `nomor_pegawai_atasan`, `kode_lokasi`, `tanggal_bergabung`,
  `tanggal_akhir_kontrak`. Enum values accept the Indonesian labels and the API codes.
- Dates accept `YYYY-MM-DD`, `DD/MM/YYYY` and real spreadsheet date cells. Phones follow PPL-01
  (`08…` becomes `+628…`).
- Rows whose email already has an active employment in this company are invalid (`already_active`).
  Updating existing employees by import is out of scope.
- The file is stored with PLT-02 under a new purpose `import` (XLSX or CSV, at most 5 MB). Import
  records and files are deleted after 30 days.
- A company runs at most one import at a time.
- The spreadsheet library is chosen in an ADR during implementation (candidates:
  `read-excel-file`/`write-excel-file`, `exceljs`), with CSV parsed by a maintained CSV parser.

### Data model
- `employee_imports` (tenant-scoped, forced RLS): `id`, `company_id`, `file_id`, `status` (`validating`,
  `validated`, `importing`, `completed`, `failed`, `cancelled`), `total_rows`, `valid_rows`,
  `created_rows`, `send_invitations`, `created_by`, timestamps.
- `employee_import_rows` (tenant-scoped, forced RLS): `id`, `company_id`, `import_id`, `row_no`, `data`
  (`jsonb`), `errors` (`jsonb`), `status` (`valid`, `invalid`, `created`, `skipped`), `employee_id` null.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Download the template, upload, preview, confirm, cancel | `people.employee.manage` | company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/employee-imports/template?format=xlsx\|csv` | The template file |
| POST | `/api/v1/employee-imports` | `{ fileId }` → starts validation → `{ id, status }` |
| GET | `/api/v1/employee-imports/{id}` | Status and counts |
| GET | `/api/v1/employee-imports/{id}/rows` | `?status=&limit=&cursor=` |
| POST | `/api/v1/employee-imports/{id}/confirm` | `{ sendInvitations }` → starts the import |
| POST | `/api/v1/employee-imports/{id}/cancel` | Cancel before confirming |
| GET | `/api/v1/employee-imports/{id}/error-report` | CSV of invalid and skipped rows with errors |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Import (`/$company/people/import`, from the employee list's overflow menu) | Steps: 1 template and upload, 2 preview (summary chips, cards per row with errors, filter "Hanya yang bermasalah"), 3 confirm sheet with the invitation option, 4 result | Same | Steps with a table preview |

### Notifications and jobs
- BullMQ jobs `people.import.validate` and `people.import.commit` (tenant context, progress reported).
- Daily cleanup of imports older than 30 days.

### Audit
- `employee_import` · `create`, `confirm`, `cancel`. Each employee and user is audited as in PPL-01, with
  the import ID in `metadata`.

### Tests
- Unit: column mapping, date and enum parsing, in-file duplicates, manager references within the file.
- Integration: validate and commit against seeded structure; a partial import with an error report;
  tenant isolation for both tables; one import at a time.
- HTTP: permission matrix; file limits.
- E2E: upload a sample file with one bad row, see the error, import the rest; responsive checks.

### Open questions
- Should the import also update existing employees (matched by employee number)? Default: no in the MVP.

---

## PPL-05 — My profile and account settings

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As a user, I want to set my photo, phone and language, so that my profile is right in every company.
- As a user, I want one account page that links my password, devices and companies, so that I can find
  my settings.

### Acceptance criteria
- [ ] Given a signed-in user, when they open "Akun saya", then they see their photo, name, email
      (read-only, with "Hubungi admin untuk mengubah email"), phone, language and the directory phone
      setting, plus links to password (IAM-02), devices (IAM-04) and companies (PPL-02).
- [ ] Given a new photo (PNG, JPEG or WebP, at most 2 MB, PLT-02 `avatar`), then it replaces the old
      one, which is soft-deleted, and the photo shows in the shell, the directory and employee records in
      every company.
- [ ] Given a change of full name or phone, then it is saved on `users`, audited, and shown in every
      company. Phones are normalized as in PPL-01.
- [ ] Given a change of language, then `users.locale` is updated, the UI switches right away, and later
      emails use it.
- [ ] Given "Tampilkan nomor telepon di direktori", then the directory (PPL-03) shows the phone only
      when it is on.
- [ ] Given the theme choice (system, light, dark), then it is stored on the device only.
- [ ] The page works at 360 px with a sticky Save for the form fields.

### Business rules and edge cases
- Once the person has signed in, HR can no longer edit their name and phone (PPL-01), so this page is
  where they change them.
- Email changes are out of scope; a Group Super Admin handles them later.
- Removing the photo returns to initials.

### Data model
- `users.show_phone_in_directory` (`boolean`, default `false`).

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View and edit own profile | authenticated | self |

### API
| Method | Path | Purpose |
|---|---|---|
| PATCH | `/api/v1/me` | `{ fullName?, phone?, locale?, avatarFileId?, showPhoneInDirectory? }` → the updated user |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Akun saya (`/account`, from More and the user menu) | Full-screen: photo with "Ganti foto", fields, language select, the directory toggle, then list links (Kata sandi, Perangkat & sesi, Perusahaan saya, Tema); sticky Save | Same | Settings layout with a left section menu |

### Notifications and jobs
- None.

### Audit
- `user` · `update` (diff of name, phone, locale, photo, directory setting), actor the user.

### Tests
- Unit: phone normalization; the patch schema.
- Integration: an update is visible from two companies; the avatar replaces and soft-deletes the old
  file.
- E2E: change the photo, name and language and see them in the shell; responsive checks.

### Open questions
- None.
