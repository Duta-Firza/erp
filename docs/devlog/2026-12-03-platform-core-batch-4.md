# 2026-12-03 — Fourth platform-core batch: account, companies, sessions, directory and import

- **Phase:** 1 — Platform core in progress (20 of 21 done)
- **Features:** IAM-04, PPL-02, PPL-03, PPL-04 and PPL-05 done. OPS-01 is the last Phase 1 feature.
- **Repos touched:** erp, erp-api, erp-web

## Done
- **Owner approval** (2026-12-03) of the IAM-04, PPL-02, PPL-03, PPL-04 and PPL-05 specs, with the
  proposed defaults for their open questions. Before the build, the lead added
  "Clarifications (2026-12-03)" to each spec.
- **erp-api:**
  - #25: `PATCH /me` with photo, phone, language and the directory phone setting; `avatarUrl` on
    `/me` and on employees.
  - #26: `GET /me/companies` and the default company.
  - #27: own sessions and revoking them; a user-agent parser with no dependency; group users with
    detail, revoke, disable and enable; `iam.user.manage`; the `disabled` account status.
  - #28: the directory, profiles with field visibility, and my team (`people.directory.read`).
  - #29: the implicit `employee` role reads departments.
  - #30: the bulk employee import (XLSX and CSV, ZIP guard, validate and commit jobs, error report).
  - #31: an error report in the downloader's language, stalled imports failed after 30 minutes, and a
    seeded directory phone.
  - 798 tests.
- **erp-web:**
  - #23: `/account` with `AccountLayout`, photo, language from `users.locale`, and theme.
  - #24: `/account/companies`; `/` opens the default company.
  - #25: `/account/sessions`, `/group/users` and the user detail; the "Nonaktif" badge.
  - #26: `/$company/directory`, profiles and `/$company/team`.
  - #27: the administration navigation rule.
  - #28: `/$company/people/import`.
  - 282 unit tests and 863 e2e tests.
  - Full-stack runs against the real API and worker covered:
    - a photo upload;
    - signing out another browser;
    - disabling and enabling an account;
    - the directory;
    - an import with one bad row, three invitations and the error report.
- **Superproject:**
  - [ADR 0011](../adr/0011-spreadsheet-import-libraries.md) (spreadsheet and CSV libraries).
  - Updated docs: data model, multi-tenancy (per-person reads across companies, jobs that run before
    their request commits), security (account disable, import files, directory privacy), system
    overview queues, testing, frontend architecture, the design docs, and the spec implementation
    notes.

## Decisions
- **Spreadsheet libraries:** `read-excel-file` and `write-excel-file` with `csv-parse`, plus an
  in-house ZIP guard (50 MB unpacked, no ZIP64 or encryption, at most 200 entries)
  ([ADR 0011](../adr/0011-spreadsheet-import-libraries.md)).
- **The implicit `employee` role reads departments** (`org.department.read`), for the directory's
  department filter. Department names are already public to members there.
- **Administration menu:** its entries need an admin role in the company, a group role, or the page's
  manage or update permission.
  - Employees still see "Lokasi kerja" read-only, next to "Direktori" and "Tim saya" (ORG-04 user
    story).
  - The read permissions stay, because the app needs the data.
- **Account status gains `disabled`** ("Nonaktif"), which wins over every other value. Invitations skip
  disabled accounts with `account_disabled`.
- **Per-person reads across companies** (My companies, the group user detail) use one tenant
  transaction per company after a membership check. No group policy on business tables.
- **Import error reports** are written in the language of the user who downloads them, because a
  spreadsheet cannot be translated by the web app. The rows endpoint stays codes-only.
- **Theme and language moved to "Akun saya".** The company profile page is renamed "Profil
  perusahaan".

## Open questions
- The group user detail and My companies read company data without the daily tenant-access audit
  entry that ORG-03 writes for super admins. Should these reads be audited too? The current choice:
  no, because they show only a summary of one person's employment.
- Still open from earlier sessions:
  - real company codes and legal names (the seed uses placeholders);
  - whether the holding company employs staff;
  - the VPS, domain, SMTP provider, production storage and backup destination for OPS-01 to OPS-03;
  - branch protection, which needs GitHub Team.

## Problems and notes
- **The agents shared PID files** in the scratchpad. The web agent stopped two of the API agent's
  processes, after the API agent's smoke check had already finished. Agents now use their own
  scratchpad folders (`api-agent/`, `web-agent/`) and check a PID's command before stopping it.
- **The owner's dev server on port 5174** runs from the erp-web working tree, which the agent switched
  between branches. The tree is back on `main`.
- **A permission check blocked the web agent's merge of erp-web #28** after its CI passed. The lead
  merged it only after the owner confirmed.
- **Local data:**
  - Siti Rahayu (DF) has a phone that is shown in the directory;
  - the bucket CORS rule is back to `http://localhost:5174`.
- **Template example row:** the template's example row is imported if HR leaves it in. The "Petunjuk"
  sheet says to delete it.

## Next step
- **OPS-01 (staging)** closes Phase 1. It needs the owner's decisions:
  - VPS provider and size;
  - domain;
  - SMTP provider;
  - production object storage;
  - backup destination.
- Then start Phase 2 (attendance) with its specs, from ATT-01.
