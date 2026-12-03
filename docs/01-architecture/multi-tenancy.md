# Multi-Tenancy

Decision: [ADR 0003](../adr/0003-shared-schema-multi-tenancy-with-rls.md).

## Model

- **Tenant = company.** All companies share one PostgreSQL database and one schema.
- Companies can have a `parent_company_id`. This is used for display and group reporting only. Data
  never flows between companies through it.
- The **group** is not a tenant. It is the platform level, and group-scoped data has no `company_id`.

## Data classification

| Scope | Examples | Rule |
|---|---|---|
| Group-scoped | `users`, `sessions`, `companies`, group role assignments, national holidays, default templates, `permissions` | No `company_id`, no RLS. Access is guarded by group permissions in the API. |
| Tenant-scoped | `employees`, `departments`, `positions`, `work_locations`, attendance, leave, approvals, `company_role_assignments`, `invitations`, `employee_imports`, `employee_import_rows`, company settings | `company_id NOT NULL` plus RLS. Accessed only inside a tenant transaction (or read through a self policy where one exists). |
| Mixed (template + override) | holidays | Rows with `company_id IS NULL` are group defaults; rows with a company are overrides. RLS allows reading `company_id IS NULL OR company_id = current`. Leave type templates live in code and are copied per company (LEV-01), so `leave_types` is a plain tenant table. |
| Mixed (platform records) | `audit_logs`, `files` | Rows with `company_id IS NULL` are group events (`audit_logs`) or shared images such as the group logo and avatars (`files`). Tenant policy for company rows, plus the group policy for group-admin reads (`audit_logs`) or the shared policies for shared images (`files`) ([ADR 0009](../adr/0009-rls-session-contexts.md)). |

## Request flow

1. The client sends `X-Company-Id: <uuid>`. The web app derives it from the company code in the URL
   (`/df18/...`).
2. `AuthGuard` resolves the session and loads the user.
3. `TenantGuard` checks that the user has an active employment or a company-scoped role in that
   company, or is a Group Super Admin. Super-admin access to a company is written to the audit log.
4. The request handler runs inside a transaction that first executes
   `SELECT set_config('app.company_id', $1, true)` (transaction-local, so it is safe with connection
   pooling).
5. Repositories always also filter by `company_id` explicitly. RLS is the safety net, not the only
   filter.

Endpoints without a tenant context (login, my profile, my companies, group admin) do not use the
tenant transaction and must never touch tenant tables.

## Row-Level Security pattern

```sql
ALTER TABLE employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE employees FORCE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation ON employees
  USING (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid)
  WITH CHECK (company_id = NULLIF(current_setting('app.company_id', true), '')::uuid);
```

- If no tenant is set, the expression is `NULL` and **no rows** are visible. The policy fails closed.

### Database contexts

[ADR 0009](../adr/0009-rls-session-contexts.md) defines four transaction contexts. Each one has a
single helper in `erp-api`, and nothing else calls `set_config`:

| Context | Helper | Settings |
|---|---|---|
| none | — | — |
| tenant | `withTenant(companyId)` | `app.company_id`, `app.user_id` |
| self | `withSelf()` | `app.user_id` |
| group | `withGroupScope()` | `app.scope = 'group'`, `app.user_id` |

Tables that hold per-person rows across companies (for example `company_role_assignments`, later
`employees`) add a read-only self policy. Mixed platform tables add a read-only group policy and accept
group-level inserts:

```sql
CREATE POLICY self_read ON company_role_assignments FOR SELECT
  USING (user_id = NULLIF(current_setting('app.user_id', true), '')::uuid);

CREATE POLICY group_read ON audit_logs FOR SELECT
  USING (current_setting('app.scope', true) = 'group');

CREATE POLICY tenant_or_group_insert ON audit_logs FOR INSERT
  WITH CHECK (company_id IS NULL
    OR company_id = NULLIF(current_setting('app.company_id', true), '')::uuid
    OR current_setting('app.scope', true) = 'group');
```

Business tables never get a group policy.

Policy names are fixed, and the RLS guard test (`erp-api/test/integration/rls-guard.int.spec.ts`)
enforces them:

| Name | Command | Use |
|---|---|---|
| `tenant_isolation` | ALL | Tenant tables |
| `tenant_read` | SELECT | Mixed tables (for example `audit_logs`) |
| `self_read` | SELECT | Per-person rows across companies |
| `group_read` | SELECT | Mixed platform tables |
| `tenant_or_group_insert` | INSERT | Mixed platform tables |
| `shared_read` | SELECT | Shared, non-sensitive rows of a mixed table (`company_id IS NULL`), for example the group logo and avatars in `files` |
| `shared_update` | UPDATE | Shared rows in the group context. `files` also lets the owner update their own shared rows (`owner_user_id = app.user_id`). The group calendar of `holidays` is written in the group context only |

`tenant_isolation` may also be used on a mixed table for its company rows (`files`). Policies are
permissive, so a row is visible when any policy allows it.

In the API, guards run in the order Origin → Auth → Tenant → Permission. The tenant guard answers
`TENANT_REQUIRED`, `TENANT_FORBIDDEN` or `COMPANY_ARCHIVED`, and the whole tenant handler runs inside
one `withTenant` transaction.
- **DB roles:** `erp_owner` owns the schema and runs migrations. `erp_app` is used at runtime, has no
  `BYPASSRLS`, and does not own the tables. Default privileges grant `erp_app` DML on every table that
  `erp_owner` creates. Both roles are created by
  [`infra/postgres/init/10-erp-roles.sh`](../../infra/postgres/init/10-erp-roles.sh).
- Every migration that creates a tenant table must enable and force RLS and create the policy. A test
  asserts that every table with a `company_id` column has RLS enabled.

## Background jobs

A job payload that touches tenant data must carry `companyId`, and the job must open its own tenant
transaction. Jobs that span companies (for example nightly attendance computation) iterate companies and
open one transaction per company.

A request may queue a job before its own transaction commits. A job that reads rows its request wrote
must therefore retry when they are not visible yet. The PPL-04 import jobs throw a "not ready" error and
retry with backoff.

## Cross-company (group) reads

Group dashboards need data across companies. They will use a dedicated read-only reporting path,
decided in a later ADR when the first group report is built (Phase 4+). Until then, nothing reads tenant
data across companies in one query.

**Per-person reads across companies** use one tenant transaction per company. "My companies" (PPL-02)
and the group user detail (IAM-04) need one person's employment in each company:
- First, they find the companies: the self context for the person's own employments, or the caller's
  openable companies (`OpenableCompanies` in org core, the one source for that set).
- Then they read each company in its own tenant context, after the same membership check the tenant
  guard makes.

Business tables still get no group policy.

## Web URLs

Company-scoped routes are prefixed with the company code: `/{companyCode}/attendance`,
`/{companyCode}/leave/requests/{id}`. Links in emails and notifications therefore open the right
company. The company switcher changes the prefix.

## Testing requirements

- Every tenant table gets an **isolation test**: create data in company A and assert that it is
  invisible and unmodifiable from company B, at the repository level (RLS) and the HTTP level (guard).
- A tenant-scoped endpoint called without `X-Company-Id`, or with a company the user does not belong to,
  must return `403`.
