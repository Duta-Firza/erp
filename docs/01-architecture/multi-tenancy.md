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
| Tenant-scoped | `employees`, `departments`, `positions`, `work_locations`, attendance, leave, approvals, company roles, company settings | `company_id NOT NULL` plus RLS. Accessed only inside a tenant transaction. |
| Mixed (template + override) | holidays, leave type templates | Rows with `company_id IS NULL` are group defaults; rows with a company are overrides. RLS allows reading `company_id IS NULL OR company_id = current`. |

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

## Cross-company (group) reads

Group dashboards need data across companies. They will use a dedicated read-only reporting path,
decided in a later ADR when the first group report is built (Phase 4+). Until then, nothing reads tenant
data across companies.

## Web URLs

Company-scoped routes are prefixed with the company code: `/{companyCode}/attendance`,
`/{companyCode}/leave/requests/{id}`. Links in emails and notifications therefore open the right
company. The company switcher changes the prefix.

## Testing requirements

- Every tenant table gets an **isolation test**: create data in company A and assert that it is
  invisible and unmodifiable from company B, at the repository level (RLS) and the HTTP level (guard).
- A tenant-scoped endpoint called without `X-Company-Id`, or with a company the user does not belong to,
  must return `403`.
