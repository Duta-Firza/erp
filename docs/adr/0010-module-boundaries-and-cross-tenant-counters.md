# 0010. Module boundaries: lookup ports, display joins and cross-tenant counters

- **Status:** Accepted
- **Date:** 2026-12-02
- **Related:** PPL-01, ORG-05, ORG-06, IAM-05, [0003](0003-shared-schema-multi-tenancy-with-rls.md),
  [0009](0009-rls-session-contexts.md)

## Context

`erp-api` is a modular monolith, and its rules say modules use each other's exported services, never
each other's tables. PPL-01 (employee records) exposed three places where that rule needs a precise
shape:

1. **Circular needs.** IAM needs to know whether a user has an active employment (membership), and Org
   needs employee counts (the "in use" checks for departments, positions and job levels). People in turn
   depends on IAM (users) and Org (departments, positions). Direct imports would be circular.
2. **Display data.** Lists and details show names from other modules: the actor's name in the audit
   log, the department and position names on an employee, the user's name and email on an employee.
   Calling a service for every row would mean N+1 queries or a lot of batching code for read-only text.
3. **A rule that spans tenants.** HR may edit a person's shared data only while the person has no other
   active employment (PPL-01). Inside one company's tenant context, RLS correctly hides the person's
   employments in other companies, so the rule cannot be checked by counting them.

## Decision

1. **Lookup ports for reverse dependencies.**
   - A module that needs data owned by a module that depends on it declares a small interface (a
     "port"), for example `EmploymentDirectory` in IAM and `EmployeeLookup` in Org.
   - The owning module registers the implementation at startup (`PeopleLookups` fills both).
   - Ports are read-only, and they answer only narrow questions (counts, existence, membership).
2. **Read-only display joins are allowed.**
   - Query code for lists and details may join another module's tables to read display fields: names,
     codes, emails and statuses.
   - Writes, business rules and validation of another module's data always go through that module's
     services or ports.
   - Display joins still run inside the request's database context, so RLS applies.
3. **Cross-tenant facts are kept as group-level counters.**
   - When a rule needs one fact about a person across all companies, keep a counter on the group-scoped
     row: `users.active_employment_count`.
   - A database trigger on `employees` maintains it.
   - The counter reveals no tenant data (not which companies, only how many), so any context may read
     it.

## Consequences

- **Positive:**
  - module dependencies stay acyclic;
  - lists stay fast with plain joins;
  - the person-data rule works without weakening RLS or adding a cross-tenant context.
- **Negative / trade-offs:**
  - display joins couple query code to another module's column names, so renaming such a column means
    updating those queries (the tests catch it);
  - triggers are logic outside TypeScript, so each one needs an integration test and a comment that
    points to its rule.
- **Follow-ups:** record any new counter or port in this ADR's list when it is added. The list today
  is:
  - `users.active_employment_count`;
  - `EmploymentDirectory`;
  - `EmployeeLookup`;
  - `CompanyLifecycle` (ATT-02): an org core hook that runs when a company is created and when its
    work week changes. Attendance registers on it to create the default schedule and the policy row,
    and to keep the work week in sync. Every process that creates companies or changes the work week
    must import `AttendanceCoreModule`, and the CLI does.
  - `EmploymentChanges` (ATT-07): a people hook that runs when an employment's join or end date
    changes. Attendance registers on it to recompute the affected days.
  - `DirectoryReader.cardsFor()` (ATT-09): the people directory's person cards, read by attendance for
    team views.
  - `EmploymentChanges.reportingChanged()` and `ended()` (APR-01): further people hooks. Approvals
    registers on them to re-resolve steps when a manager changes, and to cancel the requests of a person
    who leaves. Leave registers on the date changes to recount its days (LEV-05).
  - `CompanyRoleChanges.rolesChanged()` and `UserAccountChanges.userDisabled()` (APR-01): IAM hooks.
    Approvals registers on them to re-resolve role steps and to move steps away from disabled
    approvers.
  - `CompanyCapabilities` (APR-02): an IAM port that adds flags to the `/me` companies. Approvals
    registers `canApprove` on it.
  - `ApprovalEngine` and `ApprovalHandlerRegistry` (APR-01): the approvals port that request modules
    call, and the registry where they register their handlers. Approvals never imports a request
    module. Request modules learn who took part in an approval through `isParticipant` and the batch
    `participantIn` (LEV-07), never by reading approval tables.
  - `NotificationTypes` and `NotificationService` (PLT-04): the platform registry where each module
    registers its notification types, and the service it calls to notify people.
  - `WorkingCalendar` and `WorkCalendarChanges` (LEV-04, ATT-13): an attendance port that answers
    which dates an employee works, and an attendance hook that fires in the same transaction when
    holidays, schedule assignments or schedule days change. Leave reads the first and registers on the
    second.
  - `LeaveDays` (ATT-13): an attendance port for approved leave days. Leave implements it in
    `LeaveAttendanceDays`. Without a registered source it returns nothing, so attendance never depends on
    leave.
  - `LeaveFacts` (LEV-01): a port inside leave. The ledger and requests fill in the usage counts and
    locks that the types and settings show.

## Alternatives considered

| Option | Why not |
|---|---|
| Shared "kernel" module that owns users, employees and structure | Collapses the module boundaries the monolith relies on, and every feature would touch it. |
| Domain events with read models in each module | More moving parts than this scale needs. Can be revisited if modules are ever split into services. |
| Checking other employments in the self context of the person | The acting user is HR, not the person, so the self policy does not apply. A special context for this one rule would widen ADR 0009. |
