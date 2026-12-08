# Privacy Notes (UU PDP)

An engineering record of how BILO by Duta Firza handles personal data under UU 27/2022 (Pelindungan
Data Pribadi). It is a **draft for counsel**: the company's legal or HR adviser reviews it before
rollout (OPS-05, [operations.md](../02-product/modules/operations.md#ops-05--security-hardening)). The
public summary for employees is the in-app page "Kebijakan privasi" (`/privacy`).

**The in-app page** is content version 2026-12 (dated 2026-12-08). Its text lives in erp-web's
`src/modules/privacy/privacy-notice.ts` and `src/i18n/locales/*/privacy.json` (`id` and `en`). It names
each company's HR as the contact until a `privasi@` mailbox exists on the production domain (OPS-01).
Counsel reviews it together with this document; a change of substance gets a new version and date.

## For counsel to confirm

- who the data controller is: each company for its employees, with Duta Firza Group operating the
  platform, as a joint controller or a processor;
- whether a data protection officer is needed;
- the legal bases, the transfer basis and the answer deadlines below.

## Data inventory

The draft, to be completed with HR and counsel.

  | Category | Examples | Purpose | Legal basis (draft) | Retention | Who sees it |
  |---|---|---|---|---|---|
  | Account | Name, email, phone, photo, language | Sign-in, identification, contact | Contract (employment) | While the account exists. Disabled accounts are kept, and deletion is a manual procedure (below) | The person; colleagues see directory fields; admins of their companies; Group Super Admins |
  | Authentication | Password hash, sessions (IP, user agent), 2FA secret (encrypted), recovery code hashes | Account security | Legitimate interest, and the duty to secure processing | Sessions and tokens: 30 days after they end. 2FA: until turned off | The person (their sessions); Group Super Admins |
  | Employment | Employee number, type, department, positions, manager, work location, dates | HR administration | Contract; legal obligation (labour law) | The employment plus the statutory period (to confirm with HR) | The person, their managers (limited), HR |
  | Attendance | Clock times, flags, notes; at clock events only: coordinates, accuracy, address, device | Attendance and working time | Contract and legal obligation; location with the consent notice of ATT-04 | Location: `location_retention_days` per company (default 365), then anonymized. Events and days: with the employment records | The person, their managers, HR |
  | Leave and approvals | Requests, reasons, attachments, balances, decisions | Leave administration | Contract and legal obligation. Leave types and attachments can reveal **health information, which is specific personal data** under UU 27/2022 and needs extra care | With the employment records | The person, the approvers, HR |
  | Notifications and push | Texts, links; push endpoint and keys | Informing people | Contract; the browser permission for push | Notifications: 180 days. Push: until the session ends | The person |
  | Audit log | Actor, action, changes, IP, user agent | Accountability and security | Legal obligation and legitimate interest | Indefinitely (decision of 2026-12-02, to be reviewed with counsel) | Company Admins (their company), Group Super Admins |
  | Files | Logos, photos, request attachments, import files, feedback screenshots | Per feature | Per feature | Imports: 30 days. Deleted files: purged after 30 days | Per feature |
  | Feedback | Message, screenshot, device and app details (the page path without its query, the app version, viewport, language, timezone, the active company, and from an error state the request ID). The form lists them under "Info yang ikut terkirim" | Improving the product | Legitimate interest | 12 months after it is done | The reporter, Group Super Admins |
  | Operational logs | IP, path, user ID, request ID | Operations and security | Legitimate interest | 30 days | The operator |
  | Error events | Stack traces, route, release, browser and system, user UUID | Fixing errors | Legitimate interest | The shortest Sentry retention (30 days on the free plan) | The operator |
  | Backups | All of the above | Recovery | Legitimate interest | Up to 6 months (OPS-03) | The operator |

## Processors and third parties

  | Recipient | Receives | Where | Safeguard |
  |---|---|---|---|
  | Sentry (Functional Software, Inc.) | Scrubbed error events with a user UUID; cron check-ins. The browser downloads the SDK only when a DSN is configured | EU data region (proposed) | DPA, scrubbing in the app and on the server |
  | Geoapify | Coordinates rounded to about 11 m, without identity, outside work locations | Germany | [ADR 0012](../adr/0012-reverse-geocoding-provider.md) |
  | SMTP provider (chosen at OPS-01) | Recipient name and email; notification and account emails without reasons, leave types or balances | To be decided | DPA |
  | Web Push services (Google, Mozilla, Apple, Microsoft) | The endpoint, an encrypted payload, its time and size | Global | RFC 8291 encryption, [ADR 0013](../adr/0013-web-push-notifications.md) |
  | OpenStreetMap tile servers | The viewer's IP address and the map area viewed | UK and a CDN | No account; mentioned in the notice |
  | VPS and object storage (chosen at OPS-01) | Everything, as the host | To be decided (an Indonesian or Singapore region is proposed) | Contract |
  | Backup storage (chosen at OPS-03) | Encrypted backups | To be decided | Encryption at rest |

## Transfers abroad

 Sentry, Geoapify, the push services and the tile servers process data outside
  Indonesia. UU 27/2022 Pasal 56 allows a transfer to a country with equal or higher protection, or
  with adequate and binding safeguards, or with consent. The EU region and the vendors' data processing
  agreements are the proposed basis, which counsel confirms.
## Data subject rights

  - requests go to the privacy contact (open question 4) or the person's HR. Identity is verified
    against the account email;
  - every request is logged in a request register (date, person, right, answer, closed on);
  - the answer deadlines follow UU 27/2022, which sets 3 × 24 hours for several obligations. The
    document lists them per right after counsel confirms them;
  - **how each right is met today:**
    - **information:** the privacy page;
    - **access and copy:** `privacy:export`;
    - **rectification:** "Akun saya" for profile fields, HR for employment data;
    - **withdrawing consent for location:** the employee stops using GPS clock-in and HR records
      attendance another way;
    - **deletion:** a manual, documented anonymization of the account after employment ends, weighed
      against the duty to keep employment records. A built-in offboarding flow belongs to the HRX epic;
    - **objection and restriction:** decided case by case and recorded.
## Breach procedure

  1. detect: Sentry, the uptime checks, the audit log or a report;
  2. contain: revoke sessions, rotate keys, disable accounts;
  3. assess: what data, how many people, which companies, the likely harm;
  4. **notify within 3 × 24 hours** (UU 27/2022 Pasal 46): a written notice to the affected people and
     to the data protection authority. It states the personal data disclosed, when and how it was
     disclosed, and the handling and recovery steps;
  5. record it in an incident register, and write a post-mortem.
  
  Roles: the owner leads, the developer handles the technical side, and each company's HR handles
  communication with its employees. The document includes an Indonesian notice template.

## Super admin reads and personal data exports

- **Super admin reads** (the open question from 2026-12-03). Proposed default: keep today's rule.
  - **Audited:**
    - a Group Super Admin entering a company they are not a member of (`tenant` · `access`, once per
      company and day, ORG-03);
    - views of other people's locations;
    - personal data exports;
    - `privacy:export`.
  - **Not audited:** the employment summaries in the group user detail and "My companies". They show
    one person's employment summary to a role that can already open every company, and auditing them
    would add noise without a new safeguard.
- **`privacy:export`** (CLI, server access only):
  - **What it writes:** a JSON file in the format `bilo-privacy-export/1`, with the person's profile,
    their 2FA state (never the secret or the codes), active sessions (device and IP), notifications,
    and per company their roles, employments and positions, attendance consents, events and days,
    leave requests and ledger, and the approval actions they took. It ends with the audit entries
    where they are the actor or the entity;
  - **Usage:** `node dist/cli/main.js privacy:export --email <email> --out <file>`. The file is created
    with mode `0600` and never overwrites an existing one. Hand it over through a secure channel and
    delete the server copy afterwards;
  - **How it reads:** each company in its own tenant context, after finding the companies through the
    self context;
  - **Audit:** `user` · `privacy_export` with `actor_type = cli`;
  - **File contents** are never logged.
