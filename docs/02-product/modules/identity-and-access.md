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
  | `iam.user.read` | group | Search users across the group, view a user's detail and sessions (IAM-04) |
  | `iam.user.manage` | group | Revoke a user's sessions, disable and enable accounts (IAM-04) |
  | `iam.role.read` | company | View roles and their permissions |
  | `iam.role_assignment.read` | company | View who holds which role in the company |
  | `iam.role_assignment.manage` | company | Assign and remove company roles |
  | `iam.group_role_assignment.manage` | group | Assign and remove group roles |
  | `platform.audit_log.read` | company (also group) | View the audit log |
  | `org.company_settings.read`, `.update` | company | Company settings (ORG-07) |
  | `org.work_location.read`, `.manage` | company | Work locations (ORG-04) |
  | `org.department.read`, `.manage` | company | Departments (ORG-05) |
  | `org.position.read`, `.manage` | company | Positions and job levels (ORG-06) |
  | `people.employee.read`, `.manage` | company | Employee records (PPL-01) |
  | `people.directory.read` | company | The directory, public profiles and my team (PPL-03) |

  Role mapping for these (PPL-01):
  - `company_admin` has all of them;
  - `hr_admin` has the `.read` codes, `org.position.manage`, `people.employee.manage` and
    `people.directory.read`;
  - the implicit `employee` role has `org.work_location.read`, `org.company_settings.read`,
    `org.department.read` (added for PPL-03) and `people.directory.read` (PPL-03).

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

---

## Account tokens data model (IAM-02, IAM-03)

**`user_tokens`** (group-scoped; no RLS):
- `id`, `user_id`, `purpose` (`password_reset` or `activation`);
- `token_hash` (SHA-256, unique);
- `expires_at`, `used_at`, `revoked_at`;
- `created_ip`, `created_at`.

Tokens are random 256-bit values, sent only by email, single use. Issuing a new token of the same
purpose revokes the user's earlier unused ones.

**`invitations`** (tenant-scoped, forced RLS: `tenant_isolation` plus the read-only `self_read`):
- `id`, `company_id`, `user_id`, `email`;
- `status` (`sent`, `accepted`, `notified`, `expired`, `revoked`);
- `activation_token_id` (null for `notified`);
- `invited_by`, `sent_at`, `accepted_at`, `revoked_at`.

---

## IAM-02 — Password reset and change

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As a user who forgot my password, I want a reset link by email, so that I can get back in without
  calling an admin.
- As a signed-in user, I want to change my password, so that I can keep my account safe.

### Acceptance criteria
- [ ] Given any email, when it is submitted to the reset request, then the API always answers `202`
      with the same message, so account existence is not revealed.
- [ ] Given an active user, then a `password_reset` token valid for **30 minutes** is created, earlier
      ones are revoked, and an email with `<APP_ORIGIN>/reset-password#token=…` is queued (PLT-03).
- [ ] Given a valid token and a new password that meets the policy, when the reset is confirmed, then
      the password is set, the token is used, **all** the user's sessions are revoked, and the user signs
      in again. An expired, used or unknown token returns `422` `TOKEN_INVALID`.
- [ ] Given a signed-in user, when they change their password with the right current password, then the
      new password is set and every **other** session is revoked. A wrong current password returns
      `422` `CURRENT_PASSWORD_INVALID`.
- [ ] Given too many reset requests for one email (3 per hour) or IP (20 per hour), then further requests
      still answer `202` but send nothing, and the event is logged.
- [ ] The request, reset and change screens work at 360 px with the keyboard open.

### Business rules and edge cases
- A user without a password yet (never activated) may use the reset flow. It works as an activation,
  because it proves email ownership.
- Disabled users receive no email (the API still answers `202`).
- The password policy is the same as in ORG-01: at least 10 characters, not on the common list, and
  not equal to the email.
- The reset page reads the token from the URL, then removes it from the address bar and history
  (`history.replaceState`) before showing the form.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Request a reset, confirm a reset | public | — |
| Change own password | authenticated | self |

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/auth/password-reset/request` | `{ email }` → `202` |
| POST | `/api/v1/auth/password-reset/confirm` | `{ token, newPassword }` → `204` |
| POST | `/api/v1/me/password` | `{ currentPassword, newPassword }` → `204` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Forgot password (`/forgot-password`, linked from login) | Full-screen form with email; confirmation message after submit | Centered card | Centered card |
| Reset password (`/reset-password`) | Full-screen form with new password twice and policy hints | Centered card | Centered card |
| Change password (`/account/password`, linked from More and the user menu) | Full-screen form, sticky Save | Same | Settings layout |

### Notifications and jobs
- Email template `password_reset` (PLT-03), in the user's locale.

### Audit
- `user` · `password_reset_requested` (only for existing users), `password_reset`, `password_change`.

### Tests
- Unit: token lifecycle; the policy including "not equal to the email".
- Integration: request → email job → confirm → sessions revoked; expiry and reuse; rate limits.
- HTTP: `202` for unknown emails with similar timing; error codes.
- E2E: forgot → email link (mocked) → reset → login; change password; responsive checks.

### Clarifications (2026-12-02)
- **Tokens travel in the URL fragment:** `<APP_ORIGIN>/reset-password#token=…` (and
  `/activate#token=…` in IAM-03).
  - Browsers never send the fragment to a server, so tokens stay out of web-server logs and `Referer`
    headers.
  - The page reads the token, then clears it with `history.replaceState` as described above.
- Request timing must not depend on whether the account exists. One way is to do the lookup, token and
  email in a job and answer `202` right away.
- When a password is set through a reset, the user's unused `activation` tokens are revoked. The
  account then counts as active (IAM-03 account status), so an old invitation link shows
  `TOKEN_INVALID` with a hint to sign in.
- The rate limits reuse the Redis counters of the login throttle (IAM-01).

### Implementation notes (2026-12-03)
- Built in erp-api #20.
  - The request handler only counts the request in Redis and queues `iam.password_reset.request`, then
    answers `202` with no body.
  - The worker looks the email up, issues the token, audits and queues the email. The typed email sits
    in the job only until it is processed. A failed job keeps only the request ID.
- When Redis is down, the request answers `503 SERVICE_UNAVAILABLE`, like login. The answer still does
  not depend on whether the account exists.
- Password-policy errors are `422 PASSWORD_POLICY_VIOLATED`, with one `errors[]` entry per problem
  (`too_short`, `too_long`, `too_common`, `same_as_email`).
- A disabled user who confirms a valid token gets `TOKEN_INVALID`. A password change revokes the other
  sessions with the reason `password_reset`.
- Any password set revokes the user's unused reset and activation tokens.
- The same PR reserved the company codes `ACCOUNT`, `ACTIVATE` and `DEV` (ORG-02).
- erp-api #24 hardening:
  - `POST /me/password` locks after 5 wrong current passwords in 15 minutes (`429`, the login
    settings), audited as `user` · `password_change_locked`;
  - the daily `iam.tokens.purge` deletes tokens used, revoked or expired more than 30 days ago
    (`invitations.activation_token_id` becomes null).
- Web in erp-web #19:
  - the public pages share the login frame (`PublicPage`);
  - the reset page keeps the token in memory only, so reloading it after the token was cleared shows
    "Tautan tidak lengkap" with a way to request a new link;
  - policy errors map to messages at the field;
  - the change page is linked from More and the user menu.

### Open questions
- None.

---

## IAM-03 — Invitations

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As an HR Admin, I want to invite an employee by email, so that they can activate their account and
  sign in.
- As an invited employee, I want to set my password from the email link and land in the app, so that
  getting started is simple.
- As a person who already has an account, I want to be told I was added to another company, without
  creating a second account.

### Acceptance criteria
- [ ] Given an employee (PPL-01) or a company-role holder whose account has **no password**, when HR
      sends an invitation, then an `activation` token valid for **7 days** is created, an `invitations`
      row is stored with status `sent`, and an email "Anda diundang ke <company>" with
      `<APP_ORIGIN>/activate#token=…` is queued.
- [ ] Given an account that **already has a password**, then no token is created. The invitation is
      stored as `notified`, and the email says they were added to the company and can switch to it after
      signing in.
- [ ] Given a valid activation token, when the person sets a password that meets the policy, then the
      account is activated, the invitation becomes `accepted`, a session is created (they are signed
      in), and they land in that company.
- [ ] Given an expired, used or revoked token, then the activation page shows `TOKEN_INVALID` with a
      hint to ask HR for a new invitation.
- [ ] Given HR, when they resend, then the previous token is revoked and a new one is sent. When they
      revoke, then the token stops working.
- [ ] Given HR selects several employees without an active account, when they choose "Undang", then
      one invitation per person is sent (at most 100 per request), and the response reports sent and
      skipped counts.
- [ ] Given the employee list and detail, then each person shows an account status: `Belum diundang`,
      `Undangan terkirim` (with date), `Aktif`, or `Kedaluwarsa`.

### Business rules and edge cases
- An invitation is always for an existing user record in the company (created by PPL-01 or held through
  a company role). Creating people by email is PPL-01's job, which keeps one source of truth.
- Expired invitations are marked `expired` by a daily job.
- Invitation emails use the company's display name, and the recipient's locale (falling back to the
  company default).
- Accepting is public, by token only. The API finds the token in the group-scoped `user_tokens` table,
  then updates the invitation inside that company's tenant context.
- Rate limit: at most 5 invitations per person per day.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Send, resend, revoke, list invitations | `iam.invitation.manage` (company) | company |
| Activate | public (token) | — |

Role mapping: `company_admin` and `hr_admin` get `iam.invitation.manage`.

### API
| Method | Path | Purpose |
|---|---|---|
| POST | `/api/v1/invitations` | `{ userIds: [...] }` → `{ sent, notified, skipped: [{ userId, reason }] }` |
| GET | `/api/v1/invitations` | `?status=&userId=&limit=&cursor=` |
| POST | `/api/v1/invitations/{id}/resend` | Resend |
| POST | `/api/v1/invitations/{id}/revoke` | Revoke |
| POST | `/api/v1/auth/activation/check` | Public: `{ token }` → `{ email, companyName }` (no other data) |
| POST | `/api/v1/auth/activation` | Public: `{ token, password }` → `200 { user, company: { id, code } }` and `Set-Cookie` |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Invite actions | On the employee detail: "Kirim undangan", "Kirim ulang", "Batalkan"; on the employee list: multi-select, then "Undang" in a sticky action bar | Same | Same, with row checkboxes |
| Account status | A badge on each employee card and on the detail page | Same | A table column |
| Activate (`/activate`) | Full-screen: company name, email (read-only), password twice with policy hints, "Aktifkan akun" | Centered card | Centered card |

### Notifications and jobs
- Email templates `invitation_activate` and `invitation_added` (PLT-03).
- Daily job `iam.invitations.expire`.

### Audit
- `invitation` · `create`, `resend`, `revoke`, `accept`. `user` · `activate`.

### Tests
- Unit: invitation state machine.
- Integration:
  - invite a user without a password and a user with one;
  - activation signs the user in and marks the invitation accepted inside the right tenant;
  - expiry, resend, revoke and rate limits;
  - tenant isolation for `invitations`.
- HTTP: permission matrix; the token-check endpoint reveals only the email and company name.
- E2E: HR invites, the employee activates through the mocked email link and lands in the company;
  responsive checks.

### Clarifications (2026-12-02)
- **Finding the company of an activation token** without a cross-tenant bypass:
  - the token row in `user_tokens` gives the user;
  - `invitations` gets a read-only `self_read` policy (ADR 0009), so `withSelf(userId)` finds the
    invitation whose `activation_token_id` matches, and with it the company;
  - the invitation is then updated in that company's tenant context.
- **Tokens stay out of URLs sent to the API.** The token check is
  `POST /api/v1/auth/activation/check { token }` → `{ email, companyName }` instead of a `GET` with a
  query string. Email links use the fragment: `<APP_ORIGIN>/activate#token=…`.
- `POST /api/v1/auth/activation` returns `{ user, company: { id, code } }` with the session cookie, so
  the web app lands in that company.
- **Account status** (`accountStatus` on the employee list and detail, PPL-01), derived in this order
  (IAM-04 added `disabled` first):
  1. `disabled`: the account is disabled, shown as "Nonaktif";
  2. `active`: the user has a password;
  3. `invited`: the latest invitation in this company is `sent` and has not expired;
  4. `expired`: the latest invitation in this company is `expired`;
  5. `not_invited`: anything else, including a revoked invitation.
- **Skip reasons** in the bulk response: `not_member`, `account_disabled` (renamed from `user_disabled`
  in IAM-04), `already_invited` (an unexpired
  `sent` invitation exists; use resend) and `rate_limited`.
- Activating sets `password_changed_at` and `last_login_at`, revokes the user's other unused
  `activation` tokens, and is audited as `user` · `activate` and `invitation` · `accept`.

### Implementation notes (2026-12-03)
- Built in erp-api #22. The activation lookup follows the clarification (token → user → self read →
  tenant update) and re-checks under row locks. Invitations are never deleted.
- Extra column `invitations.expires_at`, copied from the token. `POST /invitations` answers `200`.
  `iam.invitations.expire` runs daily at 01:00 WIB.
- The employee list and detail carry `accountStatus` and the latest `invitation` (for resend and
  revoke), and the list filters by `accountStatus`.
- Shared token rule across companies:
  - issuing an activation token revokes the user's earlier unused ones, so a person invited by two
    companies activates through the newest link;
  - the older invitation stays `sent` until it expires, while `accountStatus` already shows `active`;
  - the 5-per-day limit counts across companies.
- `already_invited` applies only to accounts without a password. `user` · `activate` is audited under
  the inviting company.
- Seed: `wahyu.saputra@example.test` and `lina.marlina@example.test` in DFT have no password, so
  invitations can be tried locally.
- Web in erp-web #21:
  - bulk invite selects only active employees whose account status is `not_invited` or `expired`, and
    sends batches of 100. Row checkboxes on desktop; a "Pilih" mode on mobile and tablet;
  - the detail page has an "Akses aplikasi" card with send, resend and revoke;
  - after activation the app reloads `/me` and opens the company with a welcome toast.

### Open questions
- None.

---

## IAM-04 — Sessions and devices

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As a user, I want to see where I am signed in, so that I notice a device I don't recognize.
- As a user who lost a phone, I want to sign out one device or every other device, so that nobody can
  use my account.
- As a Group Super Admin, I want to disable an account and end all its sessions, so that a person who
  left the group, or whose account was compromised, loses access right away.

### Acceptance criteria
- [ ] Given a signed-in user, when they open "Perangkat & sesi", then they see each active session with
      a device label (browser and operating system), the approximate place (IP only, no geolocation),
      sign-in time and last activity, with the current device marked "Perangkat ini".
- [ ] Given another session of their own, when they sign it out, then it is revoked
      (`revoked_by_user`) and its next request returns `401`.
- [ ] Given "Keluar dari semua perangkat lain", then every session except the current one is revoked.
- [ ] Given a session ID that belongs to another user, then the API returns `404`.
- [ ] Given a Group Super Admin, when they open a user in the group user list, then they see the user's
      active sessions, companies and status, and can revoke all sessions (`revoked_by_admin`), disable
      the account (all sessions revoked, sign-in refused with `ACCOUNT_DISABLED`) or enable it again.
- [ ] Given a Group Super Admin trying to disable their own account or the last active super admin, then
      the API returns `422` `CANNOT_DISABLE_SELF` or `LAST_SUPER_ADMIN`.
- [ ] The screens work at 360 px with cards and a ConfirmSheet for every sign-out action.

### Business rules and edge cases
- Device labels come from the stored user agent, parsed at read time by a small in-house parser for the
  common browsers (Chrome, Safari, Firefox, Edge, Samsung Internet) and systems (Android, iOS, Windows,
  macOS, Linux). Anything else shows "Perangkat tidak dikenal". No new dependency.
- An installed PWA shares the browser's session, so it appears as that browser.
- Only active sessions are listed (not revoked, not expired). Purged sessions are gone (IAM-01).
- Disabling keeps all data (employments, roles, audit). It is the account-level switch referred to by
  PPL-01 and IAM-02. Re-enabling does not restore old sessions.
- Changing a password already revokes other sessions (IAM-02). This feature adds manual control.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| List and revoke own sessions | authenticated | self |
| List users, view a user's sessions | `iam.user.read` (group) | group |
| Revoke a user's sessions, disable or enable a user | `iam.user.manage` (group, new) | group |

`iam.user.manage` is a group permission, so only group roles can hold it (in the MVP, the Group Super
Admin).

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/me/sessions` | Own active sessions `{ id, device, ip, createdAt, lastSeenAt, current }` |
| POST | `/api/v1/me/sessions/{id}/revoke` | Revoke one own session → `204` |
| POST | `/api/v1/me/sessions/revoke-others` | Revoke every other own session → `{ revoked }` |
| GET | `/api/v1/group/users/{id}` | User detail for super admins: status, last login, companies, active sessions |
| POST | `/api/v1/group/users/{id}/sessions/revoke` | Revoke all of a user's sessions |
| POST | `/api/v1/group/users/{id}/disable`, `/enable` | Disable or enable the account |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Perangkat & sesi (`/account/sessions`, from More and the user menu) | Card list (device icon, label, IP, last activity, "Perangkat ini" badge), "Keluar" per card, a sticky "Keluar dari semua perangkat lain" | Same | Settings layout with a list |
| Group users (`/group/users`) | Search and card list (name, email, status badge) | List/detail split | Table with a side panel |
| Group user detail (`/group/users/$id`) | Full-screen page: status, companies, sessions, actions in a bottom sheet | Split | Side panel or page |

### Notifications and jobs
- None. (An email for sign-ins from a new device is an open question.)

### Audit
- `session` · `revoke` (own, with the session ID), `user` · `sessions_revoked` (by an admin, with the
  count), `user` · `disable`, `enable`.

### Tests
- Unit: the user-agent parser; the last-super-admin rule.
- Integration: listing returns only the caller's active sessions; revoke-others keeps the current one;
  disabling revokes every session and blocks login.
- HTTP: the permission matrix; another user's session returns `404`; error codes.
- E2E: sign in on two browser contexts, revoke one from the other, and see it sent to login; the super
  admin disables a user, who then cannot sign in; responsive checks.

### Clarifications (2026-12-03)
- **What already exists:** `users.status` (`active`, `disabled`), login refusing a disabled account with
  `403 ACCOUNT_DISABLED`, the session revocation reasons `user_disabled`, `revoked_by_user` and
  `revoked_by_admin`, and `GET /api/v1/group/users` (search by name or email, `iam.user.read`). No
  migration is needed for the status.
- **The group user list extends the existing search** instead of adding a second list endpoint:
  - each item adds `status` and `lastLoginAt`;
  - a `status` filter (`active`, `disabled`) is added.
- **Revoking a session:**
  - `POST /me/sessions/{id}/revoke` on the current session returns `422 CURRENT_SESSION`. The UI offers
    the normal sign-out there.
  - An unknown, revoked or expired session, or one of another user, returns `404`.
- **Sort order of the session list:** the current session first, then by last activity, newest first.
- **Disabling an account:**
  - sets `status = disabled`;
  - revokes every session (`user_disabled`);
  - revokes the user's unused reset and activation tokens.
  
  Enabling sets `active` and restores nothing.
- **LAST_SUPER_ADMIN:** disabling the only active Group Super Admin is refused. "Active" means a
  `group_super_admin` assignment on a user whose status is `active`. The IAM-05 rule for removing the
  last super admin counts the same way.
- **Companies in the user detail:**
  - company role assignments come from their table;
  - active employments are read per company in that company's tenant context, as in PPL-02. A super
    admin can open every company, and business tables still get no group policy (ADR 0009).
- **A disabled account in the companies:**
  - IAM-03 account status gets a fifth value, `disabled`, which wins over every other value. HR sees
    "Nonaktif" on the employee.
  - Inviting a disabled account skips it with the reason `account_disabled`.
- **Audit metadata** names the session ID or the count, never the token or its hash.

### Implementation notes (2026-12-03)
- **API:** built in erp-api #27.
  - The user-agent parser lives in `src/iam/sessions/user-agent.ts` and has no dependency. It returns
    `{ label, browser, os, kind }` and also recognizes ChromeOS.
    - The label is language-neutral (`"Chrome · Windows"`). For an unknown device it is `null`, and the
      web shows "Perangkat tidak dikenal".
  - Revoking other sessions writes one `session` · `revoke` entry per session.
  - Disable and enable are idempotent.
- **Group users:**
  - `GET /group/users` items are now `GroupUser`, with `status` and `lastLoginAt`.
  - The user detail reads only the companies the caller can open, one tenant transaction each. It
    writes no daily tenant-access audit entry for these reads.
- **The last-super-admin rule** counts only active accounts, both here and in the IAM-05 removal rule.
  An advisory lock serializes the checks.
- **IAM-03 changes:** the skip reason `user_disabled` is renamed `account_disabled`, and `accountStatus`
  gains `disabled`.
- **Web:** built in erp-web #25.
  - **Layout below 1024 px:** `/group/users` opens a full page instead of a list/detail split, as the
    audit log does.
  - **The "Nonaktifkan akun" button** is a neutral outline, because a red outline failed AA contrast in
    dark mode.
  - **Full-stack run:**
    - one browser signed out the other;
    - a disabled user lost their session, could not sign in and showed "Nonaktif" to HR;
    - enabling the user let them sign in again.

### Open questions
- Resolved 2026-12-03: no email for a sign-in from a new device in the MVP.
- Resolved 2026-12-03: the group user list and the disable switch are part of IAM-04.
