# 2026-12-11 — Page data preloading

- **Phase:** 4 (rollout and hardening)
- **Features:** OPS-08: specified and done. Phase 4 is complete.
- **Repos touched:** erp / erp-web

## Done
- **The OPS-08 spec**, written from a local Lighthouse trace of Home, Cuti and Persetujuan. Their
  largest element is a line of the page's data, painted at the end of four steps that waited for one
  another:
  1. the entry;
  2. `/me`;
  3. 35 to 52 small page chunks;
  4. the page's data.

  The owner asked to build it ("lanjut OPS-08").
- **erp-web #76:**
  - **code with the session:** the opening URL's route chunks and `/me` start together, before the
    `_app` guard runs;
  - **data with the code:** Cuti and Persetujuan prefetch their first screen in route loaders, as
    Home did, from query helpers they share with the pages, so nothing is asked twice;
  - **no shifts:** loaders wait at most a second for the few queries that decide the first screen's
    layout;
  - **first screen only:**
    - Cuti stopped loading the request page, the form, the decision sheet and the team calendar,
      which came in through two imports of small helpers;
    - Persetujuan's detail panel and bulk dialog load on use;
  - **a quarter of the files:** an `app` chunk group for the entry's code and a `shared` one for the
    components, helpers and icons the pages share. A cold load of Cuti asks for 24 JavaScript files
    instead of 93;
  - **the gate rose** after twelve CI runs:
    - Home: 55 → 71;
    - Cuti: 55 → 80;
    - Persetujuan: 55 → 79;
    - CLS: ≤ 0.1 on every page.

    The PR's last CI run, under the new gate, scored `/login` 98, Home 95, Absensi 93, Cuti 97 and
    Persetujuan 94.
- **Docs:**
  - the OPS-08 spec and its implementation notes;
  - "How a page loads" in `frontend-architecture.md`;
  - ADR 0017's gate update;
  - PROGRESS.

## Decisions
- **Wait, but only for layout.** A loader waits at most a second, and only for the queries that
  decide the first screen's height:
  - Home: the approvals count, the Today card and the leave balances;
  - Cuti: the direct reports and the balances;
  - Persetujuan: the request types.

  Rendering once in the final shape beats a skeleton that jumps, and a slow query only costs that
  second.
- **Merge chunks with groups, not by copying.** Rolldown's `experimentalInlineCommonChunks` would copy
  small icon chunks into their users. It also copied them into the initial chunk, adding 16 KiB, so it
  was dropped. Two groups do the job: `app` (the entry's code) and `shared` (what two or more pages
  use).
- **Persetujuan's push prompt moved below the list**, as Home's did in OPS-07, because it appears once
  the push config lands.
- **The floors follow the data.** On a slow runner, BILO's loading screen (after 400 ms, BRD-01)
  paints before Home's content, and Home scores 76 or 77 instead of about 90. That is intended
  behavior, so Home's floor is 71, not something tuned to the good runs.

## Open questions
- None new. Lighthouse's simulation now flatters the data pages: their first paint holds the content,
  so it scores LCP like FCP, about one second. Real phone timings on staging (OPS-01) are the next
  check, as OPS-07 planned.

## Problems and notes
- **An e2e test passed by accident.** `company-settings.spec.ts` counted links on Lainnya before the
  page rendered. Since PLT-04's rename (#74), the page has a "Pengaturan notifikasi" link, which the
  faster load exposed. The test now waits for the page. Other `toHaveCount(0)` checks right after a
  `goto` may hide the same mistake.
- **The CI Lighthouse runs** were taken by rerunning the job, so each attempt keeps its own log. The
  score table is in the "Summarise the scores" step.

## Next step
- OPS-01 (staging), once a VPS and a domain are available. It unlocks the pilot, Phase 4's deferred
  live checks and real phone timings.
- Otherwise the next epic: HRX (HR extended), starting with discovery with HR.
