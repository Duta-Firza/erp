# Glossary

## Product

| Term | Meaning |
|---|---|
| BILO by Duta Firza | The product name of this platform (2026-12-08). The repositories keep the names `erp`, `erp-api` and `erp-web` |
| BILO | The mascot and work buddy. Bisnis · Integrasi · Layanan · Operasional (Business Integration & Lifecycle Operations). See [bilo.md](../03-design/bilo.md) |

## Company structure

| Term (code and docs) | Indonesian | Meaning in this platform |
|---|---|---|
| Group | Grup / induk usaha | Duta Firza Group. The platform level above all companies, managed by the Group Super Admin. |
| Company (= tenant) | Perusahaan / anak perusahaan / lini bisnis | DF, DF18, DFT, DSAI, ADIGSI… Each has its own rules, employees and admins, isolated from other companies. A company may have a parent company. |
| Work location | Kantor / cabang / lokasi kerja | A physical site with a map pin, a radius and a timezone. Used to tell whether a clock-in happened at a known location. |
| Department | Departemen / divisi | An organizational unit inside a company. Departments form a tree. |
| Position | Jabatan | A job title, for example Director or HR Manager. |
| Job level | Golongan / level | A seniority grade (optional). |
| User (account) | Akun | One real person and their login. Global across the group. |
| Employee (employment) | Pegawai / data kepegawaian | A user's employment record **in one company**: employee number, department, manager, schedule and so on. One user can have employee records in several companies. |
| Primary position | Jabatan utama | The main position of an employee in a company. |
| Concurrent position | Jabatan rangkap | An extra position held by the same employee in the same company. |
| Direct manager | Atasan langsung | The employee's manager. Drives "my team" views and default approval chains. |
| Role | Peran akses | A bundle of permissions, for example Group Super Admin, Company Admin, HR Admin or Employee. |
| Permission | Hak akses | One allowed action, for example `leave.request.approve`. |
| Employment type | Status kepegawaian | Permanent (PKWTT), contract (PKWT), probation, intern or freelance. |
| Work arrangement | Pola kerja | Office, remote, hybrid or field. |

## HR terms

| Term | Indonesian | Meaning |
|---|---|---|
| Attendance | Absensi / kehadiran | Clock-in and clock-out records and the daily status computed from them. |
| Clock in / clock out | Absen masuk / absen pulang | The event an employee submits, with a timestamp and GPS location. |
| Work schedule | Jadwal kerja | Working days and hours (fixed or flexible) assigned to employees. |
| Grace period | Toleransi keterlambatan | Minutes after the start time before an employee counts as late. |
| Attendance correction | Koreksi absensi | A request to fix a missing or wrong clock event. Needs approval. |
| Leave | Cuti | Time off: annual, sick, maternity, special paid leave, unpaid and so on. |
| Leave balance | Saldo cuti | Remaining days of a leave type, kept as a ledger of transactions. |
| Accrual | Akrual | How leave entitlement is granted over time (yearly upfront, monthly, prorated). |
| Carry-over | Sisa cuti terbawa | Unused leave moved to the next period, usually capped and with an expiry date. |
| Approval chain | Alur persetujuan | The ordered approvers a request must pass through. |
| Holiday | Hari libur | A national or company-specific non-working day. |

## Technical terms

| Term | Meaning |
|---|---|
| Tenant | A company, technically. Data is isolated per tenant. |
| Tenant context | The company a request acts on, sent as the `X-Company-Id` header and shown as the company code in web URLs. |
| RLS | PostgreSQL Row-Level Security. The database itself filters rows by `company_id`. |
| Superproject | This repository, which contains the `erp-api` and `erp-web` submodules. |
| Submodule | A git repository embedded at a fixed commit inside the superproject. |
| PWA | Progressive Web App. The web app can be installed on a phone like an app. |
| ADR | Architecture Decision Record: a short document explaining one decision. |
| Devlog | Per-session development notes in `docs/devlog/`. |
| Feature ID | A stable identifier such as `ATT-04` used in the catalog, the progress board, branches and commits. |
| DoD | Definition of Done: the checklist a feature must pass before it is marked `done`. |
