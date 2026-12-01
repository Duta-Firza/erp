# Scope

## MVP (Phases 0–3)

The MVP covers the platform foundation plus the two priority business features.

**In scope**
- Group and company (tenant) setup, company switching, and multi-company accounts.
- Organization structure: work locations, departments, positions and job levels.
- Employee records, bulk import and invitations.
- Login, sessions, password reset, and role-based access with system roles.
- Audit log, file storage, email and notifications (in-app, email, web push).
- **Attendance:** GPS clock in/out (location recorded, not enforced), schedules, holidays, daily
  status, offline queue, personal history, team view and HR reports.
- **Leave:** leave types and policies per company, a balance ledger, requests, a generic multi-step
  approval engine, a team calendar and HR admin tools.
- Attendance corrections through the approval engine.
- Responsive UI for mobile, tablet and desktop, installable as a PWA, in Indonesian and English.
- Staging and production on a VPS, with backups.

**Out of scope for the MVP** (planned later; see the [roadmap](../roadmap/ROADMAP.md))
- Selfie or face recognition at clock-in, enforced geofences and mock-location detection (these need
  the native app)
- Shift rostering and fingerprint-machine integration
- Custom roles (the MVP ships system roles only)
- Payroll, finance and accounting, procurement, assets, CRM and projects
- Cross-company BI dashboards beyond basic counts
- SSO and WhatsApp integrations

## Assumptions

- Users number in the hundreds to low thousands across all companies, so a single VPS is enough for
  the MVP.
- Employees use reasonably modern Android or iOS phones with GPS and a browser that supports PWAs.
- Indonesian labor-law defaults (leave entitlements, holidays) are verified with HR before go-live.
