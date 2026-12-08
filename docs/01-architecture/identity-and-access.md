# Identity and Access

Decision: [ADR 0005](../adr/0005-session-based-authentication.md).

## Entities

```
users (global person / login)
  ├── sessions (one per device / login)
  ├── group_role_assignments (group-scope roles)
  ├── company_role_assignments (company-scope roles, one company each)
  └── employees (one per company the person works for)
        └── employee_positions (primary + concurrent positions in that company)
```

- A **user** without any employment can still exist, for example a Group Super Admin who is not on any
  company payroll.
- A user can have **at most one active employee record per company**. Several roles in the same company
  are modelled as concurrent positions, not as duplicate employees.
- The **direct manager** is an employee-to-employee link inside the same company.

## Authentication

| Flow | Behavior |
|---|---|
| Login | Email + password. Passwords are hashed with argon2id. Login is rate-limited per IP and per account, with temporary lockout after repeated failures. |
| Session | A random 256-bit token. Only its SHA-256 hash is stored. Sent as the cookie `erp_session` (`HttpOnly`, `Secure`, `SameSite=Lax`, `Path=/`). Sliding expiry with an absolute maximum lifetime. |
| Logout | Revokes the current session. |
| Sessions list | The user sees active sessions (device, IP, last seen) and can revoke them. |
| Password reset | A single-use token valid for a short time, sent by email. All other sessions are revoked after the reset. |
| Invitation | An admin invites an email address to a company. If the account exists, accepting links a new employment to it. Otherwise the invitee sets a password and the account is created. |
| Bootstrap | A CLI command creates the first Group Super Admin. There is no public sign-up. |
| Native app (later) | The same `sessions` table issues bearer tokens for the Capacitor app. |
| 2FA (OPS-05) | TOTP ([ADR 0016](../adr/0016-totp-2fa-and-qr-library.md)), required for admin roles. Details below. |

### Two-step verification (OPS-05)

- **Sign-in** is two steps when the account has 2FA on. `POST /auth/login` answers a union:
  - `{ status: "signed_in", user }` when 2FA is off;
  - `{ status: "mfa_required", methods, expiresAt }` otherwise. It sets the `erp_mfa` challenge cookie
    (`HttpOnly`, `Secure`, `SameSite=Strict`, `Path=/api/v1/auth/mfa`, 5 minutes) and creates no
    session yet.

  `POST /auth/mfa/verify` takes `{ code }` (TOTP) or `{ recoveryCode }`, creates the session, and records
  `sessions.mfa_verified_at` and `mfa_method` (`totp`, `recovery_code` or `setup`). A 401
  `MFA_CHALLENGE_INVALID` sends the user back to the password step.
- **Secrets** are encrypted with AES-256-GCM under `MFA_ENCRYPTION_KEY`, with the user ID as
  additional data. `MFA_ENCRYPTION_KEY_PREVIOUS` and `mfa:rotate-key` rotate the key. Codes are
  checked with replay protection (a code works once).
- **Recovery codes:** 10, shown once and stored as argon2id hashes. Each works once. Regenerating them
  replaces the old set.
- **Limits:** 5 wrong codes per challenge, and 5 per user in 15 minutes, which locks the second step
  for 15 minutes (the `LOGIN_*` settings). A lock sends the `account.security` notification with the
  event `mfa_locked`, whose email cannot be turned off.
- **Enforcement for admins** (`MFA_ENFORCE_FOR_ADMINS`, default `true`, and `false` is refused in
  production). A user with a group role, `company_admin` or `hr_admin` who has no 2FA gets
  `403 MFA_SETUP_REQUIRED` on every route except `getMe`, `logout`, `getMyMfa`, `startMfaSetup`,
  `confirmMfaSetup`, the public routes and the health probes. The web redirects to `/two-factor-setup`.
  This covers fresh sign-ins and older sessions alike.
- **Turning it off** is refused while the role requires it and enforcement is on.
- **Recent sign-in rule:** setting up, regenerating codes and turning 2FA off ask for the current
  password when the session's last sign-in is older than 10 minutes.
- **Reset by a Group Super Admin** (`iam.user_mfa.reset`, with a reason): it turns 2FA off, revokes every
  session of the user (revocation reason `mfa_reset`) and is audited. Nobody can reset their own 2FA
  that way. The `mfa:reset` CLI covers the case of a locked-out last super admin.
- Turning 2FA on revokes the user's other sessions (revocation reason `mfa_enabled`).
- **Development:** seeded admins share a published development secret, and `pnpm cli mfa:code --email
  …` prints the current code. Both are refused in production.

## Authorization (RBAC)

- **Permissions** are code-defined strings: `<module>.<resource>.<action>`, for example
  `attendance.record.read` or `leave.request.approve`. The catalog lives in `erp-api` and is synced to
  the `permissions` table.
- **Roles** bundle permissions. A role assignment has a scope:
  - **group scope**, which applies to the platform and all companies, or
  - **company scope**, which applies to one company.
- **Data scope** (self, team, department or company) is resolved in services, mostly from the manager
  tree. For example, a manager can read the attendance of their direct and indirect reports.

### System roles (MVP)

| Role | Scope | Can do |
|---|---|---|
| Group Super Admin | group | Everything: manage companies, assign company admins, access any company (audited). |
| Company Admin | company | Manage company settings, organization structure, employees, roles and policies in that company. |
| HR Admin | company | Manage employees, attendance, leave policies and balances, and reports in that company. |
| Employee | company (implicit for every active employee) | Self-service: own profile, attendance, leave and requests. Managers get team capabilities from the manager tree, not from a role. |

Custom roles per company come after the MVP.

## Active company

- The web app keeps the active company in the URL. The company switcher lists the companies where the
  user has an active employment or a company-scoped role. Group Super Admins see all companies.
- `GET /api/v1/me` returns the user, their companies (with employee ID, primary position and roles) and
  their group roles. The UI uses this for navigation and gating.
