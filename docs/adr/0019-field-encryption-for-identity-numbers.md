# 0019. Field encryption for identity numbers

- **Status:** Proposed
- **Date:** 2026-12-15
- **Related:** HRX-03, OPS-05, the PAY epic, [0009](0009-rls-session-contexts.md),
  [0016](0016-totp-2fa-and-qr-library.md)

## Context

HRX-03 keeps each employee's personnel file. Several document types carry a number that identifies
the person or their money:
- NIK (KTP), KK number, NPWP;
- BPJS Kesehatan and BPJS Ketenagakerjaan numbers;
- passport and SIM numbers;
- the bank account number.

These are personal data under UU 27/2022 (PDP). Leaked together with names, they enable identity fraud.
Payroll (PAY) will need NIK, NPWP and the BPJS numbers as data, not only as scans, so the numbers must
be stored readable by the application.

What protects them today:
- RLS keeps each company's rows apart, but any query in the right tenant context reads them;
- the database volume and the off-site backups (OPS-03) are not encrypted per field. A leaked dump or
  backup would show every number in clear.

OPS-05 already seals TOTP secrets with AES-256-GCM in the application ([ADR 0016](0016-totp-2fa-and-qr-library.md)):
a random IV per seal, additional authenticated data, a key from the environment, and a rotation command.

## Decision

1. **Seal each number in the application** with AES-256-GCM:
   - a random 12-byte IV per seal;
   - the row as additional authenticated data (`employee_document:<id>`), so a sealed value cannot be
     moved to another row;
   - a `key_id` per row, as for MFA.
2. **Use a separate key.** `PII_ENCRYPTION_KEY` (32 bytes, base64) is required in production and is
   backed up apart from the database. `PII_ENCRYPTION_KEY_PREVIOUS` and `pnpm cli pii:rotate-key`
   handle rotation. The command reseals every number with the current key, and fails while listing the
   rows that neither key opens. Development and test use a fixed development key, as MFA does.
3. **Reuse the secret box.** OPS-05's secret box moves from `src/iam/mfa/secret-box.ts` to
   `src/common/crypto/secret-box.ts`, with its additional-data argument named `aad`. MFA keeps its own
   key and behaviour.
4. **Store the last four characters in clear** for the masked display (`•••• 1234`). Full numbers
   come back only from an audited reveal endpoint, to the person and to holders of
   `documents.record.manage`. The audit entry records the reveal, never the number.
5. **Keep numbers out of every side channel:** logs, Sentry, the audit log, exports and
   `privacy:export` carry masked values only. Tests assert it.

## Consequences

- **Positive:**
  - a leaked dump, backup or SQL read without the key shows no identity numbers;
  - two keys limit the damage of one leak, and rotations can follow different schedules;
  - no new dependency: `node:crypto` and the existing secret box.
- **Negative / trade-offs:**
  - SQL cannot search, sort or check uniqueness by number. Duplicate checks by NIK or NPWP wait for a
    blind index (below);
  - losing `PII_ENCRYPTION_KEY` loses every stored number. The scans stay readable, so HR can type the
    numbers again;
  - a new production secret for OPS-01, its backup and the restore rehearsal (OPS-03).
- **Follow-ups:**
  - add both variables to `.env.example`, the OPS-01 secrets list and the backup notes;
  - PAY reads numbers through the documents service, never with SQL;
  - revisit a keyed blind index (HMAC with its own key) if PAY or HR needs search or duplicate checks.

## Alternatives considered

| Option | Why not |
|---|---|
| PostgreSQL `pgcrypto` | The key would travel inside SQL statements and could land in logs and `pg_stat_statements` |
| Disk or volume encryption only | Protects a stolen disk, not a leaked dump or backup, nor a database role that reads the table |
| Reusing `MFA_ENCRYPTION_KEY` | One leak would expose both kinds of secret, and rotating one would force rotating the other |
| Not storing numbers (scans only) | PAY needs NIK, NPWP and the BPJS numbers as data |
| A blind index now | Needs its own key, and a 16-digit NIK with a known structure is easy to guess against an index; deferred until search is needed |
