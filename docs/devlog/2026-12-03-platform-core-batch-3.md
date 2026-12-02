# 2026-12-03 — Third platform-core batch: email, password reset, invitations and files

- **Phase:** 1 — Platform core in progress (15 of 21 done)
- **Features:**
  - done: PLT-03, IAM-02, IAM-03 and PLT-02;
  - PPL-01 follow-ups done (email lookup, manager filter, account status);
  - IAM-04 and PPL-02 to PPL-05 at `spec` (drafts waiting for approval).
- **Repos touched:** erp, erp-api, erp-web

## Done
- **Owner approval** (2026-12-02) of the PLT-03, IAM-02, IAM-03 and PLT-02 specs, and of the optional
  employee email lookup. Before the build, the lead added "Clarifications (2026-12-02)" to each spec,
  so both agents worked from the same decisions (see Decisions).
- **erp-api:**
  - #19: transactional email (BullMQ `email` queue, nodemailer worker, `id`/`en` templates,
    `email:test`).
  - #20: password reset and change. It also reserves the `ACCOUNT`, `ACTIVATE` and `DEV` company codes.
  - #21: the employee email lookup and the `managerEmployeeId` filter.
  - #22: invitations, activation and employee account status. The seed adds two DFT employees without a
    password.
  - #23: file storage (presigned uploads checked by magic number), logos, `storage:setup` and the
    inline email logo.
  - #24, hardening: a throttle on wrong current passwords, the daily `user_tokens` purge, and a flaky
    test-IP collision fix.
  - 615 tests, including Mailpit and Garage in Testcontainers.
- **erp-web:**
  - #19: forgot, reset and change password pages.
  - #20: the email lookup in the employee form, and the filtered reports picker.
  - #21: bulk invite, account status and `/activate`.
  - #22: logo uploads, shown in the switcher, the company list and the public pages.
  - 253 unit tests and 671 e2e tests.
  - A full-stack run passed against the real API, worker, Mailpit and Garage: reset by email link,
    invite and activate into DFT, and a logo uploaded straight to storage.
- **Superproject:**
  - `bootstrap.sh` fills the local storage and email settings into a new `erp-api/.env` and applies
    the bucket CORS rule.
  - Docs updated: security (account tokens, presigned files, CSP), deployment (SMTP and S3 settings,
    worker, `storage:setup`), system overview (queues, email and storage clients), data model,
    multi-tenancy (`shared_read`, `shared_update`), testing, infra, frontend architecture, components
    and the spec implementation notes.
- **Draft specs for the fourth batch:**
  - IAM-04: sessions and devices, with the group user list and account disable;
  - PPL-02: my companies and a default company;
  - PPL-03: directory, profile and my team;
  - PPL-04: bulk import;
  - PPL-05: my profile.

## Decisions
- **Account tokens travel in the URL fragment** (`#token=…`) and go to the API only in request
  bodies, so they never reach server logs or `Referer` headers. The activation token check is
  `POST /auth/activation/check`.
- **Activation finds its company without a bypass:**
  - the token proves the user;
  - `withSelf` reads the person's invitation through `self_read`;
  - the invitation is updated in that company's tenant context.
  
  Recorded as an ADR 0009 amendment, together with the `shared_read` and `shared_update` policies for
  shared files.
- **Account status** is derived: `active` when the user has a password, else from the latest invitation
  in the company.
- **Emails embed the group logo inline** (`cid:`), because presigned URLs expire after 5 minutes.
- **Company codes for top-level web routes are reserved.** Every new top-level route must be reserved
  first.
- **New dependencies:**
  - `nodemailer` (SMTP);
  - AWS SDK v3 (S3, already named in ADR 0008);
  - `testcontainers` images for Mailpit `v1.34.1` and Garage `v2.6.0` in tests.

## Open questions
- Approve the draft specs IAM-04, PPL-02, PPL-03, PPL-04 and PPL-05. Their open questions:
  - an email on sign-in from a new device;
  - whether the group user list and account disable belong in IAM-04;
  - whether the phone is visible in the directory by default;
  - whether employees see the directory;
  - whether import may update existing employees.
- Still open from earlier sessions:
  - real company codes and legal names (the seed uses placeholders);
  - whether the holding company employs staff;
  - the VPS, domain, SMTP provider, production storage and backup destination for OPS-01 to OPS-03;
  - branch protection, which needs GitHub Team.

## Problems and notes
- **GitHub Actions had a major outage** (about 17:42–18:30 UTC on 2026-12-02) and later dropped or
  delayed `pull_request` events.
  - The agents closed and reopened PRs, or merged `main` into stacked branches, and merged only after a
    green run.
  - The squash of erp-api #20 folded the reserved-codes commit into the IAM-02 commit, so its
    `ORG-02, IAM-03` refs are visible only in the PR.
- **`storage:setup` replaces the bucket CORS rule with a single `APP_ORIGIN`.** When the web dev server
  runs on another port, set `APP_ORIGIN` and run the command again. Allowing several origins is a
  follow-up.
- **Local data changed by the agents' checks:**
  - the group logo is set;
  - DFT has a smoke user `smoke.invite.<timestamp>@example.test`;
  - the Mailpit inbox was cleared once.
- **The `.env.example` S3 keys are empty in erp-api**, because a commit guard refused the local Garage
  key. `bootstrap.sh` copies the key from `infra/.env.example` into a new `.env`.

## Next step
- After approval, run the fourth batch in parallel:
  1. PPL-05 (it reuses PLT-02 avatars);
  2. PPL-02;
  3. IAM-04;
  4. PPL-03;
  5. PPL-04 (with an ADR for the spreadsheet library).
  
  API first, web one step behind.
- Then OPS-01 (staging), once the VPS, domain and SMTP provider are decided. That closes Phase 1.
