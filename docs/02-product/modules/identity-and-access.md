# Identity and Access

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

This module covers who a person is (`users`), how they sign in (`sessions`, IAM-01 to IAM-04) and what
they may do (roles and permissions, IAM-05). The architecture is in
[identity-and-access.md](../../01-architecture/identity-and-access.md) and
[ADR 0005](../../adr/0005-session-based-authentication.md).

- A **user** is one real person with one login, global across the group. Employments (`employees`,
  PPL-01) attach that person to companies. Person data is never copied per company.
- **Roles** bundle **permissions**. A role is assigned either at group scope (applies to the platform
  and every company) or at company scope (applies to one company).
- Every mutation writes to the audit log ([platform-services.md](platform-services.md), PLT-01).
  Database contexts follow [ADR 0009](../../adr/0009-rls-session-contexts.md).

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md).

**`users`** (group-scoped)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | `uuidv7()` |
| `email` | `citext` UNIQUE | Required, valid email, stored trimmed |
| `password_hash` | `text` null | argon2id (PHC string). Null until a password is set (invitation, IAM-03) |
| `full_name` | `text` | Required, 2–120 chars |
| `phone` | `text` null | E.164 |
| `avatar_file_id` | `uuid` null | Once PLT-02 exists |
| `locale` | `text` | `id` or `en`. Default from `group_settings.default_locale` |
| `status` | `text` | `active`, `disabled` (`CHECK`). Disabled users cannot sign in, and their sessions are revoked |
| `last_login_at` | `timestamptz` null | |
| `password_changed_at` | `timestamptz` null | |
| `created_at`, `updated_at` | | |

**`sessions`** (group-scoped)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | |
| `user_id` | `uuid` | References `users(id)`. Indexed |
| `token_hash` | `bytea` UNIQUE | SHA-256 of the 256-bit random token. The token itself is never stored |
| `user_agent` | `text` null | Truncated to 500 chars |
| `ip` | `inet` null | |
| `created_at`, `last_seen_at` | `timestamptz` | |
| `expires_at` | `timestamptz` | Sliding: `min(now + idle timeout, absolute_expires_at)` |
| `absolute_expires_at` | `timestamptz` | `created_at + maximum lifetime` |
| `revoked_at`, `revoked_reason` | null | Reasons: `logout`, `password_reset`, `user_disabled`, `revoked_by_user`, `revoked_by_admin` |

**`permissions`** (group-scoped, synced from code)

| Column | Type | Rules |
|---|---|---|
| `code` | `text` PK | `<module>.<resource>.<action>` |
| `module` | `text` | `iam`, `org`, `people`, `platform`, `attendance`, `approvals`, `leave` |
| `scope` | `text` | `group` (grantable only by group roles) or `company` (grantable by company roles and evaluated against the active company) |
| `description` | `text` | English, for admins and developers |
| `deprecated_at` | `timestamptz` null | Set when a code disappears from the catalog. Never deleted |

**`roles`** (group-scoped; MVP has system roles only)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | |
| `code` | `text` UNIQUE | `group_super_admin`, `company_admin`, `hr_admin`, `employee` |
| `scope` | `text` | `group` or `company` |
| `is_system` | `boolean` | `true` for every MVP role. System roles cannot be edited from the UI |
| `created_at` | | |

Role names are i18n keys in the web app (`roles.company_admin`), not database text. Custom roles per
company come after the MVP and will add a nullable `company_id` with RLS.

**`role_permissions`** (group-scoped, synced from code): `role_id`, `permission_code`, primary key on
both.

**`group_role_assignments`** (group-scoped): `id`, `user_id`, `role_id` (must be a group-scope role),
`created_at`, `created_by`. `UNIQUE (user_id, role_id)`.

**`company_role_assignments`** (tenant-scoped): `id`, `company_id`, `user_id`, `role_id` (must be a
company-scope role, and not `employee`, which is implicit), `created_at`, `created_by`.
`UNIQUE (company_id, user_id, role_id)`. Indexes `(company_id, role_id)` and `(user_id)`. RLS is forced,
with the tenant policy plus the read-only self policy (ADR 0009), so `/me` can list a user's roles across
companies.

---

## IAM-01 — Login and sessions

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As an employee, I want to sign in once on my phone and stay signed in, so that clocking in each day is
  quick.
- As a user, I want to sign out, so that nobody else can use my session on a shared device.
- As the platform, I want brute-force attempts slowed down and blocked, so that accounts stay safe.

### Acceptance criteria
- [ ] Given an active user with a password, when they submit the right email (any letter case) and
      password, then the API returns `200` with the user summary and sets the `erp_session` cookie
      (`HttpOnly`, `Secure`, `SameSite=Lax`, `Path=/`), and `last_login_at` is updated.
- [ ] Given a wrong password **or** an unknown email, then the API returns `401` `INVALID_CREDENTIALS`
      with the same message and similar timing, so account existence is not revealed.
- [ ] Given 5 consecutive failures for one email within 15 minutes, then further attempts for that email
      return `429` `TOO_MANY_ATTEMPTS` with `Retry-After` for 15 minutes, whether or not the account
      exists. A successful login resets the counter.
- [ ] Given 20 failed attempts from one IP within 15 minutes, then that IP gets `429` for the rest of
      the window.
- [ ] Given a disabled user who enters the right password, then the API returns `403`
      `ACCOUNT_DISABLED`. With a wrong password they get the normal `401`.
- [ ] Given a valid session, when any authenticated endpoint is called, then the session's expiry
      slides (at most one DB write per 5 minutes per session), up to the absolute maximum lifetime.
- [ ] Given an expired, revoked or unknown session cookie, then authenticated endpoints return `401`
      `UNAUTHENTICATED`, and the web app sends the user to `/login?redirect=<current path>`.
- [ ] Given a signed-in user, when they sign out, then the session is revoked, the cookie is cleared,
      and the old token no longer works.
- [ ] Given a state-changing request (`POST`, `PUT`, `PATCH`, `DELETE`) whose `Origin` header is not
      the app's origin, then the API returns `403` `ORIGIN_NOT_ALLOWED`.
- [ ] Given `GET /api/v1/me` with a valid session, then it returns the user's profile, group roles and
      group permissions. ORG-03 adds the companies.
- [ ] The login page works at 360 px with the on-screen keyboard open, shows the group branding, and
      lets the user switch between Indonesian and English.

### Business rules and edge cases
- Email is matched case-insensitively (`citext`) after trimming.
- Passwords are verified with argon2id. For an unknown email the server still verifies against a dummy
  hash, to keep timing similar. If the stored hash uses outdated parameters, it is rehashed on
  successful login.
- **Session lifetime** (configurable): idle timeout `SESSION_IDLE_DAYS` (default **30**) and maximum
  lifetime `SESSION_MAX_DAYS` (default **90**). After the maximum, the user signs in again.
- Login always creates a **new** session (no fixation). A user may have many sessions, one per device.
- The cookie's `Secure` flag can be turned off with `COOKIE_SECURE=false` for local HTTP development
  only. Startup refuses `false` when `NODE_ENV=production`.
- **CSRF:** a `SameSite=Lax` cookie, a same-origin deployment, and an `Origin` (or
  `Sec-Fetch-Site: same-origin`) check on state-changing requests against `APP_ORIGIN`.
- Rate-limit counters live in Redis, keyed by a hash of the normalized email and by IP. Thresholds are
  configurable. When Redis is down, login fails closed with `503`.
- `/api/v1/auth/login` is the only way to create a session in this feature. Password reset (IAM-02),
  invitations (IAM-03) and device management (IAM-04) come later.
- Every endpoint requires a session by default. Public endpoints opt out explicitly (`@Public()`):
  health, branding and login.
- Raw email input from failed logins is never stored or logged, because users sometimes type their
  password into the email field. Logs carry the email hash.
- A redirect target after login must be a same-origin path. Anything else falls back to `/`.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Sign in, sign out | public / authenticated | self |
| Read own profile (`/me`) | authenticated | self |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/auth/login` | `{ email, password }` → `200 { user }` and `Set-Cookie`; `401`, `403`, `429` |
| POST | `/api/v1/auth/logout` | Revoke the current session, clear the cookie → `204` |
| GET | `/api/v1/me` | `{ user: { id, email, fullName, locale, avatarUrl }, groupRoles[], groupPermissions[], companies[] }` (`companies[]` is filled by ORG-03) |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Login (`/login`) | Full-screen: group logo or initials and name on top, email and password fields (`autocomplete="username"` / `"current-password"`, show/hide password), full-width "Masuk" button, language switch at the bottom; safe areas respected | Centered card | Centered card on a neutral background |
| Sign out | "Keluar" in the More tab, with a ConfirmSheet | In the user menu | In the user menu |
| Session expired | Toast "Sesi Anda telah berakhir. Silakan masuk kembali." and redirect to login | Same | Same |

### Notifications and jobs
- Daily BullMQ job `iam.sessions.purge`: deletes sessions whose `absolute_expires_at` or `revoked_at`
  is more than 30 days in the past.

### Audit
- `user` · `login` (session ID, IP, user agent).
- `user` · `logout`.
- `user` · `login_failed`, only when the email belongs to an existing user. Records the user ID, never
  the input.
- `user` · `login_locked`, when the per-email lock starts for an existing user.

### Tests
- Unit: sliding-expiry math; redirect-target validation; Origin check.
- Integration:
  - session create, lookup by token hash, slide, expiry and revoke;
  - the rehash path for outdated hashes;
  - rate limits and lockout with Testcontainers Redis, including the fail-closed `503`;
  - the purge job.
- HTTP: the login matrix (success, wrong password, unknown email, disabled, locked, IP-limited); the
  cookie attributes; logout invalidates the token; `401` on every non-public endpoint without a cookie;
  `ORIGIN_NOT_ALLOWED`.
- E2E: log in, reload and stay signed in, log out and get sent to login; a deep link redirects back after
  login; responsive checks for the login page at 360, 768 and 1280 px.

### Implementation notes (2026-12-02)
- argon2id via `@node-rs/argon2` with OWASP parameters (m=19456, t=2, p=1). `@fastify/cookie` sets the cookie.
- `login_failed` and `login_locked` use `actor_type = 'user'` with the account's ID.
- Extra config: `TRUST_PROXY` (client IPs behind Caddy) and `LOGIN_*` thresholds. Redis down returns `503` `SERVICE_UNAVAILABLE`.
- The same-origin redirect rule lives in erp-web, because the API has no redirect surface.

### Open questions
- Resolved 2026-12-02: sessions use 30 days idle and 90 days maximum for every role. OPS-05 adds 2FA
  for admins.

---

## IAM-05 — Roles and permissions

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As a developer, I want permissions defined in code and checked by one guard, so that access rules are
  consistent and testable.
- As a Group Super Admin, I want to grant and remove the Group Super Admin role, so that more than one
  person can run the platform.
- As a Company Admin, I want to give people in my company the Company Admin or HR Admin role, so that
  the right people can manage it.
- As any user, I want the app to show only what I can use, so that the interface stays simple.

### Acceptance criteria
- [ ] Given the permission catalog and system-role mapping in code, when the API starts, then the
      `permissions`, `roles` and `role_permissions` tables match the code: missing rows are inserted,
      changed rows are updated, and removed permissions get `deprecated_at`. Concurrent starts are safe
      (advisory lock).
- [ ] Given an endpoint decorated with `@RequirePermission('org.company.create')` (a group permission),
      when the caller holds no group role granting it, then the API returns `403` `FORBIDDEN`.
- [ ] Given an endpoint with a company permission and a valid tenant context, when the caller has a
      company role in that company granting it, or a group role granting it, then access is allowed.
      A role in a different company does not count.
- [ ] Given the Group Super Admin role, then it implicitly holds every permission, including future
      ones, without a mapping update.
- [ ] Given a Company Admin, when they assign `company_admin` or `hr_admin` to a user who is already a
      member of the company, then the assignment is created and audited. Assigning to a non-member
      returns `422` `USER_NOT_MEMBER`.
- [ ] Given a Company Admin, when they try to remove the last Company Admin of their company (including
      themselves), then the API returns `409` `LAST_COMPANY_ADMIN`. A Group Super Admin may do it.
- [ ] Given a Group Super Admin, when they try to remove the last Group Super Admin role assignment,
      then the API returns `409` `LAST_SUPER_ADMIN`.
- [ ] Given `/me`, then it returns `groupPermissions[]` and, per company (ORG-03), `permissions[]`, and
      the web app's `can()` helper hides or disables actions accordingly.

### Business rules and edge cases
- **Catalog after this batch** (more are added by later features, each in its own spec):

  | Code | Scope | Purpose |
  |---|---|---|
  | `org.group_settings.read` | group | Read group settings |
  | `org.group_settings.update` | group | Update group settings |
  | `org.company.read` | company (also group) | Read company profiles |
  | `org.company.create` | group | Create companies |
  | `org.company.update` | group | Update companies |
  | `org.company.archive` | group | Archive and unarchive companies |
  | `org.company.access_any` | group | Open any company's tenant context (audited) |
  | `iam.user.read` | group | Search users across the group |
  | `iam.role.read` | company | View roles and their permissions |
  | `iam.role_assignment.read` | company | View who holds which role in the company |
  | `iam.role_assignment.manage` | company | Assign and remove company roles |
  | `iam.group_role_assignment.manage` | group | Assign and remove group roles |
  | `platform.audit_log.read` | company (also group) | View the audit log |

- **System roles:**

  | Role | Scope | Permissions in this batch |
  |---|---|---|
  | `group_super_admin` | group | All (implicit wildcard) |
  | `company_admin` | company | `org.company.read`, `iam.role.read`, `iam.role_assignment.read`, `iam.role_assignment.manage`, `platform.audit_log.read` |
  | `hr_admin` | company | `org.company.read`, `iam.role.read`, `iam.role_assignment.read` |
  | `employee` | company (implicit) | none yet (self-service endpoints need only a session). PPL-01 makes it implicit for active employees |

- A permission with scope `company` can also be granted by a group role. It then applies in every
  company, which is how the super admin works. A `group` permission can never come from a company role.
- **Data scope** (self, team, department or company) is not a permission. Services apply it, mostly from
  the manager tree (PPL-01).
- **Member** of a company: see ORG-03. Company Admins can assign roles only to members, so they never
  search users across the group. In practice this becomes useful once employees exist (PPL-01) and
  invitations exist (IAM-03). Until then, super admins assign Company Admins through ORG-02.
- Role changes take effect on the next request (the API resolves permissions per request, with an
  optional short Redis cache invalidated on change). The web app refetches `/me` after any role change
  it makes.
- Permission checks happen only in the API. The UI uses `/me` for display only.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View roles and permissions | `iam.role.read` | company |
| View company role assignments | `iam.role_assignment.read` | company |
| Assign or remove company roles | `iam.role_assignment.manage` | company |
| View, assign or remove group roles | `iam.group_role_assignment.manage` (group) | group |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/roles` | Tenant: system roles with their permission codes |
| GET | `/api/v1/role-assignments` | Tenant: `?roleCode=&limit=&cursor=` → users with company roles |
| POST | `/api/v1/role-assignments` | Tenant: `{ userId, roleCode }` |
| DELETE | `/api/v1/role-assignments/{id}` | Tenant: remove |
| GET | `/api/v1/group/role-assignments` | Group roles and their holders |
| POST | `/api/v1/group/role-assignments` | `{ userId, roleCode }` |
| DELETE | `/api/v1/group/role-assignments/{id}` | Remove |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Company access (`/{code}/settings/access`) | Card list of people with their role badges; tapping opens a bottom sheet to add or remove roles; sticky "Tambah peran" button | List | Table (name, email, roles, since) with role filter; a dialog to assign |
| Group admins (`/group/admins`) | Card list of super admins with an add button and a ConfirmSheet to remove | List | Table and dialog |

### Notifications and jobs
- None. Role-change emails come with PLT-03.

### Audit
- `role_assignment` · `create` and `delete` (company assignments with `company_id`; group assignments
  without).
- Permission catalog sync: one `permission_catalog` · `sync` entry when something changed, with the
  added, updated and deprecated codes.

### Tests
- Unit: permission resolution (group wildcard, company scope, a group grant of a company permission, a
  role in another company not counting); the last-admin rules.
- Integration: the catalog sync (insert, update, deprecate, concurrency with the advisory lock); RLS on
  `company_role_assignments` (tenant isolation plus the self policy, through the ORG-03 suite).
- HTTP: a guard matrix over a sample of endpoints for each system role; the `USER_NOT_MEMBER`,
  `LAST_COMPANY_ADMIN` and `LAST_SUPER_ADMIN` errors.
- E2E: a Company Admin grants HR Admin to a member, and that member's UI shows the matching menu items
  after a refresh.

### Implementation notes (2026-12-02)
- Extra codes: `ROLE_ALREADY_ASSIGNED`, `USER_NOT_FOUND`, `INVALID_CURSOR`. `USER_NOT_MEMBER` is also returned for unknown user IDs, so Company Admins cannot discover group users.
- `/me` expands the super-admin wildcard to the full permission list. Catalog sync records the system actor.
- A test fails if any route is neither public, nor permission-guarded, nor on the session-only list (`getMe`, `logout`).
- Web: the Approvals tab shows for users with any company or group role, as a heuristic until the manager tree (PPL-01) and the approvals permissions exist.

### Open questions
- Resolved 2026-12-02: only Company Admins (and Group Super Admins) read the audit log. HR Admins do
  not.
