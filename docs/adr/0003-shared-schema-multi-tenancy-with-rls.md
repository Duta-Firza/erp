# 0003. Shared-schema multi-tenancy with Row-Level Security

- **Status:** Accepted
- **Date:** 2026-12-01
- **Related:** ORG-03, [multi-tenancy.md](../01-architecture/multi-tenancy.md)

## Context

Each company must be isolated (its own employees, rules and admins), yet the group needs one platform.
One person can belong to several companies. The number of companies is small (under 20) and the data
volume is moderate.

## Decision

- Use one database and one schema. Every tenant-owned table carries `company_id`.
- The API sets the tenant per request (`X-Company-Id`, validated against membership) and runs tenant
  work in a transaction with `set_config('app.company_id', …, true)`.
- PostgreSQL RLS is enabled **and forced** on every tenant table as a second line of defense. The runtime
  DB role does not own the tables and has no `BYPASSRLS`.
- Identity (`users`) is global. Employment (`employees`) is per company.

## Consequences

- **Positive:** simple operations (one database to migrate, back up and monitor), easy cross-company
  features later, and isolation enforced by the database itself.
- **Negative:** every tenant table and query must follow the pattern, so tests and a schema check are
  required. Cross-company reporting needs a deliberate path, to be decided later.

## Alternatives considered

| Option | Why not |
|---|---|
| Schema per company | Migrations multiply per tenant, and cross-company views and multi-company users get complicated. |
| Database per company | Strongest isolation, but the heaviest to operate for one developer. |
| `company_id` filtering without RLS | One missed `WHERE` clause leaks data between companies. |
