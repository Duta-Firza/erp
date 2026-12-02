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
| 2FA (Phase 4) | TOTP, required for admin roles. |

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
