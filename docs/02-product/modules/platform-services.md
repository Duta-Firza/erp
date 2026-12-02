# Platform Services

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

Shared services that every business module uses:
- the audit log (PLT-01);
- file storage (PLT-02);
- transactional email (PLT-03);
- notifications (PLT-04).

They have little UI of their own. Their contracts are what other modules call, so they are kept small
and stable. Database contexts follow [ADR 0009](../../adr/0009-rls-session-contexts.md).

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md).

**`audit_logs`** (mixed: group events have `company_id IS NULL`; append-only)

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` PK | `uuidv7()`, so IDs sort by time |
| `occurred_at` | `timestamptz` | Default `now()` |
| `actor_type` | `text` | `user`, `system` (jobs) or `cli` (`CHECK`) |
| `actor_user_id` | `uuid` null | References `users(id)`. Required when `actor_type = 'user'` |
| `company_id` | `uuid` null | References `companies(id)`. Null for group-level events |
| `entity_type` | `text` | `snake_case` noun: `company`, `user`, `group_settings`, `role_assignment`, `tenant`, … |
| `entity_id` | `text` null | Usually a UUID. Text, so composite or external keys also fit |
| `action` | `text` | `create`, `update`, `archive`, `unarchive`, `delete`, `login`, `logout`, `access`, … |
| `changes` | `jsonb` null | `{ "<field>": { "from": …, "to": … } }` for updates; the created values for creates |
| `metadata` | `jsonb` null | Extra context, for example a reason or the session ID |
| `request_id` | `text` null | Correlates with the API logs |
| `ip` | `inet` null | |
| `user_agent` | `text` null | Truncated to 500 chars |

- Indexes: `(company_id, occurred_at DESC)`, `(entity_type, entity_id, occurred_at DESC)`,
  `(actor_user_id, occurred_at DESC)`.
- RLS is forced:
  - the tenant policy, for reads in the company context;
  - the group policy, for reads across all rows in the group context;
  - inserts with `company_id IS NULL OR company_id = <current company>`.
- **Append-only:** the migration revokes `UPDATE` and `DELETE` on `audit_logs` from `erp_app`. Nothing
  in the app can change or remove an entry.

---

## PLT-01 — Audit log

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-02

### User stories
- As a Group Super Admin, I want to see who changed what, when and from where, across the group, so
  that I can investigate problems and answer audits.
- As a Company Admin, I want to see the change history of my company, so that I can check what my team
  did.
- As a developer, I want one simple call that records a mutation in the same transaction, so that no
  change can happen without its audit entry.

### Acceptance criteria
- [ ] Given any mutating service call, when it commits, then exactly one audit entry per changed entity
      exists in the same transaction. When it rolls back, then no audit entry remains.
- [ ] Given an update, then `changes` holds only the fields that actually changed, with `from` and `to`
      values. Sensitive fields (`password_hash`, `token_hash`, secrets, raw tokens) are never stored,
      even if they changed. They appear as `"[redacted]"`.
- [ ] Given `erp_app`, when it tries `UPDATE` or `DELETE` on `audit_logs`, then PostgreSQL refuses.
- [ ] Given a Company Admin of DF18, when they open the audit log, then they see only DF18's entries,
      newest first, filterable by date range, actor, entity type and action, with cursor pagination.
- [ ] Given a Group Super Admin, when they open the group audit log, then they see entries from every
      company and the group-level entries, with an extra company filter.
- [ ] Given an entry, when it is opened, then the detail shows the actor, time (in the viewer's
      timezone, with the zone shown), company, entity, action, IP, user agent, request ID and a
      readable before-and-after diff.
- [ ] Given a user without `platform.audit_log.read`, then the audit endpoints return `403`.
- [ ] On mobile, entries render as cards with a filter sheet, and the detail opens full-screen. On
      desktop, a table with a side detail panel. No horizontal scroll at 360 px.

### Business rules and edge cases
- `AuditService.record({ entityType, entityId, action, changes?, metadata? })` takes the actor, company,
  request ID, IP and user agent from the request context. Jobs record `actor_type = 'system'` and the
  CLI records `cli`. It must be called with the current transaction. A helper builds `changes` from
  before and after objects with the redaction list applied.
- Reads are not audited, except super-admin tenant access (ORG-03) and, later, exports of personal data
  ([security.md](../../04-engineering/security.md)).
- Entries are kept indefinitely in the MVP. Location data is not stored in the audit log; attendance has
  its own retention rules.
- The viewer shows entity and action labels through i18n keys (`audit.entity.company`,
  `audit.action.archive`). Unknown keys fall back to the raw value.
- Actor names come from a join on `users` (group-scoped), so a renamed user shows the current name. The
  actor ID is always kept.
- The date filter is required on the group viewer, with a maximum range of 1 year and a default of the
  last 30 days. This keeps queries on the indexes.
- Export is out of scope for the MVP.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View the company audit log | `platform.audit_log.read` (company) | company |
| View the group audit log | `platform.audit_log.read` (group role) | group |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/audit-logs` | Tenant: `?from=&to=&actorUserId=&entityType=&action=&limit=&cursor=` |
| GET | `/api/v1/audit-logs/{id}` | Tenant: one entry |
| GET | `/api/v1/group/audit-logs` | Group context: the same filters plus `companyId` (or `none` for group-level entries) |
| GET | `/api/v1/group/audit-logs/{id}` | Group context: one entry |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Company audit log (`/{code}/settings/audit`) | Card list (action icon, "<actor> <action> <entity>", relative time, StatusBadge for the action type); filter button opens a FilterSheet; active filters shown as chips; infinite scroll | Card list or compact table | Table (time, actor, action, entity, IP) with a filter bar; a side panel for the detail |
| Group audit log (`/group/audit`) | Same, with a company chip filter | Same | Same, with a company column |
| Entry detail | Full-screen page: summary card, then a diff list (field, old → new) | Dialog or split | Side panel |

### Notifications and jobs
- None.

### Audit
- Not applicable. This feature is the audit log, and reading it is not audited.

### Tests
- Unit: the change-diff builder (nested values, arrays, unchanged fields omitted, redaction list).
- Integration:
  - the entry rolls back with its transaction;
  - `UPDATE` and `DELETE` are refused for `erp_app`;
  - RLS: tenant isolation through the ORG-03 suite, the group policy sees all rows, and inserts of
    group-level (`NULL`) rows work from any context;
  - the filter queries use the indexes (`EXPLAIN` in a test on a seeded table).
- HTTP: the permission matrix for both endpoints; validation of the date range; cursor pagination is
  stable under concurrent inserts.
- E2E: a super admin edits a company, then finds the change in the group audit log with its diff;
  responsive checks at 360, 768 and 1280 px.

### Implementation notes (2026-12-02)
- The 30-day default and the 1-year maximum range apply to the company viewer as well as the group viewer (`AUDIT_RANGE_INVALID`, `AUDIT_RANGE_TOO_LONG`).
- Extra index `(occurred_at DESC, id DESC)` serves the group viewer without a company filter. The cursor is `(occurred_at, id)` at microsecond precision.
- Owner decision (2026-12-02): company profile events (`company` · `create`, `update`, `archive`, `unarchive`) carry that company's `company_id`, so Company Admins see them in their company log. The group context may insert audit rows for any company (see [multi-tenancy.md](../../01-architecture/multi-tenancy.md)).
- The session purge job writes a `session` · `purge` entry with `actor_type = 'system'`.
- Web: on tablet the entry opens as a full page. There is no actor picker: the actor filter is set from an entry and shown as a chip, because Company Admins cannot search users across the group.

### Open questions
- Resolved 2026-12-02: audit entries are kept indefinitely in the MVP.
