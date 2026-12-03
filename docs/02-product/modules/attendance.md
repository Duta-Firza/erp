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
| `flags` | `text[]` | `outside_location`, `low_accuracy`, `no_location`; later `offline` (ATT-06) |
| `source` | `text` | `online` now; `offline` (ATT-06) and `native` later |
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

`attendance_days` (ATT-07) is specified with ATT-07.

---

## ATT-01 — Holiday calendar

**Status:** spec · **Owner approval:** approved · **Approved on:** 2026-12-03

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
- **Collective leave:** observing it as a day off is the default. Whether it deducts annual leave is a
  leave-policy question (LEV-02, Phase 3).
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

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - the Group Super Admin enters the official dates each year, and the dev seed has samples only;
  - there are no location or regional holidays in the MVP;
  - collective leave is a day off by default, switchable per date per company.

---

## ATT-02 — Work schedules

**Status:** spec · **Owner approval:** approved · **Approved on:** 2026-12-03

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

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - no overnight schedules in the MVP;
  - the default schedule runs 08:00–17:00 with a 60-minute break and no grace period.

---

## ATT-03 — Attendance policy

**Status:** spec · **Owner approval:** approved · **Approved on:** 2026-12-03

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

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - coordinates are kept for 365 days, and the daily status without limit;
  - a clock-in that is too early is refused, and admins can turn the limit off;
  - only `office` employees are flagged outside a work location.

---

## ATT-04 — Clock in / clock out

**Status:** spec · **Owner approval:** approved · **Approved on:** 2026-12-03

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
  applies `locationRetentionDays` and writes one audit entry per company and run, with the count.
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

### Open questions
- None. The owner approved the defaults on 2026-12-03:
  - the attendance timezone is the assigned work location's, else the company's; this refines ORG-04;
  - a person in two companies clocks in separately in each, in the active company;
  - several in/out pairs per day are allowed, up to 20 events.
