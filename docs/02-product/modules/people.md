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

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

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

### Clarifications (2026-12-03)
- **Which companies are listed:** the same companies as `/me` `companies` (where the user can open
  the company).
  - Roles appear where the user holds a role.
  - The employment summary appears where the user has an active employment.
  - A Group Super Admin with `org.company.access_any` therefore sees every company, mostly with no role
    and no employment.
- **Riwayat** lists ended employments only in companies the user can still open, so the acceptance
  criterion "nothing about the person in companies they cannot open" holds.
- **Reading the summaries:**
  - the self context finds which companies have the user's employments;
  - each summary is then read in that company's tenant context, after the same membership check the
    tenant guard makes.
  
  No group policy and no bypass (ADR 0009).
- **Default company:**
  - `PUT /me/default-company` accepts only a company from the list above.
  - On `GET /me`, a stored default the user can no longer open is returned as `null` and cleared in
    the same request. The clear is audited as `user` · `update` with `metadata.reason =
    "default_company_unavailable"`.
- **Web:**
  - the `/` order becomes last used on this device, then the default company, then the only company,
    then the picker;
  - the company switcher gets a "Perusahaan saya" link.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #26.
  - **Response shape:** `GET /me/companies` returns `{ data: [{ company, roles, isDefault, employment,
    endedEmployments }] }`. `roles` matches `/me`, so it includes `employee`.
  - **Default company:** `defaultCompanyId` is a top-level field on the `/me` response, not inside
    `user`.
  - **Openable companies:** the set of companies a user can open now lives in one service,
    `OpenableCompanies` (org core). `/me`, My companies, the default-company check and file access all
    use it.
  - **Audit:** reading the summaries writes no daily tenant-access audit entry.
- **Web:** built in erp-web #24. Besides setting the main company, the overflow menu can also remove it
  (`companyId: null`).

### Open questions
- None.

---

## PPL-03 — Employee directory and profile

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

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

### Clarifications (2026-12-03)
- **Who sees the directory:** every member sees the public fields, through `people.directory.read`,
  which is mapped to `employee`, `company_admin` and `hr_admin`.
- **The department filter** lists the company's departments from `GET /departments`, so the implicit
  `employee` role also gets `org.department.read` (decided 2026-12-03, during the build). Department
  names and paths are already public to members in the directory.
- **The phone** is shown only when `users.show_phone_in_directory` is on (PPL-05, built first).
- **Work email** is the person's login email (`users.email`). There is no separate work email in the
  MVP.
- **Profiles of ended employees:** members with `people.employee.read` get `200` with `status: ended`,
  so links from employee records keep working. Everyone else gets `404`.
- **Field visibility:**
  - the employment fields come back only for the person themselves, a manager above them (walked up to
    10 levels) or a holder of `people.employee.read`;
  - otherwise `employment` is `null`.
  
  The rule is one function with unit tests.
- **`GET /me/team`:**
  - it runs in the active company (tenant guard) and returns the directory card plus `isDirect`;
  - because the caller manages these people, it also returns `employmentType` and `contractEndDate`;
  - for a caller with no employment or no reports, it returns an empty list, not an error.
- **Search** uses `ILIKE` on the full name, the primary position title and the department name, with
  cursor pagination by name, then ID. The person fields come from a read-only display join on `users`
  (ADR 0010).
- **Web navigation:**
  - "Direktori" and "Tim saya" go in More on mobile and in the sidebar on wider screens. The bottom tab
    bar stays as it is.
  - "Tim saya" is shown to members with an active employment and has an empty state for people with no
    reports.
- **Photos:** cards and profiles use `avatarUrl` (PPL-05) and fall back to initials.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #28. erp-api #29 gives the implicit `employee` role `org.department.read`
  for the department filter.
  - **The visibility rule** is the pure function in `src/people/directory/visibility.ts`. The manager
    chain is a recursive CTE limited to 10 levels.
  - **Permission for my team:** `GET /me/team` is guarded by `people.directory.read`, not session-only.
  - **Hidden fields:** a hidden phone is an absent key, and hidden employment fields come back as
    `employment: null`.
  - **Seed:** the DF seed already had a three-level chain (Andi → Siti → Budi, with Dewi under Andi), so
    it did not change.
- **Web:** built in erp-web #26, with the navigation rule in erp-web #27.
  - **Filters:** the department and location filters show only when their options can be read.
  - **Approvals tab:** it no longer shows for every employee, because the implicit `employee` role no
    longer counts for it.
  - **Company switching:** `/me/employment` and `/me/team` are cleared on a switch.
  - **Administration menu:** its entries need an admin role or a manage permission.
    - Employees see "Lokasi kerja" read-only, after "Direktori" and "Tim saya".
    - The rule is in [responsive-layout](../../03-design/responsive-layout.md).

### Open questions
- Resolved 2026-12-03: the phone is hidden in the directory until the person turns it on (PPL-05).
- Resolved 2026-12-03: every member sees the directory's public fields.

---

## PPL-04 — Bulk employee import

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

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
- The libraries are `read-excel-file` and `write-excel-file` for XLSX and `csv-parse` for CSV, with an
  in-house ZIP guard ([ADR 0011](../../adr/0011-spreadsheet-import-libraries.md)).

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

### Clarifications (2026-12-03)
- **The spreadsheet library:**
  - the API agent compares maintained options and picks one;
  - the lead records the choice in [ADR 0011](../../adr/0011-spreadsheet-import-libraries.md) before
    the PR merges;
  - SheetJS from its own CDN is out, because it is not published on npm.
  
  The parser must limit the unpacked size of an XLSX file (it is a ZIP), so a small file cannot expand
  without bound.
- **The `import` file purpose:**
  - scope `company`;
  - types XLSX (`application/vnd.openxmlformats-officedocument.spreadsheetml.sheet`) and CSV (`text/csv`),
    at most 5 MB;
  - uploading needs `people.employee.manage` in the company.
  
  The content check:
  - an XLSX must start with the ZIP signature, and the parser rejects any ZIP that is not a workbook;
  - a CSV must be UTF-8 (a BOM is allowed) with no NUL bytes.
- **Headers** match the column keys without regard to case, spaces or underscores. Unknown columns are
  ignored. Missing required columns fail the whole file with `IMPORT_MISSING_COLUMNS`, which lists them.
- **Row errors** are `{ field, code }` pairs. The web translates each code, so the API sends no
  Indonesian text.
- **Template:**
  - the XLSX template has a second sheet, "Petunjuk", listing the company's active department, position
    and location codes and the accepted enum labels;
  - the CSV template has the header and the example row only.
- **Progress:** `employee_imports` gets `processed_rows`. The web polls the import about every 2 seconds
  while it is `validating` or `importing`.
- **One import at a time:**
  - a new upload while another import is `validating` or `importing` returns `409 IMPORT_IN_PROGRESS`;
  - a new upload while one is `validated` (not yet confirmed) cancels the older one.
- **Commit:**
  - each row is created in its own transaction with the PPL-01 rules checked again, so a row that became
    invalid since the preview is `skipped` with its error and the rest still import;
  - managers that refer to rows in the file are set in a second pass;
  - a cycle among in-file managers is a validation error.
- **Existing accounts:** rows for an existing account link to it, as in PPL-01. The file's name and
  phone are ignored for those rows, and the preview counts them as "akun terhubung".
- **Invitations:** "Kirim undangan ke akun baru" invites the accounts created by this import that have
  no password, through the IAM-03 invitation service, after all rows are processed.
- **Error report:**
  - a UTF-8 CSV with a BOM, so Excel opens it correctly;
  - it has the original columns plus `kesalahan`.
  
  A cell that starts with `=`, `@`, a tab or a carriage return, or with `+` or `-` not followed by a
  digit, is prefixed with `'`, so a spreadsheet cannot run it as a formula.
- **Cleanup:** the daily job deletes imports and their rows older than 30 days and soft-deletes their
  files.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #30 with the libraries from
  [ADR 0011](../../adr/0011-spreadsheet-import-libraries.md).
- **Queue:** `people-imports`.
  - The commit job runs as the HR user who confirmed. That user is `created_by` and the audit actor,
    with `metadata.importId` on each entry.
  - The jobs retry when they run before the request that queued them has committed.
- **Beyond the spec:**
  - extra columns for the format, headers, per-status counts, the error code and detail, and the
    confirmation;
  - `linked_account` on rows;
  - `GET /employee-imports` (a list);
  - semicolon-separated CSV files;
  - Excel serial dates, and numeric phones that lost their leading zero are repaired;
  - the audit actions `validate`, `complete`, `fail` and `purge`.
- **Example files:** `erp-api/test/fixtures/employee-import/contoh-impor.xlsx` and `.csv`.
- **Template example row:** it is imported if HR leaves it in, so the "Petunjuk" sheet tells HR to
  delete it.
- **Follow-ups in erp-api #31:**
  - **Error report text:** the `kesalahan` column is readable text in the downloader's language
    (`users.locale`), for example `Kode departemen: Tidak ada departemen dengan kode ini.`
    - It comes from typed `id` and `en` dictionaries, and a test fails on a missing translation.
    - The rows endpoint stays codes-only.
  - **Stalled imports:** an import that is `validating` or `importing` with no progress for 30 minutes is
    marked `failed` with `IMPORT_STALLED` when it is read or when a new import starts. The failure is
    audited, with the system as actor.
  - **Seed:** Siti Rahayu (DF) shows her phone in the directory, as a local example for PPL-03.
- **Web:** built in erp-web #28.
  - **Entry point:** a new overflow menu on the employee list.
  - **File type:** it comes from the file extension when the browser reports something else.
  - **Downloads:** a new `apiDownload` helper handles them, so binary templates are not read as text.
  - **Full-stack run** with the real worker: the sample file with one bad row validated and imported
    (3 created, 2 skipped, 3 invitations sent), and the error report downloaded.

### Open questions
- Resolved 2026-12-03: the import only adds new employees and never updates existing ones in the MVP.

---

## PPL-05 — My profile and account settings

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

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

### Clarifications (2026-12-03)
- **`PATCH /me` returns the same `user` object as `GET /me`.** It gains:
  - `phone`;
  - `avatarUrl`, a presigned GET valid for 5 minutes (the web refetches on an image error, as with
    logos);
  - `showPhoneInDirectory`.
  
  Today `avatarUrl` is always `null`.
- **Photo rules:**
  - `avatarFileId` must be a completed `avatar` upload made by the same user and not used yet; other
    files fail with the codes PLT-02 uses for logos;
  - `avatarFileId: null` removes the photo;
  - a replaced or removed photo is soft-deleted.
- **Clearing the phone:** `phone: null` clears it. The name and phone follow the PPL-01 validation and
  normalization.
- **Where the photo shows:** `avatarUrl` is added to the employee list and detail (PPL-01) and to the
  directory (PPL-03). Signing a URL is local work, so this costs no extra request to storage.
- **Language:** after sign-in the language comes from `users.locale`, and the web saves a change through
  `PATCH /me`. The device setting is used only on public pages.
- **Account pages:**
  - `/account` is the account hub;
  - `/account/password` (IAM-02) already exists;
  - IAM-04 adds `/account/sessions`, and PPL-02 adds `/account/companies`.
  
  On desktop all of them share one settings layout with a section menu.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #25.
  - **The user object:** the `/me` user is a new `MeUser` component, which is `UserSummary` plus `phone`
    and `showPhoneInDirectory`. Login and activation still return `UserSummary`, now with a real
    `avatarUrl`.
  - **Photo errors:** an unusable `avatarFileId` returns `422 FILE_NOT_FOUND`, the code logos use.
  - **Audit:** a patch that changes nothing writes no audit entry.
  - **Shared rules:** the name and phone rules moved to `src/iam/users/person-data.ts`, and the people
    module imports them.
  - **Employee records** now carry `person.avatarUrl` on the list and detail.
- **Web:** built in erp-web #23.
  - **Photo:** it is saved as soon as it is uploaded. Save covers only the other fields.
  - **Theme and language** moved from More to "Akun saya".
  - **Page names:** the company profile page is now titled "Profil perusahaan", so that two pages are
    not both called "Perusahaan saya".

### Change (2026-12-09): light by default, and a quick dark mode switch
Owner decision, 2026-12-09: every device starts in the light theme, and the dark theme applies only
after the person picks it. The owner also asked for a theme toggle that is easy to reach.

- **Default.** A device with no saved choice shows **Terang**, even when the operating system is dark.
  "Sistem" stays as a choice in "Akun saya", but it is no longer the default. A choice already saved on
  a device ("Terang", "Gelap" or "Sistem") is kept.
- **Quick switch.** The user menu (the avatar menu, at every screen size) gains **"Mode gelap"**, a
  checkbox menu item:
  - it is on when the theme shown now is dark, including "Sistem" on a dark system;
  - turning it on saves "Gelap", and turning it off saves "Terang";
  - the menu stays open, so the person sees the change.
- **Public pages** (sign-in, activation, password reset) have no switch. They use the choice saved on
  the device.
- **No flash.** `theme-init.js` applies the same default before the first paint. `index.html` ships one
  light `theme-color` meta, which the script updates.
- **Guides.** The Bantuan articles "Mengenal BILO" and "Akun saya" mention "Mode gelap".

#### Acceptance criteria
- [ ] Given a device with no saved choice and a dark system, when any page opens, then it shows the
      light theme.
- [ ] Given "Mode gelap" turned on in the user menu, then the dark theme applies at once, "Gelap" is saved
      on the device, and "Akun saya" shows "Gelap" selected. After a reload the page is dark with no
      flash.
- [ ] Given "Mode gelap" turned off, then the light theme applies and "Terang" is saved.
- [ ] Given "Sistem" chosen in "Akun saya", then the theme follows the system live, and "Mode gelap"
      shows the theme on screen.

#### Tests
- Unit: the default is light without a saved choice, and the init script follows the same rules; the
  user menu item toggles and saves the choice.
- E2E: a dark system shows the light theme by default; "Mode gelap" switches and persists across a
  reload. The dark-theme axe and responsive checks set the saved choice instead of emulating a dark
  system.

#### Implementation notes (2026-12-09)
- **Web:** built in erp-web #67.
  - `defaultThemePreference` is `light` in `src/app/theme/theme.ts`; `public/theme-init.js` falls back
    to light in the same way.
  - "Mode gelap" is a `DropdownMenuCheckboxItem` between the account pages and "Bantuan". It shows a
    check mark when on.
  - The route-wide axe spec now asserts the theme of each pass, so a dark pass cannot silently run on
    the light theme.
- **API:** no change. The choice stays on the device.

### Change (2026-12-09): language, theme and profile in the content header
Owner decision, 2026-12-09: the language and theme switches sit at the top, next to the bell, and the
profile shows the name with the role under it.

- **Order** of the content header's end, from 768 px: language, theme, bell, then the profile.
- **Language** ("Bahasa: ID"): a menu with "Bahasa Indonesia" and "English".
  - Signed in, a pick saves the account's language (`PATCH /me` `{ locale }`, as "Akun saya" does, so
    it is audited). It applies at once, and to the emails sent to the person.
  - Without a session (the not-found page of a visitor), it is this device's choice, as on the public
    pages.
  - A failed save leaves the language as it was and shows the error as a toast.
- **Theme**: one icon button between light and dark, saved on the device. Its icon and label name what
  a tap does: a moon with "Ganti ke mode gelap", or a sun with "Ganti ke mode terang". "Mode gelap" in
  the user menu and the three choices in "Akun saya" stay.
- **Profile**: the avatar, the full name (14 px) and, under it, the roles in a smaller, muted line
  (12 px), at most 240 px wide. Long text ends in "…". The roles shown are:
  - in a company, the person's roles there ("Admin HR · Karyawan");
  - in the group area, the group roles ("Super Admin Grup");
  - elsewhere (Akun saya, the notification list, Bantuan), the roles in the company `/` opens.

  A Group Super Admin with no role in the company shows the group roles. The accessible name is "Menu
  akun: <name>, <roles>".
- **Phones** have no room in the top app bar. The quick theme switch stays in the user menu, and the
  language joined it later the same day (see the next change).
- **Guides.** "Mengenal BILO" and "Akun saya" mention the buttons at the top.

#### Acceptance criteria
- [ ] Given a signed-in page from 768 px, then the content header ends with the language button, the
      theme button, the bell and the profile, in that order.
- [ ] Given I pick "English" in the language menu, then `PATCH /me` saves `locale: "en"` and the app
      switches to English at once.
- [ ] Given I tap the theme button, then the theme switches, the choice is saved on the device, and the
      button's icon and label change.
- [ ] Given a long name or long roles, then the profile stays within 240 px and the text ends in "…",
      with no horizontal scroll.

#### Tests
- Unit: the order of the header controls; the language pick saves `PATCH /me` and applies; the theme
  button switches and saves; the roles of the current company, another company and the group area.
- E2E: the theme and language switches from the header at 768 and 1280 px; a long name is cut with
  "…" within 240 px and no overflow; the name and roles show in the sticky header test.

#### Implementation notes (2026-12-09)
- **Web:** built in erp-web #72. `LanguageMenu` (`src/modules/people/account/language-menu.tsx`),
  `ThemeToggleButton` (`src/app/theme/`), and the `header` variant of `UserMenu` with
  `contextRoles()`.
- **API:** no change.

### Change (2026-12-09): the user menu fits each width, and notification settings get their own name
Owner decisions, 2026-12-09: on phones the language is in the user menu, like "Mode gelap"; where the
language and theme buttons sit in the header, the user menu leaves them out; and the two "Notifikasi"
entries (the list and its settings) must not share a name.

- **Phones** (the user menu at the end of the top app bar): after the account pages come "Mode
  gelap" and then **"Bahasa"**, with "Bahasa Indonesia" and "English" as radio items, each named in its
  own language. A pick saves the account's language (`PATCH /me`, as the header's language button
  does), applies at once and keeps the menu open, so the person sees the change.
- **From 768 px** (the user menu at the end of the content header): no "Mode gelap" and no language,
  because the buttons beside it do both.
- **Notification settings** (`/account/notifications`, PLT-04) are now **"Pengaturan notifikasi"**
  ("Notification settings") in the user menu, Lainnya, the "Akun saya" section menu and hub, and the
  page title. **"Notifikasi"** is only the list the bell opens. The list page links to "Pengaturan
  notifikasi", and the notification emails' footer names it ("Akun saya → Pengaturan notifikasi").
- **Guides.** "Mengenal BILO", "Akun saya", "Notifikasi" and "Pasang aplikasi" follow.

#### Acceptance criteria
- [ ] Given a phone, when I open the user menu, then it shows "Mode gelap" and "Bahasa" with the
      current language checked.
- [ ] Given I pick "English" there, then `PATCH /me` saves `locale: "en"`, the app switches to English
      and the menu stays open.
- [ ] Given 768 px or wider, when I open the user menu, then it shows neither "Mode gelap" nor the
      languages.
- [ ] Given any width, then the user menu, Lainnya and "Akun saya" name the settings "Pengaturan
      notifikasi", and its page title matches; the bell and the list keep "Notifikasi".
- [ ] Given the notifications page, when I tap "Pengaturan notifikasi", then the settings open.

#### Tests
- Unit: the phone menu's language pick saves and keeps the menu open; the header's menu has no theme
  or language items; the menu names "Pengaturan notifikasi".
- E2E: the phone menu switches the language; the header's menu leaves out both, at 768 and 1280 px;
  the list links to the settings; the responsive and axe checks of `/account/notifications` use the new
  heading.

#### Implementation notes (2026-12-09)
- **Web:** built in erp-web #74. `useLanguageChoice()` and `LanguageRadioItems` are shared by
  `LanguageMenu` and the phone's `UserMenu`.
- **API:** erp-api #68 changes the email footer only.

### Open questions
- None.

