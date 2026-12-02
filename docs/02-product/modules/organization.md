# Organization

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

The organization module models the **group** (Duta Firza Group, the platform level) and its
**companies** (the tenants), and gives every request its tenant context. Later features add each
company's structure: work locations (ORG-04), departments (ORG-05), positions and job levels (ORG-06)
and company settings (ORG-07).

- **Users:** the Group Super Admin manages the group profile and companies. Company Admins see their
  own company's profile. Every signed-in user picks an active company in the company switcher.
- **Relations:** identity and roles come from [identity-and-access.md](identity-and-access.md). Every
  mutation writes to the audit log ([platform-services.md](platform-services.md), PLT-01). People
  (`employees`) arrive in PPL-01 and become a second way to be a member of a company.
- **Tenancy:** `group_settings` and `companies` are group-scoped (no `company_id`, no RLS). Everything a
  company owns is tenant-scoped. Database contexts follow [ADR 0009](../../adr/0009-rls-session-contexts.md).

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md).

**`group_settings`** (group-scoped, exactly one row)

| Column | Type | Rules |
|---|---|---|
| `id` | `smallint` PK | Always `1` (`CHECK (id = 1)`) |
| `name` | `text` | Required, 2–100 chars. Default "Duta Firza Group" |
| `logo_file_id` | `uuid` null | References `files(id)` once PLT-02 exists |
| `default_timezone` | `text` | One of `Asia/Jakarta`, `Asia/Makassar`, `Asia/Jayapura`. Default `Asia/Jakarta` |
| `default_locale` | `text` | `id` or `en`. Default `id` |
| `updated_at`, `updated_by` | | `updated_by` references `users(id)`, null when set by the CLI |

**`companies`** (group-scoped)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | `uuidv7()` |
| `code` | `text` UNIQUE | 2–10 chars, `^[A-Z][A-Z0-9]{1,9}$`, stored upper case, **immutable** after creation. Lower case in URLs (`/df18/...`). Reserved: `API`, `AUTH`, `GROUP`, `LOGIN`, `LOGOUT`, `ME`, `SETTINGS`, `ADMIN`, `PUBLIC`, `STATIC`, `ASSETS` |
| `legal_name` | `text` | Required, 2–200 chars (for example "PT Duta Firza Mulia") |
| `display_name` | `text` | Required, 2–60 chars (short name shown in the UI) |
| `parent_company_id` | `uuid` null | References `companies(id)`. Not itself, and no cycles. Display and grouping only |
| `logo_file_id` | `uuid` null | Set once PLT-02 exists |
| `brand_color` | `text` null | `#RRGGBB`. Identity cue only (avatar ring, switcher dot) |
| `default_timezone` | `text` | Same allowed values as the group. Defaults to the group default |
| `address` | `text` null | Up to 500 chars |
| `tax_id` | `text` null | NPWP, stored as 15 or 16 digits, shown formatted. Unique when set |
| `status` | `text` | `active` or `archived` (`CHECK`) |
| `archived_at`, `archived_by` | null | Set together with `status = 'archived'` |
| `created_at`, `created_by`, `updated_at`, `updated_by` | | |

Indexes: `UNIQUE (code)`, `UNIQUE (tax_id) WHERE tax_id IS NOT NULL`, `(parent_company_id)`,
`(status)`.

---

## ORG-01 — Group profile and bootstrap

**Status:** approved · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As the person installing the ERP, I want one command that creates the group and the first Group
  Super Admin, so that I can sign in without any public sign-up.
- As a Group Super Admin, I want to edit the group name, logo, default timezone and default language,
  so that new companies and the login page start from the right defaults.
- As anyone opening the app, I want the login page to show the group's name and logo, so that I know I
  am in the right place.

### Acceptance criteria
- [ ] Given an empty database, when `pnpm cli bootstrap --email <email> --name "<full name>"` runs and
      a valid password is entered twice, then the `group_settings` row exists, the user exists with an
      argon2id hash, the user holds the Group Super Admin role, and three audit entries are written with
      `actor_type = 'cli'`.
- [ ] Given the group already exists, when `bootstrap` runs again with another email, then only the new
      user and role assignment are created (the command is idempotent), and the group name is left
      unchanged unless `--group-name` is passed.
- [ ] Given `bootstrap` runs with an email that already exists, then the existing user gets the role,
      and the password changes only if `--reset-password` is passed.
- [ ] Given a password shorter than 10 characters or on the common-password list, then the CLI refuses
      it and asks again.
- [ ] Given a Group Super Admin, when they open Group settings and save a new name, timezone or
      language, then the change persists, is audited with before and after values, and the login page
      shows the new name.
- [ ] Given a user without `org.group_settings.update`, when they call `PATCH /api/v1/group/settings`,
      then the API returns `403`.
- [ ] Given no session, when the login page loads, then `GET /api/v1/branding` returns the group name,
      logo URL (or `null`) and default locale.

### Business rules and edge cases
- There is no public sign-up. Accounts are created only by the CLI, by a Group Super Admin (ORG-02) or
  by invitation (IAM-03).
- The CLI connects with the **runtime** role (`erp_app`) after migrations have run. It is the only
  writer that may leave `actor_user_id` empty, and it records `actor_type = 'cli'`.
- For automation, `--password-stdin` reads the password from standard input. The password is never
  accepted as a command-line argument, and it is never logged.
- `group_settings` always has exactly one row. The first migration inserts the default row.
- New companies default their timezone to `group_settings.default_timezone` (ORG-02). Changing the
  group default does not change existing companies.
- The logo can be uploaded once PLT-02 lands. Until then the UI shows the group initials, and the API
  rejects `logoFileId`.
- Extra CLI commands for local and staging use, which also write audit entries:
  - `pnpm cli user:set-password --email <email>` is a break-glass reset until IAM-02 exists. It revokes
    the user's sessions.
  - `pnpm cli db:seed` (development only, refuses when `NODE_ENV=production`) creates demo data. The
    contents are listed under ORG-02.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Read group settings | `org.group_settings.read` (group) | group |
| Update group settings | `org.group_settings.update` (group) | group |
| Read branding (login page) | public | — |
| Bootstrap and CLI commands | server access | — |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/branding` | Public: `{ groupName, logoUrl, defaultLocale }` |
| GET | `/api/v1/group/settings` | Read group settings |
| PATCH | `/api/v1/group/settings` | Update `name`, `defaultTimezone`, `defaultLocale` (and `logoFileId` after PLT-02) |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Group settings (`/group/settings`) | Full-screen form, sticky Save button above the tab bar, logo as an avatar with initials | Form in the main column | Settings layout: section nav on the left, form on the right, Save in the page header |

### Notifications and jobs
- None.

### Audit
- `group_settings` · `update` (changed fields with before and after values).
- `user` · `create` and `role_assignment` · `create` from the CLI, with `actor_type = 'cli'`.
- `user` · `password_reset` from `user:set-password` (no password data).

### Tests
- Unit: password policy (length, common list); validation of the timezone and locale enums.
- Integration: `bootstrap` on an empty DB and when re-run (idempotency); `--reset-password`;
  `--password-stdin`; audit rows written in the same transaction (a failed step leaves nothing behind);
  `db:seed` refuses in production.
- HTTP: `GET /branding` is public; `GET` and `PATCH /group/settings` return `401` without a session,
  `403` without the permission, and `200` for a Group Super Admin; unknown fields return `422`.
- E2E: a super admin edits the group name and sees it on the login page after logging out.

### Open questions
- Resolved 2026-12-02: the seeded group name is "Duta Firza Group".

---

## ORG-02 — Company management

**Status:** approved · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As a Group Super Admin, I want to create a company with its code, names, timezone and optional parent,
  so that it can start using the ERP.
- As a Group Super Admin, I want to edit and archive companies, so that the list stays accurate without
  losing history.
- As a Group Super Admin, I want to assign and remove Company Admins, so that each company can manage
  itself.
- As a Company Admin, I want to see my company's profile, so that I can check its official data.

### Acceptance criteria
- [ ] Given a Group Super Admin, when they create a company with a valid, unused code, then the
      company exists with `status = 'active'`, its timezone defaults to the group default, and the
      creation is audited.
- [ ] Given a code that is taken, reserved, lower case or malformed, then the API returns `422` with a
      field error on `code` (`COMPANY_CODE_TAKEN`, `COMPANY_CODE_RESERVED` or `COMPANY_CODE_INVALID`).
- [ ] Given an existing company, when its `code` is sent in an update, then the API returns `422`
      `COMPANY_CODE_IMMUTABLE`.
- [ ] Given a parent that would create a cycle (A → B → A) or point to itself, then the API returns
      `422` `COMPANY_PARENT_CYCLE`.
- [ ] Given an active company, when the super admin archives it after confirming the company code,
      then its status is `archived`, it disappears from every company switcher, and its members get
      `403` `COMPANY_ARCHIVED` on its tenant endpoints. Unarchiving restores access.
- [ ] Given a company, when the super admin assigns the Company Admin role to an existing user, then the
      user sees the company in their switcher after their next `/me` refresh, and the change is audited.
- [ ] Given a Company Admin, when they open their company profile, then they see it read-only. They
      cannot see other companies or edit the profile.
- [ ] On mobile, the company list renders as cards with no horizontal scroll at 360 px. On desktop it
      renders as a table with search and a status filter.

### Business rules and edge cases
- Codes are immutable because they appear in URLs, emails and exports. Correcting a code later is a
  maintenance task, not a UI action.
- Companies are never hard-deleted. Archived companies keep all data. Super admins can still open them
  (read and write, audited) and unarchive them.
- Archiving does not cascade. Child companies stay active, and their parent is shown as "(archived)".
- Assigning a Company Admin works only for **existing users**. Creating accounts by email is IAM-03
  (invitations). Until then, accounts come from the CLI or `db:seed`.
- The super admin may remove the last Company Admin of a company. The UI warns first. A Company Admin
  removing admins is covered by IAM-05.
- Each user list for a company is read inside that company's tenant context (ADR 0009), so the group
  endpoints open a tenant transaction for the company in the path after the group permission check.
- `tax_id` input accepts dots and dashes, which are stripped before validation.
- Development seed (`pnpm cli db:seed`):
  - the group;
  - a Group Super Admin (`admin@example.test`);
  - companies DF, DF18 and DFT (DFT with parent DF), with timezones Asia/Jakarta, Asia/Jakarta and
    Asia/Makassar;
  - a Company Admin for DF18 who also holds the HR Admin role in DF.
  
  PPL-01 extends the seed with employees, including one person employed by two companies (see
  [testing.md](../../04-engineering/testing.md)).

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| List and read all companies | `org.company.read` (group) | group |
| Read own company profile | `org.company.read` (company) | company |
| Create company | `org.company.create` (group) | group |
| Update company | `org.company.update` (group) | group |
| Archive or unarchive | `org.company.archive` (group) | group |
| List, assign and remove Company Admins | `iam.role_assignment.manage` (group) | the company in the path |
| Search users to assign | `iam.user.read` (group) | group |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/group/companies` | List with `?query=&status=&limit=&cursor=` |
| POST | `/api/v1/group/companies` | Create |
| GET | `/api/v1/group/companies/{id}` | Detail, including the parent and child summaries |
| PATCH | `/api/v1/group/companies/{id}` | Update (any field except `code`) |
| POST | `/api/v1/group/companies/{id}/archive` | Archive (body: `{ confirmCode }`) |
| POST | `/api/v1/group/companies/{id}/unarchive` | Unarchive |
| GET | `/api/v1/group/companies/{id}/admins` | List Company Admins |
| POST | `/api/v1/group/companies/{id}/admins` | Assign: `{ userId }` |
| DELETE | `/api/v1/group/companies/{id}/admins/{userId}` | Remove |
| GET | `/api/v1/group/users` | Search users by name or email: `?query=&limit=&cursor=` |
| GET | `/api/v1/company` | Tenant context (`X-Company-Id`): the active company's profile |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Companies (`/group/companies`) | Card list (initials or logo with brand dot, display name, code, status badge), search field, filter sheet, sticky "Add company" button | Card or compact table | Table (code, display name, legal name, parent, timezone, status) with search, status filter and an "Add company" button in the header |
| Create or edit company | Full-screen form with a sticky Save button | Dialog | Dialog or side panel |
| Company detail (`/group/companies/{id}`) | Full-screen page with "Profile" and "Admins" tabs; actions in the "⋯" menu | List/detail split | Detail in a side panel or page, tabs at the top |
| Archive confirmation | ConfirmSheet that asks for the company code | Alert dialog | Alert dialog |
| Assign admin | Bottom sheet with user search (ListItem results) | Dialog | Dialog |
| My company (`/{code}/settings/company`) | Read-only profile card | Same | Same, in the settings layout |

### Notifications and jobs
- None in this feature. Email to a newly assigned admin comes with PLT-03 and IAM-03.

### Audit
- `company` · `create`, `update` (field diff), `archive`, `unarchive`.
- `role_assignment` · `create` and `delete` for Company Admin assignments, with `company_id` set.

### Tests
- Unit: code validation (pattern, reserved list, upper case), parent-cycle detection, NPWP
  normalization.
- Integration: create, update, archive and unarchive with their audit rows; unique code and NPWP;
  an archived company blocks the tenant context for members but not for super admins.
- HTTP: every group endpoint returns `401` without a session and `403` for a Company Admin; validation
  errors return `422` with field paths; the admin assignment shows up in the target user's `/me`.
- E2E: a super admin creates DF18, assigns an admin, and the admin logs in and sees DF18 in the switcher;
  responsive checks for the list and form at 360, 768 and 1280 px.

### Open questions
- Open: the codes, legal names and display names of DF, DF18, DFT, DSAI and ADIGSI, for staging and
  production data. The development seed uses placeholder names until the owner supplies them.
- Open: whether the holding company employs staff directly (if so, add it as a company, for example
  `DFG`).
- Resolved 2026-12-02: company codes are immutable from the UI.

---

## ORG-03 — Tenant context

**Status:** approved · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As a user with roles or jobs in several companies, I want to switch the active company, so that I
  see the right data, menus and rules for each one.
- As a Group Super Admin, I want to open any company, so that I can help it, with my access recorded.
- As the platform, I want every tenant request isolated by the API and by the database, so that one
  company can never see another company's data, even when the code has a bug.

### Acceptance criteria
- [ ] Given a user who is a member of DF18, when they call a tenant endpoint with
      `X-Company-Id: <DF18 id>`, then it succeeds and every query runs in a transaction where
      `app.company_id` is DF18.
- [ ] Given a tenant endpoint, when it is called without `X-Company-Id`, with a malformed ID, with a
      company that does not exist, or with a company the user is not a member of, then the API returns
      `403` (`TENANT_REQUIRED` or `TENANT_FORBIDDEN`) and never reveals whether the company exists.
- [ ] Given an archived company, when a member calls its tenant endpoints, then the API returns `403`
      `COMPANY_ARCHIVED`. A Group Super Admin still gets through.
- [ ] Given a Group Super Admin opening a company they are not a member of, then the first request each
      day for that session and company writes a `tenant` · `access` audit entry.
- [ ] Given `GET /api/v1/me`, then the response lists every company the user can open (active
      companies only, every company for a super admin), each with its code, display name, brand color,
      the user's roles there and the effective permissions there.
- [ ] Given the web app at `/{code}/...`, when the code belongs to one of the user's companies, then the
      fetch wrapper sends that company's ID as `X-Company-Id`. An unknown code shows a not-found page,
      and a company the user cannot open shows a no-access page.
- [ ] Given the company switcher, when the user picks another company, then the URL prefix changes, the
      company-scoped query caches are cleared, and the choice is remembered for the next visit to `/`.
- [ ] Given the isolation suite, for every tenant table, data created in company A cannot be read,
      updated or deleted from company B, at the repository level (RLS) and over HTTP.

### Business rules and edge cases
- **Membership** in a company means one of these:
  - an active company role assignment (IAM-05);
  - an active employment (PPL-01, which adds this rule);
  - a group role granting `org.company.access_any` (the Group Super Admin role).
- **Contexts** follow [ADR 0009](../../adr/0009-rls-session-contexts.md):
  - `withTenant(companyId)` sets `app.company_id` and `app.user_id`.
  - `withSelf()` sets `app.user_id` for cross-company reads of the user's own rows.
  - `withGroupScope()` sets `app.scope = 'group'` for mixed platform tables.
  
  Each is a transaction helper in one place, and nothing else calls `set_config`.
- Repositories always filter by `company_id` explicitly as well. RLS is the safety net.
- Tenant endpoints opt in with a decorator (for example `@TenantScoped()`). Endpoints without it run in
  no context and cannot see tenant rows.
- BullMQ jobs that touch tenant data carry `companyId` and use `withTenant` per company.
- `/` resolves in this order:
  1. the last company used on this device, if the user can still open it;
  2. the only company, if there is one;
  3. a company picker page, if there are several;
  4. `/group` for a super admin with no company;
  5. otherwise a "no company yet" empty state.
- Company codes in URLs are case-insensitive and normalized to lower case.
- The `/me` response is cached by TanStack Query and refetched on window focus and after any role
  change, so a removed membership takes effect within one refetch. The API always enforces it anyway.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Use a company's tenant endpoints | membership (see the rules above) | company |
| Open any company as a super admin | Group Super Admin role (audited) | company |
| Read own companies (`/me`) | authenticated | self |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me` | Extends IAM-01's response with `companies[]`: `{ id, code, displayName, brandColor, roles[], permissions[] }` |
| (all tenant endpoints) | `X-Company-Id` header | Required. Errors: `TENANT_REQUIRED`, `TENANT_FORBIDDEN`, `COMPANY_ARCHIVED` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Company switcher | The top app bar shows the active company (code + brand dot ▾); tapping opens a bottom sheet listing companies (ListItem with brand dot, display name, code, roles) | Popover from the icon rail header | Popover from the sidebar header |
| Company picker (`/`) | Full-screen list of companies | Centered list | Centered card list |
| No access / not found | EmptyState with a "Switch company" action | Same | Same |

### Notifications and jobs
- None.

### Audit
- `tenant` · `access` for a Group Super Admin who opens a company they are not a member of (at most
  once per session, company and day).

### Tests
- Unit: membership resolution; the `/` redirect rules; company-code normalization.
- Integration:
  - the three context helpers (settings are transaction-local and gone after commit, so the next
    pooled transaction sees nothing);
  - a tenant table without a tenant context returns no rows;
  - the self policy returns only the user's rows and is read-only;
  - the group policy works on mixed platform tables only;
  - the global guard: every table with `company_id` has RLS enabled and forced, and every policy name
    follows the convention.
- Isolation suite: a reusable helper (`expectTenantIsolation(table, factory)`) that every tenant table's
  tests call; the first users are `company_role_assignments` and `audit_logs`.
- HTTP: the error matrix (missing, malformed, unknown, not a member, archived) for one tenant endpoint;
  super-admin access writes one audit entry per day.
- E2E: a user with two companies switches between them and sees the URL prefix change and data
  refresh; a direct link to another company's URL shows the no-access page.

### Open questions
- None. [ADR 0009](../../adr/0009-rls-session-contexts.md) was accepted on 2026-12-02.
