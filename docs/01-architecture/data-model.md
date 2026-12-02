# Data Model

This document describes the **intended** data model. The authoritative schema is the Drizzle schema
and the migrations in `erp-api`. When they diverge, update this file in the same change.

## Conventions

| Topic | Convention |
|---|---|
| Naming | `snake_case`. Tables are plural (`employees`) and columns singular. |
| Primary key | `id uuid` with the default `uuidv7()` (native in PostgreSQL 18), so IDs sort by time. |
| Tenant key | `company_id uuid NOT NULL REFERENCES companies(id)` on every tenant table, plus an RLS policy ([multi-tenancy](multi-tenancy.md)). |
| Timestamps | `created_at`, `updated_at` as `timestamptz` (UTC). Business local dates use `date`. |
| Actors | `created_by`, `updated_by` reference `users(id)` where useful. The full history is in `audit_logs`. |
| Deletion | Master data is archived with `archived_at`, not hard-deleted. Transactional records are never deleted. They are cancelled or reversed. |
| Enums | `text` with a `CHECK` constraint, which is easier to migrate than PostgreSQL enums. |
| Ledgers | Balances (for example leave) are stored as append-only ledger rows. Current values are derived and may be cached. |
| Uniqueness | Unique codes are unique per company: `UNIQUE (company_id, code)`. |
| Indexes | Every foreign key is indexed, and tenant tables lead composite indexes with `company_id`. |

## Phase 1 — platform core

Group-scoped tables:
- `users`: email (unique, citext), password_hash, full_name, phone, avatar_file_id, locale, status, last_login_at
- `sessions`: user_id, token_hash, user_agent, ip, last_seen_at, expires_at, revoked_at
- `password_reset_tokens`, `invitations` (company_id, email, role, token_hash, expires_at, accepted_at)
- `companies`: code (unique), legal_name, display_name, parent_company_id, logo_file_id, brand_color, default_timezone, address, tax_id (NPWP), status
- `group_settings`: a single row with the group name, logo and defaults
- `permissions` (code, module, scope, description, deprecated_at), `roles` (code, scope, is_system; system roles only in the MVP, so there is no company_id until custom roles arrive), `role_permissions`, `group_role_assignments` (user_id, role_id)
- `audit_logs` (mixed, append-only): occurred_at, actor_type, actor_user_id, company_id nullable, entity_type, entity_id, action, changes jsonb, metadata jsonb, request_id, ip, user_agent
- `files`: company_id nullable, storage_key, filename, mime_type, size, uploaded_by

Tenant-scoped tables:
- `company_role_assignments`: user_id, role_id. Has a read-only self policy ([ADR 0009](../adr/0009-rls-session-contexts.md))
- `company_settings`: work_week, timezone, locale and other per-company options
- `work_locations`: name, address, latitude, longitude, radius_m, timezone
- `departments`: name, code, parent_id, head_employee_id
- `job_levels`: name, rank
- `positions`: title, code, department_id, job_level_id
- `employees`: user_id, employee_no, employment_type, work_arrangement, department_id, manager_employee_id, work_location_id, join_date, end_date, status. `UNIQUE (company_id, user_id)` for active employment.
- `employee_positions`: employee_id, position_id, is_primary, start_date, end_date

## Phase 2 — attendance

- `holidays`: company_id nullable (NULL means a national holiday), date, name, type
- `work_schedules`: name, type (fixed / flexible), days jsonb (per weekday: working?, start, end), grace_minutes, min_work_minutes
- `employee_schedules`: employee_id, schedule_id, effective_from, effective_to
- `attendance_policies`: one per company. Holds accuracy_threshold_m, location_mode (record / flag / enforce), clock-in window, allow_offline and retention_days.
- `attendance_events`: employee_id, kind (in / out), occurred_at (device), received_at (server), latitude, longitude, accuracy_m, address, nearest_location_id, distance_m, within_location, source (online / offline / native), device_info, note, idempotency_key (unique per employee)
- `attendance_days`: employee_id, local_date, schedule snapshot, first_in_at, last_out_at, worked_minutes, late_minutes, early_out_minutes, status. Recomputed from events, leave and holidays.

## Phase 3 — leave, approvals, notifications

- `leave_types`: company_id nullable (template), code, name, paid, requires_attachment, counts_working_days_only, allow_half_day
- `leave_policies`: leave_type_id, entitlement_days, eligibility_months, accrual_method, carry_over_max, carry_over_expiry_months, min_notice_days, max_consecutive_days, allow_negative
- `leave_ledger`: employee_id, leave_type_id, period, entry_type (grant / accrual / usage / adjustment / carry_over / expiry / reversal), days (signed), reference (request_id), note
- `leave_requests`: employee_id, leave_type_id, start_date, end_date, half_day_part, days_count, reason, attachment_file_id, handover_employee_id, status, approval_instance_id
- `approval_flows`: request_type, name, steps jsonb (approver resolver: direct_manager / manager_level_n / role / position / user), active
- `approval_instances`: request_type, request_id, requester_employee_id, status, current_step
- `approval_actions`: instance_id, step, approver_user_id, action (approve / reject / cancel / skip), comment, acted_at
- `attendance_corrections`: employee_id, local_date, requested in/out times, reason, status, approval_instance_id
- `notifications`: user_id, company_id nullable, type, payload jsonb, read_at
- `push_subscriptions`: user_id, endpoint, keys, user_agent
