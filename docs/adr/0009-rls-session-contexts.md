# 0009. RLS session contexts: tenant, self and group

- **Status:** Accepted
- **Date:** 2026-12-02
- **Related:** ORG-03, PLT-01, IAM-05, PPL-02, [0003](0003-shared-schema-multi-tenancy-with-rls.md),
  [multi-tenancy.md](../01-architecture/multi-tenancy.md)

## Context

ADR 0003 isolates tenants with a single `app.company_id` setting. That covers requests that act on one
company, but three needs in Phase 1 do not fit it:

1. **Cross-company reads for one person.** `GET /api/v1/me` and the company switcher must list every
   company where the user has a role or an employment. Those rows live in tenant tables
   (`company_role_assignments`, later `employees`), and no single `app.company_id` covers them.
2. **Group-level records that may belong to a company.** `audit_logs` holds both group events
   (`company_id IS NULL`, for example "company created") and tenant events. The Group Super Admin's
   audit viewer must read all of them, while a Company Admin reads only their company's events.
3. **The RLS guard test.** Every table with a `company_id` column must have forced RLS, including mixed
   tables such as `audit_logs`, so "no RLS" is not an option for them.

## Decision

The API opens every database transaction in exactly one of four **contexts**, using transaction-local
settings (`set_config(..., true)`), so pooled connections never leak a context:

| Context | Settings | Used by | Visible rows |
|---|---|---|---|
| none | — | login, health, group-scoped tables (`users`, `companies`, …) | Tenant and mixed tables: nothing (fail closed) |
| **tenant** | `app.company_id`, `app.user_id` | Every request with `X-Company-Id`, and per-company jobs | Rows of that company |
| **self** | `app.user_id` | `/me`, "my companies" and other per-person reads across companies | Only rows whose `user_id` is the current user, **read-only**, on tables that opt in |
| **group** | `app.scope = 'group'`, `app.user_id` | Group-admin endpoints that already passed a group permission check | All rows of **mixed platform tables** only (`audit_logs`, later `files` and `invitations`) |

Policy rules:

- Every table with `company_id` has RLS **enabled and forced**, with the tenant policy from ADR 0003.
- Tables that hold per-person rows across companies add a `SELECT`-only **self policy**:
  `USING (user_id = NULLIF(current_setting('app.user_id', true), '')::uuid)`.
- Mixed platform tables add a `SELECT`-only **group policy**:
  `USING (current_setting('app.scope', true) = 'group')`. Business tables (employees, attendance,
  leave and so on) **never** get a group policy. A Group Super Admin who works inside a company uses the
  tenant context, and that access is audited.
- Rows with `company_id IS NULL` in mixed tables can be inserted from any context
  (`WITH CHECK (company_id IS NULL OR company_id = <current company>)`), so group-level mutations can
  write their audit entries.
- Only one helper per context exists in the API (`withTenant`, `withSelf`, `withGroupScope`). The group
  helper can be called only from handlers guarded by a group permission. A lint rule or a code-review
  check forbids calling `set_config` anywhere else.

## Consequences

- **Positive:** every company-related table stays under forced RLS, cross-company reads are possible
  without a bypass role, and each wider read is explicit in the code and limited to specific tables.
- **Negative / trade-offs:** there are more policies to write and test per table. A bug in a guard that
  then calls `withGroupScope` could expose mixed platform tables (never business tables). This is
  mitigated by the single helper, guard tests and the isolation suite.
- **Follow-ups:** document the three policy snippets in [multi-tenancy.md](../01-architecture/multi-tenancy.md)
  when this ADR is accepted. ORG-03 provides the helpers and the isolation test suite. PLT-01 is the
  first table to use the group policy.

## Alternatives considered

| Option | Why not |
|---|---|
| A second DB role with `BYPASSRLS` for cross-company reads | It turns off isolation for every table at once, and one misuse leaks business data. |
| `SECURITY DEFINER` functions for each cross-company read | Hard to keep in sync with Drizzle, and FORCE RLS still applies to the owner, so every function would need its own policy workaround. |
| No RLS on mixed tables | Breaks the guardrail that every table with `company_id` is protected, and the guard test could not tell mixed and business tables apart. |

## Amendments

- **2026-12-02:** the group context may also **insert** rows into mixed platform tables for any
  company (`OR current_setting('app.scope', true) = 'group'` in the insert check). Group-admin actions
  on a company, such as editing its profile, are then audited under that company, and its Company
  Admins can see them. Reads are unchanged.
- **2026-12-03:** two additions from PLT-02 and IAM-03.
  - **Shared rows of mixed tables.** Non-sensitive shared rows (`company_id IS NULL`, for example the
    group logo and avatars in `files`) are readable from any context through a `shared_read` policy.
    They can be updated (soft delete) only by their owner in the self context or in the group context,
    through `shared_update`.
  - **Token-proven self context.** A public endpoint may open the self context for a user once a
    single-use account token (stored hashed in the group-scoped `user_tokens`) has proven who the user
    is. Activation (IAM-03) uses it to read the person's own invitation through `self_read`, then
    updates it in that company's tenant context. No other public endpoint may open a context.
- **2026-12-03:** two notes from ATT-01 to ATT-03.
  - **Group-only shared rows.** The group calendar in `holidays` has no owner. Its `shared_update`
    and its group-row insert work only in the group context. The RLS guard test now requires every
    `shared_update` policy to read `app.scope`. Owner updates, as in `files`, are an addition on top.
  - **Backfills in migrations.** FORCE RLS also applies to the table owner. A migration that backfills
    tenant rows therefore loops over the companies and calls `set_config('app.company_id', …)` for
    each one, inside a `DO` block. This is allowed in migrations only. The guard that forbids
    `set_config` scans the application code (`src`).
- **2026-12-03 (ATT-07):** a job that reads rows written by its own request is enqueued only after the
  request's transaction commits, through `DbContext.afterCommit()`. Jobs never see uncommitted data,
  and a rolled-back request queues nothing. The existing retry for jobs that run before their request
  commits stays as a safety net.
- **2026-12-04:** notes from Phase 3 (PLT-04, APR-02, LEV-03, ATT-12).
  - **Per-person writes and purges.** `notifications` adds two policy names:
    - `self_update`: `UPDATE` of the person's own rows in the self context, and `erp_app` may update
      only `read_at`;
    - `group_purge`: `DELETE` in the group context, used only by the purge job, with `group_read`
      because PostgreSQL needs `SELECT` for a `DELETE … WHERE`.

    `notifications` is the only table with them. The RLS guard test requires `self_update` to read
    `app.user_id` and `group_purge` to read `app.scope`.
  - **Self reads for counts.** `approval_assignees` has a `self_read` policy, so the cross-company
    approval counts (`GET /me/approvals/summary`) run in the self context.
  - **Endpoints with their own transactions.** Bulk approval runs each item in its own tenant
    transaction. The `@OwnTransactions()` decorator keeps such a request out of the usual single tenant
    transaction. Each transaction still opens the tenant context through `withTenant`.
  - **Append-only tables** are enforced with grants: `erp_app` has only `SELECT` and `INSERT` on
    `approval_actions`, `leave_ledger` and `attendance_event_voids`.
  - **Views over tenant tables** are created with `security_invoker = true`, so the RLS policies of the
    underlying table apply to the reader. The first one is `attendance_events_active` (ATT-12), the
    clock events without voided ones.
