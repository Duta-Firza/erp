# Approvals

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

The approvals module is a generic engine that routes a request through an ordered chain of approvers,
records every decision and tells the request's module the outcome. It owns:
- the approval flows of each company (APR-01);
- the approval instances, their approvers and their history (APR-01);
- the approvals inbox, the "Pengajuan" list of a person's own requests, and the admin overview
  (APR-02).

It does **not** own requests. Each request module keeps its own table, form, rules and status, and
hands the approval part to the engine:
- `leave_request` and `leave_cancellation` (LEV-04, LEV-05, [leave.md](leave.md));
- `attendance_correction` (ATT-12, [attendance.md](attendance.md)).

New request types register later without changes to the engine.

- **Users:**
  - **Requesters** are employees. They submit requests in a module and follow them under "Pengajuan".
  - **Approvers** are whoever a flow step resolves to: managers, HR Admins, Company Admins, holders of a
    position, or a named person. They decide from the "Persetujuan" inbox.
  - **Company Admins and HR Admins** configure the flows, watch all requests and reassign stuck ones.
  - **Group Super Admins** are told when a company has no approver at all.
- **Relations:**
  - the manager tree (`employees.manager_employee_id`, PPL-01) drives the manager steps;
  - positions (ORG-06) and `employee_positions` (PPL-01) drive the position steps;
  - company roles (IAM-05) drive the role steps and the fallback;
  - notifications go through PLT-04 ([platform-services.md](platform-services.md));
  - every mutation is audited (PLT-01).
- **Module boundaries** ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)):
  - request modules depend on approvals. They call the `ApprovalEngine` port and register a handler;
  - approvals never imports a request module. It calls the registered handlers;
  - approvals reads the manager chain and position holders through people's exported services, and
    role holders through IAM's. People and IAM tell approvals about changes through hooks (see APR-01).
- Tenant tables use the tenant context. `approval_assignees` adds a read-only self policy for the
  per-company counts in the company switcher
  ([ADR 0009](../../adr/0009-rls-session-contexts.md)).

**Terms used in every feature:**
- **Flow.** The ordered steps a company uses for one request type.
- **Instance.** One request's journey through a flow. It snapshots the flow's steps when it is
  submitted, so later flow edits never change a request in progress.
- **Step.** One stage of an instance. A step is decided by the **first** of its approvers to approve
  or reject. Every step must be approved, in order, for the request to be approved. One rejection ends
  the instance.
- **Assignee.** A user who may decide the current step. An assignee is always a member of the company
  (an active employment or a company role) with an active account.
- **Requester.** The employee who submitted the request, in the company of the request.

### Engine contract

The contract below is shared with the request modules (LEV-04, LEV-05, ATT-12). It lives in erp-api as
the `ApprovalEngine` port and the `ApprovalHandlerRegistry`, exported by the approvals core module.

```ts
type ApprovalRequestType = 'leave_request' | 'leave_cancellation' | 'attendance_correction';

type ApprovalActor = { type: 'user'; userId: string } | { type: 'system' };

/** Why a pending instance ended without a decision. */
type ApprovalCancelReason = 'withdrawn' | 'admin' | 'requester_left' | 'expired';

interface ApprovalEngine {
  /**
   * Starts the flow. Call it inside the request module's tenant transaction, after the request row
   * exists with its pending status. Resolves step 1 (and skips steps, see APR-01). When every step is
   * skipped, the instance is approved at once and the handler's onApproved has already run when
   * submit returns.
   */
  submit(input: {
    requestType: ApprovalRequestType;
    requestId: string;
    requesterEmployeeId: string;
  }): Promise<ApprovalInstanceSummary>;

  /**
   * Ends a pending instance. The caller has already checked that the actor may do it (the requester,
   * or the module's own admin rule). Calls the handler's onCancelled in the same transaction.
   * The default reason is `withdrawn` for a user actor and `expired` for the system.
   */
  cancel(input: {
    instanceId: string;
    actor: ApprovalActor;
    reason?: ApprovalCancelReason;
  }): Promise<ApprovalInstanceSummary>;

  /** Read-only summaries for module lists and detail pages, in the current tenant transaction. */
  summaries(instanceIds: readonly string[]): Promise<ReadonlyMap<string, ApprovalInstanceSummary>>;

  /**
   * Whether the user takes part in an instance: a current, past or removed approver of any step.
   * Request modules use it to let approvers open their detail pages (LEV-04, ATT-12).
   */
  isParticipant(instanceId: string, userId: string): Promise<boolean>;
  /** The same check for many instances at once, in one query (LEV-07's `canOpen`). */
  participantIn(instanceIds: readonly string[], userId: string): Promise<ReadonlySet<string>>;
}

interface ApprovalInstanceSummary {
  id: string;
  requestType: ApprovalRequestType;
  requestId: string;
  status: 'pending' | 'approved' | 'rejected' | 'cancelled';
  currentStep: number | null; // null once finished
  totalSteps: number;
  pendingApprovers: { userId: string; fullName: string }[];
  needsAssignment: boolean;
}

interface ApprovalCallbackContext {
  companyId: string;
  instanceId: string;
  actor: ApprovalActor; // who made the final decision or ended the instance
  occurredAt: Date;
  cancelReason?: ApprovalCancelReason; // onCancelled only
}

interface ApprovalDescribeContext {
  companyId: string;
  locale: 'id' | 'en'; // the viewer's language
  viewer: { userId: string; relation: 'requester' | 'approver' | 'admin' };
}

/** What an inbox card, a list row and a notification show. Strings are already translated. */
interface ApprovalCard {
  title: string; // "Cuti tahunan"
  subtitle: string | null; // "3 hari kerja"
  period: { from: string; to: string } | null; // local dates; one day: from = to
  link: string; // company-relative web path of the module's detail page, e.g. "leave/requests/<id>"
  facts: { label: string; value: string }[]; // at most 6
  requestStatus: string | null; // the module's own status code when it differs from the outcome
}

interface ApprovalRequestHandler {
  readonly type: ApprovalRequestType;
  onApproved(ctx: ApprovalCallbackContext, requestId: string): Promise<void>;
  onRejected(ctx: ApprovalCallbackContext, requestId: string, reason: string): Promise<void>;
  onCancelled(ctx: ApprovalCallbackContext, requestId: string): Promise<void>;
  describe(
    ctx: ApprovalDescribeContext,
    requestIds: readonly string[],
  ): Promise<ReadonlyMap<string, ApprovalCard>>;
}

// At module init: approvalHandlers.register(handler)
```

Rules of the contract:
- **One transaction.** The callbacks run inside the tenant transaction of the decision that triggers
  them: an approve, a reject, a cancel, or a submit that skips every step. If a callback throws, the
  whole decision rolls back, nothing is recorded or notified, and the API answers with the callback's
  problem code. For example, LEV-05 may refuse an approval with `409` and its own code when the
  balance no longer covers the leave.
- **Status lives in the module.** The module sets its request's status in the callbacks: approved,
  rejected or cancelled. `onCancelled` runs whoever started the cancellation: the requester through the
  module, the generic withdraw endpoint (APR-02), or the system.
- **Intermediate steps** do not call the handler. Only the final outcome does.
- **One pending instance per request.** `submit` answers `409` `APPROVAL_PENDING_EXISTS` when the
  same type and request already have a pending instance. A request that was rejected or cancelled is
  final; a new request is a new row.
- **Describe** is called in batches, once per type per page, never per row. It must return a card for
  every ID. A missing card shows as "Pengajuan tidak tersedia". The module may hide sensitive facts
  (for example a sick-leave reason) by `viewer.relation`.
- **Notifications.** The engine stores its notifications in the same transaction, and PLT-04 delivers
  them after the commit (see APR-01). Request modules may send their own types through
  `NotificationService.notify`.
- **Tests.** The engine's own tests use a test-only request type, `test_request`, registered by a test
  handler. The request type check in the database and the `ApprovalRequestType` enum in the OpenAPI
  spec include it, but no handler registers it outside the tests, so `GET /approval-request-types` never
  lists it.

## Shared data model

Conventions: [data-model.md](../../01-architecture/data-model.md). All four tables are tenant tables
with `company_id`, forced RLS with `tenant_isolation`, and composite `(company_id, id)` foreign keys
inside the company. `approval_assignees` also has a read-only `self_read` policy.

**`approval_flows`** (APR-01)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `request_type` | `text` | A registered type (`CHECK`: `leave_request`, `leave_cancellation`, `attendance_correction`). A module that adds a type extends the check in its own migration. Unique on `(company_id, request_type)` |
| `steps` | `jsonb` | 1–5 ordered steps, each `{ "resolver": … }` (below) |
| `skip_repeated_approver` | `boolean` | Default `true` (see APR-01) |
| timestamps, actors | | |

A company without a row for a type uses the **built-in default**: one `direct_manager` step, with
`skip_repeated_approver` on. Saving a flow creates its row. No rows are seeded, so new companies and
new request types need no backfill.

Step resolvers:
- `{ "type": "direct_manager" }`;
- `{ "type": "manager_level_n", "level": 2 }`: the manager `level` steps up the chain (2–10; level 1
  is the direct manager);
- `{ "type": "role", "role": "hr_admin" }`: `hr_admin` or `company_admin`;
- `{ "type": "position", "positionId": "<uuid>" }`: everyone who currently holds the position in the
  company, as a primary or concurrent position;
- `{ "type": "user", "userId": "<uuid>" }`: one named member of the company.

The same resolver may not appear twice in a flow.

**`approval_instances`** (APR-01)

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id` | `uuid` | |
| `request_type` | `text` | Same check as the flows |
| `request_id` | `uuid` | The request module's row. No foreign key, because the engine is generic. A partial unique index on `(company_id, request_type, request_id) WHERE status = 'pending'` allows one pending instance per request |
| `requester_employee_id` | `uuid` | The requester's employee record in this company |
| `requester_user_id` | `uuid` | References `users(id)`. Copied for lists, notifications and the self summary |
| `flow_id` | `uuid` null | The flow row used, or null for the built-in default |
| `steps` | `jsonb` | Snapshot of the flow's steps at submission |
| `skip_repeated_approver` | `boolean` | Snapshot of the flow setting |
| `status` | `text` | `pending`, `approved`, `rejected`, `cancelled` |
| `current_step` | `int` null | 1-based. Null once the instance has finished |
| `needs_assignment` | `boolean` | True while the current step has no approver at all (see APR-01) |
| `cancel_reason` | `text` null | `withdrawn`, `admin`, `requester_left`, `expired` |
| `submitted_at` | `timestamptz` | |
| `step_started_at` | `timestamptz` null | When the current step became active. Drives waiting times and reminders |
| `decided_at` | `timestamptz` null | When the instance finished |
| timestamps | | |

Indexes:
- `(company_id, status, submitted_at)`;
- `(company_id, requester_user_id, submitted_at DESC)`;
- `(company_id, request_type, request_id)`.

**`approval_assignees`** (APR-01): who may decide each step.

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `instance_id` | `uuid` | |
| `step` | `int` | |
| `user_id` | `uuid` | References `users(id)` |
| `employee_id` | `uuid` null | The approver's employee record in this company, when they have one (display only) |
| `source` | `text` | `resolver`, `fallback_hr_admin`, `fallback_company_admin`, `reassigned` |
| `status` | `text` | `pending`, `approved`, `rejected`, `superseded` (the step ended through someone else's decision, a withdrawal or a cancellation), `removed` (re-resolution or reassignment took the step away) |
| `assigned_at`, `closed_at` | `timestamptz`, `timestamptz` null | |

- A partial unique index on `(company_id, instance_id, step, user_id) WHERE status = 'pending'`.
- Indexes: `(company_id, user_id, status)` for the inbox, and `(user_id) WHERE status = 'pending'` for
  the self summary.
- RLS: `tenant_isolation`, plus `self_read`
  (`USING (user_id = NULLIF(current_setting('app.user_id', true), '')::uuid)`), so the company switcher
  can count a person's pending approvals in every company in one self-context query. The rows hold
  IDs and statuses only, no request data.

**`approval_actions`** (APR-01, append-only): the history of an instance.

| Column | Type | Rules |
|---|---|---|
| `id`, `company_id`, `instance_id` | `uuid` | |
| `step` | `int` null | Null for `submit` and `cancel` |
| `action` | `text` | `submit`, `approve`, `reject`, `skip`, `reassign`, `cancel` |
| `actor_type` | `text` | `user` or `system` |
| `actor_user_id` | `uuid` null | Required when `actor_type = 'user'` |
| `reason` | `text` null | Free text: the rejection reason (required), the approval note (optional), the reassignment reason (required). At most 500 chars |
| `reason_code` | `text` null | For skips and system actions: `self`, `already_approved`, `manager_changed`, `position_changed`, `role_changed`, `approver_left`, and the cancel reasons |
| `metadata` | `jsonb` null | For example `{ "from": [userIds], "to": [userIds] }` for a reassignment |
| `acted_at` | `timestamptz` | |

- Indexes: `(company_id, instance_id, acted_at)`, and `(company_id, actor_user_id, acted_at DESC)` for
  "decided by me".
- `erp_app` has no `UPDATE` or `DELETE` on `approval_actions`.
- Compared with the sketch in [data-model.md](../../01-architecture/data-model.md): `approver_user_id`
  becomes `actor_user_id` (the actor of a cancel is the requester), `comment` becomes `reason` plus
  `reason_code`, and `submit` and `reassign` are added. `approval_flows` has no `name` or `active`:
  there is exactly one flow per company and type.

Request tables (`leave_requests`, `attendance_corrections`, …) keep their own `status` and an
`approval_instance_id` (`uuid` null, a composite foreign key into `approval_instances`).

---

## APR-01 — Approval engine

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As a Company Admin or HR Admin, I want to set who approves each kind of request in my company, for
  example the direct manager and then HR, so that approvals follow our rules.
- As an admin, I want to try a flow on an employee before saving it, so that I can see who would
  approve their requests.
- As an approver, I want to approve or reject a request with a note or a reason, so that the requester
  knows why.
- As a requester, I want my request to reach someone even when I have no manager, and never to wait
  on myself, so that it does not get stuck.
- As an HR Admin, I want stuck requests to move to someone else when an approver leaves or changes
  role, and to reassign them by hand when needed, so that nothing waits forever.
- As an auditor, I want a full history of every request, so that each decision can be traced.
- As a developer of a request module, I want one engine to call, so that leave, corrections and later
  modules share the same approval behavior.

### Acceptance criteria
- [ ] Given "Alur persetujuan" (`/$company/settings/approvals`), then each registered request type is
      listed with its steps, a "Bawaan" badge while it uses the built-in default, and a warning badge
      when a step has a problem (see the business rules).
- [ ] Given an admin with `approvals.flow.manage`, when they save a flow with 1–5 steps, each with one
      resolver, then the flow is stored and audited with a diff, and **only new requests** use it.
      Pending instances keep their snapshot.
- [ ] Given a step with an unknown or archived position, a user who is not a member of the company, a
      level outside 2–10, more than 5 steps, or the same resolver twice, then the API returns `422`
      `VALIDATION_FAILED` with field errors (`position_not_found`, `user_not_member`,
      `duplicate_step`, …).
- [ ] Given "Kembalikan ke bawaan", then the flow returns to one `direct_manager` step, audited as a
      reset.
- [ ] Given "Coba alur" with an employee and the steps on screen (saved or not), then the API answers
      the approvers each step would have today, with notes for fallbacks and skips. Nothing is stored.
- [ ] Given a request module that calls `submit`, then an instance is created with a snapshot of the
      flow, step 1 is resolved by the rules below, a `submit` action is recorded, the assignees get
      `approval.requested`, and the submit is audited.
- [ ] Given the direct manager of the requester as the only approver of a step, when they approve with
      an optional note (at most 500 characters), then:
  - the step is approved, and the next step is resolved and notified;
  - after the last step, the instance is `approved`, the handler's `onApproved` runs in the same
    transaction, and the requester gets `approval.decided`.
- [ ] Given a rejection, then a reason of 5–500 characters is required (`422` `VALIDATION_FAILED` on
      `reason`). The instance becomes `rejected` at once, `onRejected` receives the reason, the
      remaining steps never start, and the requester gets `approval.decided`.
- [ ] Given two approvers of the same step who decide at the same time, then the first decision wins.
      The second gets `409` `APPROVAL_ALREADY_DECIDED` with the outcome, the name of who decided and
      when, and nothing of theirs is recorded.
- [ ] Given a request whose step resolves to nobody (for example no manager), then the step goes to the
      company's HR Admins, else to its Company Admins. The requester is never one of the approvers.
- [ ] Given a step whose only resolved approver is the requester, then it is skipped and recorded as
      `skip` with `self`. When every step is skipped, the instance is approved during `submit`.
- [ ] Given `skip_repeated_approver` on, when every approver of a step already approved an earlier
      step of the same request, then the step is skipped with `already_approved`.
- [ ] Given no approver at all, not even through the fallback, then the instance stays pending with
      `needs_assignment`, is never approved automatically, and the Group Super Admins get
      `approval.unassigned`.
- [ ] Given a pending instance and its requester, when the request is withdrawn (through the module or
      the generic withdraw endpoint), then it becomes `cancelled` with `withdrawn`, `onCancelled` runs,
      and the pending approvers get `approval.cancelled`. A withdrawal after a decision returns `409`
      `APPROVAL_ALREADY_DECIDED`.
- [ ] Given a pending step that uses the manager tree, when the requester's manager (or a manager
      higher up the chain) changes, then the step is re-resolved: new approvers are added and
      notified, approvers who no longer apply are removed, and a `reassign` action with
      `manager_changed` is recorded. The same holds when a position, a company role or an approver's
      employment or account changes.
- [ ] Given a step that an admin reassigned by hand, then automatic re-resolution leaves it alone,
      unless an assignee stops being a member of the company.
- [ ] Given the requester's employment ends while a request is pending, then the instance is cancelled
      with `requester_left` by the system, and the handler's `onCancelled` runs.
- [ ] Given an admin with `approvals.request.manage`, when they reassign the current step to 1–5
      members with a reason, then the previous assignees are removed, the new ones are notified, and a
      `reassign` action is recorded and audited. The requester cannot be chosen (`422`
      `REASSIGN_TARGET_INVALID`).
- [ ] Given the instance detail, then the requester, every current or past assignee, and holders of
      `approvals.request.read` see its full history. Everyone else gets `404`.
- [ ] Given company A, then company B's flows, instances, assignees and actions are invisible and
      unmodifiable (isolation suite).
- [ ] Given a person employed by DF and DF18, then a DF request is routed with DF's flow and DF's
      manager tree only, and it appears only in the DF context.
- [ ] At 360 px the flow list and the flow editor render as cards and full-screen forms, with no
      horizontal scroll.

### Business rules and edge cases
- **Resolving a step.** For step *k* of a request by requester R in company C:
  1. The step's resolver gives a set of users:
     - `direct_manager`: the user of R's `manager_employee_id`;
     - `manager_level_n`: the manager *n* steps up the chain, walked inside C (at most 10 levels);
     - `role`: the holders of that company role in C;
     - `position`: the users with an active employment in C who hold the position on C's local date;
     - `user`: that user, if they are a member of C.
     
     Only users with an active account count.
  2. If the set is exactly {R}, the step is skipped (`self`).
  3. Otherwise R is removed. If anyone is left, they are the approvers (`resolver`).
  4. If nobody was resolved, the fallback applies: the HR Admins of C without R
     (`fallback_hr_admin`), else the Company Admins of C without R (`fallback_company_admin`).
  5. If the only person the fallback found is R, the step is skipped (`self`). If the fallback found
     nobody at all, the instance gets `needs_assignment` (see below).
  6. With `skip_repeated_approver` on, a step whose approvers all approved an earlier step of the same
     instance is skipped (`already_approved`).
  7. A skipped step records a `skip` action, and the next step is resolved at once. Past the last step,
     the instance is approved and `onApproved` runs.
- **Manager steps beyond the top.** `manager_level_n` for a requester whose chain is shorter resolves
  nobody and so falls back to HR (see the open questions).
- **No approver at all.** This happens only when the company has no HR Admin and no Company Admin,
  for example after its only admin left.
  - The instance stays pending with `needs_assignment`. It is never approved automatically.
  - The Group Super Admins get `approval.unassigned`. They open the company and reassign the step.
  - As soon as an HR Admin or Company Admin exists, the nightly check (below) assigns them.
- **Deciding.**
  - Only a pending assignee of the current step may approve or reject it. The request names the step
    it acts on (`step`), so a decision never lands on a later step by accident.
  - The decision locks the instance row (`SELECT … FOR UPDATE`). If the instance or that step is no
    longer pending, the answer is `409` `APPROVAL_ALREADY_DECIDED`. If the caller is not, or no longer,
    a pending assignee of that step, the answer is `403` `APPROVAL_NOT_APPROVER`.
  - When a step is decided, its other assignees become `superseded`.
  - There is no "all approvers of a step must approve" rule in the MVP: the first decision wins.
- **Re-resolution while pending.** People and IAM tell approvals about changes through hooks
  ([ADR 0010](../../adr/0010-module-boundaries-and-cross-tenant-counters.md)), in the same tenant
  transaction as the change:
  - people's `EmploymentChanges` gains `reportingChanged(companyId)` (a manager set or changed, an
    employment ended, a position assigned or ended);
  - IAM gains `CompanyRoleChanges` (`rolesChanged(companyId, userId)`) and a `userDisabled(userId)`
    event. A disabled account is handled by a job that visits each company the person belonged to.
  
  On a change, the engine re-resolves the **current step** of every pending instance in the company
  whose resolver depends on it (manager, position or role). Requests are few, so it does not try to
  narrow them down further.
  - Unchanged result: nothing happens.
  - New approvers: added (`resolver`) and sent `approval.requested`.
  - Approvers who no longer apply: `removed`.
  - One `reassign` action is recorded, with `actor_type = system` and the reason code
    (`manager_changed`, `position_changed`, `role_changed` or `approver_left`).
  - The fallback and skip rules apply as at submission.
  - A step reassigned by hand is left alone, unless one of its assignees stops being a member of the
    company. Then that assignee is removed, and if nobody is left, the step is resolved again.
  - Steps that were already decided never change.
- **Nightly safety check.** The job `approvals.assignees.verify` re-resolves every pending step where an
  assignee is no longer an active member, and every instance with `needs_assignment`. It catches any
  change a hook missed.
- **Requester leaves.** When the requester's employment becomes `ended` (at once or through the closing
  job), their pending instances are cancelled with `requester_left`.
- **Reassignment by hand.** Holders of `approvals.request.manage` may replace the current step's
  assignees with 1–5 members of the company (not the requester), with a reason of 5–500 characters.
  Reassigning to themselves and then deciding is how HR settles an urgent request.
- **Delegation** (an approver hands their approvals to someone while away) is not in the MVP. HR
  reassigns instead (see the open questions).
- **Reminders.** The job `approvals.remind` runs hourly. For each company where it is 08:00 local time
  (the company's timezone), it sends one `approval.reminder` per assignee who has steps waiting for more
  than 24 hours, with the count. There is no automatic escalation.
- **Flow warnings.** The flow list flags steps that would fall back today:
  - `user_not_member`: the named person left the company;
  - `position_archived` or `position_unfilled`: the position is archived or nobody holds it;
  - `role_unassigned`: nobody holds the role.
  
  Saving refuses unknown positions and non-members, but these can drift later, so they are warnings.
- **Statuses.** An instance moves `pending → approved | rejected | cancelled`. Finished instances never
  change. A cancelled leave after approval is a new `leave_cancellation` instance (LEV-05), not a change
  to the approved one.
- **Time.** All instants are stored in UTC. Waiting times count from `step_started_at`. Reminders use
  the company's default timezone.
- **Per-company isolation.**
  - Flows, instances, assignees and actions belong to one company and are read in its tenant context.
  - A person employed by two companies (for example Rina Wijaya in DF and DF18) has a separate
    employee record, manager and flow in each. Her DF request never involves DF18.
  - As an approver, she sees DF items only in DF. The company switcher shows how many wait in the other
    company (APR-02), through the self policy on `approval_assignees`.
  - Notifications carry the company, and opening one switches to it (PLT-04).
- **Who may see an instance:** the requester, its current and past assignees, and holders of
  `approvals.request.read`. The requester's managers who are not assignees do not see it. Everyone
  else gets `404`.
- **Error codes:**
  - `APPROVAL_ALREADY_DECIDED` (`409`): the instance or the step is no longer pending. The problem
    body adds `approvalStatus` (not `status`, which problem+json keeps for the HTTP status), `decidedBy`
    (`{ fullName }`, when a person decided) and `decidedAt`;
  - `APPROVAL_NOT_APPROVER` (`403`): the caller may see the instance but cannot decide that step;
  - `APPROVAL_NOT_REQUESTER` (`403`): someone other than the requester tried the generic withdraw;
  - `APPROVAL_PENDING_EXISTS` (`409`): from `submit`, see the contract;
  - `REASSIGN_TARGET_INVALID` (`422`): a reassignment to the requester or to a non-member.

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| View the flows | `approvals.flow.read` (new; `company_admin`, `hr_admin`) | company |
| Edit, reset and preview flows | `approvals.flow.manage` (new; `company_admin`, `hr_admin`) | company |
| Approve or reject a step | implicit: a pending assignee of that step | assigned |
| Withdraw a pending request | implicit: the requester (modules may add their own admin rule) | self |
| View an instance and its history | implicit for the requester and the assignees; otherwise `approvals.request.read` (new; `company_admin`, `hr_admin`) | self / assigned / company |
| Reassign the current step | `approvals.request.manage` (new; `company_admin`, `hr_admin`) | company |

Decisions are checked in the API from `approval_assignees`, never from the UI.

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/approval-request-types` | The registered types: `[{ type, module }]`. Labels are i18n keys in the web app |
| GET | `/api/v1/approval-flows` | Each type's flow: `[{ requestType, steps: [{ resolver, label }], skipRepeatedApprover, isDefault, updatedAt, updatedBy, warnings: [{ step, code }] }]` |
| GET | `/api/v1/approval-flows/{requestType}` | One flow, with the names of named users and positions |
| PUT | `/api/v1/approval-flows/{requestType}` | `{ steps: [{ resolver }], skipRepeatedApprover }` → the saved flow |
| POST | `/api/v1/approval-flows/{requestType}/reset` | Back to the built-in default → the flow |
| POST | `/api/v1/approval-flows/{requestType}/preview` | `{ employeeId, steps?, skipRepeatedApprover? }` → `{ steps: [{ step, outcome: approvers \| skip \| needs_assignment, source, skipReason, approvers: [{ userId, fullName, avatarUrl }] }] }` |
| GET | `/api/v1/approvals/{id}` | The instance: requester, card, steps with their assignees and statuses, history, and `can: { approve, reject, withdraw, reassign }` |
| POST | `/api/v1/approvals/{id}/approve` | `{ step, note? }` → the updated summary |
| POST | `/api/v1/approvals/{id}/reject` | `{ step, reason }` → the updated summary |
| POST | `/api/v1/approvals/{id}/withdraw` | The requester withdraws → the updated summary (`cancel` with `withdrawn`) |
| POST | `/api/v1/approvals/{id}/reassign` | `{ step, userIds (1–5), reason }` → the updated summary |

All paths are tenant-scoped (`X-Company-Id`). The inbox and list endpoints are in APR-02.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Alur persetujuan (`/$company/settings/approvals`, Administrasi) | One card per type ("Cuti", "Pembatalan cuti", "Koreksi absensi") showing the chain as chips ("Atasan langsung → HR Admin"), a "Bawaan" badge and warning badges | Cards in two columns | Table: type, steps, last changed, warnings |
| Flow editor (`/$company/settings/approvals/$requestType`) | Full-screen form: numbered StepRows (resolver label and detail, "Naikkan", "Turunkan" and "Hapus" buttons, 44 px), "Tambah langkah", the switch "Lewati penyetuju yang sudah menyetujui", "Kembalikan ke bawaan" in the overflow menu, sticky "Simpan" | Same, with "Coba alur" below the steps | Steps on the left, "Coba alur" in a side panel |
| Step sheet | Bottom sheet: the resolver as a radio list ("Atasan langsung", "Atasan tingkat ke-…", "Peran", "Jabatan", "Orang tertentu"), then its field: a level select, a role select, a position picker or a member picker | Dialog | Dialog |
| Coba alur | EmployeePickerField, then each step with its approvers and notes such as "Dialihkan ke HR Admin karena tidak ada atasan" or "Dilewati: pengaju sendiri" | Same | Side panel |
| Tugaskan ulang (from the instance detail, APR-02) | Bottom sheet: current approvers, a member picker (up to 5), "Alasan" (required), "Tugaskan" | Dialog | Dialog |

Example copy:
- Warning: "Langkah 2 akan dialihkan ke HR Admin: jabatan ini belum ada pemegangnya."
- Save toast: "Alur persetujuan disimpan. Pengajuan yang sedang berjalan tetap memakai alur lama."
- `409` on a decision: "Pengajuan ini sudah disetujui oleh Sari Dewi pada 3 Des 2026 pukul 09.12."

### Notifications and jobs
- **Notification types** registered with PLT-04 (defaults in PLT-04):

  | Type | To | When |
  |---|---|---|
  | `approval.requested` | The assignees of the step | A step starts, or someone is added by re-resolution or reassignment |
  | `approval.decided` | The requester | The instance is approved or rejected |
  | `approval.cancelled` | The pending assignees | The instance is withdrawn or cancelled |
  | `approval.reminder` | Each assignee with steps waiting over 24 hours | Daily at 08:00 company time, one per person and company |
  | `approval.unassigned` | The Group Super Admins | An instance gets `needs_assignment` |

  Payloads hold the instance ID, request type, requester name, the card title and period from
  `describe` (in the recipient's language), the step, the outcome and the company. They never hold the
  rejection reason or the module's facts.
- Notifications are stored in the decision's transaction and delivered after the commit, so a
  rolled-back decision notifies nobody.
- **Queue `approvals`:**
  - `approvals.remind`: hourly, for the companies whose local hour is 08;
  - `approvals.assignees.verify`: hourly, for the companies whose local hour is 01;
  - `approvals.user.disabled`: re-resolves a disabled user's steps in each company they belonged to.

### Audit
- `approval_flow` · `update` (diff of the steps and the setting) and `reset`.
- `approval` · `submit`, `approve`, `reject`, `cancel` and `reassign`, with the instance ID as the
  entity. Metadata holds the request type, request ID, step, the reason or note, and for `submit` the
  resolved approvers and skips. System re-resolutions and cancellations record `actor_type = system`.
- Previews and reads are not audited.

### Tests
- Unit:
  - the resolution rules, table-driven: each resolver, the fallback order, the self skip in the
    resolver and in the fallback, `already_approved`, `needs_assignment`, and all steps skipped;
  - the manager walk with a short chain and the 10-level cap;
  - flow validation;
  - the state machine.
- Integration (with the `test_request` handler):
  - a two-step approval end to end; the callbacks run in the decision's transaction, and a callback
    that throws rolls back the action, the status and the notification rows;
  - concurrency: two assignees approve in parallel and exactly one gets `409`; an approval racing a
    withdrawal;
  - re-resolution on a manager change, a position change, a role removal and an approver's
    employment end; a manual reassignment is kept; the requester's employment end cancels;
  - editing a flow leaves pending instances on their snapshot;
  - `needs_assignment` and the nightly check;
  - tenant isolation for the four tables, the `self_read` policy on `approval_assignees`, and the
    append-only grants on `approval_actions`;
  - Rina's DF request is invisible in the DF18 context.
- HTTP: the permission matrix for the flows, the decisions and the reassignment; every error code
  above.
- E2E:
  - `df18.admin` changes DF's leave flow to "Atasan langsung → HR Admin", tries it on Budi, and sees
    Siti then the HR Admins;
  - the step sheet on a phone;
  - responsive checks.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #47 (migrations `0045` and `0046`).
  - **The engine** lives in `src/approvals/engine/`. `contract.ts` holds the contract block as written,
    `step-resolution.ts` holds the step resolution as a pure function, and `ApprovalEngineService` does
    the rest.
  - **Decisions:** the first one wins. The engine locks the instance with `SELECT … FOR UPDATE` before
    any handler runs.
  - **Grants:** `erp_app` has no `DELETE` on instances and assignees, and no `UPDATE` or `DELETE` on
    `approval_actions`.
  - **Hooks** (ADR 0010 style):
    - people: `EmploymentChanges.reportingChanged(companyId, change)` and
      `ended(companyId, employeeId)`;
    - IAM: `CompanyRoleChanges.rolesChanged(companyId, userId)` and
      `UserAccountChanges.userDisabled(userId)`.
  - **`APPROVAL_ALREADY_DECIDED`** carries `approvalStatus` rather than `status` (see the error codes
    above).
  - **Jobs** on the `approvals` queue:
    - `approvals.remind`, hourly for local 08:00;
    - `approvals.assignees.verify`, hourly for local 01:00;
    - `approvals.user.disabled`, queued after the commit that disables an account.
  - **Seed:** DF's `leave_request` flow is the direct manager, then the HR Admin.
  - **`participantIn`** came later, in erp-api #56. `isParticipant` delegates to it.
- **Web:** built in erp-web #42.
  - **The approval detail** (`/$company/approvals/$instanceId`) is built here, because its endpoints
    are APR-01. `ApprovalTimeline` is exported for the request modules' pages.
  - **Reassignment** picks among active employees with the employee picker. Members who only hold a
    company role cannot be picked in the UI, although the API accepts them.
  - **"Coba alur"** shows below the steps on phones and tablets, and in a sticky side panel on desktop.
  - **A decision someone made first** shows "Pengajuan ini sudah disetujui oleh … pada …" from the
    problem's `approvalStatus`, `decidedBy` and `decidedAt`. Decisions are disabled offline.

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. Who may edit flows? Proposed: Company Admins and HR Admins.
2. When the requester's manager changes while a manager step is pending, does the step move to the new
   manager? Proposed: yes; steps reassigned by hand stay.
3. Are pending requests cancelled when the requester's employment ends? Proposed: yes, with
   `requester_left`.
4. Is "skip an approver who already approved an earlier step" on by default? Proposed: yes, per flow.
5. When a requester is the only possible approver (for example the only admin, with no manager), is
   the step skipped so the request approves itself? Proposed: yes, as agreed in the contract, and
   recorded as `skip` with `self`. The alternative is to send it to the Group Super Admins.
6. When nobody can approve at all, does the request wait for a Group Super Admin? Proposed: yes; it is
   never approved automatically.
7. Does `manager_level_n` beyond the top of the chain fall back to HR, or is the step skipped?
   Proposed: fall back to HR, as the contract says for steps that resolve to nobody.
8. Is personal delegation (an approver names a stand-in while away) needed in the MVP? Proposed: no;
   HR reassigns. Delegation can come after Phase 3, using LEV leave dates.
9. Reminders: one digest a day at 08:00 for steps waiting over 24 hours, and no automatic escalation?
   Proposed: yes.
10. Are conditional steps needed, for example HR only for leave longer than 3 days? Proposed: not in
    the MVP; one flow per request type.

---

## APR-02 — Approvals inbox

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-03

### User stories
- As a manager, I want one inbox of the requests that wait for me, with the key facts on each card, so
  that I can decide quickly from my phone.
- As a manager, I want to approve with one tap and a confirmation, and reject with a reason, in a
  bottom sheet, so that I do not have to open each request.
- As an HR Admin at my desk, I want to approve many routine requests at once, so that Monday mornings
  stay short.
- As an approver, I want to see what I decided before, so that I can answer questions about it.
- As an employee, I want one "Pengajuan" list of everything I submitted and its status, so that I know
  what is still waiting and for whom.
- As an HR Admin, I want to see every request in the company and find the stuck ones, so that I can
  reassign them.
- As a person in two companies, I want to see that approvals wait in my other company, so that I do
  not miss them.

### Acceptance criteria
- [ ] Given "Persetujuan" (`/$company/approvals`), then it has the sub-tabs:
  - **Menunggu:** the steps waiting for me in this company, oldest first;
  - **Riwayat:** the steps I approved or rejected, newest first;
  - **Semua:** every instance in the company, for holders of `approvals.request.read`.
- [ ] Given a pending card, then it shows:
  - the requester's photo, name and position;
  - the type label and the card's title, subtitle and period from `describe`;
  - "Langkah 1 dari 2" when there are several steps;
  - how long it has waited ("Menunggu 2 hari").
- [ ] Given a pending card on a phone, when the approver taps "Setujui", then a bottom sheet confirms
      with an optional note. "Setujui" in the sheet approves, the card leaves the list, a toast says
      "Pengajuan disetujui", and the badge goes down.
- [ ] Given "Tolak", then the bottom sheet requires a reason of 5–500 characters before "Tolak" is
      enabled.
- [ ] Given a decision that someone else made first, then the sheet shows the `409` message with who
      decided and when, and the list refreshes.
- [ ] Given a desktop (≥1024 px), when the approver selects rows in "Menunggu" and chooses
      "Setujui (N)", then one dialog confirms with an optional shared note, each item is approved in
      its own transaction, and a summary says how many were approved and which failed and why. Bulk
      reject does not exist.
- [ ] Given the type filter, then chips show each type with its count ("Cuti (3)"). A search box finds
      requesters by name.
- [ ] Given a card, when it is opened, then the detail (`/$company/approvals/$instanceId`) shows:
  - the requester, the card's facts and a link to the module's full page ("Lihat detail pengajuan");
  - the steps with their approvers and statuses;
  - the history as a timeline: submitted, approved with the note, rejected with the reason, skipped
    with why, reassigned with the reason, withdrawn or cancelled;
  - the actions the caller may take, from `can`: "Setujui" and "Tolak" for an assignee, "Batalkan
    pengajuan" for the requester while pending, "Tugaskan ulang" for `approvals.request.manage`.
- [ ] Given the "Persetujuan" tab and the sidebar item, then they show the number of steps waiting
      for me in the active company. It refreshes when the app regains focus,
      every 60 seconds while visible, after each decision, and when a push arrives.
- [ ] Given the company switcher, then each other company where steps wait for me shows its count.
- [ ] Given "Pengajuan" (`/$company/requests`), then I see my own requests in this company across all
      types, newest first, filterable by type and status. Each shows the type, title, period, status
      badge and, while pending, "Menunggu persetujuan Andi Pratama (langkah 1 dari 2)".
- [ ] Given a pending request of mine, then "Batalkan pengajuan" asks for confirmation and withdraws
      it.
- [ ] Given "Ajukan" on "Pengajuan", then a sheet lists the request types I can create and opens the
      module's form.
- [ ] Given the "Persetujuan" tab, then it shows only for people who can approve something (see the
      business rules). "Pengajuan" shows for members with an active employment.
- [ ] Given "Semua", then filters cover status, type, requester, "Menunggu lebih dari 3 hari" and
      "Perlu penugasan".
- [ ] Given company A, then nothing from company B appears in any list or count (isolation suite).
- [ ] At 360 px every list renders as cards, with sheets instead of dialogs and no horizontal scroll.
      Offline, the decision buttons are disabled and the offline banner shows.

### Business rules and edge cases
- **Who sees the "Persetujuan" tab.** `GET /approvals/summary` returns `canApprove`, which is true when
  the caller, in this company:
  - has any assignee row, pending or past; or
  - has active direct reports; or
  - holds a role, position or named-user slot used by a flow step; or
  - holds `approvals.request.read`.
  
  The web app shows the tab when `canApprove` is true, replacing today's role heuristic. Navigation is
  display only: the API decides.
- **"Pengajuan" belongs to APR-02.** It is one generic list of the caller's approval instances, built
  from `approval_instances` and the handlers' `describe`.
  - Each module keeps its own form, its detail page and its own history, for example "Cuti saya"
    (LEV-06) with balances and leave recorded by HR, which never goes through approval.
  - Module detail pages embed the shared ApprovalTimeline, so the requester sees the same history
    there.
  - The "Ajukan" sheet lists the types that have a create form: "Cuti" (LEV-04) and "Koreksi
    absensi" (ATT-12). Their routes are decided in those specs. A leave cancellation starts from the
    approved leave's page.
- **Statuses shown to the requester:** Menunggu, Disetujui, Ditolak, Dibatalkan. When the card's
  `requestStatus` differs from the outcome (an approved leave that was later cancelled), the list also
  shows the module's status.
- **Pending for me** counts my `pending` assignee rows in the active company. **Decided by me** lists my
  `approve` and `reject` actions.
- **Bulk approve** takes at most 50 items, each with the step it acts on. Each item runs in its own
  transaction, so one failure (already decided, a module refusal such as a balance problem) does not
  stop the others. The response lists each item's result.
- **Cards and describe:** each page calls `describe` once per type, with the viewer's language and
  relation (`approver` for the inbox, `requester` for "Pengajuan", `admin` for "Semua").
- **Other companies' counts** come from the self context (`self_read` on `approval_assignees`), limited
  to the companies the user can open (`OpenableCompanies`). They are counts only.
- **Sorting:** "Menunggu" is oldest first, so nobody waits longest. "Riwayat" and "Pengajuan" are
  newest first. Lists use cursor pagination (20 per page).
- **No offline decisions.** Decisions need the server's answer (the first decision wins), so they are
  never queued offline.
- **Push prompt:** approvers who have not decided on push notifications see a card in the inbox
  offering to turn them on (PLT-04).

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| Pending and decided lists, summary, bulk approve | implicit: own assignee rows and actions | assigned |
| "Pengajuan" (my requests) and withdraw | implicit: own requests | self |
| "Semua" overview | `approvals.request.read` | company |
| Counts in other companies | authenticated, self context | self |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/approvals/summary` | `{ pending, byType: [{ requestType, count }], canApprove }` for the caller in this company |
| GET | `/api/v1/approvals/inbox` | `?view=pending\|decided&requestType=&q=&limit=&cursor=` → `[{ id, requestType, requestId, status, step, totalSteps, requester: { employeeId, fullName, avatarUrl, positionTitle }, card, submittedAt, stepStartedAt, myAction? }]` |
| POST | `/api/v1/approvals/bulk-approve` | `{ items: [{ id, step }] (1–50), note? }` → `{ results: [{ id, result: approved \| advanced \| failed, code? }] }` |
| GET | `/api/v1/approvals/mine` | `?requestType=&status=&limit=&cursor=` → my instances with their card, status, step and pending approvers |
| GET | `/api/v1/approvals` | `approvals.request.read`: `?status=&requestType=&requesterEmployeeId=&waitingDays=&needsAssignment=&limit=&cursor=` |
| GET | `/api/v1/me/approvals/summary` | Session only, self context: `[{ companyId, pending }]` for the companies the user can open |

The detail, decision, withdraw and reassign endpoints are in APR-01.

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| Persetujuan (`/$company/approvals`) | SubNav "Menunggu", "Riwayat", "Semua"; type chips with counts; ApprovalCards with "Tolak" and "Setujui" buttons (44 px); infinite scroll; empty state "Tidak ada pengajuan yang menunggu Anda." | List/detail split: cards on the left, the detail on the right | Table with a checkbox column (requester, type, title, period, step, waiting time); the detail in a side panel; a SelectionBar with "Setujui (N)" |
| Decision sheets | Bottom sheet: summary of the request, "Catatan (opsional)" or "Alasan penolakan" (required, with a counter), the primary button | Dialog | Dialog |
| Bulk approve | — | — | Dialog: the count, an optional note, "Setujui semua"; then a result summary ("8 disetujui, 2 gagal") listing each failure with its reason |
| Approval detail (`/$company/approvals/$instanceId`) | Full-screen page: header (requester, type, status badge), facts, "Lihat detail pengajuan", steps, ApprovalTimeline, actions in a StickyActionBar | Detail pane of the split | Side panel, or a page when opened by URL |
| Pengajuan (`/$company/requests`) | Cards (type icon, title, period, StatusBadge, waiting-for line); a filter sheet for type and status; sticky "Ajukan" opening a sheet of request types | Same, two columns | Table with filters; "Ajukan" in the PageHeader |
| Company switcher | A count badge next to each other company with waiting approvals | Same | Same |
| Push prompt (PLT-04) | A dismissible card at the top of "Menunggu" | Same | Same |

New shared components: ApprovalCard, DecisionSheet, ApprovalTimeline (also used by module detail
pages), and a count badge on BottomTabBar items and sidebar links.

### Notifications and jobs
- None of its own. The notification types are in APR-01, and the click target of approval
  notifications is the approval detail page.

### Audit
- Decisions, withdrawals and reassignments made from these screens are audited by APR-01 (one entry per
  item for bulk approval). Lists and counts are reads and are not audited.

### Tests
- Unit (web): ApprovalCard; the decision sheets (the reason is required to reject); the bulk result
  summary; the tab-visibility rule from `canApprove`.
- Integration:
  - the inbox queries: pending for me, decided by me, the filters, search and the cursor;
  - the summary counts and `canApprove` for each rule;
  - bulk approval with one item already decided and one refused by the handler;
  - "mine" for the requester;
  - `describe` called once per type per page;
  - the self summary covers only companies the user can open;
  - tenant isolation.
- HTTP: the permission matrix ("Semua" needs `approvals.request.read`); the bulk size limit.
- E2E (typed mock API):
  - Andi approves Budi's leave from "Menunggu" on a phone through the bottom sheet;
  - Andi cannot reject without a reason;
  - a `409` because Siti decided first;
  - an HR Admin bulk-approves three requests on desktop, one of which fails;
  - Budi sees his request as "Menunggu persetujuan Andi Pratama" in "Pengajuan" and withdraws another;
  - Rina, in DF, sees a count next to DF18 in the switcher;
  - responsive and axe checks on every new route.

### Implementation notes (2026-12-04)
- **API:** built in erp-api #48. It has no migrations.
  - **Bulk approval** runs each item in its own tenant transaction. `@OwnTransactions()` keeps the
    request out of the usual single tenant transaction.
  - **Refusal details:** engine refusals carry a translated `detail`, and a module refusal keeps its own
    problem `detail`.
  - **`canApprove`** reaches `/me` through a new IAM port, `CompanyCapabilities` (ADR 0010 style).
  - **Cards:** one `describe` call per request type and page, in the viewer's language and relation.
  - **`GET /me/approvals/summary`** runs in the self context (`self_read` on `approval_assignees`). It
    lists only companies the user can open.
- **Web:** built in erp-web #43.
  - **"Pengajuan"** shows only for members with an active employment, as the spec says, so a Group
    Super Admin no longer sees it. The shell e2e tests sign in as Siti for that reason.
  - **"Persetujuan"** shows when `/me` says `canApprove`. This replaces the earlier role heuristic.
  - **Layout:**
    - tablets get a list/detail split (`?instance=`);
    - desktops get a table with a checkbox column and the detail in a side panel.
  - **The company switcher** shows the waiting count next to each other company.
  - **The "Ajukan" sheet** offers "Cuti" and "Koreksi absensi".

### Open questions
Resolved on 2026-12-03: the owner approved every proposed default below. The questions stay listed
as the record of those decisions.

1. Does APR-02 own one generic "Pengajuan" list across request types, with each module keeping its own
   detail pages and histories? Proposed: yes.
2. Bulk approval on desktop only, at most 50 at a time, and no bulk reject? Proposed: yes.
3. Does approving on a phone need a confirmation sheet, rather than one tap? Proposed: yes, with an
   optional note.
4. Does the company switcher show waiting approvals in the other companies? Proposed: yes, as counts.
5. Who sees "Semua"? Proposed: Company Admins and HR Admins (`approvals.request.read`).
6. Is "Menunggu" sorted oldest first by default? Proposed: yes.
