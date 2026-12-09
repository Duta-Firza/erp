# Permission Review

The record of who can do what in the API, reviewed by a person. The API enforces every rule; the web
only hides what a user cannot do ([identity-and-access.md](../01-architecture/identity-and-access.md)).

- **When:** first during OPS-05 (this review), then every quarter and whenever a role mapping changes.
- **Source of truth:** erp-api's generated `docs/permission-matrix.md` (`pnpm permission-matrix`). It is
  built from `src/iam/access/permission-catalog.ts` and the route decorators, and CI fails when the
  committed file is stale (`pnpm permission-matrix:check`). Every access change therefore shows in the
  PR diff.
- **How to review:** regenerate the matrix, copy it to the end of this file, walk through the
  session-only routes and the findings below, and record the result in the review log.

## Review log

| Date | Reviewer | Scope | Result |
|---|---|---|---|
| 2026-12-08 | Lead engineer (OPS-05) | Every role and route after Phase 3, plus the Phase 4 permissions | Three findings fixed with tests; three items for the owner to confirm (F-1, F-2, F-4) |
| 2026-12-09 | Owner | F-1, F-2 and F-4 | All three accepted as they are |

## Roles in short

- **Group Super Admin** (`group_super_admin`) holds every permission, including future ones (F-4).
- **Company Admin** (`company_admin`) and **HR Admin** (`hr_admin`) administer one company. HR lacks
  `iam.role_assignment.manage`, `org.company_settings.update` and `org.department.manage`.
- **Employee** (`employee`) is implicit for every active employment. It holds self-service permissions
  only. Managers get their team views from the manager tree, not from a role.
- **Group permissions** (`group` scope) come only from a group role, never from a company role.
- **2FA:** every group role, `company_admin` and `hr_admin` must use two-step verification. Until they
  set it up, only the setup allowlist answers (the "2FA setup" column of the matrix).

## Session-only routes

A session-only route needs a signed-in session and no permission. The service decides what the caller
may see or do, so each family below has named tests that a caller outside the rule gets `403` or
`404`. The test files are in erp-api's `test/integration/api/`.

| Family | Routes | Service rule | Tests that prove the refusal |
|---|---|---|---|
| Own account | `getMe`, `updateMe`, `changeMyPassword`, `listMyCompanies`, `setMyDefaultCompany`, `listMySessions`, `revokeMySession`, `revokeMyOtherSessions`, `logout` | Always the session's own user. A company the person cannot open is refused | `my-profile`, `my-companies` ("refuses a company the person cannot open"), `my-sessions` ("404 for another user's … session"), `auth` (logout from another origin) |
| Own 2FA | `getMyMfa`, `startMfaSetup`, `confirmMfaSetup`, `regenerateMyRecoveryCodes`, `disableMyMfa` | The session's own user. Setup, new codes and turning it off need a sign-in within 10 minutes or the current password; turning it off is refused while a role requires it | `mfa-enrollment` |
| Own attendance | `getMyAttendanceToday`, `getMyAttendanceMonth`, `getMyAttendanceDay`, `listMyAttendanceEvents`, `listMyAttendanceCorrections`, `getMyEmployment` | The caller's employment in the active company; members without one are refused | `my-attendance-days` ("refuses members without an employment") |
| Own leave | `listMyLeaveBalances`, `getMyLeaveLedger`, `listMyLeaveRequests`, `listMyLeaveTypes`, `getMyLeaveUsage` | The caller's employment in the active company | `my-leave` ("shows nothing of another company") |
| Team attendance | `getTeamAttendance`, `getTeamAttendanceMap`, `getEmployeeAttendanceMonth`, `getEmployeeAttendanceDay` | The manager tree, or `attendance.record.read` for the whole company and the company map | `team-attendance` ("refuses the company map to a manager without attendance.record.read", "404 for the day of a person outside the viewer's scope", "404 outside it") |
| Leave calendar | `getLeaveCalendar` | The manager tree; leave type names only for managers and HR | `my-leave` ("follows the manager tree when a report moves") |
| Approvals | `getApproval`, `approveApproval`, `rejectApproval`, `withdrawApproval`, `bulkApproveApprovals`, `listApprovalInbox`, `listMyApprovalRequests`, `getApprovalsSummary`, `getMyApprovalsSummary`, `listApprovalRequestTypes` | `approval_assignees` for deciding; the requester for withdrawing and "mine"; `approvals.request.read` for every approval | `approvals` (reject by a non-approver `403`, a colleague `404`), `approvals-inbox` ("fails the items of a caller who is not their approver, and keeps them out of the inbox") |
| Request details | `getLeaveRequest`, `getLeaveAttachment`, `getAttendanceCorrection`, `getAttendanceCorrectionAttachment` | The employee, the request's approvers, or `leave.record.read` / `attendance.record.read` | `leave-requests` ("404 for the attachment to a colleague who cannot read the request"), `attendance-corrections` |
| Files | `createUpload`, `completeUpload`, `getFileUrl` | The rules per purpose ([security.md](security.md#files)); `getFileUrl` refuses request attachments | `files`, `my-profile` ("refuses files that are not an unused avatar upload of the same user"), `group-settings` (group logo) |
| Notifications and push | `listNotifications`, `markNotificationRead`, `markAllNotificationsRead`, `getUnreadNotificationCount`, `listMyNotificationPreferences`, `updateMyNotificationPreferences`, `listMyPushSubscriptions`, `registerMyPushSubscription`, `deleteMyPushSubscription`, `sendMyTestPush`, `getPushConfig` | The session's own user, with the `self_read` and `self_update` RLS policies | `notifications` ("404 for someone else's notification", the locked `account.security` email) |
| Feedback (OPS-06) | `createFeedback`, `listMyFeedback` | The session's own user. A screenshot must be the caller's own unused `feedback_attachment` upload; 5 per hour and 20 per day | `feedback` (another user's screenshot is refused, and the files RLS isolation cases) |

## UI gating (cosmetic only)

- `can()` in erp-web (`src/modules/iam/permissions.tsx`) reads the permissions from `/me` to show or
  hide actions. It is never a security measure.
- Administration entries are listed for company admins (`company_admin`, `hr_admin` or any group role)
  and for holders of the page's manage permission (`adminEntryVisible` in `src/app/navigation.ts`).
  Admin pages still open by URL; whatever the API refuses shows as `NoAccessState`.
- Group area entries (`/group/...`) are listed by their group permission (`groupNavItems`).

## Findings

| ID | Finding | Severity | Fix or accepted risk | Status |
|---|---|---|---|---|
| F-1 | `hr_admin` holds `approvals.flow.manage`, `attendance.policy.update` and `leave.type.manage`, so HR can change who approves requests and the leave rules | Medium | **Accepted by the owner (2026-12-09).** In the pilot companies HR owns these rules. To change it later, remove the three permissions from `hr_admin` in the catalog | Accepted |
| F-2 | `hr_admin` holds both export permissions (`attendance.report.export` with coordinates, `leave.report.export`) | Medium | **Accepted by the owner (2026-12-09).** Exports are audited with their filters and row count, and leave exports leave out the reason | Accepted |
| F-3 | Some session-only routes had no named refusal test | Medium | Fixed in erp-api #62: tests for `rejectApproval`, `bulkApproveApprovals`, `getTeamAttendanceMap`, `getEmployeeAttendanceDay` and `getLeaveAttachment`. The other 16 checked routes already had one | Fixed |
| F-4 | The Group Super Admin wildcard grants every future permission at once | Low | **Accepted by the owner** when IAM-05 was built, and confirmed on 2026-12-09. Every new group permission reaches every super admin, so new permissions are reviewed in their PR | Accepted |
| F-5 | An `employee`-only user must be refused on every admin page's API | High | Verified: `permission-review.int.spec.ts` calls every route needing a permission the `employee` role lacks (over 100 routes) and expects `403` | Fixed |
| F-6 | The Phase 4 permissions must be group-only | Medium | Verified by a test: `platform.system_status.read`, `platform.feedback.*` and `iam.user_mfa.reset` have the `group` scope | Fixed |

## The matrix

Copied from erp-api's `docs/permission-matrix.md` (erp-api `54ec17b`, 2026-12-09) at the time of the
review. Regenerate it there; never edit this copy.

### Roles and permissions

`group_super_admin` holds every permission, including future ones. `employee` is implicit for
active employees. A `group` permission comes only from a group role.

| Permission | Scope | `group_super_admin` | `company_admin` | `hr_admin` | `employee` | Description |
|---|---|---|---|---|---|---|
| `approvals.flow.manage` | company | ✓ | ✓ | ✓ |  | Edit, reset and try the approval flows |
| `approvals.flow.read` | company | ✓ | ✓ | ✓ |  | View the approval flows of each request type |
| `approvals.request.manage` | company | ✓ | ✓ | ✓ |  | Reassign the current step of a pending approval |
| `approvals.request.read` | company | ✓ | ✓ | ✓ |  | View every approval in the company and its history |
| `attendance.correction.create` | company | ✓ |  |  | ✓ | Preview, request and withdraw corrections of my own attendance |
| `attendance.day.recompute` | company | ✓ | ✓ | ✓ |  | Recompute the daily attendance of employees over a date range |
| `attendance.event.create` | company | ✓ |  |  | ✓ | Clock in and out, and accept the location notice |
| `attendance.event.manage` | company | ✓ | ✓ | ✓ |  | Record a missing clock-out on an employee's incomplete day, and apply attendance corrections directly, with a note |
| `attendance.holiday.manage` | company | ✓ | ✓ | ✓ |  | Add, edit, archive and restore company holidays, and set the observance of group holidays |
| `attendance.holiday.read` | company | ✓ | ✓ | ✓ | ✓ | View the company's holiday calendar |
| `attendance.national_holiday.manage` | group | ✓ |  |  |  | Manage the group calendar of national holidays and collective leave |
| `attendance.policy.read` | company | ✓ | ✓ | ✓ |  | Read the attendance policy |
| `attendance.policy.update` | company | ✓ | ✓ | ✓ |  | Update the attendance policy |
| `attendance.record.read` | company | ✓ | ✓ | ✓ |  | Read the whole company's attendance: the team view, the map and anyone's days |
| `attendance.report.export` | company | ✓ | ✓ | ✓ |  | Export the attendance reports to XLSX or CSV, with coordinates in the events view |
| `attendance.report.read` | company | ✓ | ✓ | ✓ |  | View the attendance reports: the recap, the daily rows and the clock events |
| `attendance.schedule.manage` | company | ✓ | ✓ | ✓ |  | Create, edit, archive and restore work schedules, assign them, make the default |
| `attendance.schedule.read` | company | ✓ | ✓ | ✓ |  | List and view work schedules and their assignments |
| `iam.group_role_assignment.manage` | group | ✓ |  |  |  | Assign and remove group roles |
| `iam.invitation.manage` | company | ✓ | ✓ | ✓ |  | Send, resend, revoke and list account invitations |
| `iam.role.read` | company | ✓ | ✓ | ✓ |  | View roles and their permissions |
| `iam.role_assignment.manage` | company | ✓ | ✓ |  |  | Assign and remove company roles |
| `iam.role_assignment.read` | company | ✓ | ✓ | ✓ |  | View who holds which role in the company |
| `iam.user.manage` | group | ✓ |  |  |  | Revoke a user's sessions, and disable or enable an account |
| `iam.user.read` | group | ✓ |  |  |  | Search users across the group and view a user's companies and sessions |
| `iam.user_mfa.reset` | group | ✓ |  |  |  | Reset another user's two-factor authentication |
| `leave.balance.adjust` | company | ✓ | ✓ | ✓ |  | Adjust balances, grant leave in bulk, import opening balances and run the reconciliation |
| `leave.balance.read` | company | ✓ | ✓ | ✓ |  | Read anyone's leave balances and ledger, and the reconciliation results |
| `leave.record.read` | company | ✓ | ✓ | ✓ |  | Read every leave request of the company, with its reason and attachment |
| `leave.report.export` | company | ✓ | ✓ | ✓ |  | Export the leave balances, requests and ledger to XLSX or CSV |
| `leave.request.create` | company | ✓ |  |  | ✓ | Request leave, upload its attachment, withdraw it and ask to cancel an approved leave |
| `leave.request.manage` | company | ✓ | ✓ | ✓ |  | Record leave for an employee and cancel any leave request |
| `leave.type.manage` | company | ✓ | ✓ | ✓ |  | Create, edit, archive, restore and review leave types; edit policies and leave settings |
| `leave.type.read` | company | ✓ | ✓ | ✓ |  | View leave types, their policies, the templates and the leave settings |
| `org.company.access_any` | group | ✓ |  |  |  | Open any company's tenant context (audited) |
| `org.company.archive` | group | ✓ |  |  |  | Archive and unarchive companies |
| `org.company.create` | group | ✓ |  |  |  | Create companies |
| `org.company.read` | company | ✓ | ✓ | ✓ |  | Read company profiles |
| `org.company.update` | group | ✓ |  |  |  | Update companies |
| `org.company_settings.read` | company | ✓ | ✓ | ✓ | ✓ | Read the company settings (work week, timezone, default language) |
| `org.company_settings.update` | company | ✓ | ✓ |  |  | Update the company settings |
| `org.department.manage` | company | ✓ | ✓ |  |  | Create, update, move, archive and restore departments |
| `org.department.read` | company | ✓ | ✓ | ✓ | ✓ | View the department tree |
| `org.group_settings.read` | group | ✓ |  |  |  | Read group settings |
| `org.group_settings.update` | group | ✓ |  |  |  | Update group settings |
| `org.position.manage` | company | ✓ | ✓ | ✓ |  | Manage positions and job levels |
| `org.position.read` | company | ✓ | ✓ | ✓ |  | View positions and job levels |
| `org.work_location.manage` | company | ✓ | ✓ |  |  | Create, update, archive and restore work locations |
| `org.work_location.read` | company | ✓ | ✓ | ✓ | ✓ | List and view work locations |
| `people.directory.read` | company | ✓ | ✓ | ✓ | ✓ | Browse the employee directory and view public profiles |
| `people.employee.manage` | company | ✓ | ✓ | ✓ |  | Create and update employees, change their positions and end employments |
| `people.employee.read` | company | ✓ | ✓ | ✓ |  | List and view employees |
| `platform.audit_log.read` | company | ✓ | ✓ |  |  | View the audit log |
| `platform.feedback.manage` | group | ✓ |  |  |  | Change a feedback item's status and admin note |
| `platform.feedback.read` | group | ✓ |  |  |  | Read the feedback inbox and its screenshots |
| `platform.system_status.read` | group | ✓ |  |  |  | View the system status: dependencies, queues, scheduled jobs and versions |

### Routes

Access: `public` (no session), `session` (a session only; the service checks the rest), or
the permission the route requires. Company: the route runs in the company of `X-Company-Id`.
2FA setup: allowed for a session that must set up two-step verification first.

| Operation | Method | Path | Access | Company | 2FA setup |
|---|---|---|---|---|---|
| `getHealth` | GET | `/api/health` | public |  |  |
| `getHealthReady` | GET | `/api/health/ready` | public |  |  |
| `getWorkerHealth` | GET | `/api/health/worker` | public |  |  |
| `listApprovalFlows` | GET | `/api/v1/approval-flows` | `approvals.flow.read` | yes |  |
| `getApprovalFlow` | GET | `/api/v1/approval-flows/{requestType}` | `approvals.flow.read` | yes |  |
| `saveApprovalFlow` | PUT | `/api/v1/approval-flows/{requestType}` | `approvals.flow.manage` | yes |  |
| `previewApprovalFlow` | POST | `/api/v1/approval-flows/{requestType}/preview` | `approvals.flow.manage` | yes |  |
| `resetApprovalFlow` | POST | `/api/v1/approval-flows/{requestType}/reset` | `approvals.flow.manage` | yes |  |
| `listApprovalRequestTypes` | GET | `/api/v1/approval-request-types` | session | yes |  |
| `listApprovals` | GET | `/api/v1/approvals` | `approvals.request.read` | yes |  |
| `getApproval` | GET | `/api/v1/approvals/{id}` | session | yes |  |
| `approveApproval` | POST | `/api/v1/approvals/{id}/approve` | session | yes |  |
| `reassignApproval` | POST | `/api/v1/approvals/{id}/reassign` | `approvals.request.manage` | yes |  |
| `rejectApproval` | POST | `/api/v1/approvals/{id}/reject` | session | yes |  |
| `withdrawApproval` | POST | `/api/v1/approvals/{id}/withdraw` | session | yes |  |
| `bulkApproveApprovals` | POST | `/api/v1/approvals/bulk-approve` | session | yes |  |
| `listApprovalInbox` | GET | `/api/v1/approvals/inbox` | session | yes |  |
| `listMyApprovalRequests` | GET | `/api/v1/approvals/mine` | session | yes |  |
| `getApprovalsSummary` | GET | `/api/v1/approvals/summary` | session | yes |  |
| `getAttendancePolicy` | GET | `/api/v1/attendance-policy` | `attendance.policy.read` | yes |  |
| `updateAttendancePolicy` | PATCH | `/api/v1/attendance-policy` | `attendance.policy.update` | yes |  |
| `acceptAttendanceConsent` | POST | `/api/v1/attendance/consent` | `attendance.event.create` | yes |  |
| `listAttendanceCorrections` | GET | `/api/v1/attendance/corrections` | `attendance.record.read` | yes |  |
| `submitAttendanceCorrection` | POST | `/api/v1/attendance/corrections` | `attendance.correction.create` | yes |  |
| `getAttendanceCorrection` | GET | `/api/v1/attendance/corrections/{id}` | session | yes |  |
| `getAttendanceCorrectionAttachment` | GET | `/api/v1/attendance/corrections/{id}/attachment` | session | yes |  |
| `withdrawAttendanceCorrection` | POST | `/api/v1/attendance/corrections/{id}/withdraw` | `attendance.correction.create` | yes |  |
| `previewAttendanceCorrection` | POST | `/api/v1/attendance/corrections/preview` | `attendance.correction.create` | yes |  |
| `recomputeAttendanceDays` | POST | `/api/v1/attendance/days/recompute` | `attendance.day.recompute` | yes |  |
| `getEmployeeAttendanceMonth` | GET | `/api/v1/attendance/employees/{id}/days` | session | yes |  |
| `getEmployeeAttendanceDay` | GET | `/api/v1/attendance/employees/{id}/days/{date}` | session | yes |  |
| `recordHrClockOut` | POST | `/api/v1/attendance/employees/{id}/days/{date}/clock-out` | `attendance.event.manage` | yes |  |
| `applyAttendanceCorrection` | POST | `/api/v1/attendance/employees/{id}/days/{date}/corrections` | `attendance.event.manage` | yes |  |
| `previewEmployeeAttendanceCorrection` | POST | `/api/v1/attendance/employees/{id}/days/{date}/corrections/preview` | `attendance.event.manage` | yes |  |
| `createAttendanceEvent` | POST | `/api/v1/attendance/events` | `attendance.event.create` | yes |  |
| `exportAttendanceReport` | GET | `/api/v1/attendance/reports/{view}/export` | `attendance.report.export` | yes |  |
| `listAttendanceDailyReport` | GET | `/api/v1/attendance/reports/daily` | `attendance.report.read` | yes |  |
| `listAttendanceEventsReport` | GET | `/api/v1/attendance/reports/events` | `attendance.report.read` | yes |  |
| `listAttendanceRecap` | GET | `/api/v1/attendance/reports/recap` | `attendance.report.read` | yes |  |
| `getTeamAttendance` | GET | `/api/v1/attendance/team` | session | yes |  |
| `getTeamAttendanceMap` | GET | `/api/v1/attendance/team/map` | session | yes |  |
| `listAuditLogs` | GET | `/api/v1/audit-logs` | `platform.audit_log.read` | yes |  |
| `getAuditLog` | GET | `/api/v1/audit-logs/{id}` | `platform.audit_log.read` | yes |  |
| `activateAccount` | POST | `/api/v1/auth/activation` | public |  |  |
| `checkActivation` | POST | `/api/v1/auth/activation/check` | public |  |  |
| `login` | POST | `/api/v1/auth/login` | public |  |  |
| `logout` | POST | `/api/v1/auth/logout` | session |  | yes |
| `verifyMfa` | POST | `/api/v1/auth/mfa/verify` | public |  |  |
| `confirmPasswordReset` | POST | `/api/v1/auth/password-reset/confirm` | public |  |  |
| `requestPasswordReset` | POST | `/api/v1/auth/password-reset/request` | public |  |  |
| `getBranding` | GET | `/api/v1/branding` | public |  |  |
| `getClientConfig` | GET | `/api/v1/client-config` | public |  |  |
| `getCompany` | GET | `/api/v1/company` | `org.company.read` | yes |  |
| `getCompanySettings` | GET | `/api/v1/company-settings` | `org.company_settings.read` | yes |  |
| `updateCompanySettings` | PATCH | `/api/v1/company-settings` | `org.company_settings.update` | yes |  |
| `listDepartments` | GET | `/api/v1/departments` | `org.department.read` | yes |  |
| `createDepartment` | POST | `/api/v1/departments` | `org.department.manage` | yes |  |
| `updateDepartment` | PATCH | `/api/v1/departments/{id}` | `org.department.manage` | yes |  |
| `archiveDepartment` | POST | `/api/v1/departments/{id}/archive` | `org.department.manage` | yes |  |
| `restoreDepartment` | POST | `/api/v1/departments/{id}/restore` | `org.department.manage` | yes |  |
| `listDirectory` | GET | `/api/v1/directory` | `people.directory.read` | yes |  |
| `getDirectoryProfile` | GET | `/api/v1/directory/{employeeId}` | `people.directory.read` | yes |  |
| `listEmployeeImports` | GET | `/api/v1/employee-imports` | `people.employee.manage` | yes |  |
| `startEmployeeImport` | POST | `/api/v1/employee-imports` | `people.employee.manage` | yes |  |
| `getEmployeeImport` | GET | `/api/v1/employee-imports/{id}` | `people.employee.manage` | yes |  |
| `cancelEmployeeImport` | POST | `/api/v1/employee-imports/{id}/cancel` | `people.employee.manage` | yes |  |
| `confirmEmployeeImport` | POST | `/api/v1/employee-imports/{id}/confirm` | `people.employee.manage` | yes |  |
| `getEmployeeImportErrorReport` | GET | `/api/v1/employee-imports/{id}/error-report` | `people.employee.manage` | yes |  |
| `listEmployeeImportRows` | GET | `/api/v1/employee-imports/{id}/rows` | `people.employee.manage` | yes |  |
| `getEmployeeImportTemplate` | GET | `/api/v1/employee-imports/template` | `people.employee.manage` | yes |  |
| `endEmployeeSchedule` | POST | `/api/v1/employee-schedules/{id}/end` | `attendance.schedule.manage` | yes |  |
| `listEmployees` | GET | `/api/v1/employees` | `people.employee.read` | yes |  |
| `createEmployee` | POST | `/api/v1/employees` | `people.employee.manage` | yes |  |
| `getEmployee` | GET | `/api/v1/employees/{id}` | `people.employee.read` | yes |  |
| `updateEmployee` | PATCH | `/api/v1/employees/{id}` | `people.employee.manage` | yes |  |
| `endEmployment` | POST | `/api/v1/employees/{id}/end` | `people.employee.manage` | yes |  |
| `addEmployeePosition` | POST | `/api/v1/employees/{id}/positions` | `people.employee.manage` | yes |  |
| `endEmployeePosition` | POST | `/api/v1/employees/{id}/positions/{employeePositionId}/end` | `people.employee.manage` | yes |  |
| `getEmployeeSchedule` | GET | `/api/v1/employees/{id}/schedule` | `attendance.schedule.read` | yes |  |
| `listEmployeeSchedules` | GET | `/api/v1/employees/{id}/schedules` | `attendance.schedule.read` | yes |  |
| `lookupEmployeeEmail` | POST | `/api/v1/employees/email-lookup` | `people.employee.manage` | yes |  |
| `createFeedback` | POST | `/api/v1/feedback` | session |  |  |
| `getFileUrl` | GET | `/api/v1/files/{id}/url` | session |  |  |
| `createUpload` | POST | `/api/v1/files/uploads` | session |  |  |
| `completeUpload` | POST | `/api/v1/files/uploads/{uploadId}/complete` | session |  |  |
| `reverseGeocode` | POST | `/api/v1/geocoding/reverse` | `org.work_location.manage` | yes |  |
| `listGroupAuditLogs` | GET | `/api/v1/group/audit-logs` | `platform.audit_log.read` |  |  |
| `getGroupAuditLog` | GET | `/api/v1/group/audit-logs/{id}` | `platform.audit_log.read` |  |  |
| `listCompanies` | GET | `/api/v1/group/companies` | `org.company.read` |  |  |
| `createCompany` | POST | `/api/v1/group/companies` | `org.company.create` |  |  |
| `getGroupCompany` | GET | `/api/v1/group/companies/{id}` | `org.company.read` |  |  |
| `updateCompany` | PATCH | `/api/v1/group/companies/{id}` | `org.company.update` |  |  |
| `listCompanyAdmins` | GET | `/api/v1/group/companies/{id}/admins` | `iam.role_assignment.manage` |  |  |
| `assignCompanyAdmin` | POST | `/api/v1/group/companies/{id}/admins` | `iam.role_assignment.manage` |  |  |
| `removeCompanyAdmin` | DELETE | `/api/v1/group/companies/{id}/admins/{userId}` | `iam.role_assignment.manage` |  |  |
| `archiveCompany` | POST | `/api/v1/group/companies/{id}/archive` | `org.company.archive` |  |  |
| `unarchiveCompany` | POST | `/api/v1/group/companies/{id}/unarchive` | `org.company.archive` |  |  |
| `listFeedback` | GET | `/api/v1/group/feedback` | `platform.feedback.read` |  |  |
| `getFeedback` | GET | `/api/v1/group/feedback/{id}` | `platform.feedback.read` |  |  |
| `updateFeedback` | PATCH | `/api/v1/group/feedback/{id}` | `platform.feedback.manage` |  |  |
| `getFeedbackSummary` | GET | `/api/v1/group/feedback/summary` | `platform.feedback.read` |  |  |
| `listGroupHolidays` | GET | `/api/v1/group/holidays` | `attendance.national_holiday.manage` |  |  |
| `createGroupHolidays` | POST | `/api/v1/group/holidays` | `attendance.national_holiday.manage` |  |  |
| `updateGroupHoliday` | PATCH | `/api/v1/group/holidays/{id}` | `attendance.national_holiday.manage` |  |  |
| `archiveGroupHoliday` | POST | `/api/v1/group/holidays/{id}/archive` | `attendance.national_holiday.manage` |  |  |
| `restoreGroupHoliday` | POST | `/api/v1/group/holidays/{id}/restore` | `attendance.national_holiday.manage` |  |  |
| `listGroupRoleAssignments` | GET | `/api/v1/group/role-assignments` | `iam.group_role_assignment.manage` |  |  |
| `createGroupRoleAssignment` | POST | `/api/v1/group/role-assignments` | `iam.group_role_assignment.manage` |  |  |
| `deleteGroupRoleAssignment` | DELETE | `/api/v1/group/role-assignments/{id}` | `iam.group_role_assignment.manage` |  |  |
| `getGroupSettings` | GET | `/api/v1/group/settings` | `org.group_settings.read` |  |  |
| `updateGroupSettings` | PATCH | `/api/v1/group/settings` | `org.group_settings.update` |  |  |
| `getSystemStatus` | GET | `/api/v1/group/system-status` | `platform.system_status.read` |  |  |
| `listGroupUsers` | GET | `/api/v1/group/users` | `iam.user.read` |  |  |
| `getGroupUser` | GET | `/api/v1/group/users/{id}` | `iam.user.read` |  |  |
| `disableGroupUser` | POST | `/api/v1/group/users/{id}/disable` | `iam.user.manage` |  |  |
| `enableGroupUser` | POST | `/api/v1/group/users/{id}/enable` | `iam.user.manage` |  |  |
| `resetGroupUserMfa` | POST | `/api/v1/group/users/{id}/mfa/reset` | `iam.user_mfa.reset` |  |  |
| `revokeGroupUserSessions` | POST | `/api/v1/group/users/{id}/sessions/revoke` | `iam.user.manage` |  |  |
| `listHolidays` | GET | `/api/v1/holidays` | `attendance.holiday.read` | yes |  |
| `createHolidays` | POST | `/api/v1/holidays` | `attendance.holiday.manage` | yes |  |
| `updateHoliday` | PATCH | `/api/v1/holidays/{id}` | `attendance.holiday.manage` | yes |  |
| `archiveHoliday` | POST | `/api/v1/holidays/{id}/archive` | `attendance.holiday.manage` | yes |  |
| `setHolidayObservance` | PUT | `/api/v1/holidays/{id}/observance` | `attendance.holiday.manage` | yes |  |
| `restoreHoliday` | POST | `/api/v1/holidays/{id}/restore` | `attendance.holiday.manage` | yes |  |
| `listInvitations` | GET | `/api/v1/invitations` | `iam.invitation.manage` | yes |  |
| `sendInvitations` | POST | `/api/v1/invitations` | `iam.invitation.manage` | yes |  |
| `resendInvitation` | POST | `/api/v1/invitations/{id}/resend` | `iam.invitation.manage` | yes |  |
| `revokeInvitation` | POST | `/api/v1/invitations/{id}/revoke` | `iam.invitation.manage` | yes |  |
| `listJobLevels` | GET | `/api/v1/job-levels` | `org.position.read` | yes |  |
| `createJobLevel` | POST | `/api/v1/job-levels` | `org.position.manage` | yes |  |
| `updateJobLevel` | PATCH | `/api/v1/job-levels/{id}` | `org.position.manage` | yes |  |
| `archiveJobLevel` | POST | `/api/v1/job-levels/{id}/archive` | `org.position.manage` | yes |  |
| `restoreJobLevel` | POST | `/api/v1/job-levels/{id}/restore` | `org.position.manage` | yes |  |
| `listLeaveBalanceImports` | GET | `/api/v1/leave-balance-imports` | `leave.balance.adjust` | yes |  |
| `startLeaveBalanceImport` | POST | `/api/v1/leave-balance-imports` | `leave.balance.adjust` | yes |  |
| `getLeaveBalanceImport` | GET | `/api/v1/leave-balance-imports/{id}` | `leave.balance.adjust` | yes |  |
| `cancelLeaveBalanceImport` | POST | `/api/v1/leave-balance-imports/{id}/cancel` | `leave.balance.adjust` | yes |  |
| `confirmLeaveBalanceImport` | POST | `/api/v1/leave-balance-imports/{id}/confirm` | `leave.balance.adjust` | yes |  |
| `getLeaveBalanceImportErrorReport` | GET | `/api/v1/leave-balance-imports/{id}/error-report` | `leave.balance.adjust` | yes |  |
| `listLeaveBalanceImportRows` | GET | `/api/v1/leave-balance-imports/{id}/rows` | `leave.balance.adjust` | yes |  |
| `getLeaveBalanceImportTemplate` | GET | `/api/v1/leave-balance-imports/template` | `leave.balance.adjust` | yes |  |
| `withdrawLeaveCancellation` | POST | `/api/v1/leave-cancellations/{id}/withdraw` | `leave.request.create` | yes |  |
| `listLeaveRequests` | GET | `/api/v1/leave-requests` | `leave.record.read` | yes |  |
| `submitLeaveRequest` | POST | `/api/v1/leave-requests` | `leave.request.create` | yes |  |
| `getLeaveRequest` | GET | `/api/v1/leave-requests/{id}` | session | yes |  |
| `getLeaveAttachment` | GET | `/api/v1/leave-requests/{id}/attachment` | session | yes |  |
| `replaceLeaveAttachment` | PUT | `/api/v1/leave-requests/{id}/attachment` | `leave.request.create` | yes |  |
| `requestLeaveCancellation` | POST | `/api/v1/leave-requests/{id}/cancellations` | `leave.request.create` | yes |  |
| `hrCancelLeaveRequest` | POST | `/api/v1/leave-requests/{id}/hr-cancel` | `leave.request.manage` | yes |  |
| `withdrawLeaveRequest` | POST | `/api/v1/leave-requests/{id}/withdraw` | `leave.request.create` | yes |  |
| `previewLeaveRequest` | POST | `/api/v1/leave-requests/preview` | `leave.request.create` | yes |  |
| `getLeaveSettings` | GET | `/api/v1/leave-settings` | `leave.type.read` | yes |  |
| `updateLeaveSettings` | PATCH | `/api/v1/leave-settings` | `leave.type.manage` | yes |  |
| `listLeaveTypeTemplates` | GET | `/api/v1/leave-type-templates` | `leave.type.read` | yes |  |
| `listLeaveTypes` | GET | `/api/v1/leave-types` | `leave.type.read` | yes |  |
| `createLeaveType` | POST | `/api/v1/leave-types` | `leave.type.manage` | yes |  |
| `getLeaveType` | GET | `/api/v1/leave-types/{id}` | `leave.type.read` | yes |  |
| `updateLeaveType` | PATCH | `/api/v1/leave-types/{id}` | `leave.type.manage` | yes |  |
| `archiveLeaveType` | POST | `/api/v1/leave-types/{id}/archive` | `leave.type.manage` | yes |  |
| `markLeaveTypeReviewed` | POST | `/api/v1/leave-types/{id}/mark-reviewed` | `leave.type.manage` | yes |  |
| `updateLeavePolicy` | PATCH | `/api/v1/leave-types/{id}/policy` | `leave.type.manage` | yes |  |
| `restoreLeaveType` | POST | `/api/v1/leave-types/{id}/restore` | `leave.type.manage` | yes |  |
| `listLeaveBalances` | GET | `/api/v1/leave/balances` | `leave.balance.read` | yes |  |
| `createLeaveBulkGrant` | POST | `/api/v1/leave/bulk-grants` | `leave.balance.adjust` | yes |  |
| `previewLeaveBulkGrant` | POST | `/api/v1/leave/bulk-grants/preview` | `leave.balance.adjust` | yes |  |
| `getLeaveCalendar` | GET | `/api/v1/leave/calendar` | session | yes |  |
| `adjustLeaveBalance` | POST | `/api/v1/leave/employees/{id}/adjustments` | `leave.balance.adjust` | yes |  |
| `listEmployeeLeaveBalances` | GET | `/api/v1/leave/employees/{id}/balances` | `leave.balance.read` | yes |  |
| `recordEmployeeLeave` | POST | `/api/v1/leave/employees/{id}/leave-requests` | `leave.request.manage` | yes |  |
| `previewEmployeeLeaveRequest` | POST | `/api/v1/leave/employees/{id}/leave-requests/preview` | `leave.request.manage` | yes |  |
| `getEmployeeLeaveLedger` | GET | `/api/v1/leave/employees/{id}/ledger` | `leave.balance.read` | yes |  |
| `listLeaveLedger` | GET | `/api/v1/leave/ledger` | `leave.balance.read` | yes |  |
| `getLeaveReconciliation` | GET | `/api/v1/leave/reconciliation` | `leave.balance.read` | yes |  |
| `runLeaveReconciliation` | POST | `/api/v1/leave/reconciliation/run` | `leave.balance.adjust` | yes |  |
| `exportLeaveReport` | GET | `/api/v1/leave/reports/{view}/export` | `leave.report.export` | yes |  |
| `getMe` | GET | `/api/v1/me` | session |  | yes |
| `updateMe` | PATCH | `/api/v1/me` | session |  |  |
| `getMyApprovalsSummary` | GET | `/api/v1/me/approvals/summary` | session |  |  |
| `listMyAttendanceCorrections` | GET | `/api/v1/me/attendance/corrections` | session | yes |  |
| `getMyAttendanceMonth` | GET | `/api/v1/me/attendance/days` | session | yes |  |
| `getMyAttendanceDay` | GET | `/api/v1/me/attendance/days/{date}` | session | yes |  |
| `listMyAttendanceEvents` | GET | `/api/v1/me/attendance/events` | session | yes |  |
| `getMyAttendanceToday` | GET | `/api/v1/me/attendance/today` | session | yes |  |
| `listMyCompanies` | GET | `/api/v1/me/companies` | session |  |  |
| `setMyDefaultCompany` | PUT | `/api/v1/me/default-company` | session |  |  |
| `getMyEmployment` | GET | `/api/v1/me/employment` | session | yes |  |
| `listMyFeedback` | GET | `/api/v1/me/feedback` | session |  |  |
| `listMyLeaveBalances` | GET | `/api/v1/me/leave/balances` | session | yes |  |
| `getMyLeaveLedger` | GET | `/api/v1/me/leave/ledger` | session | yes |  |
| `listMyLeaveRequests` | GET | `/api/v1/me/leave/requests` | session | yes |  |
| `listMyLeaveTypes` | GET | `/api/v1/me/leave/types` | session | yes |  |
| `getMyLeaveUsage` | GET | `/api/v1/me/leave/usage` | session | yes |  |
| `getMyMfa` | GET | `/api/v1/me/mfa` | session |  | yes |
| `disableMyMfa` | POST | `/api/v1/me/mfa/disable` | session |  |  |
| `regenerateMyRecoveryCodes` | POST | `/api/v1/me/mfa/recovery-codes` | session |  |  |
| `confirmMfaSetup` | POST | `/api/v1/me/mfa/totp/confirm` | session |  | yes |
| `startMfaSetup` | POST | `/api/v1/me/mfa/totp/setup` | session |  | yes |
| `listMyNotificationPreferences` | GET | `/api/v1/me/notification-preferences` | session |  |  |
| `updateMyNotificationPreferences` | PUT | `/api/v1/me/notification-preferences` | session |  |  |
| `changeMyPassword` | POST | `/api/v1/me/password` | session |  |  |
| `listMyPushSubscriptions` | GET | `/api/v1/me/push-subscriptions` | session |  |  |
| `registerMyPushSubscription` | PUT | `/api/v1/me/push-subscriptions` | session |  |  |
| `deleteMyPushSubscription` | DELETE | `/api/v1/me/push-subscriptions/{id}` | session |  |  |
| `sendMyTestPush` | POST | `/api/v1/me/push-subscriptions/{id}/test` | session |  |  |
| `listMySessions` | GET | `/api/v1/me/sessions` | session |  |  |
| `revokeMySession` | POST | `/api/v1/me/sessions/{id}/revoke` | session |  |  |
| `revokeMyOtherSessions` | POST | `/api/v1/me/sessions/revoke-others` | session |  |  |
| `getMyTeam` | GET | `/api/v1/me/team` | `people.directory.read` | yes |  |
| `listNotifications` | GET | `/api/v1/notifications` | session |  |  |
| `markNotificationRead` | POST | `/api/v1/notifications/{id}/read` | session |  |  |
| `markAllNotificationsRead` | POST | `/api/v1/notifications/read-all` | session |  |  |
| `getUnreadNotificationCount` | GET | `/api/v1/notifications/unread-count` | session |  |  |
| `listPositions` | GET | `/api/v1/positions` | `org.position.read` | yes |  |
| `createPosition` | POST | `/api/v1/positions` | `org.position.manage` | yes |  |
| `updatePosition` | PATCH | `/api/v1/positions/{id}` | `org.position.manage` | yes |  |
| `archivePosition` | POST | `/api/v1/positions/{id}/archive` | `org.position.manage` | yes |  |
| `restorePosition` | POST | `/api/v1/positions/{id}/restore` | `org.position.manage` | yes |  |
| `getPushConfig` | GET | `/api/v1/push/config` | session |  |  |
| `listRoleAssignments` | GET | `/api/v1/role-assignments` | `iam.role_assignment.read` | yes |  |
| `createRoleAssignment` | POST | `/api/v1/role-assignments` | `iam.role_assignment.manage` | yes |  |
| `deleteRoleAssignment` | DELETE | `/api/v1/role-assignments/{id}` | `iam.role_assignment.manage` | yes |  |
| `listRoles` | GET | `/api/v1/roles` | `iam.role.read` | yes |  |
| `listWorkLocations` | GET | `/api/v1/work-locations` | `org.work_location.read` | yes |  |
| `createWorkLocation` | POST | `/api/v1/work-locations` | `org.work_location.manage` | yes |  |
| `getWorkLocation` | GET | `/api/v1/work-locations/{id}` | `org.work_location.read` | yes |  |
| `updateWorkLocation` | PATCH | `/api/v1/work-locations/{id}` | `org.work_location.manage` | yes |  |
| `archiveWorkLocation` | POST | `/api/v1/work-locations/{id}/archive` | `org.work_location.manage` | yes |  |
| `restoreWorkLocation` | POST | `/api/v1/work-locations/{id}/restore` | `org.work_location.manage` | yes |  |
| `listWorkSchedules` | GET | `/api/v1/work-schedules` | `attendance.schedule.read` | yes |  |
| `createWorkSchedule` | POST | `/api/v1/work-schedules` | `attendance.schedule.manage` | yes |  |
| `getWorkSchedule` | GET | `/api/v1/work-schedules/{id}` | `attendance.schedule.read` | yes |  |
| `updateWorkSchedule` | PATCH | `/api/v1/work-schedules/{id}` | `attendance.schedule.manage` | yes |  |
| `archiveWorkSchedule` | POST | `/api/v1/work-schedules/{id}/archive` | `attendance.schedule.manage` | yes |  |
| `listScheduleAssignments` | GET | `/api/v1/work-schedules/{id}/assignments` | `attendance.schedule.read` | yes |  |
| `assignWorkSchedule` | POST | `/api/v1/work-schedules/{id}/assignments` | `attendance.schedule.manage` | yes |  |
| `makeDefaultWorkSchedule` | POST | `/api/v1/work-schedules/{id}/make-default` | `attendance.schedule.manage` | yes |  |
| `restoreWorkSchedule` | POST | `/api/v1/work-schedules/{id}/restore` | `attendance.schedule.manage` | yes |  |
