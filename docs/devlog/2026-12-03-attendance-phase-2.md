# 2026-12-03 — Phase 2 attendance: ATT-01 to ATT-11

- **Phase:** 2 — Attendance. All eleven attendance features are done. OPS-02 and OPS-03 are deferred,
  and so is OPS-01 from Phase 1.
- **Features:** ATT-01 to ATT-11 done.
- **Repos touched:** erp, erp-api, erp-web

## Done
- **Specs:** written and approved by the owner on 2026-12-03 in three batches:
  - ATT-01 to ATT-04;
  - ATT-05 to ATT-08, with Geoapify chosen;
  - ATT-09 to ATT-11. The owner asked to build everything and to test locally only.
  
  Each spec has "Clarifications (2026-12-03)" and implementation notes. The module is in
  [attendance.md](../02-product/modules/attendance.md).
- **erp-api** (#32 to #45, migrations `0030` to `0042`, 1014 tests):
  - #32: the group and company holiday calendars, and observance.
  - #33: work schedules, bulk assignment, and the default schedule synced with the work week.
  - #34: the attendance policy.
  - #35: clock in and out, consent, idempotent events, and the anonymization job.
  - #36: the daily computation (`attendance_days`, triggers, hourly tick, recompute).
  - #37: my attendance (month and day).
  - #38 and #40: offline clock events, including the fix for a race between concurrent events.
  - #39: reverse geocoding (the adapter, the cache, the queue and the sweep).
  - #41 and #44: the team view, the map, member days and the location-view audit.
  - #42: the recap, daily and events reports, with XLSX and CSV export.
  - #43: the clock-out reminder email and the HR clock-out.
  - #45: the timezone on the team responses.
- **erp-web** (#29 to #39; 413 unit tests, about 1,140 e2e tests):
  - #29: holidays.
  - #30: schedules and the policy.
  - #31: the Today card.
  - #32: CI e2e split into four shards. A run now takes about 7 minutes, down from about 22.
  - #33: the group tab bar gets "Lainnya".
  - #34: the calculation settings and My attendance.
  - #35: the offline queue.
  - #36: addresses and the team view.
  - #37: reports and the missing clock-out.
  - #38: fixes from the smoke run.
  - #39: the team timezone and the export limit from the API.
- **Full-stack runs** against the real API and worker covered:
  - Siti's first clock-in with consent, at Site Bekasi;
  - Budi's offline clock-in and its sync;
  - Dewi's month;
  - Andi's team view and map;
  - `df18.admin`'s recap export;
  - an HR clock-out on Rina's incomplete day;
  - the reminder email in Mailpit.
- **Superproject:**
  - [ADR 0012](../adr/0012-reverse-geocoding-provider.md) (Geoapify);
  - amendments to [ADR 0004](../adr/0004-react-spa-pwa.md) (the page sends the offline queue),
    [ADR 0009](../adr/0009-rls-session-contexts.md) (group-only shared rows, backfills in migrations,
    `afterCommit`) and [ADR 0010](../adr/0010-module-boundaries-and-cross-tenant-counters.md)
    (`CompanyLifecycle`, `EmploymentChanges`, `DirectoryReader.cardsFor()`);
  - updates to the data model, multi-tenancy, system overview, security, deployment, testing, frontend
    architecture and design docs.

## Decisions
- **The owner approved the proposed defaults of all eleven specs.** Among them:
  - the attendance timezone is the assigned location's, else the company's;
  - a person in two companies clocks in separately in each;
  - several in/out pairs per day are allowed, up to 20 events;
  - late minutes count from the scheduled start;
  - the break is deducted only after 4 hours of presence;
  - offline events need no note;
  - managers see their reports' coordinates, and each view is audited;
  - HR can record a missing clock-out with a reason.
- **Geoapify for reverse geocoding**
  ([ADR 0012](../adr/0012-reverse-geocoding-provider.md)). It receives only coordinates rounded to
  about 11 m. Development uses the provider `none`.
- **OPS-01 to OPS-03 are deferred.** The project stays in local development, and all testing is local.
  The VPS, domain, SMTP, storage and backup decisions wait until the owner wants a server.
- **Jobs after commit:** attendance jobs are queued only after the request's transaction commits
  (`DbContext.afterCommit()`).
- **Location-view audit:** an entry is written at most once per viewer, person and day. The dedup key is
  set only after the audit entry commits.

## Open questions
- **Phase 2's exit criteria** (a two-week pilot in production and a rehearsed restore) wait for
  OPS-01 to OPS-03.
- Still open from earlier sessions:
  - real company codes and legal names;
  - whether the holding company employs staff;
  - whether super admin reads should be audited;
  - branch protection, which needs GitHub Team.

## Problems and notes
- **Owner's dev API:** the API agent found the owner's dev API running as a `node --watch` process
  (pid 30993), not the pid recorded earlier. It restarts by itself when files change. Agents used
  their own ports (3100, 3101 and 5180) and their own scratchpad folders, and no process was stopped by
  mistake.
- **CI found a race** between concurrent clock events (erp-api #40) and an axe `target-size` failure on
  overlapping map pins (erp-web #38).
- **A flaky API test,** `group-role-assignments.int.spec.ts`, failed once locally under load. It
  passed on rerun and was never seen in CI.
- **Local data:** the smoke runs left an open clock-in for Budi on 2026-12-03 and an HR clock-out for
  Rina on 2026-12-02. Re-run `pnpm cli db:seed` in erp-api to reset.
- **Required CI check:** erp-web's final CI job keeps the name `CI`. Required checks cannot be
  confirmed on the current GitHub plan.

## Next step
- **Phase 3 (leave and approvals):** write the specs, starting from APR-01 (the approval engine) and
  PLT-04 (notifications). Then LEV-01 to LEV-08, ATT-12 (correction requests) and ATT-13 (leave on
  attendance days).
- **When the owner wants a server:** OPS-01 to OPS-03, with the decisions listed in
  [deployment.md](../04-engineering/deployment.md).
