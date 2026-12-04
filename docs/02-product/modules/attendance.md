# Attendance

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

The attendance module lets employees, including remote and field staff, clock in and out with GPS from
their phones. Managers and HR see the results. It owns:
- holidays;
- work schedules;
- the per-company attendance policy;
- clock events;
- the daily attendance status computed from them;
- the views and reports built on that status.

- **Users:**
  - **Employees** clock in and out and see their own attendance.
  - **Managers** see their team, using the manager tree from PPL-01.
  - **HR Admins and Company Admins** set holidays, schedules and the policy, and read reports.
  - **The Group Super Admin** keeps the national holiday calendar.
- **Relations:**
  - Clock events belong to an **employee record** (PPL-01) in one company. Role-only members cannot
    clock in.
  - Clock events are matched to the company's **work locations** (ORG-04).
  - The default schedule follows the **company work week** (ORG-07).
  - **Leave** (Phase 3) marks days "on leave" (ATT-13). **Corrections** go through the approval engine
    (ATT-12).
- **Privacy:**
  - Location is captured only at clock events. There is no tracking in between
    ([security](../../04-engineering/security.md)).
  - Employees accept a consent notice before their first clock-in.
  - Coordinates are anonymized after the company's retention period (ATT-03, ATT-04).
- Every mutation is audited (PLT-01). Tenant tables use the tenant context
  ([ADR 0009](../../adr/0009-rls-session-contexts.md)).

**Terms used in every feature:**
- **Attendance timezone.** It is the timezone of the employee's assigned work location
  (`employees.work_location_id`). Without a location, it is the company's default timezone.
- **Attendance day.** It is the local date, in the attendance timezone, of the clock-in that opens it.
  - The clock-out that closes a clock-in belongs to the same day, even after midnight (ATT-04).
  - Holidays and schedules are looked up by that date.
- **Expected to work.** The employee is expected to work on a day when all three hold:
  - the schedule (ATT-02) makes it a working day;
  - it is not an observed holiday (ATT-01);
  - the employee has an active employment on that date (and, from Phase 3, is not on leave).

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md).
- Tenant tables have `company_id`, forced RLS with `tenant_isolation`, and composite `(company_id, id)`
  foreign keys inside the company.
- `holidays` is a **mixed** table, like `files`:
  - company rows use `tenant_isolation`;
  - group rows (`company_id IS NULL`) use `shared_read`;
  - group writes use `tenant_or_group_insert` and the group context.

**`holidays`** (ATT-01)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid`, `uuid` null | Null for the group calendar (national holidays and collective leave) |
| `date` | `date` | One row per date. A range in the UI creates one row per day |
| `name` | `text` | 2–100 chars |
| `type` | `text` | `national`, `collective_leave` (group rows only) or `company` (company rows only) |
| `archived_at` | `timestamptz` null | Archived holidays are ignored everywhere |
| timestamps, actors | | |

A partial unique index on `(coalesce(company_id, nil uuid), date, lower(name))` covers non-archived
rows.

**`holiday_exclusions`** (ATT-01, tenant): `company_id`, `holiday_id` (a group holiday), `reason` (text,
optional), actors. If a row exists, the company works on that group holiday. Unique on
`(company_id, holiday_id)`.

**`work_schedules`** (ATT-02, tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `code`, `name` | `text` | Code 1–20 chars, unique per company. Name 2–80 chars |
| `type` | `text` | `fixed` or `flexible` |
| `days` | `jsonb` | Seven entries keyed by ISO weekday `1`–`7`, each described below |
| `break_minutes` | `int` | 0–240. Deducted from worked minutes (ATT-07) |
| `late_grace_minutes` | `int` | 0–120. Fixed: lateness starts after start + grace. Flexible: after the latest start + grace |
| `early_out_grace_minutes` | `int` | 0–120. Fixed schedules only |
| `is_default` | `boolean` | Exactly one per company (partial unique index) |
| `archived_at` | `timestamptz` null | |
| timestamps, actors | | |

Each `days` entry looks like this:
- **fixed:** `{ working, start: "HH:mm", end: "HH:mm" }`, with `end` after `start`;
- **flexible:** `{ working, requiredMinutes, latestStart: "HH:mm" | null }`.

**`employee_schedules`** (ATT-02, tenant): `employee_id`, `schedule_id`, `effective_from` (date),
`effective_to` (date null), actors.
- An employee's assignments never overlap. An exclusion constraint on the date range enforces it, which
  needs the `btree_gist` extension.
- Without an assignment covering a date, the company's default schedule applies.

**`attendance_policies`** (ATT-03, tenant): one row per company. The columns and defaults are in ATT-03.

**`attendance_consents`** (ATT-04, tenant): `employee_id`, `version` (int), `accepted_at`. Unique on
`(company_id, employee_id, version)`.

**`attendance_events`** (ATT-04, tenant, append-only)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id` | `uuid` | |
| `kind` | `text` | `in` or `out` |
| `occurred_at` | `timestamptz` | Server time for online events (authoritative) |
| `device_time` | `timestamptz` null | What the device reported, for reference |
| `local_date` | `date` | The attendance day the event belongs to (see the terms above) |
| `timezone` | `text` | The attendance timezone used |
| `latitude`, `longitude`, `accuracy_m` | `numeric`, `numeric`, `int` null | Null when there was no location, or after anonymization |
| `nearest_location_id` | `uuid` null | Nearest active work location at the time |
| `distance_m` | `int` null | Distance to it |
| `within_location` | `boolean` null | `distance_m <= radius_m` |
| `flags` | `text[]` | `outside_location`, `low_accuracy`, `no_location`; `offline` (ATT-06); `manual` (ATT-11) |
| `source` | `text` | `online`; `offline` (ATT-06); `hr` (ATT-11); `native` later |
| `note` | `text` null | At most 500 chars |
| `device` | `jsonb` | `{ label, kind }` from the IAM-04 user-agent parser. No fingerprinting |
| `address`, `address_resolved_at` | `text`, `timestamptz` null | Filled by ATT-05 |
| `idempotency_key`, `request_hash` | `text`, `bytea` | Unique on `(company_id, employee_id, idempotency_key)` |
| `anonymized_at` | `timestamptz` null | Set by the retention job |
| `created_by`, `created_at` | | |

`erp_app` has no `DELETE` on `attendance_events`. `UPDATE` is granted only on the columns that
anonymization and geocoding change, so a clock event cannot be rewritten. Those columns are
`latitude`, `longitude`, `accuracy_m`, `distance_m`, `device`, `address`, `address_resolved_at` and
`anonymized_at`. Corrections come as new records (ATT-12).

Indexes:
- `(company_id, employee_id, occurred_at)`;
- `(company_id, local_date)`.

**`geocode_cache`** (ATT-05, tenant)
- Columns:
  - `company_id`;
  - `lat_key` and `lng_key`: `numeric(7,4)`, the coordinates rounded to 4 decimals, about 11 m;
  - `address`, `provider`, `resolved_at`.
- Unique on `(company_id, lat_key, lng_key)`.
- Rows older than 90 days are deleted.
- The cache is per company, so one company's places never show up in another's.

**`attendance_days`** (ATT-07, tenant, derived)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id` | `uuid` | |
| `local_date` | `date` | Unique on `(company_id, employee_id, local_date)` |
| `timezone` | `text` | The attendance timezone of that day |
| `expected` | `boolean` | Expected to work (see the terms above) |
| `schedule_id` | `uuid` null | The schedule in force |
| `schedule_snapshot` | `jsonb` null | The schedule type, the day's entry, the break and the grace periods, copied when the row is first computed |
| `holiday_id` | `uuid` null | The observed holiday of that date |
| `status` | `text` | `pending`, `open`, `present`, `incomplete`, `absent`, `holiday`, `day_off`, and `on_leave` (ATT-13) |
| `first_in_at`, `last_out_at` | `timestamptz` null | |
| `presence_minutes`, `worked_minutes` | `int` | Closed in/out pairs only |
| `late_minutes`, `early_out_minutes`, `short_minutes` | `int` | 0 when not applicable |
| `event_count` | `int` | |
| `flags` | `text[]` | The union of the day's event flags |
| `clock_out_reminded_at` | `timestamptz` null | Set when the missing clock-out reminder is sent (ATT-11) |
| `computed_at` | `timestamptz` | |

- Index: `(company_id, local_date, status)`.
- Rows are derived data. Recomputation replaces them, and removes rows for dates outside the
  employment.
- **Retention:** `attendance_days` keeps no coordinates and is kept without limit.

`attendance_policies` gains `attendance_start_date` (ATT-07).

---

## ATT-01 — Holiday calendar

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As the Group Super Admin, I want to keep one calendar of national holidays and collective leave
  (cuti bersama) for the whole group, so that every company starts from the official dates.
- As a Company Admin or HR Admin, I want to add our own company holidays and choose which national
  dates we observe, so that attendance and leave follow our rules.
- As an employee, I want to see the holidays that apply to me, so that I know when I am off.

### Acceptance criteria
- [ ] Given the Group Super Admin, when they add a holiday with a name, a type (`national` or
      `collective_leave`) and a date or date range, then one group row per date is created and audited,
      and it appears in every company's calendar.
- [ ] Given a Company Admin or HR Admin, when they add a company holiday (one date or a range), then it
      appears only in that company's calendar.
- [ ] Given a group holiday in a company's calendar, when an admin switches "Diliburkan" off with an
      optional reason, then the company works on that date (`holiday_exclusions`). Switching it back on
      removes the exclusion. Both are audited.
- [ ] Given a holiday that is archived (group or company), then it disappears from calendars and from
      every computation, and can be restored.
- [ ] Given `GET /holidays?year=`, then the company receives the effective calendar:
  - group holidays with `observed` and the exclusion reason;
  - company holidays;
  
  sorted by date, with archived rows left out.
- [ ] Given the same name twice on one date in the same calendar, then the API returns `422`
      `HOLIDAY_DUPLICATE`. A range longer than 31 days returns `422` `HOLIDAY_RANGE_TOO_LONG`.
- [ ] Given company A, then company B's holidays and exclusions are invisible (isolation suite). Group
      rows are readable by every company but writable only in the group context.
- [ ] At 360 px the calendar renders as a list grouped by month, with no horizontal scroll.

### Business rules and edge cases
- **Holiday types:** `national` and `collective_leave` live in the group calendar, and `company` in a
  company calendar.
- **Collective leave:** observing it as a day off is the default. It never deducts annual leave
  (UU 27/2026 Pasal 118(6); see [leave.md](leave.md)).
- **Applying a holiday:** an observed holiday on a working day makes the day not expected to work
  (ATT-07). Leave counting skips it (LEV-04). A holiday on a non-working day changes nothing.
- **Clock-ins on a holiday** are allowed and recorded, as on any day off (ATT-04).
- **Holidays apply by local date** in each employee's attendance timezone.
- **Editing a past holiday** (adding, archiving, changing observance) changes the attendance days already
  computed for that date. ATT-07 recomputes the affected dates.
- **Company holidays apply company-wide.** Holidays for one location or region are out of scope in the
  MVP.
- **No official list ships with the code.** The Group Super Admin enters each year's dates from the
  official joint decree (SKB). The dev seed uses clearly named sample holidays.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View the company calendar | `attendance.holiday.read` (new; `employee`, `company_admin`, `hr_admin`) | company |
| Add, edit, archive and restore company holidays; set the observance of group holidays | `attendance.holiday.manage` (new; `company_admin`, `hr_admin`) | company |
| Manage the group calendar | `attendance.national_holiday.manage` (new, group) | group |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/group/holidays` | `?year=&includeArchived=` → group holidays |
| POST | `/api/v1/group/holidays` | `{ name, type, startDate, endDate? }` → created rows |
| PATCH | `/api/v1/group/holidays/{id}` | `{ name?, date?, type? }` |
| POST | `/api/v1/group/holidays/{id}/archive`, `/restore` | Archive or restore |
| GET | `/api/v1/holidays` | `?year=` → the effective company calendar `[{ id, date, name, type, scope: group \| company, observed, exclusionReason }]` |
| POST | `/api/v1/holidays` | `{ name, startDate, endDate? }` → company rows |
| PATCH | `/api/v1/holidays/{id}` | Company holidays only (`404` for group rows) |
| POST | `/api/v1/holidays/{id}/archive`, `/restore` | Company holidays only |
| PUT | `/api/v1/holidays/{id}/observance` | Group holidays only: `{ observed, reason? }` → `204` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Hari libur nasional (`/group/holidays`, group nav) | Year switcher, list grouped by month (date chip, name, "Nasional"/"Cuti bersama" badge), sticky "Tambah hari libur"; form in a full-screen sheet with a single date or a range | Same | Table with a year switcher; form in a dialog |
| Hari libur (`/$company/settings/holidays`, Administrasi) | Year switcher; month groups mixing group holidays (badge, "Diliburkan" switch for managers) and company holidays ("Perusahaan" badge, overflow edit/archive); sticky "Tambah libur perusahaan" | Same | Table with type, observance and actions |

Employees see holidays in the Today card (ATT-04) and in the My attendance calendar (ATT-08). They have
no separate page.

### Notifications and jobs
- None. ATT-07 handles the recomputation of affected dates.

### Audit
- `holiday` · `create`, `update` (diff), `archive`, `restore`. Group rows are audited at group level,
  company rows under the company.
- `holiday_exclusion` · `create` (with the reason) and `delete` when observance is switched back on.

### Tests
- Unit: range expansion; the effective calendar merge (exclusions, archived rows).
- Integration:
  - group rows are visible to every company, and company rows only to their company;
  - group writes fail outside the group context;
  - exclusions are tenant-isolated;
  - the duplicate rule.
- HTTP: the permission matrix (super admin; Company Admin and HR Admin manage the company calendar; an
  employee reads it).
- E2E: the super admin adds a range of collective leave; a Company Admin switches one date off and adds
  a company holiday; responsive checks.

### Clarifications (2026-12-03)
- **A range is all or nothing.** If any date in it is a duplicate, the request fails with
  `HOLIDAY_DUPLICATE` and `meta.dates` lists the clashing dates.
- **`year` defaults** to the current year in the company timezone (the group timezone for
  `/group/holidays`).
- **Group rows** are written in the group context. Updates and archiving of group rows use a group
  update policy limited to `company_id IS NULL`; company contexts never write them.
- **Navigation:**
  - "Hari libur nasional" sits in the group navigation for holders of
    `attendance.national_holiday.manage`;
  - "Hari libur" sits under Administrasi, following the navigation rule of 2026-12-03.
- **The calendar resolver** (`isObservedHoliday(companyId, date)` and the year view) is a shared
  service, so that ATT-04 and later ATT-07 and LEV-04 use the same logic.
- **Recomputing past days** is a no-op until ATT-07 exists.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #32 (migrations `0030`–`0031`).
  - **RLS on `holidays`:**
    - `tenant_isolation` covers company rows;
    - `shared_read` lets every context read group rows;
    - `shared_update` lets the group context update group rows;
    - `tenant_or_group_insert` inserts group rows only in the group context.
    
    There is no `DELETE`. `holiday_exclusions` is a plain tenant table.
  - **Validation:** a check constraint ties `type` to the calendar (`national` and `collective_leave`
    have no company; `company` has one).
  - **`GET /holidays`** also accepts `includeArchived`, and its entries carry `archivedAt`, so archived
    company holidays can be restored.
  - **Extra codes:**
    - `422` `HOLIDAY_RANGE_INVALID` when the end is before the start;
    - `409` `HOLIDAY_ALREADY_ARCHIVED` and `HOLIDAY_NOT_ARCHIVED`.
  - **Audit:** changing only the reason of an exclusion is audited as `holiday_exclusion` · `update`.
  - **The shared resolver** is `HolidayCalendar`: `isObservedHoliday`, `yearView`, `entriesBetween` and
    `observedBetween`.

- **Web:** built in erp-web #29.
  - **Archived holidays:** both holiday pages have an archived filter (`?status=all`), so managers can
    restore archived holidays.
  - **`HOLIDAY_DUPLICATE`** lists the clashing dates from `meta.dates`. `HOLIDAY_RANGE_TOO_LONG` is also
    checked before sending.
  - **Group tab bar:** the group area's mobile tab bar reached seven items with "Hari libur". It is
    being moved behind a "Lainnya" item, to keep the rule of at most five tabs.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - the Group Super Admin enters the official dates each year, and the dev seed has samples only;
  - there are no location or regional holidays in the MVP;
  - collective leave is a day off by default, switchable per date per company.

---

## ATT-02 — Work schedules

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an HR Admin, I want to define the schedules we use (office hours, flexible hours, a field schedule),
  so that attendance knows when each person is expected to work.
- As an HR Admin, I want to assign a schedule to many employees from a date, so that a change of
  working hours is easy.
- As an employee, I want to see my schedule for today, so that I know when I am expected.

### Acceptance criteria
- [ ] Given a company, then it has a default schedule "Reguler", created by migration for existing
      companies and with each new company:
  - type `fixed`;
  - the working days of the company work week (ORG-07);
  - 08:00–17:00 with a 60-minute break;
  - grace 0.
- [ ] Given an HR Admin, when they create a `fixed` schedule, then each working day has a start and an
      end with the end after the start. Otherwise `422` `SCHEDULE_TIME_INVALID` on that day.
- [ ] Given a `flexible` schedule, then each working day has required minutes (60–960) and an optional
      latest start.
- [ ] Given a schedule with no working day, then `422` `SCHEDULE_NO_WORKING_DAY`.
- [ ] Given "Jadikan default", then that schedule becomes the company default and the old default stops
      being one.
- [ ] Given the default schedule's working days and the company work week (ORG-07), then they are one
      setting: changing either updates the other in the same transaction, and both are audited.
- [ ] Given "Tetapkan ke pegawai" with employees and an effective date, then each employee's open
      assignment ends the day before, and a new one starts on that date.
  - A date before the employee's join date fails for that employee with `SCHEDULE_BEFORE_JOIN`.
  - The bulk response lists `{ assigned, failed: [{ employeeId, code }] }`.
- [ ] Given an assignment that ends, then the employee falls back to the default schedule from the next
      day.
- [ ] Given a schedule that is the default, or that is used by a current or future assignment, then
      archiving it returns `422` `SCHEDULE_IS_DEFAULT` or `SCHEDULE_IN_USE`.
- [ ] Given `GET /employees/{id}/schedule?date=`, then the API returns the schedule in force on that date
      and whether it came from an assignment or the default.
- [ ] Given company A, then company B's schedules and assignments are invisible (isolation suite).

### Business rules and edge cases
- **Editing a schedule** applies to attendance days computed from today (local) on. Past days keep the
  schedule snapshot stored by ATT-07.
- **Assignments may start in the past.** ATT-07 then recomputes the affected days. The UI warns when the
  date is in the past.
- **Lateness and early leave** (computed in ATT-07):
  - fixed: late after `start + late_grace_minutes`, and early out before `end - early_out_grace_minutes`;
  - flexible: late only when `latestStart` is set, after `latestStart + late_grace_minutes`. There is no
    early out, and short days are measured against `requiredMinutes`.
- **The break** is deducted from presence time to get worked minutes (ATT-07), so 08:00–17:00 with
  60 minutes is 480 worked minutes.
- **Overnight schedules** (the end after midnight) and shift rostering are out of scope in the MVP.
- **Times** are local times in the employee's attendance timezone.
- **Ended employments** keep their assignments as history.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| List and view schedules and assignments | `attendance.schedule.read` (new; `company_admin`, `hr_admin`) | company |
| Create, edit, archive and restore schedules; assign; make default | `attendance.schedule.manage` (new; `company_admin`, `hr_admin`) | company |
| See own schedule | authenticated employee (`/me/attendance/today`, ATT-04) | self |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/work-schedules` | `?includeArchived=` → schedules with an assigned-employee count |
| POST | `/api/v1/work-schedules` | Create |
| GET | `/api/v1/work-schedules/{id}` | Detail |
| PATCH | `/api/v1/work-schedules/{id}` | Update |
| POST | `/api/v1/work-schedules/{id}/archive`, `/restore`, `/make-default` | Lifecycle |
| GET | `/api/v1/work-schedules/{id}/assignments` | `?status=current\|upcoming\|ended&limit=&cursor=` |
| POST | `/api/v1/work-schedules/{id}/assignments` | `{ employeeIds (≤ 200), effectiveFrom }` → `{ assigned, failed }` |
| POST | `/api/v1/employee-schedules/{id}/end` | `{ effectiveTo }` |
| GET | `/api/v1/employees/{id}/schedule` | `?date=` → the schedule in force and its source |
| GET | `/api/v1/employees/{id}/schedules` | The employee's assignment history |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Jadwal kerja (`/$company/settings/schedules`, Administrasi) | Cards: name, "Tetap"/"Fleksibel", a day summary ("Sen–Jum · 08:00–17:00"), employee count, "Default" badge; sticky "Tambah jadwal" | List/detail split | Table with a side panel |
| Schedule form | Full-screen form: name, code, type (SegmentedControl), one row per weekday (switch plus times or required hours), break and grace fields; sticky Save | Dialog | Side panel |
| Schedule detail | Days, then "Pegawai" (current and upcoming) with "Tetapkan ke pegawai": employee picker in select mode, then the effective date in a bottom sheet | Split | Side panel with tabs |
| Employee detail (PPL-01), new "Jadwal kerja" section | Current schedule (or "Default: Reguler"), any upcoming change, history; "Ubah jadwal" for managers | Same | Same |

### Notifications and jobs
- None. ATT-07 handles recomputation after past-dated changes.

### Audit
- `work_schedule` · `create`, `update` (diff), `archive`, `restore`, `make_default`.
- `employee_schedule` · `assign` (one entry per employee, with the bulk request ID in `metadata`), `end`,
  `cancel` (a future assignment replaced by a new one).
- `company_settings` · `update` when the work week changes through the default schedule.

### Tests
- Unit:
  - schedule validation (times, required minutes, no working day);
  - resolving the schedule for an employee and date (assignment, default, gaps);
  - the lateness and early-out thresholds as pure functions, reused by ATT-07.
- Integration:
  - assigning closes the previous open assignment;
  - the exclusion constraint rejects overlaps;
  - the default schedule and the work week stay in sync;
  - tenant isolation for both tables.
- HTTP: the permission matrix; the error codes.
- E2E: HR creates a flexible schedule, assigns it to two employees from next Monday, and sees it on
  the employee detail; responsive checks.

### Clarifications (2026-12-03)
- **A new assignment replaces everything from its date on:**
  - the assignment covering `effectiveFrom` ends the day before;
  - assignments that start on or after it are deleted, because they never applied, and audited as
    `employee_schedule` · `cancel`.
  
  The new assignment is open-ended.
- **Bulk failures:**
  - `SCHEDULE_BEFORE_JOIN` for a date before the join date;
  - `EMPLOYMENT_ENDED` for an employment that ends before the date;
  - `EMPLOYEE_NOT_FOUND` for an ID outside the company.
  
  Each failed employee is skipped, and the others are assigned.
- **Ending an assignment** needs `effectiveTo` on or after its `effectiveFrom` (`422`
  `SCHEDULE_END_INVALID`).
- **Work week sync:**
  - when the work week adds a day to a `fixed` default schedule, the new day copies the times of the
    first working day;
  - for a `flexible` default, it copies the first working day's required minutes and latest start.
  
  "Jadikan default" also sets the work week to the new default's working days.
- **The schedule resolver** (`scheduleFor(employeeId, date)`) and the lateness thresholds are a shared
  service, reused by ATT-04 and ATT-07.
- **Archived schedules** cannot be assigned (`SCHEDULE_ARCHIVED`).

### Implementation notes (2026-12-03)
- **API:** built in erp-api #33 (migrations `0032`–`0033`, which create the `btree_gist` extension).
  - **Backfill:** the migration gives every existing company the default schedule "Reguler" (code
    `REGULER`), built from its work week.
  - **The org core hook `CompanyLifecycle`:** it runs when a company is created and when its work week
    changes, and attendance registers on it. It keeps the default schedule and the work week in sync
    in one transaction ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)).
  - **`days` in the API:** each day has one flat shape, `{ working, start, end, requiredMinutes,
    latestStart }`, with `null` where a field does not apply to the type. The database keeps the
    type-specific shape.
  - **Bulk assignment** answers `200` with `{ assigned: [employeeId], failed: [{ employeeId, code }] }`.
  - **`assignedEmployeeCount`** counts current and upcoming assignments. It leaves out people who fall
    back to the default schedule without an assignment.
  - **Errors:**
    - `SCHEDULE_TIME_INVALID` carries one `errors[]` entry per day;
    - `SCHEDULE_IN_USE` carries `assignedEmployeeCount`;
    - new codes are `422` `SCHEDULE_CODE_TAKEN`, and `409` `SCHEDULE_ALREADY_ARCHIVED` and
      `SCHEDULE_NOT_ARCHIVED`.
  - **Lateness thresholds** are pure functions in `schedule-rules.ts`. They count late minutes from the
    start, or from the latest start, as ATT-07 proposes. `ScheduleResolver.scheduleFor()` is the shared
    resolver.

- **Web:** built in erp-web #30.
  - **Employee detail:** the "Jadwal kerja" section is a third tab (`?tab=schedule`), not an inline
    section.
  - **Ending assignments:** `POST /employee-schedules/{id}/end` has no screen, because the spec has
    none. A new assignment replaces the old one.
  - **Phones:** the schedule detail is its own route, `/$company/settings/schedules/$scheduleId`.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - no overnight schedules in the MVP;
  - the default schedule runs 08:00–17:00 with a 60-minute break and no grace period.

---

## ATT-03 — Attendance policy

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As a Company Admin or HR Admin, I want to set how strict attendance is about location, GPS accuracy
  and timing, so that the rules fit how our people work.
- As a Company Admin, I want to decide how long location data is kept, so that we follow UU PDP.

### Acceptance criteria
- [ ] Given a company, then it has an `attendance_policies` row with the defaults below. The row is
      created by migration for existing companies and with each new company. `GET` falls back to the
      defaults if the row is missing.
- [ ] Given an admin, when they change any field, then it is validated against the ranges below, saved
      and audited with a diff.
- [ ] Given `locationMode = enforce`, then `422` `LOCATION_MODE_NOT_AVAILABLE`. Enforcing needs the
      native app (out of scope).
- [ ] Given a change, then it applies to clock events received after it. Stored events are never
      re-flagged.
- [ ] Given an employee, then the policy fields they need come with `/me/attendance/today` (ATT-04), so
      they need no policy permission.

| Field | Default | Range | Meaning |
|---|---|---|---|
| `requireLocation` | `true` | — | A clock event needs coordinates (`LOCATION_REQUIRED` otherwise). When `false`, events without coordinates get the `no_location` flag |
| `locationMode` | `flag` | `record`, `flag` | `record`: store and show the distance only. `flag`: events outside every work location get `outside_location` for the arrangements below |
| `flaggedArrangements` | `["office"]` | subset of `office`, `hybrid`, `remote`, `field` | Whose events are flagged outside a location. Remote and field staff are not flagged by default |
| `noteRequiredWhenFlagged` | `false` | — | A flagged event needs a note (`NOTE_REQUIRED`) |
| `accuracyThresholdM` | `100` | 10–1000 | Worse accuracy adds `low_accuracy`; the event is still accepted |
| `clockInEarlyMinutes` | `120` | 0–720, or `null` for no limit | Fixed schedules only: the earliest clock-in is this many minutes before the start (`CLOCK_IN_TOO_EARLY`) |
| `maxShiftHours` | `16` | 4–24 | How long a clock-in stays open for its clock-out (ATT-04). Older open clock-ins are "incomplete" (ATT-11) |
| `allowOffline` | `true` | — | Whether offline clock events are accepted (ATT-06) |
| `offlineMaxAgeHours` | `72` | 1–168 | The oldest offline event accepted on sync (ATT-06) |
| `locationRetentionDays` | `365` | 90–1825 | After this, coordinates, distance, address and device are removed from clock events (ATT-04) |

### Business rules and edge cases
- **One policy per company.** Per-location or per-department policies are out of scope.
- **Flags never block,** except `noteRequiredWhenFlagged`, which only asks for a note.
- **Shortening the retention period** applies at the next nightly run of the anonymization job. The
  settings page warns that anonymized data cannot be restored.
- **`clockInEarlyMinutes`** uses the schedule start in force on the attendance day. It is ignored on
  days off and holidays, and for flexible schedules.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read the policy | `attendance.policy.read` (new; `company_admin`, `hr_admin`) | company |
| Update the policy | `attendance.policy.update` (new; `company_admin`, `hr_admin`) | company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/attendance-policy` | The policy |
| PATCH | `/api/v1/attendance-policy` | Update any field |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Kebijakan absensi (`/$company/settings/attendance`, Administrasi) | Form in sections: Lokasi (require location, mode, arrangement chips, note when flagged, accuracy), Waktu (earliest clock-in, maximum shift), Offline (allow, maximum age), Privasi (retention with an explanation); a short help text under each field; sticky Save | Same | Settings layout with a section menu |

### Notifications and jobs
- None. The retention job is part of ATT-04.

### Audit
- `attendance_policy` · `update` (diff).

### Tests
- Unit: field validation and defaults.
- Integration: the row is created with a company and backfilled for existing companies; tenant
  isolation.
- HTTP: the permission matrix; `LOCATION_MODE_NOT_AVAILABLE`.
- E2E: an admin turns on "catatan wajib" and switches arrangements; responsive checks.

### Clarifications (2026-12-03)
- **`clockInEarlyMinutes: null`** means there is no limit. The settings form shows it as a "Tanpa
  batas" switch.
- **New companies** get the policy row in the same transaction as the company (ORG-02), like
  `company_settings`.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #34 (migrations `0034`–`0035`).
  - **Backfill** for existing companies. New companies get their row through the `CompanyLifecycle`
    hook.
  - **`GET`** also returns `updatedAt`, which is `null` while the defaults are in use.
  - **Errors:** out-of-range values return `422` `VALIDATION_FAILED`.
  - **Audit:** the first save is audited as `attendance_policy` · `create`.

- **Web:** built in erp-web #30, together with ATT-02.
  - **Disabled and hidden fields:**
    - the arrangement chips are disabled in `record` mode;
    - the earliest clock-in field is hidden while "Tanpa batas" is on;
    - the offline maximum age is hidden while offline clock events are off.
  - **The retention warning** is stronger when the period is shortened.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - coordinates are kept for 365 days, and the daily status without limit;
  - a clock-in that is too early is refused, and admins can turn the limit off;
  - only `office` employees are flagged outside a work location.

---

## ATT-04 — Clock in / clock out

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an employee, I want to clock in and out with one tap from my phone's home screen, so that
  attendance takes seconds.
- As a field or remote worker, I want my location recorded with the clock event, so that my attendance
  counts wherever I work.
- As an employee, I want to know what is collected and why before my first clock-in, so that I can
  trust the app.

### Acceptance criteria
- [ ] Given an employee on Home, then the Today card shows:
  - the date and the server time;
  - today's schedule ("08:00–17:00"), or "Libur: <name>", or "Hari ini bukan hari kerja";
  - the current state (not clocked in, clocked in at …, clocked out at …);
  - one large button, "Absen Masuk" or "Absen Pulang".
- [ ] Given the first clock-in in this company, then a consent sheet explains:
  - what is collected: the location at clock events only, and the device type;
  - why it is collected;
  - who can see it: the employee, their managers and HR;
  - how long it is kept: the policy's retention.
  
  "Saya mengerti" records the consent (`attendance_consents`). Without it, the API returns `409`
  `CONSENT_REQUIRED`.
- [ ] Given a tap, then the app asks the browser for a high-accuracy position (timeout 15 s) and shows
      its progress, the accuracy (±m) and the nearest work location with its distance, before sending.
  - If the accuracy is worse than the threshold, the app offers "Coba lagi" and "Tetap kirim".
  - If permission is denied or no position arrives, the app explains how to allow location.
    - When `requireLocation` is on, it does not send.
    - When it is off, it sends without coordinates.
- [ ] Given `POST /attendance/events` with an `Idempotency-Key`, then the event is stored with:
  - the server time as `occurred_at`;
  - its attendance day and timezone;
  - the nearest active work location, the distance and `within_location`;
  - flags from the policy.
  
  The API returns `201` with the event and the new today state.
- [ ] Given the same key and payload again, then the API returns `200` with the original event and stores
      nothing. The same key with a different payload returns `409` `IDEMPOTENCY_KEY_REUSED`. A missing
      key returns `422` `IDEMPOTENCY_KEY_REQUIRED`.
- [ ] Given a clock-in while one is open (within `maxShiftHours`), then `409` `ALREADY_CLOCKED_IN`.
      Given a clock-out with nothing open, then `409` `NOT_CLOCKED_IN`.
- [ ] Given a clock-out after midnight that closes an open clock-in, then it belongs to the clock-in's
      attendance day.
- [ ] Given a clock-in earlier than the policy allows, then `422` `CLOCK_IN_TOO_EARLY` with `opensAt`.
- [ ] Given a flagged event and `noteRequiredWhenFlagged`, then `422` `NOTE_REQUIRED`. The app asks for a
      note and sends again with the same key.
- [ ] Given a member with no active employment in the company, then `403` `NOT_AN_EMPLOYEE`, and Home
      shows no clock button. Given a join date in the future, then `422` `EMPLOYMENT_NOT_STARTED`.
- [ ] Given success, then the app confirms with the time and a place label, and adds the event to
      today's list:
  - "Di Kantor Pusat · 35 m";
  - "Di luar lokasi kerja · 2,3 km dari Kantor Pusat";
  - "Tanpa lokasi".
- [ ] Given the device is offline, then the button is disabled with a notice until ATT-06 adds the
      offline queue.
- [ ] Given another company or another employee, then their events are invisible (isolation suite).
      Audit entries contain no coordinates.
- [ ] Given the retention job, then events older than `locationRetentionDays` lose their location data,
      device and address, keeping `within_location` and the nearest location.

### Business rules and edge cases
- **Server time is authoritative.** `device_time` is stored only for reference. The Today card shows the
  server time, using the offset from the `serverTime` field.
- **Event order:**
  - events alternate in, out, in, out;
  - several pairs per day are allowed (for example a field visit), up to 20 events per day
    (`DAILY_EVENT_LIMIT`);
  - the day's first in and last out feed ATT-07.
- **An open clock-in** is the latest `in` with no later `out` within `maxShiftHours`.
  - An older open clock-in does not block a new one.
  - That older day becomes "incomplete" (ATT-11).
- **Nearest location:**
  - computed with the haversine formula over the company's active work locations;
  - archived locations are ignored;
  - with no locations, the nearest-location fields are null and no `outside_location` flag is set.
- **Flags:**
  - `outside_location`: `locationMode = flag`, the employee's arrangement is in `flaggedArrangements`,
    and the event is not within any location;
  - `low_accuracy`: the accuracy is worse than the threshold;
  - `no_location`: no coordinates were sent.
- **Days off and holidays:** clocking in is allowed and recorded. The card shows "Hari ini libur. Absen
  tetap dicatat." ATT-07 decides the day's status.
- **One person in several companies** clocks in separately in each one, in the active company. Home
  shows the active company's card, and the switcher changes it.
- **Who sees the data:** the employee sees their own events with coordinates. Managers (ATT-09) and HR
  (ATT-10) get access in their own features. Nobody can edit or delete an event. Fixes are corrections
  (ATT-12).
- **Consent:** the text is versioned in code, starting at version 1. A new version asks for consent
  again.
- **Geolocation** uses the browser Geolocation API ([ADR 0004](../../adr/0004-react-spa-pwa.md)).
  Coordinates are rounded to 6 decimals, about 0.1 m.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Clock in and out, give consent | `attendance.event.create` (new; `employee`) | self |
| Read own today state and own events | authenticated employee | self |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/attendance/today` | `{ serverTime, localDate, timezone, schedule \| null, holiday \| null, expectedToWork, state, openEvent \| null, events[], policy: { requireLocation, accuracyThresholdM, noteRequiredWhenFlagged, locationMode }, consent: { required, version } }` |
| POST | `/api/v1/attendance/consent` | `{ version }` → `204` |
| POST | `/api/v1/attendance/events` | Header `Idempotency-Key`. Body `{ kind, location: { latitude, longitude, accuracyM } \| null, note?, deviceTime }` → `201` `{ event, today }` (`200` on a replay) |
| GET | `/api/v1/me/attendance/events` | `?from=&to=` (at most 31 days) → own events |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Home Today card (`/$company`) | Full-width card at the top: date and server time, schedule or holiday line, state, ClockButton (full width, at least 56 px), a GPS status line, an optional "Tambah catatan", today's events (time, kind, place label, flag badges); "Lihat peta" opens a lazy LocationMap preview | Card in the dashboard grid | Card in the dashboard grid |
| Consent sheet | Bottom sheet with short sections and "Saya mengerti" | Dialog | Dialog |
| Low-accuracy prompt | Bottom sheet: "Akurasi lokasi ±250 m", "Coba lagi", "Tetap kirim" | Dialog | Dialog |
| Location help | Sheet with steps for Android Chrome and iOS Safari | Same | Same |

### Notifications and jobs
- The daily `attendance.location.anonymize` job runs per company at 02:00 in the company timezone. It
  applies `locationRetentionDays` and writes one audit entry per company and run that changed
  something, with the count.
- None for the employee. Reminders come with ATT-11 and PLT-04.

### Audit
- `attendance_event` · `create`, with `metadata` `{ kind, source, withinLocation, flags }`. There are
  never coordinates or addresses in the audit log, which is kept forever.
- `attendance_consent` · `accept` (version).
- `attendance_policy` · `anonymize` (system actor, with the count).

### Tests
- Unit:
  - haversine and nearest-location selection;
  - flag rules (each arrangement and mode);
  - the open-clock-in state machine (alternation, `maxShiftHours`, after midnight);
  - the attendance day and timezone resolution;
  - the early clock-in window.
- Integration:
  - idempotent replay and a reused key;
  - concurrent double taps produce one event;
  - consent required;
  - role-only member refused;
  - tenant isolation;
  - `erp_app` cannot delete or rewrite events;
  - the anonymization job.
- HTTP: the permission matrix; every error code.
- E2E (mocked geolocation):
  - first clock-in with consent;
  - inside a location, then clock-out;
  - outside with a required note;
  - low accuracy with "Tetap kirim";
  - denied permission;
  - responsive checks at 360, 768 and 1280 px.

### Clarifications (2026-12-03)
- **The daily event limit** counts events per attendance day.
- **Concurrency:** clock events of one employee are serialized by locking the employee row
  (`SELECT … FOR UPDATE`) inside the tenant transaction. Two taps with different keys therefore
  produce one event and one `ALREADY_CLOCKED_IN`.
- **`CLOCK_IN_TOO_EARLY`** applies only on days the employee is expected to work under a `fixed`
  schedule. `opensAt` is an ISO timestamp.
- **`/me/attendance/today` for a member without an active employment** returns `403`
  `NOT_AN_EMPLOYEE`. The web app then hides the Today card instead of showing an error.
- **The anonymization job** is an hourly repeatable job. Each run handles the companies whose local
  hour is 02, and processes in batches. Running it twice changes nothing.
- **Seed:**
  - the dev seed gives DF employees a consent and a few clock events from past days, so that later
    views have data;
  - Siti Rahayu has no event today, so the clock-in flow can be tried.
- **Geolocation** uses `enableHighAccuracy: true`, `timeout: 15000` and `maximumAge: 0`.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #35 (migrations `0036`–`0037`).
  - **Grants:**
    - `attendance_consents` allows only `INSERT` and `SELECT`;
    - `attendance_events` has no `DELETE`, and `UPDATE` only on the columns listed in the shared data
      model.
  - **Serialization:** the employee row is locked through `EmployeeReader.lockForUpdate`.
  - **`DAILY_EVENT_LIMIT`** is a `409`.
  - **Problem extension members:**
    - `CONSENT_REQUIRED` carries `version`;
    - `EMPLOYMENT_NOT_STARTED` carries `joinDate`;
    - `NOTE_REQUIRED` carries `flags`.
  - **Extra codes:** `422` `LOCATION_REQUIRED`, `CONSENT_VERSION_INVALID`, `DATE_RANGE_INVALID` and
    `DATE_RANGE_TOO_LONG`.
  - **Role-only members** get `403` `FORBIDDEN` on the two POST endpoints, because they lack
    `attendance.event.create`. `GET /me/attendance/today` answers them with `NOT_AN_EMPLOYEE`.
  - **The Today response:**
    - `policy` also includes `locationRetentionDays`, for the consent text;
    - while a clock-in is open, the card shows that clock-in's day, even after midnight;
    - an expired clock-in (past `maxShiftHours`) brings the state back to `not_clocked_in`.
  - **The anonymization job** runs on the new `attendance` queue every hour at minute 0. It writes its
    audit entry only when it changed something, so a second run changes nothing.
  - **Seed:**
    - Andi Pratama, Budi Santoso and Dewi Lestari (DF) have a consent and an in/out pair on each of the
      five working days before today. Budi's first clock-in is outside every location.
    - Siti Rahayu has no consent and no events, so the first clock-in can be tried.
    - DF's "Fleksibel" schedule (480 minutes, latest start 10:00, 15-minute grace) is assigned to Dewi
      Lestari and Rina Wijaya.

- **Web:** built in erp-web #31.
  - **One tap:** the clock button locates the employee and sends at once when the accuracy is good.
    The accuracy and the nearest location show in the GPS status line instead of a confirmation step.
    Low accuracy still opens the "Coba lagi" / "Tetap kirim" sheet.
  - **"Lihat peta"** expands inline, with the last located event and the work-location circles.
  - **Location help** is a bottom sheet on phones and a dialog from 768 px.
  - **Home** places the Today card next to the "Segera hadir" placeholder, in a 2-column grid from
    768 px.
  - **Full-stack check:** Siti Rahayu accepted the consent, clocked in at Site Bekasi ("Di Site Bekasi ·
    33 m") and clocked out, against erp-api `5855df0`.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - the attendance timezone is the assigned work location's, else the company's; this refines ORG-04;
  - a person in two companies clocks in separately in each, in the active company;
  - several in/out pairs per day are allowed, up to 20 events.

---

## ATT-05 — Reverse geocoding

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an HR Admin or a manager, I want a readable address on clock events outside a work location, so
  that I understand where the person was without opening a map.
- As an employee, I want my own clock events to show a place, so that my history makes sense.
- As a Company Admin, I want a new work location's address suggested from its map pin, so that I type
  less.

### Acceptance criteria
- [ ] Given a clock event with coordinates outside every work location, or in a company without work
      locations, then the `attendance.geocode` job fills `address` and `address_resolved_at`. In
      normal operation this happens within a minute of the event.
- [ ] Given a clock event within a work location, then it is not geocoded. Views show the location's
      name, and reports (ATT-10) use the location's address.
- [ ] Given coordinates whose rounded key is in the company's `geocode_cache` (less than 90 days old),
      then the cached address is used and the provider is not called.
- [ ] Given a provider error or timeout, then the job retries five times with exponential backoff over
      about an hour.
  - After that, the address stays empty, and views show the coordinates (`-6,20880, 106,84560`).
  - A daily sweep re-queues unresolved events from the last 7 days.
- [ ] Given the provider is `none` (the default in development and tests), then no call is made and
      addresses stay empty.
- [ ] Given the anonymization job (ATT-04), then the address is removed together with the coordinates.
- [ ] Given the work location form (ORG-04), when an admin taps "Isi alamat dari pin", then
      `POST /geocoding/reverse` returns a suggested address, which the admin can edit before saving.
  - Without a working provider, it returns `503` `GEOCODING_UNAVAILABLE`, and the form says the address
    must be typed.
- [ ] Given company A, then company B's cache rows are invisible (isolation suite).

### Business rules and edge cases
- **Only coordinates leave the system.** They are rounded to 4 decimals (about 11 m) before they are
  sent. No name, employee ID, company or time is sent.
- **Address format:** short, in Indonesian, from the most specific part to the broadest:
  - the road and number;
  - the village or kelurahan;
  - the district;
  - the city or regency.
  
  For example: "Jl. Jend. Sudirman No. 5, Karet Tengsin, Tanah Abang, Jakarta Pusat". Missing parts
  are left out.
- **The provider sits behind an adapter** (`ReverseGeocoder`), with these implementations:
  - `geoapify`;
  - `nominatim`, for a self-hosted instance only;
  - `none`.
  
  It is configured with `GEOCODER_PROVIDER`, `GEOCODER_API_KEY`, `GEOCODER_URL` and
  `GEOCODER_RATE_PER_SECOND` (default 2).
- **Rate limit:** the queue keeps to the provider's rate across all workers (a BullMQ limiter).
- **Not allowed:** the public OpenStreetMap Nominatim service. Its usage policy discourages this kind
  of regular, commercial use.
- **Expected volume:** events inside work locations are skipped. For example, 300 field and remote
  staff clocking 4 times a day make 1,200 calls a day at most, before the cache. That fits a free plan
  of 3,000 calls a day.
- **Offline events** (ATT-06) are geocoded the same way when they arrive.
- **Attribution:** views that show a geocoded address carry the provider's required attribution and
  "© OpenStreetMap contributors" in the event detail.
- **Consent text:** it gains one sentence: "Alamat lokasi absen di luar lokasi kerja dicari melalui
  layanan peta pihak ketiga, tanpa nama atau identitas Anda."
  - The consent version stays at 1, because no employee outside development has accepted it yet.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Suggest an address from a pin | `org.work_location.manage` | company |
| Fill event addresses | system job | company |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/geocoding/reverse` | `{ latitude, longitude }` → `{ address }`, at most 30 calls a minute per user (`429` `RATE_LIMITED`) |

Clock-event responses already carry `address` (ATT-04).

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Clock-event rows (Today card, ATT-08, ATT-09, ATT-10) | Outside events show the address under the place label, or the coordinates when it is empty | Same | Same |
| Work location form (ORG-04) | "Isi alamat dari pin" text button under the address field, with a spinner; the suggestion fills the field | Same | Same |

### Notifications and jobs
- **`attendance.geocode`** (queue `attendance-geocode`):
  - one job per event, enqueued after the event commits;
  - rate-limited, with 5 attempts and exponential backoff;
  - it retries when its event is not visible yet.
- **A daily sweep** at 03:00 in the company timezone:
  - it re-queues unresolved events from the last 7 days;
  - it deletes cache rows older than 90 days;
  - it writes one audit entry per company with the counts.

### Audit
- Address fills are not audited one by one: they come from stored coordinates, and the audit log never
  holds location data. Instead, the daily sweep writes `attendance_event` · `geocode` (system actor)
  with the number of addresses filled and failed.
- Suggestions from a pin are reads and are not audited.

### Tests
- Unit:
  - the address format from recorded provider responses;
  - coordinate rounding and the cache key.
- Integration:
  - the job fills the address;
  - a cache hit makes no call;
  - events within a location are skipped;
  - retries, then the sweep;
  - anonymization clears the address;
  - cache purge;
  - tenant isolation of the cache.
- Provider adapters are tested against recorded responses, and CI never calls a live provider.
- HTTP: the permission check; `503` with the provider `none`; the rate limit.
- E2E: an outside event shows its address (mocked); the location form fills the address from the pin.

### Clarifications (2026-12-03)
- **The provider is Geoapify** ([ADR 0012](../../adr/0012-reverse-geocoding-provider.md)). Development
  and CI use `none` unless `GEOCODER_API_KEY` is set.
- **The consent sentence is always shown,** whatever the provider, because production always uses one.
  The consent version stays at 1.
- **When the job runs:** it is enqueued by the clock-event service after commit, for online and offline
  events alike, and only for events with coordinates and `within_location` not true.
- **Attribution** is a fixed line in the event detail whenever an address is shown. The API sends no
  attribution field.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #39 (migrations `0040`–`0041`).
  - **Permission:** `POST /geocoding/reverse` uses `org.work_location.manage`, the actual name of the
    work-location permission.
  - **Response:** `{ address | null }`. `429` `RATE_LIMITED` comes with `Retry-After`.
  - **The geocoding job** backs off from 2 minutes.
  - **The sweep** runs hourly and acts on the companies whose local hour is 03. It writes its audit entry
    only when a count is above zero. With the provider `none`, it re-queues nothing.
  - **Test fixtures** for Geoapify and Nominatim are built from the providers' published response
    formats. No test calls a live provider.
- **Web:** built in erp-web #36, together with ATT-09.
  - **Consent:** the sentence about the third-party lookup sits in the consent sheet's "who can see
    it" section. The version stays 1.
  - **Attribution:** a fixed, untranslated line, "Powered by Geoapify · © OpenStreetMap contributors".
  - **Addresses and coordinates** show only for events the API judged outside every work location
    (`withinLocation === false`), so a queued offline event shows neither.
  - **Work location form:** "Isi alamat dari pin" handles `503` and `429`.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - Geoapify as the provider;
  - coordinates rounded to about 11 m before sending;
  - no geocoding for events inside a work location.

---

## ATT-06 — Offline clock queue

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As a field worker without signal, I want to clock in anyway and have it sent once I am back online,
  so that my attendance is not lost.
- As an HR Admin, I want offline clock events to be clearly marked, so that I can judge them.

### Acceptance criteria
- [ ] Given the device is offline (no network, or the request fails with a network error) and the
      policy allows offline events, when the employee taps the clock button, then the app:
  - takes the position (GPS works without a network);
  - stores the event in IndexedDB with its idempotency key, kind, device time, clock offset, location
    and note;
  - shows it in today's list with a "Menunggu dikirim" badge.
- [ ] Given queued events, then the Today state combines the server state with the queue, so the next
      tap after an offline clock-in is "Absen Pulang".
- [ ] Given the app comes back online, regains focus or starts, then it sends the queue in capture order,
      one event at a time, with `source: "offline"`.
  - Each accepted event leaves the queue.
  - A toast confirms, for example "2 absen offline terkirim".
  - While events are queued and the page is open, the app also retries every 60 seconds.
- [ ] Given an offline event, then the server stores it:
  - with `occurred_at = deviceTime + clockOffsetMs`;
  - with `source = offline` and the `offline` flag;
  - on the attendance day of that time.
- [ ] Given a rejected offline event, then the app removes it from the queue and lists it with its
      reason in a "Tidak terkirim" notice on the Today card until the employee dismisses it. Rejections
      return:
  - `422` `OFFLINE_NOT_ALLOWED` when the policy forbids offline events;
  - `422` `OFFLINE_EVENT_TOO_OLD` when the event is older than `offlineMaxAgeHours`;
  - `422` `DEVICE_TIME_INVALID` when the corrected time is more than 5 minutes in the future;
  - `409` `OFFLINE_EVENT_CONFLICT` when it would break the in/out alternation with the events around
    it;
  - the ATT-04 codes, for example `CLOCK_IN_TOO_EARLY` and `DAILY_EVENT_LIMIT`.
- [ ] Given a network error or a `5xx`, then the event stays queued and is retried with a backoff of at
      least 30 seconds. Given `401`, it stays queued and is sent after the next sign-in by the same user.
- [ ] Given a replay with the same key, then the server answers `200` and the app removes the event.
- [ ] Given queued events older than `offlineMaxAgeHours`, then the app drops them and lists them under
      "Tidak terkirim" instead of sending them.
- [ ] Given the policy forbids offline events, then the clock button stays disabled while offline, with
      a notice, as in ATT-04.
- [ ] Given a sign-out with queued events, then the app warns "N absen belum terkirim. Jika Anda keluar,
      absen ini dihapus dari perangkat ini." Confirming clears them.
  - The queue is keyed by user and company, so another user on the same device never sees or sends
    them.

### Business rules and edge cases
- **The queue:** an IndexedDB database `erp-offline` with the store `clock-events`, keyed by the
  idempotency key. Each entry holds:
  - `userId`, `companyId`, `kind`;
  - `deviceTime`, `clockOffsetMs`;
  - `location`, `note`;
  - `attempts` and `lastError`.
  
  A small wrapper over the IndexedDB API keeps this free of new dependencies.
- **Clock offset:** each Today response stores the difference between the server time and the device
  time. Offline events carry the last stored offset, so a device clock that is off is corrected. With
  no stored offset, the app sends 0.
- **Replay happens in the page,** in these cases:
  - on `online`;
  - when the page becomes visible;
  - at app start;
  - every 60 seconds while events are queued.
  
  Background Sync in the service worker works only in Chromium and not in iOS Safari, so it is a later
  enhancement. This refines [ADR 0004](../../adr/0004-react-spa-pwa.md)'s "background sync for offline
  clock events".
- **Validation uses the event's own time:**
  - the events just before and just after it must keep the alternation;
  - the schedule and holiday of its attendance day apply;
  - the early clock-in limit applies;
  - the daily event limit applies.
- **`NOTE_REQUIRED` does not apply to offline events.** The app cannot tell offline whether a location
  is flagged, and cannot ask for a note later. The `offline` flag marks the event for review instead.
- **Location matching** and the attendance timezone are computed when the event arrives, against the
  work locations active at that moment.
- **One at a time:** events are sent strictly in order, because the server's alternation check depends
  on it.
- **Lost responses** are safe: the same key replays to `200`.
- **ATT-07** recomputes the days that synced events land on. ATT-05 geocodes them.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Send offline clock events | `attendance.event.create` | self |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/attendance/events` | Gains `source: "online" \| "offline"` (default `online`) and `clockOffsetMs` (integer, at most 24 hours either way) |
| GET | `/api/v1/me/attendance/today` | `policy` gains `allowOffline` and `offlineMaxAgeHours` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Today card, offline | Banner "Anda sedang offline. Absen akan dikirim saat online."; the clock button works; queued rows show a "Menunggu dikirim" badge | Same | Same |
| Today card, syncing | Progress line "Mengirim 1 dari 2…", then a toast | Same | Same |
| "Tidak terkirim" notice | Card listing each rejected event (time, kind, reason) with "Tutup"; later links to a correction request (ATT-12) | Same | Same |
| Sign-out warning | Bottom sheet with the count, "Tetap keluar" and "Batal" | Dialog | Dialog |

### Notifications and jobs
- No server jobs. The page sends the queue.

### Audit
- `attendance_event` · `create`, as in ATT-04. The `metadata` gains `source: offline` and the delay in
  minutes between the event and its arrival.

### Tests
- Unit, API:
  - the corrected time;
  - the age and future checks;
  - the alternation check against the events around it.
- Unit, web:
  - the queue logic against an in-memory store behind the same interface;
  - the combined today state;
  - the retry backoff.
- Integration:
  - an offline clock-in inserted before an existing online clock-out;
  - a conflict;
  - a replay;
  - an event that is too old;
  - an event when offline is not allowed;
  - tenant isolation.
- E2E (Playwright `context.setOffline`):
  - clock in offline, then come back online: the event is sent and carries the offline badge;
  - a rejection shows in the notice;
  - the sign-out warning;
  - responsive checks.

### Clarifications (2026-12-03)
- **Online events** may also send `clockOffsetMs`, which is ignored. For them, `occurred_at` stays the
  server time.
- **The alternation check** for an offline event looks at the employee's events just before and just
  after its corrected time, inside the same per-employee lock as ATT-04.
- **An offline clock-out** joins the clock-in that was open at its corrected time, within
  `maxShiftHours`. Otherwise it is `NOT_CLOCKED_IN`.
- **Synced events** enqueue the ATT-07 day computation and the ATT-05 geocoding, like online events.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #38, plus #40, which closes a race between concurrent clock events that CI
  found. No migration.
  - **The alternation check** looks at the events just before and just after the corrected time. An
    offline clock-in followed by its clock-out therefore syncs in order.
- **Web:** built in erp-web #35.
  - **Retry backoff:** failed sends are retried after 30 seconds, doubling up to 10 minutes.
  - **Clock offset:** taken from each Today response.
  - **Full-stack check:** at 360 px, Budi clocked in offline and saw "Menunggu dikirim". After
    reconnecting, the event synced with the Offline badge.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - the queue is sent while the app is open (no Background Sync in the MVP);
  - offline events need no note and are flagged `offline` instead.

---

## ATT-07 — Daily attendance computation

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an HR Admin, I want each employee's day summarized with worked minutes, so that reports and payroll
  inputs are right. The summary is present, late, early out, absent, holiday or day off.
- As an employee or a manager, I want the same status everywhere, so that nobody argues about the
  numbers.

### Acceptance criteria
- [ ] Given an employee with an active employment on a date on or after the company's
      `attendance_start_date`, then they have one `attendance_days` row for that date, computed in
      their attendance timezone.
- [ ] Given the day's events, schedule, holiday and the time now, then the status is:

  | Status | When |
  |---|---|
  | `open` | The day's last clock-in has no clock-out and is still within `maxShiftHours` |
  | `present` | At least one closed in/out pair, and nothing open |
  | `incomplete` | A clock-in that was never closed within `maxShiftHours` |
  | `pending` | Expected to work, no clock-in yet, and the day has not closed |
  | `absent` | Expected to work, no clock-in, and the day has closed (local midnight passed) |
  | `holiday` | An observed holiday on a working day, with no clock-in |
  | `day_off` | Not a working day in the schedule, with no clock-in |
  | `on_leave` | Reserved for approved leave (ATT-13) |

  Clock-ins on a holiday or a day off give `open`, `present` or `incomplete` with `expected = false`.
- [ ] Given a `fixed` schedule on an expected day:
  - a first clock-in after `start + late_grace_minutes` gives `late_minutes = first_in − start`;
  - a last clock-out before `end − early_out_grace_minutes` gives `early_out_minutes = end − last_out`.
- [ ] Given a `flexible` schedule on an expected day:
  - with `latestStart` set, a first clock-in after `latestStart + late_grace_minutes` gives
    `late_minutes = first_in − latestStart`;
  - once the day is `present`, worked minutes below `requiredMinutes` give `short_minutes`.
- [ ] Given closed pairs, then:
  - `presence_minutes` is the sum of their lengths;
  - `worked_minutes` is the presence minus the schedule break, deducted once when the presence is more
    than 4 hours.
  
  Minutes are whole, rounded down.
- [ ] Given a clock event (online or offline), then its day is recomputed right after the event
      commits.
- [ ] Given the hourly run for a company, then:
  - today's rows exist for every active employee (`pending`, `holiday` or `day_off`);
  - closed days move from `pending` to `absent`;
  - `open` days past `maxShiftHours` become `incomplete`.
- [ ] Given a change to a past date, then the affected rows are recomputed:
  - a holiday added, archived or restored, or its observance changed (ATT-01): every employee of the
    affected companies on that date;
  - a schedule assignment that starts or ends in the past (ATT-02): that employee from the date to
    today;
  - an employment's join or end date edited (PPL-01): that employee over the changed range;
  - `attendance_start_date` moved earlier: every employee from the new date, at most 93 days back.
- [ ] Given `POST /attendance/days/recompute`, then the requested employees and range are recomputed
      in the background, and the request is audited.
- [ ] Given the same inputs, then a recomputation gives the same rows (idempotent).
- [ ] Given company A, then company B's rows are invisible (isolation suite).

### Business rules and edge cases
- **Schedule snapshot:**
  - a row stores the schedule it was first computed with;
  - recomputing a past day keeps that snapshot, so editing a schedule never rewrites history (ATT-02);
  - assignment changes are the exception: they resolve the schedule again for the affected days.
- **The attendance day** of each event is the stored `local_date` (ATT-04), so a clock-out after
  midnight counts for the day it closes.
- **Before `attendance_start_date`,** only days with clock events get rows. They are never `pending` or
  `absent`.
- **Pairs:**
  - an `open` or `incomplete` clock-in adds no minutes until it is closed or corrected (ATT-12);
  - gaps between pairs are not presence.
- **Lateness and early leave** apply only to expected days. Late minutes count from the scheduled start
  once the grace period is passed.
- **Overtime** is not computed in the MVP.
- **Performance:** the hourly run works in batches of 500 employees per company. Each row is an upsert
  on `(company_id, employee_id, local_date)`.
- **Jobs may run before their request commits.** They retry when their data is not visible yet, as
  other jobs do.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Set `attendance_start_date` | `attendance.policy.update` (ATT-03) | company |
| Request a recomputation | `attendance.day.recompute` (new; `company_admin`, `hr_admin`) | company |

Reading days comes with ATT-08 (own days), ATT-09 (team) and ATT-10 (reports).

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/attendance/days/recompute` | `{ employeeIds? (≤ 200, all when absent), from, to (≤ 93 days) }` → `202` |
| PATCH | `/api/v1/attendance-policy` | Gains `attendanceStartDate` (a date, not in the future) |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Kebijakan absensi (ATT-03), new section "Perhitungan" | "Mulai absensi" date field with help text; "Hitung ulang absensi" opens a sheet with a date range and an optional employee picker | Same | Same |

### Notifications and jobs
- Queue `attendance-days`:
  - `day.compute`, for one employee and date;
  - `day.range`, for employees over a range;
  - `day.tick`, hourly per company.
- No notifications. Reminders come with ATT-11.

### Audit
- Computed rows are derived data and are not audited one by one.
- `attendance_day` · `recompute`: the request, with the range and the employee count.
- `attendance_policy` · `update`: changes to `attendance_start_date`, with a diff.

### Tests
- Unit: the day computation as a pure function with a case table:
  - late within and past the grace period;
  - early out;
  - flexible days, short days and the latest start;
  - multiple pairs;
  - a clock-out after midnight;
  - work on a holiday;
  - the 4-hour break rule;
  - open and incomplete days;
  - days before the start date;
  - employment boundaries;
  - the `Asia/Makassar` and `Asia/Jayapura` timezones.
- Integration:
  - an event produces its row;
  - archiving a holiday recomputes the date;
  - a past assignment recomputes the employee;
  - the hourly run creates `pending` rows and closes `absent` ones;
  - idempotency;
  - tenant isolation.
- HTTP: the permission matrix and the range limits of the recompute endpoint.
- E2E: through ATT-08, plus the "Perhitungan" section.

### Clarifications (2026-12-03)
- **`attendance_start_date`:**
  - existing companies get the migration date in their timezone;
  - new companies get their local creation date, through the `CompanyLifecycle` hook.
- **Late minutes** use the ATT-02 threshold functions (`schedule-rules.ts`), which already count from
  the start.
- **Seed:** DF's `attendance_start_date` is the date of the earliest seeded clock event. The seeded days
  of Andi, Budi and Dewi are then `present`, and DF employees without events show `absent` days.
- **Triggers from other modules** (an employment's join or end date edited) go through a port. Attendance
  registers on it, as it does on `CompanyLifecycle`, so that people does not import attendance
  ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)).

### Implementation notes (2026-12-03)
- **API:** built in erp-api #36 (migrations `0038`–`0039`).
  - **Grants:** `erp_app` keeps `DELETE` on `attendance_days`, because it is derived data.
  - **Recompute response:** `POST /attendance/days/recompute` answers `202` with
    `{ from, to, employeeCount }`.
  - **Errors:**
    - a future start date returns `422` `ATTENDANCE_START_DATE_INVALID`;
    - the recompute endpoint returns `DATE_RANGE_INVALID`, `DATE_RANGE_TOO_LONG` and
      `EMPLOYEE_NOT_FOUND`.
  - **Jobs after commit:** attendance jobs are enqueued only after the transaction commits, through
    the new `DbContext.afterCommit()` ([ADR 0009](../../adr/0009-rls-session-contexts.md)).
  - **Employment date changes** reach attendance through the new `EmploymentChanges` port
    ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)).
- **Web:** built in erp-web #34, together with ATT-08.
  - **Policy page:** the "Perhitungan" section has "Mulai absensi" and the "Hitung ulang absensi"
    sheet (`RecomputeSheet`).

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - late minutes count from the scheduled start;
  - the break is deducted when the presence is more than 4 hours;
  - the default `attendance_start_date` is the migration date or the company's creation date;
  - no overtime in the MVP.

---

## ATT-08 — My attendance

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an employee, I want my attendance history as a calendar and as a list with a monthly summary, so
  that I can check my record.
- As an employee, I want to open a day and see my clock events, places and flags, so that I know what
  was recorded.

### Acceptance criteria
- [ ] Given the "Absensi" tab (`/$company/attendance`), then it shows:
  - a month switcher, defaulting to the current local month;
  - the summary tiles;
  - a "Kalender" / "Daftar" switch, remembered on the device.
- [ ] Given the summary, then it shows, for the month up to today:
  - **Hadir:** `present`, `open` and `incomplete` days;
  - **Terlambat:** days and total minutes;
  - **Pulang cepat:** days;
  - **Tidak hadir:** `absent` days;
  - **Tidak lengkap:** `incomplete` days;
  - **Total jam kerja:** worked minutes, shown as "152 j 30 m";
  - **Libur:** holidays falling on working days.
- [ ] Given the calendar view, then:
  - weeks start on Monday;
  - each day shows a status dot (with a legend), today is outlined, and future holidays show their
    name;
  - tapping a day opens its detail.
- [ ] Given the list view, then each day of the month, newest first, shows:
  - the date and the status badge;
  - the in and out times;
  - the worked hours;
  - "Terlambat 12 mnt" or "Pulang cepat 30 mnt" badges;
  - icons for flags, including offline.
- [ ] Given a day's detail, then it shows:
  - the status and the schedule snapshot ("08:00–17:00"), or the holiday name;
  - each event: time, kind, place label or address, flags and note;
  - presence, worked, late and early-out minutes;
  - a small map of the day's own coordinates, loaded lazily and only when coordinates remain.
  
  "Ajukan koreksi" stays hidden until ATT-12.
- [ ] Given a member without an employment in the active company, then the tab shows an empty state,
      "Anda belum terdaftar sebagai pegawai di perusahaan ini."
- [ ] Given another employee's days, then they are never returned. These endpoints are self-only.
- [ ] At 360 px the seven calendar columns fit without horizontal scroll, and the list renders as cards.

### Business rules and edge cases
- **Data and dates:** only the active company's data is shown. Dates are in the attendance timezone
  stored on each day.
- **Months without employment,** or before `attendance_start_date`, show an empty state. The month
  switcher stops at the employment's first month.
- **Days still in progress** show their live state (`open`, "Sedang bekerja"; `pending`, "Belum
  absen"). Future days show only holidays and days off.
- **Offline:** the tab shows the last loaded month with an offline notice.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read own days, summary and events | authenticated employee | self |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/attendance/days` | `?month=YYYY-MM` → `{ month, timezone, summary, days[] }`, with future holidays and days off included as days with no status |
| GET | `/api/v1/me/attendance/days/{date}` | The day with its events, own coordinates included |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Absensi (`/$company/attendance`, bottom tab) | Month switcher, 2-column summary tiles, Kalender/Daftar SegmentedControl, the calendar grid or day cards | Summary tiles in one row; calendar and list | Calendar with the selected day's detail in a side panel; list as a table |
| Day detail | Bottom sheet, with the map below the events | Side panel | Side panel |

### Notifications and jobs
- None.

### Audit
- Reads only. Nothing to audit.

### Tests
- Unit, API: the month summary from a set of days, including days in progress and future days.
- Unit, web:
  - the calendar grid builder (Monday start, leading and trailing days);
  - the duration format;
  - the summary tiles.
- Integration: self-only access, tenant isolation, month and date validation.
- E2E:
  - browse months;
  - switch between the calendar and the list;
  - open a day with an outside event and a note;
  - the empty state for a role-only member;
  - responsive checks at 360, 768 and 1280 px.

### Clarifications (2026-12-03)
- **Future and missing days:** `GET /me/attendance/days` builds future days, and days with no row,
  from the schedule and holiday resolvers. They carry no status, only `expected`, the holiday and the
  day off.
- **Map:** the day detail's map uses the existing lazy LocationMap and shows the company's work
  locations for context.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #37.
  - **Extra fields:** the month response also carries `attendanceStartDate`, `employment` and
    `timezone`, and more summary counts.
  - **Days outside the employment** return `404`.
- **Web:** built in erp-web #34.
  - **Absensi layout:** "Absensi" is a layout with the sub-tabs Saya, Tim and Laporan (`SubNav`). The
    "Saya" page takes `?month` and `?day`.
  - **Summary tiles** use four columns on tablet.
  - **Limits:** the month switcher stops at the current month, and the list shows days up to today.
  - **Offline:** the last loaded month is kept in memory only.
  - **Full-stack check:** Dewi's month summary, calendar and day detail at 360 and 1280 px.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - the calendar week starts on Monday;
  - employees cannot export their own attendance.


---

## ATT-09 — Team attendance

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As a manager, I want to see who in my team is in, late or not yet clocked in today, so that I can act
  early.
- As a manager, I want a map of today's clock-ins, so that I can see where my field staff started.
- As an HR Admin, I want the same view for the whole company, filtered by department, so that I can
  follow attendance during the day.

### Acceptance criteria
- [ ] Given the "Absensi" tab, then a "Tim" sub-tab (`/$company/attendance/team`) appears in these
      cases:
  - for managers, meaning people with at least one active report;
  - for holders of `attendance.record.read`.
- [ ] Given the view for a date (today by default), then it shows:
  - **counts:** Hadir, Terlambat, Belum absen, Tidak hadir, Tidak lengkap, Libur;
  - **the people in scope:** photo, name, position, status badge, first in and last out, the place
    label, and flag badges;
  - **filters:** a status filter and a search box.
- [ ] Given who is in scope, then:
  - a manager sees their reports;
  - "Termasuk tidak langsung" adds the indirect reports, up to 10 levels, as in PPL-03;
  - holders of `attendance.record.read` see the whole company, with a department filter, and can
    switch to "Tim saya".
- [ ] Given "Peta", then today's clock events of the people in scope appear as markers. Each marker
      shows the person's latest event, with its time and kind, and the work locations are drawn as
      circles. Events without coordinates are listed under the map.
- [ ] Given a person in the list, then their month opens, using the ATT-08 views. The day detail shows
      their events with coordinates, unless they are anonymized.
- [ ] Given a person outside the viewer's scope, then their days and events return `404`.
- [ ] Given a viewer who opens another person's day detail or the map, then the access to location
      data is audited (see Audit).
- [ ] At 360 px the list renders as cards and the map fits the width, with no horizontal scroll.

### Business rules and edge cases
- **Statuses come from ATT-07** (`attendance_days`). Today's open days count as "Hadir". `pending` days
  count as "Belum absen" while the day is open.
- **Late** is any day with `late_minutes > 0`, whatever its status.
- **Scope:**
  - the team is resolved when the request is made, so a manager loses access when a person moves to
    another manager;
  - past days are visible only to the current manager, not to earlier ones.
- **People on a day off or a holiday** are listed under "Libur" and are not counted as missing.
- **The map** shows coordinates only for the selected date. Anonymized events have no marker.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Team view, map and member details for own reports | implicit for managers | team |
| The same for the whole company | `attendance.record.read` (new; `company_admin`, `hr_admin`) | company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/attendance/team` | `?date=&scope=direct\|all\|company&departmentId=&status=&q=` → `{ date, counts, people: [{ employee, status, firstInAt, lastOutAt, lateMinutes, place, flags }] }` |
| GET | `/api/v1/attendance/team/map` | `?date=&scope=&departmentId=` → latest event per person with coordinates, plus the work locations |
| GET | `/api/v1/attendance/employees/{id}/days` | `?month=` → the ATT-08 shape for a person in scope |
| GET | `/api/v1/attendance/employees/{id}/days/{date}` | The day with events and coordinates, for a person in scope |

`scope=company` needs `attendance.record.read`.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Absensi tim (`/$company/attendance/team`) | Date switcher, scope chips, count tiles that filter on tap, then person cards; "Daftar"/"Peta" SegmentedControl; the map is full width | Tiles in one row; list and map side by side | Table (person, status, in, out, place, flags) with the map in a side panel |
| Member month | The ATT-08 views with the person's name in the top bar and a back button | Same | Same |

### Notifications and jobs
- None.

### Audit
- `attendance_location` · `view`: written when a viewer opens another person's day detail or the map.
  - It records the subject employee IDs and the date, never coordinates.
  - At most one entry per viewer, subject and date per day.
- Lists without coordinates are not audited.

### Tests
- Unit: the counts from a set of days; scope resolution (direct, all, company).
- Integration:
  - the team scope follows the manager tree;
  - someone outside the scope gets `404`;
  - `scope=company` needs the permission;
  - deduplication of the location audit;
  - tenant isolation.
- HTTP: the permission matrix.
- E2E:
  - Andi (a DF manager) sees his team today and filters "Belum absen";
  - the map;
  - opening Budi's day;
  - an HR Admin uses company scope with a department filter;
  - responsive checks.

### Clarifications (2026-12-03)
- **The "Tim" sub-tab** shows when `GET /me/team` (PPL-03) returns at least one report, or the user
  holds `attendance.record.read`. `/me` does not change.
- **The team scope** reuses the PPL-03 recursive team query through the people lookup port
  ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)).
- **Audit deduplication** may use a Redis key per viewer, subject and date that expires after a day.
- **Days without a row,** for example before `attendance_start_date`, show no status and are left out
  of the counts.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #41.
  - #44 records the audit dedup key only after the audit entry commits, for the team views and the
    events report.
  - #45 adds `timezone` to the team and map responses.
  - **Counts** are `present`, `late`, `pending`, `absent`, `incomplete` and `off`.
  - **The map** returns `{ markers, withoutLocation, locations }`.
  - **Access** depends on the data scope, so the team routes have no single permission decorator. The
    service checks the scope and `attendance.record.read`.
  - **The team** comes from the people module's exported `DirectoryReader` (`cardsFor()`).
  - **The audit** of location views is deduplicated with a Redis key per viewer, person and date. The
    key is set only after the audit entry commits.
- **Web:** built in erp-web #36, with fixes in #38 and #39 (the team view uses the response's
  `timezone`, added by erp-api #45).
  - **Member page:** the member's month is `/$company/attendance/team/$employeeId`. Its title is a
    level-2 heading inside the Absensi layout, and tapping a person opens their day.
  - **"Kembali ke tim"** restores the last team view, kept in memory.
  - **Map pins** are out of the tab order, because overlapping pins failed axe `target-size`. The list
    next to the map carries the same information.
  - **Full-stack check:** Andi saw Budi, Dewi and Siti with "Semua tingkat", the map with two pins, and
    Budi's offline event.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - managers see their reports' clock-event coordinates, and each view is audited;
  - location views are audited at most once per viewer, person and day.

---

## ATT-10 — Attendance reports

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an HR Admin, I want an attendance recap per employee for a period, so that I can prepare payroll
  inputs.
- As an HR Admin, I want the daily detail and the raw clock events with their places, so that I can
  check doubtful cases.
- As an HR Admin, I want to export these reports to XLSX or CSV, so that I can process them further.

### Acceptance criteria
- [ ] Given "Laporan" (`/$company/attendance/reports`, a sub-tab for holders of
      `attendance.report.read`), then three views are offered:
  - **Rekap:** one row per employee;
  - **Harian:** one row per employee and day;
  - **Kejadian:** one row per clock event.
- [ ] Given the filters, then each view applies them:
  - a period (recap up to 3 months; daily detail and events up to 31 days);
  - department;
  - work location;
  - employment type;
  - work arrangement;
  - status (daily view);
  - flags (events view);
  - employee search.
- [ ] Given the recap, then each employee row has:
  - **days:** expected, present, late (days and minutes), early out (days and minutes), short
    (flexible), absent, incomplete, holiday and on leave (ATT-13);
  - **worked hours;**
  - **flagged events:** outside location, offline and low accuracy.
- [ ] Given the daily view, then each row has:
  - the date and the status;
  - the schedule;
  - first in and last out with their places;
  - presence and worked minutes;
  - late, early-out and short minutes;
  - flags.
- [ ] Given the events view, then each row has:
  - the time and the kind;
  - the source (online, offline, HR);
  - the place, address and distance;
  - accuracy and coordinates, unless anonymized;
  - flags, the note and the device label.
- [ ] Given "Ekspor", then the current view and filters download as XLSX or CSV. The sheet headers use
      the downloader's language. Formula-like cells are prefixed with `'`, as in PPL-04.
  - An export larger than 100,000 rows returns `422` `EXPORT_TOO_LARGE`, and the UI asks for a smaller
    period.
- [ ] Given an export, then it is audited with its view, filters and row count.
- [ ] Given company A, then nothing from company B appears (isolation suite).
- [ ] On mobile the views render as cards with a filter sheet, with no horizontal scroll. Wide tables
      are for desktop.

### Business rules and edge cases
- **Data sources:**
  - the recap and the daily view read `attendance_days` (ATT-07);
  - the events view reads `attendance_events`.
  
  Days still in progress show their current status.
- **Ended employments** are included for the days they were active.
- **Exports** are built in the API. They reuse `write-excel-file` and the CSV serializer
  ([ADR 0011](../../adr/0011-spreadsheet-import-libraries.md)), so there is no new dependency.
- **Coordinates in exports:** they appear only in the events view, only until anonymization. Holders
  of `attendance.report.export` have company-wide access to location data.
- **Pagination:** the on-screen lists are paginated with a cursor, 50 rows per page. Exports are not
  paginated.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View reports | `attendance.report.read` (new; `company_admin`, `hr_admin`) | company |
| Export reports | `attendance.report.export` (new; `company_admin`, `hr_admin`) | company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/attendance/reports/recap` | Filters → rows, paginated |
| GET | `/api/v1/attendance/reports/daily` | Filters → rows, paginated |
| GET | `/api/v1/attendance/reports/events` | Filters → rows, paginated |
| GET | `/api/v1/attendance/reports/{view}/export` | Filters plus `format=xlsx\|csv` → file download (`Content-Disposition`), named for example `absensi-rekap-DF-2026-12.xlsx` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Laporan absensi (`/$company/attendance/reports`) | View SegmentedControl; a period chip and a "Filter" button that opens a sheet; employee cards with key numbers; "Ekspor" in the top bar opens a sheet with XLSX/CSV | Same with two-column cards | Table with sticky headers, filters in a toolbar, an "Ekspor" menu |

### Notifications and jobs
- None. Exports are synchronous within the row limit.

### Audit
- `attendance_report` · `export`, with the view, filters, format and row count.
- Viewing reports is not audited, except for the location audit of ATT-09 when coordinates are shown
  (events view): one entry per viewer and day.

### Tests
- Unit:
  - recap aggregation;
  - the export columns in `id` and `en`;
  - formula-injection escaping.
- Integration:
  - filters;
  - period limits;
  - `EXPORT_TOO_LARGE`;
  - ended employments;
  - tenant isolation.
- HTTP: the permission matrix; download headers.
- E2E:
  - an HR Admin filters the recap by department and exports XLSX;
  - the daily view shows an incomplete day;
  - responsive checks.

### Clarifications (2026-12-03)
- **Recap "expected" days** count only up to today when the period reaches into the future.
- **Download:** the web app downloads through `apiDownload`, as the PPL-04 error report does.
- **Export headers and status labels** are translated in the API, in the downloader's language
  (`users.locale`). Codes stay untranslated in the JSON views.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #42. No migration, no new dependency.
  - **Ordering:** pages are ordered by name, with a default of 50 rows and a maximum of 100.
  - **The recap period** is up to 3 calendar months.
  - **`EXPORT_TOO_LARGE`** carries `rowCount` and `maxRows`.
  - **Formula escaping:** the `'` prefix applies to CSV only. XLSX cells are written as typed strings,
    which spreadsheets never evaluate as formulas.
  - **File names** follow the language, for example `absensi-rekap-DF-2026-12.xlsx` or
    `attendance-recap-DF-2026-12.xlsx`.
  - **`onLeaveDays`** stays 0 until ATT-13.
  - **The CSV writer** moved to `src/common/export/csv-writer.ts`.
- **Web:** built in erp-web #37.
  - **Breakpoints:** the 11-column recap table starts at 1280 px. Between 768 and 1279 px the recap
    shows as two-column cards. The daily and events tables start at 1024 px.
  - **Toolbar:** "Ekspor" sits in the report toolbar, as an icon only on phones. The period button
    opens the filter sheet.
  - **Defaults and links:** the default period is the current month. Names link to the person's month
    for holders of `attendance.record.read`.
  - **Full-stack check:** `df18.admin` exported `absensi-rekap-DF-2026-12.xlsx`, a valid file.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - exports include coordinates in the events view until anonymization;
  - the recap covers up to 3 months, and the daily and events views up to 31 days.

---

## ATT-11 — Missing clock-out handling

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an employee, I want a reminder when I forgot to clock out, so that my day is recorded correctly.
- As an HR Admin, I want to record a missing clock-out with a reason, so that the pilot can run before
  correction requests exist (ATT-12).
- As an employee, I want to know when a day of mine is incomplete, so that I can sort it out with HR.

### Acceptance criteria
- [ ] Given an open clock-in and the policy's `clockOutReminderMinutes` (default 60), then the employee
      gets one email per day when this much time has passed after the expected end:
  - **fixed schedules:** the scheduled end;
  - **flexible schedules:** the first clock-in plus the required minutes and the break;
  - **days off and holidays:** the first clock-in plus 9 hours.
  
  The email is in the employee's language, says when and where they clocked in, and links to Home.
- [ ] Given `clockOutReminderMinutes` set to `null`, then no reminders are sent.
- [ ] Given a clock-out before the reminder time, then no reminder is sent.
- [ ] Given an incomplete day (ATT-07) in the last 7 days, then the Today card shows "Absensi <tanggal>
      tidak lengkap: tidak ada absen pulang. Hubungi HR." From Phase 3 this links to a correction
      request (ATT-12).
- [ ] Given an HR Admin on an `incomplete` day of an employee (ATT-09 member day or ATT-10 daily view),
      when they choose "Catat absen pulang" with a local time and a reason of at least 10 characters,
      then:
  - an `out` event is added with `source = hr` and the `manual` flag, the reason as its note, no
    location, and the HR Admin as `created_by`;
  - the day is recomputed;
  - the action is audited.
  
  The time must be after the open clock-in and within `maxShiftHours` of it (`422`
  `CLOCK_OUT_TIME_INVALID`).
- [ ] Given a day that is not `incomplete`, then the action returns `409` `DAY_NOT_INCOMPLETE`.
- [ ] Given the employee's day detail (ATT-08), then an HR clock-out shows "Dicatat oleh HR" with the
      reason.

### Business rules and edge cases
- **Channels:** reminders go by email (PLT-03) in Phase 2. In-app and push reminders come with PLT-04
  (Phase 3), using the same trigger.
- **The reminder job** runs every 15 minutes. It marks the day with `clock_out_reminded_at` on
  `attendance_days`, so a person gets at most one reminder a day.
- **No reminder** is sent when the day's open clock-in has already expired (`incomplete`).
- **An HR clock-out** is a new event, never an edit (ATT-04). ATT-12 later lets employees request
  corrections through approvals. This HR action stays for urgent cases.
- **`DAILY_EVENT_LIMIT`** also applies to HR events.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Record a missing clock-out | `attendance.event.manage` (new; `company_admin`, `hr_admin`) | company |
| Set the reminder delay | `attendance.policy.update` | company |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/attendance/employees/{id}/days/{date}/clock-out` | `{ time: "HH:mm", reason }` → `201` with the event and the recomputed day |
| PATCH | `/api/v1/attendance-policy` | Gains `clockOutReminderMinutes` (15–480, or `null` for off) |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Today card notice | Warning row under the state, linking to the day | Same | Same |
| "Catat absen pulang" | Bottom sheet: time field, reason, Save | Dialog | Dialog |
| Kebijakan absensi (ATT-03), section Waktu | "Pengingat absen pulang" switch with the delay in minutes | Same | Same |

### Notifications and jobs
- `attendance.clockout.remind` on the `attendance` queue, every 15 minutes.
- The email template `attendance_clock_out_reminder` in `id` and `en`.

### Audit
- `attendance_event` · `create` with `source: hr` and the reason (no coordinates).
- `attendance_policy` · `update` for the reminder setting.
- Reminder emails are logged by the email queue and are not audited.

### Tests
- Unit: the expected end for fixed, flexible and day-off cases; the time validation of an HR
  clock-out.
- Integration:
  - one reminder per day;
  - no reminder after a clock-out or when turned off;
  - an HR clock-out recomputes the day to `present`;
  - `DAY_NOT_INCOMPLETE`;
  - tenant isolation.
- HTTP: the permission matrix.
- E2E:
  - the incomplete notice on the Today card;
  - an HR Admin records a clock-out and the employee sees "Dicatat oleh HR";
  - the policy switch;
  - responsive checks.
- The email arrives in Mailpit in a full-stack run.

### Clarifications (2026-12-03)
- **Data model:**
  - `attendance_days` gains `clock_out_reminded_at`;
  - `attendance_events.source` gains `hr`, and the flags gain `manual`.
- **The Today response** gains `incompleteDays: [{ date }]`, covering the last 7 days, for the notice.
- **Reminder emails** read the person's email and language through the IAM lookup port. They are
  skipped for disabled accounts.
- **The HR clock-out time** is a local time on the attendance day. A time earlier than the clock-in is
  read as the next day, for a clock-in late in the evening.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #43 (migration `0042`).
  - **The email template** is `attendance_clock_out_reminder`, following the snake_case names of the
    other templates. Its button opens the company's Home.
  - **Email and language** are read from the IAM `UsersService`.
  - **Disabled accounts** are skipped without being marked, so each run checks them again.
  - **The HR clock-out time** must also be before the employee's next event and not in the future.
    `DAILY_EVENT_LIMIT` applies (`409`).
  - **Flags:** the `manual` flag is also added to the day's flags.
  - **`incompleteDays`** covers the last 7 days up to today.
  - **Full-stack check:**
    - the reminder email arrived in Mailpit, and a second run sent nothing;
    - an HR clock-out on the seeded incomplete day turned it into `present` with the `manual` flag.
- **Web:** built in erp-web #37, together with ATT-10.
  - **Today notice:** the card shows one link per incomplete day.
  - **Phones:** the day sheet closes while the HR clock-out sheet is open.
  - **Full-stack check:**
    - Rina saw the incomplete-day notice;
    - `df18.admin` recorded her clock-out at 17:10;
    - Rina then saw "Dicatat oleh HR" and "Hadir", and the notice was gone.

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - HR Admins can record a missing clock-out, with a required reason;
  - the reminder goes by email 60 minutes after the expected end.

---

## ATT-12 — Attendance correction request

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an employee, I want to ask for a missing or wrong clock event to be fixed from my day detail, so
  that my attendance is right without chasing HR.
- As a manager, I want to see the day before and after the correction in my inbox, so that I can judge
  it quickly.
- As an HR Admin, I want every correction to keep the original events and show who asked and who
  approved, so that the record stays trustworthy.
- As an HR Admin, I want to apply a correction directly when an employee cannot, so that urgent cases
  are handled.

### Data model
**`attendance_corrections`** (tenant)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `employee_id` | `uuid` | |
| `local_date` | `date` | The attendance day to correct |
| `timezone` | `text` | The day's attendance timezone (`attendance_days.timezone`, else the current one) |
| `changes` | `jsonb` | 1–6 items: `{ "action": "add", "kind": "in" \| "out", "time": "HH:mm", "nextDay": false }` or `{ "action": "void", "eventId": "<uuid>" }` |
| `reason` | `text` | 10–500 chars |
| `attachment_file_id` | `uuid` null | A `request_attachment` file (PLT-02), as in LEV-04 |
| `status` | `text` | `pending`, `approved`, `rejected`, `cancelled` |
| `origin` | `text` | `self` (through approval) or `hr` (applied directly) |
| `approval_instance_id` | `uuid` null | Composite foreign key into `approval_instances`. Null for `origin = hr` |
| `decided_at`, `decision_note`, `applied_at`, `cancelled_at` | | `decision_note` keeps the rejection reason or the HR note |
| `idempotency_key`, `request_hash` | `text`, `bytea` | Unique on `(company_id, employee_id, idempotency_key)` |
| timestamps, actors | | |

- A partial unique index on `(company_id, employee_id, local_date) WHERE status = 'pending'`.
- Indexes: `(company_id, status, local_date)`, `(company_id, employee_id, local_date)`.
- `erp_app` has no `DELETE`.

**`attendance_event_voids`** (tenant, append-only): `id`, `company_id`, `employee_id`, `event_id`
(unique per company: an event is voided at most once), `correction_id`, `reason`, `created_by`,
`created_at`. `erp_app` has only `SELECT` and `INSERT`.

**Changes to existing tables:**
- `attendance_events` gains `correction_id` (`uuid` null). `source` gains `correction`, and the flags
  gain `correction`. The `UPDATE` grant on `attendance_events` is unchanged.
- The view **`attendance_events_active`** (`security_invoker`, so RLS applies) is
  `attendance_events` without the voided ones. Every reader of clock events uses it, as listed in the
  business rules.
- `attendance_policies` gains `correction_window_days` (default 7, range 1–60) and
  `correction_monthly_limit` (default `null` for no limit, range 1–31).

### Acceptance criteria
- [ ] Given the ATT-08 day detail of a date inside the correction window, then "Ajukan koreksi" shows.
      It was hidden until now. It also opens from:
  - the ATT-11 incomplete-day notice on the Today card, for that date;
  - the ATT-06 "Tidak terkirim" notice, with the rejected event prefilled;
  - APR-02's "Ajukan" sheet ("Koreksi absensi"), which opens `/$company/attendance/corrections/new`
    and asks for the date first.
  
  When a correction for that day is pending, the day shows "Koreksi menunggu persetujuan" with a link
  instead.
- [ ] Given the form, then it lists the day's active events, each with "Ubah jam" (void and add) and
      "Hapus" (void), plus "Tambah absen masuk" and "Tambah absen pulang" with a time. It also asks for
      a reason and an optional attachment.
  - `POST /attendance/corrections/preview` shows the day before and after, for example "Tidak lengkap
    → Hadir · 8 j 0 m", or the rule each change breaks.
- [ ] Given "Kirim koreksi" with an `Idempotency-Key`, then in one tenant transaction, under the
      employee lock:
  1. the rules below are checked;
  2. the correction is inserted as `pending`;
  3. `ApprovalEngine.submit({ requestType: 'attendance_correction', requestId, requesterEmployeeId })`
     is called;
  4. `approval_instance_id` is stored.
  
  The API answers `201`. If every step was skipped, the correction comes back `approved` and already
  applied. Replays and reused keys behave as in ATT-04.
- [ ] Given a rule that fails, then:

  | Code | Status | When |
  |---|---|---|
  | `CORRECTION_DATE_OUT_OF_WINDOW` | 422 | The date is in the future, older than `correction_window_days`, before `attendance_start_date` or outside the employment (`earliestDate`) |
  | `CORRECTION_PENDING_EXISTS` | 409 | A correction for that day is already pending (`correctionId`) |
  | `CORRECTION_LIMIT_REACHED` | 422 | The month's corrections reached `correction_monthly_limit` (`limit`) |
  | `CORRECTION_NO_CHANGES` | 422 | No item, or the items cancel each other out |
  | `CORRECTION_EVENT_INVALID` | 422 | A void names an event that is not an active event of this employee and day |
  | `CORRECTION_SEQUENCE_INVALID` | 422 | The resulting day breaks a sequence rule; one `errors[]` entry per problem (`alternation`, `shift_too_long`, `in_future`, `overlaps_adjacent_day`, `daily_limit`) |
  | `NOT_AN_EMPLOYEE` | 403 | As in ATT-04 |
- [ ] Given `onApproved(ctx, correctionId)`, then, in the decision's transaction:
  1. the employee row is locked, after the engine's instance lock. The correction is read by its own
     ID;
  2. a correction already `approved` is left as it is. One that is not `pending` makes the handler
     throw `409` `CORRECTION_NOT_PENDING`;
  3. the resulting day is validated again against the current active events. If they changed so that
     it breaks a rule, the handler throws `409` `CORRECTION_CONFLICT` and the decision rolls back.
     The approver reads "Absensi hari ini sudah berubah sejak koreksi diajukan. Tolak koreksi ini dan
     minta pegawai mengajukan ulang.";
  4. each void inserts an `attendance_event_voids` row;
  5. each addition inserts an event:
     - `source = correction`, the `correction` flag, and `correction_id`;
     - no location;
     - `occurred_at` from the date, the time and the day's timezone (the next date when `nextDay`);
     - `local_date` = the corrected day;
     - `created_by` = the requester's user;
     - the idempotency key `correction:{id}:{n}`;
  6. the correction becomes `approved` with `applied_at`;
  7. ATT-07 recomputes the day after the commit.
- [ ] Given `onRejected` or `onCancelled`, then the correction becomes `rejected` (keeping the reason) or
      `cancelled`. Nothing changes in the events. Both are idempotent. The requester withdraws with
      `POST /attendance/corrections/{id}/withdraw`, which checks that the caller is the requester and
      calls `ApprovalEngine.cancel`.
- [ ] Given a corrected day, then:
  - the employee's day detail (ATT-08), the member day (ATT-09) and the reports (ATT-10) show voided
    events struck through, with "Dibatalkan lewat koreksi";
  - added events show a "Koreksi" badge and "Disetujui oleh Andi Pratama";
  - the day carries the `correction` flag.
- [ ] Given "Koreksi" in Absensi (`/$company/attendance/corrections`, a sub-tab for holders of
      `attendance.record.read`), then HR lists every correction, filtered by status, a period of up to
      3 months, department and search. Each opens the detail page.
- [ ] Given the detail (`/$company/attendance/corrections/$correctionId`), then it shows:
  - the employee and the date;
  - the day before and after;
  - the reason and the attachment;
  - APR-02's ApprovalTimeline.
  
  Only the requester, the instance's current and past approvers, and holders of
  `attendance.record.read` may read it. Everyone else gets `404`.
- [ ] Given an HR Admin with `attendance.event.manage` on a member day (ATT-09) or a daily row (ATT-10),
      when they choose "Koreksi absensi", then the same form opens with a required "Catatan HR" (at
      least 10 characters). Saving:
  - applies the correction at once, with `origin = hr`, `approved` and no approval instance;
  - audits it;
  - sends the employee `attendance.correction.applied`.
  
  ATT-11's "Catat absen pulang" stays as it is.
- [ ] Given the recap (ATT-10), then each employee row gains `correctedDays`: the days of the period
      with an approved correction.
- [ ] Given company A, then company B's corrections and voids are invisible (isolation suite), and
      `erp_app` cannot change or delete a void.
- [ ] At 360 px the form is full screen with a sticky "Kirim koreksi", the time pickers are bottom
      sheets, and nothing scrolls horizontally.

### Business rules and edge cases
- **New records, never edits.** A wrong event is voided, and a right one is added. The original stays in
  `attendance_events` and is listed, struck through, wherever events are shown to people. "Ubah jam"
  is a void and an addition of the same kind.
- **Active events only.** These readers use `attendance_events_active`:
  - the open clock-in and the alternation checks of ATT-04 and ATT-06;
  - the daily event limit (20 active events);
  - the ATT-07 computation;
  - the clock-out reminder of ATT-11;
  - the team map of ATT-09.
  
  Day details and the events report read all events and mark voided ones. The events report gains
  "Termasuk yang dibatalkan", off by default.
- **The correction window:**
  - the date is from `today − correction_window_days` to today, in the employee's attendance timezone;
  - it is on or after `attendance_start_date`, inside the employment;
  - it is checked at submission only. A correction that waits in the inbox past the window stays
    valid.
- **The monthly limit** counts the employee's pending and approved corrections whose date falls in the
  same calendar month. HR corrections do not count.
- **The resulting day** (active events minus voids plus additions, ordered by time) must:
  - alternate in, out, in, out, starting with `in`;
  - end with `out`, except today while the last clock-in is within `maxShiftHours` (the person is
    still at work);
  - keep every pair within `maxShiftHours`;
  - have no time in the future;
  - have clock-ins on the corrected date. A clock-out may fall on the next date only with `nextDay`;
  - stay after the previous day's last active event and before the next day's first one;
  - hold at most 20 active events.
- **Correction events** carry no coordinates, location or address. They are not geocoded and are left
  out of the map. Their place label is "Koreksi".
- **Any event can be voided**, whatever its source: online, offline, HR, or an earlier correction. A
  void is final. A later correction can add the event back.
- **Leave days** (ATT-13) can be corrected. The day's status follows ATT-13.
- **A pending correction and an HR clock-out** on the same day: the ATT-11 sheet warns "Ada koreksi
  yang menunggu persetujuan untuk hari ini". The correction may then conflict at approval.
- **The requester leaves:** APR-01 cancels pending instances with `requester_left`, and `onCancelled`
  marks the correction `cancelled`.
- **Cards** (`describe`, in `ctx.locale`):
  - title: "Koreksi absensi";
  - subtitle: the changes, for example "+ Pulang 17:00 · Masuk 08:47 → 08:00";
  - period: the corrected date;
  - link: `attendance/corrections/{id}`;
  - facts:
    - "Saat ini: Tidak lengkap";
    - "Setelah koreksi: Hadir, 8 j 0 m";
    - "Alasan";
    - "Lampiran";
    - "Koreksi bulan ini: 2".

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Preview, request and withdraw own corrections | `attendance.correction.create` (new; `employee`) | self |
| Read own corrections | authenticated employee | self |
| List and read every correction | `attendance.record.read` (ATT-09) | company |
| Apply a correction directly | `attendance.event.manage` (ATT-11) | company |
| Approve or reject | the approval engine's assignees (APR-01) | assigned |
| Set the window and the monthly limit | `attendance.policy.update` | company |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/attendance/corrections/preview` | `{ date, changes }` → `{ before: { events, status, workedMinutes, lateMinutes }, after: { … }, errors[] }` |
| POST | `/api/v1/attendance/corrections` | Header `Idempotency-Key`. `{ date, changes, reason, attachmentFileId? }` → `201` the correction |
| GET | `/api/v1/attendance/corrections/{id}` | The detail with the before and after, the approval summary and `can` |
| POST | `/api/v1/attendance/corrections/{id}/withdraw` | → the correction |
| GET | `/api/v1/attendance/corrections/{id}/attachment` | → `{ url, expiresAt, fileName, mimeType }` |
| GET | `/api/v1/me/attendance/corrections` | `?status=&month=&limit=&cursor=` → own corrections |
| GET | `/api/v1/attendance/corrections` | `?status=&from=&to=&departmentId=&q=&limit=&cursor=` → every correction (HR) |
| POST | `/api/v1/attendance/employees/{id}/days/{date}/corrections` | Header `Idempotency-Key`. `{ changes, hrNote }` → `201` an applied correction |
| GET | `/api/v1/me/attendance/days/{date}` | Gains `correction: { id, status } \| null` and `canRequestCorrection` |
| PATCH | `/api/v1/attendance-policy` | Gains `correctionWindowDays` and `correctionMonthlyLimit` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Ajukan koreksi (`/$company/attendance/corrections/new?date=`) | Full-screen form: the date (a picker when missing); the day's events as rows with "Ubah jam" and "Hapus"; "Tambah absen masuk" and "Tambah absen pulang" opening a time sheet (with "Hari berikutnya" for a clock-out); a before/after card; "Alasan"; the attachment field; sticky "Kirim koreksi" | One centered column | Two columns: the events on the left, the before/after card sticky on the right |
| Detail koreksi (`/$company/attendance/corrections/$correctionId`) | Full-screen page: employee, date, StatusBadge, the before/after timeline, reason, attachment, ApprovalTimeline; "Batalkan pengajuan" while pending | Page | Page, or a side panel from the HR list |
| Absensi · Koreksi (`/$company/attendance/corrections`, sub-tab for HR) | Status chips, a period chip and a filter sheet; cards (person, date, change summary, status) | Two-column cards | Table: person, date, changes, status, waiting for, submitted |
| Kebijakan absensi (ATT-03), new section "Koreksi" | "Batas hari koreksi" (days) and "Batas koreksi per bulan" with a "Tanpa batas" switch | Same | Same |

### Notifications and jobs
- The engine sends `approval.requested`, `approval.decided` and `approval.cancelled`.
- `attendance.correction.applied` (category `attendance`; in-app yes, email off, push off), to the
  employee when HR applies a correction. Public text: "HR mengoreksi absensi Anda pada 1 Des 2026."
- No jobs. The day is recomputed on the `attendance-days` queue after the commit.

### Audit
- `attendance_correction` · `create`, `approve`, `reject`, `withdraw`, `apply` (HR), with the changes in
  `metadata`.
- `attendance_event` · `create` with `source: correction` and the correction ID.
- `attendance_event_void` · `create`, with the event ID, its kind and the correction ID.
- No coordinates appear in any of them.

### Tests
- Unit:
  - the resulting-day validation, table-driven: a missing in, a missing out, a changed time, a void of a
    double clock-in, after midnight, today with an open clock-in, the adjacent days, the event limit;
  - the window and the monthly limit;
  - the change summary text.
- Integration:
  - submit, approve, apply: voids and events written, the day recomputed from `incomplete` to `present`;
  - an approval after the day changed fails with `CORRECTION_CONFLICT` and rolls back;
  - voided events are ignored by the open clock-in, the alternation check, the daily limit and the
    computation;
  - `erp_app` cannot update or delete voids;
  - an HR correction is applied without an instance;
  - handlers are idempotent;
  - tenant isolation for both tables.
- HTTP: the permission matrix; every error code.
- E2E:
  - Rina asks to add the missing clock-out of her incomplete day, Andi approves it, and Rina sees
    "Hadir" with the "Koreksi" badge;
  - a changed clock-in time shows struck through;
  - the HR list;
  - responsive checks.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #53 (migrations `0054` and `0055`).
  - **`attendance_corrections`** also stores:
    - `decided_by`, for "Disetujui oleh …";
    - `day_summary`, the day before and after as previewed at submission. It is replaced by the real day
      when the correction is applied, and the detail and cards read it.
  - **Grants:** `erp_app` has no `DELETE` on corrections, and only `SELECT` and `INSERT` on
    `attendance_event_voids`.
  - **The view `attendance_events_active`** (events without voided ones) is created with
    `security_invoker = true`, so RLS on `attendance_events` applies to whoever reads it. Every rule and
    computation reads it:
    - the open clock-in, alternation and daily-limit checks;
    - HR clock-outs and the day computation;
    - the clock-out reminder;
    - the team view and map;
    - the report places and flagged counts.

    Day details, Today and `/me/attendance/events` list every event, with `voided`,
    `voidedByCorrectionId`, `correctionId` and `correctionApprovedBy`.
  - **HR corrections:**
    - they accept any date of the employment up to today, with no window and no monthly limit;
    - they are allowed while a self correction is pending;
    - the HR note is also the correction's `reason`.
  - **HR's preview,** `POST /attendance/employees/{id}/days/{date}/corrections/preview`
    (`attendance.event.manage`), was added in erp-api #56. It answers with the same before and after as
    the employee preview, under HR's rules.
  - **`canRequestCorrection`** ignores the monthly limit. The submission reports it.
  - **The open clock-in exception** applies to any day whose last clock-in is still open, not only
    today, so night shifts can be corrected.
  - **`nextDay` on a clock-in** is refused with `VALIDATION_FAILED`.
  - **Attachments:** `RequestAttachmentUrl` moved to `platform/files` and is shared with leave.
  - **The handler** `attendance_correction` is registered by `AttendanceCorrectionApprovals`.
    - Attendance imports `ApprovalsCoreModule`, and approvals never imports attendance.
    - `onApproved` locks the employee after the instance lock and validates the changes again against
      the current active events.
    - A conflict answers `409` `CORRECTION_CONFLICT`, in the approver's language, and the decision is
      rolled back.
  - **Notification type:** `attendance.correction.applied` (in-app only).
  - **Seed:** a pending correction for Rina Wijaya (DF), adding a 16:30 clock-out to her seeded incomplete
    day.
    - It is created on a fresh database.
    - On an older dev database the incomplete day may already be outside the 7-day window, and the
      seed then skips it. A fresh database (`pnpm db:migrate`, then `pnpm cli db:seed`) has it.
  - **Test fix:** a weekend-date flake in `leave-requests.int.spec.ts` is fixed.
- **Web:** built in erp-web #46.
  - **The correction form** (`/$company/attendance/corrections/new`) opens from:
    - the day detail;
    - the incomplete-day notice;
    - a refused offline event, prefilled;
    - the "Ajukan" sheet, which asks for the date first.
  - **Changes in the form:**
    - "Ubah jam" is sent as a void plus an add;
    - "Hapus" voids an event;
    - "Tambah absen masuk/pulang" opens a time sheet with "Hari berikutnya";
    - at most 6 changes.

    The before and after come from the API preview.
  - **The correction detail** (`/$company/attendance/corrections/$correctionId`) shows the days before and
    after, the decision and the shared `ApprovalTimeline`. Its back link depends on the viewer's
    permission.
  - **HR:**
    - a "Koreksi" sub-tab in Absensi lists every correction;
    - a direct HR correction with "Catatan HR" can be made from a member day or from any daily report
      row. Its before and after come from HR's preview endpoint (erp-web #49);
    - the HR clock-out sheet warns about a pending correction.
  - **Corrected days elsewhere:**
    - voided events are struck through;
    - corrected events are labelled "Koreksi" with "Disetujui oleh …";
    - the recap shows "Dikoreksi";
    - the events report has "Termasuk yang dibatalkan".
  - **The policy page** gains a "Koreksi" section for the window and the monthly limit.
- **Full-stack check (2026-12-04):** Budi asked to change a clock-in, and Siti approved it. Budi's day then
  showed the old event struck through and the new one labelled "Disetujui oleh Siti Rahayu".

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Correction window.** Proposed: 7 days back, configurable from 1 to 60.
2. **Monthly limit.** Proposed: no limit by default, configurable per company.
3. **Showing voided events.** Confirm that a changed time shows the original struck through next to
   the new event, rather than hiding it. Proposed: show it, to people and in reports.
4. **HR corrections.** Proposed: HR with `attendance.event.manage` applies corrections directly,
   without approval, and ATT-11's clock-out action stays.
5. **Conflicts at approval.** Proposed: refuse the approval when the day changed since submission, so
   the approver rejects and the employee submits again.
6. **Attachment.** Proposed: optional for every correction.

---

## ATT-13 — Leave and attendance integration

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As an employee on approved leave, I want my attendance to show "Cuti", not "Tidak hadir", so that my
  record is right.
- As an HR Admin, I want the recap's leave days to match approved leave, including half days, so that
  payroll inputs agree.
- As a manager, I want the team view to show who is on leave today, so that I do not chase them.

### Data model
- `attendance_days` gains:
  - `leave_request_id` (`uuid` null);
  - `leave_portion` (`text` null): `full`, `first_half` or `second_half`.
  
  The status `on_leave` comes into use, and the flags gain `clocked_on_leave`.
- **Interfaces between the modules**
  ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)). Leave depends on
  attendance, so attendance never imports leave:
  - **`LeaveDays`** (a port declared by attendance and implemented by leave, read-only):
    `approvedDays({ employeeIds, from, to })` →
    `[{ employeeId, date, portion, leaveRequestId, leaveTypeName, leaveTypeColor }]`. It returns the
    active days of approved requests only.
  - **`WorkingCalendar`** (an attendance service, exported): `days(employeeId, from, to)` →
    `[{ date, inEmployment, scheduleWorking, holiday, expected }]`. It is ATT-07's "expected to work"
    without leave: the ATT-02 schedule resolver, the ATT-01 calendar and the employment dates in one
    place. LEV-04 counts leave days with it.
  - **`WorkCalendarChanges`** (a hook declared by attendance; leave registers):
    `changed({ companyId, employeeIds \| 'all', from, to })`. It runs in the same transaction as:
    - a holiday added, archived, restored, moved or its observance changed (ATT-01);
    - a schedule assignment that starts or ends, or an edit of a schedule's days (ATT-02).
    
    Listeners enqueue their work after the commit.
  - **`AttendanceDays.recompute(employeeId, dates)`** (an attendance service, exported): queues
    `day.range` after the commit. Leave calls it after approvals, cancellations, recounts and freed
    days.

### Acceptance criteria
- [ ] Given an active day of an approved leave for a full day, then the date's row has:
  - `status = on_leave` and `expected = false`;
  - `leave_request_id` and `leave_portion = full`;
  - zero late, early-out and short minutes.
  
  This holds on any date, including a weekend or a holiday covered by a calendar-day leave such as
  maternity.
- [ ] Given clock events on a full-day leave, then they are still stored and summed into the presence
      and worked minutes. The status stays `on_leave`, and the day gains the flag
      `clocked_on_leave`. The day detail says "Anda absen pada hari cuti. Ajukan pembatalan cuti jika
      Anda bekerja."
- [ ] Given a half-day leave, then:
  - `expected` stays as the schedule says, and `leave_portion` is set;
  - the status comes from the events as usual (`pending`, `open`, `present`, `incomplete`, `absent`);
  - the expected time is halved:
    - **fixed schedules:** the midpoint is `start + (end − start) / 2`, rounded down to the minute. A
      morning leave (`first_half`) moves the lateness threshold to the midpoint plus the grace. An
      afternoon leave (`second_half`) moves the early-out threshold to the midpoint minus the grace;
    - **flexible schedules:** the required minutes are halved, and a morning leave has no lateness
      check.
- [ ] Given a leave approved, cancelled, recounted or with days freed (LEV-05, LEV-08), then the
      affected dates that have rows, or that are today or earlier and on or after
      `attendance_start_date`, are recomputed after the commit. Future dates get their status when
      their row is created.
- [ ] Given the hourly run, then today's row of an employee on a full-day leave is `on_leave`, not
      `pending`, and it never becomes `absent`.
- [ ] Given `GET /me/attendance/today`, then the response gains
      `leave: { requestId, leaveTypeName, portion } | null`. `expectedToWork` is false on a full-day
      leave. The Today card shows:
  - "Hari ini Anda cuti (Cuti tahunan). Absen tetap dicatat." on a full day;
  - "Cuti setengah hari (pagi). Jam kerja Anda mulai 12:30." on a half day.
  
  The clock button stays available, as on holidays.
- [ ] Given My attendance (ATT-08), then:
  - the summary gains a "Cuti" tile (days, in steps of 0.5);
  - the calendar has an `on_leave` dot and a half-day marker;
  - future approved leave days show, built from `LeaveDays` for days without rows;
  - the day detail names the type and portion and links to "Lihat pengajuan cuti".
- [ ] Given the team view (ATT-09), then:
  - the counts gain `onLeave` ("Cuti");
  - people on a full-day leave are listed as "Cuti" with the type name, and are not counted as "Belum
    absen" or "Tidak hadir";
  - people on a half-day leave keep their status, with a "½ cuti" badge.
- [ ] Given the reports (ATT-10), then:
  - the recap's `onLeaveDays` counts full days plus 0.5 per half day;
  - `expectedDays` and `absentDays` count a half-leave day as 0.5;
  - these three become decimal numbers in steps of 0.5, a contract change from today's integers;
  - the daily view shows `on_leave` with the type and portion;
  - the export adds the type to the daily view and keeps the "Cuti" column of the recap.
- [ ] Given the clock-out reminder (ATT-11), then on an afternoon leave the expected end is the midpoint.
      On a full-day leave it follows the day-off rule (the first clock-in plus 9 hours).
- [ ] Given the same inputs, then the computation gives the same rows (idempotent), and company B's
      leave never reaches company A's days (isolation suite).

### Business rules and edge cases
- **Precedence** in the day computation: a full-day leave sets `on_leave` first. Otherwise the ATT-07
  rules apply as before, with the half-day window when `leave_portion` is a half.
- **Only approved leave counts.** Pending leave never changes attendance. Rejected, cancelled and freed
  days stop counting at the next recomputation.
- **Dates match directly.** Leave dates are local calendar dates. They are compared with the attendance
  day's `local_date` without any timezone conversion.
- **Holidays inside a working-day leave** are not leave days (LEV-04). They stay `holiday`.
- **Before `attendance_start_date`,** rows exist only for days with clock events (ATT-07). A leave there
  creates none.
- **Corrections** (ATT-12) on leave days are allowed. The status follows the rules above.
- **Payroll** reads `onLeaveDays` per type from leave (LEV-08), not from attendance. Attendance only
  records that the day was leave.

### Permissions
- None new. The views keep their ATT-08 to ATT-10 permissions.

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/attendance/today` | Gains `leave` |
| GET | `/api/v1/me/attendance/days`, `/{date}` | Days gain `leave: { requestId, leaveTypeName, portion } \| null`; the summary gains `onLeaveDays` |
| GET | `/api/v1/attendance/team` | Counts gain `onLeave`; people gain `leave` |
| GET | `/api/v1/attendance/employees/{id}/days`, `/{date}` | As for `/me` |
| GET | `/api/v1/attendance/reports/recap`, `/daily` | `onLeaveDays`, `expectedDays` and `absentDays` become decimals; daily rows gain `leave` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Today card (ATT-04) | A leave line under the date, with the type and portion | Same | Same |
| My attendance (ATT-08) | "Cuti" tile; `on_leave` dot and half marker in the legend; leave block in the day sheet | Same | Same |
| Team attendance (ATT-09) | "Cuti" count tile; "Cuti" badge with the type; "½ cuti" badge | Same | Same |
| Reports (ATT-10) | "Cuti" in the recap cards; the leave type in daily cards | Same | Recap column "Cuti"; daily column for the leave |

### Notifications and jobs
- None new. Recomputations use the existing `attendance-days` queue (`day.range`).

### Audit
- Computed rows are derived data and are not audited. The leave actions that cause them are audited in
  leave (LEV-05, LEV-08).

### Tests
- Unit: the day computation with leave, as a case table:
  - a full day on a working day, on a weekend (calendar-day leave) and on a holiday;
  - a full day with clock events;
  - a morning and an afternoon leave on fixed and flexible schedules, present, late, early and absent;
  - the recap counts in halves.
- Integration:
  - approving a leave turns a past `absent` day into `on_leave`, and cancelling it turns it back;
  - the hourly run creates today's `on_leave` row;
  - a holiday added inside an approved leave fires `WorkCalendarChanges` and the leave recount;
  - `LeaveDays` returns approved active days only;
  - tenant isolation.
- E2E:
  - Budi's approved leave shows as "Cuti" in his calendar and in Andi's team view;
  - a half day shows "½ cuti";
  - the recap shows 1.5 days of leave;
  - responsive checks.

### Changes to ATT-01 to ATT-11 (with ATT-12 and ATT-13)
The leave and correction features change these earlier behaviours. They are built with ATT-12 and
ATT-13:
- **ATT-01 and ATT-02:**
  - holiday changes, schedule assignments and edits of a schedule's days fire `WorkCalendarChanges`;
  - leave recounts its days through that hook (LEV-05).
- **ATT-04 and ATT-06:**
  - the open clock-in, alternation and daily-limit checks use active (non-voided) events only;
  - the Today response gains `leave`;
  - the "Tidak terkirim" notice links to the correction form.
- **ATT-07:**
  - reads `LeaveDays`, applies half-day windows, and ignores voided events;
  - `attendance_days` gains `leave_request_id` and `leave_portion`;
  - "not on leave" in the module terms means full-day leave.
- **ATT-08:**
  - "Ajukan koreksi" becomes visible;
  - a "Cuti" summary tile;
  - voided events are struck through.
- **ATT-09:** an `onLeave` count; the map uses active events.
- **ATT-10:**
  - `onLeaveDays`, `expectedDays` and `absentDays` become decimals in steps of 0.5, which changes the API
    contract;
  - the recap gains `correctedDays`;
  - the events report gains a voided filter and the `correction` source.
- **ATT-11:**
  - the incomplete notice links to the correction form;
  - the reminder uses active events and the half-day midpoint;
  - the HR clock-out sheet warns about a pending correction.

### Implementation notes (2026-12-04)
- **API:** `WorkingCalendar` and `WorkCalendarChanges` came with LEV-04 in erp-api #51. The rest is
  erp-api #52 (migration `0053`).
  - **`LeaveDays`** lives in `src/attendance/leave/leave-days.ts`. Leave implements it in
    `LeaveAttendanceDays`, registered in `onModuleInit`. Without a registered source it returns `[]`.
  - **`attendance_days`** gains `leave_request_id` and `leave_portion`.
    - Both are null or both are set.
    - There is no foreign key to `leave_requests`, because attendance never depends on leave.
    - The flags check is re-created with `clocked_on_leave`.
  - **`AttendanceDayLeave`** also carries `leaveTypeColor`, so the web can colour leave days. This is an
    addition to `{ requestId, leaveTypeName, portion }`.
  - **Day-level `flags`** use a new `AttendanceDayFlag` enum, because `clocked_on_leave` is a day flag,
    not an event flag. This applies to days, team people and daily report rows.
  - **Where `leave` comes from:** for a stored row, the row's own leave columns, with the type name from
    the approved days. If the request has no approved days left and the row has not been recomputed
    yet, `leave` is `null` for that short window.
  - **Older rows:** rows computed before this change pick up their leave on their next recomputation.
    Run `POST /api/v1/attendance/days/recompute` for past periods with approved leave.
  - **Two half days** from different requests on the same date count as a full day, named after the
    morning request.
  - **The daily export** gains a "Cuti" / "Leave" column after the status, for example
    `Cuti tahunan (½ hari, pagi)`.
- **Web:** built in erp-web #45.
  - **Today card:**
    - the leave line sits under the date, and a full day of leave replaces the day-off notice;
    - the card works out the half-day midpoint from the schedule, with the same formula as the API;
    - an afternoon leave reads "Cuti setengah hari (siang). Jam kerja Anda selesai 12:30.";
    - a flexible schedule reads "Waktu kerja wajib Anda 4 jam".

    The spec gave neither text. The clock button stays available.
  - **The daily report table** has its own "Cuti" column from 1280 px. From 1024 to 1279 px the leave
    shows under the status, because the fixed-width table would be too tight.
  - **The clocked-on-leave hint** reads "Ada absen pada hari cuti ini." on the team and HR views,
    because the spec's text addresses the employee.
  - **Leave colours:** `leaveTypeColor` is typed `string` in the API, so unknown values show gray
    (`asLeaveColor`).
  - **A date-dependent ATT-09 e2e test** ("opens Dewi's day") passed only on the 3rd of a month. It now
    checks the day's events section.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. **Clock events on a full-day leave.** Proposed: the day stays "Cuti", with the flag
   `clocked_on_leave`, and the employee may ask to cancel the leave. The alternative is "Hadir" with an
   automatic refund.
2. **Half-day window.** Proposed: the midpoint of the scheduled day for fixed schedules, and half the
   required minutes for flexible ones.
3. **Recap counts in halves.** Proposed: `onLeaveDays`, `expectedDays` and `absentDays` become
   decimals in steps of 0.5.
4. **Calendar-day leave over weekends.** Proposed: maternity and similar leave show "Cuti" on every
   date, weekends and holidays included.
