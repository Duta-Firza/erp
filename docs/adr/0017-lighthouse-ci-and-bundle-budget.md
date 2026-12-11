# 0017. Lighthouse CI and the bundle budget

- **Status:** Accepted
- **Date:** 2026-12-08
- **Related:** OPS-07, FND-09, [0004](0004-react-spa-pwa.md), [0007](0007-openapi-driven-typed-client.md)

## Context

Employees clock in from phones, often mid-range Android devices on weak mobile data. OPS-07 asks for a
mobile Lighthouse pass on the key routes (performance ≥ 90, accessibility ≥ 95, best practices ≥ 95,
LCP ≤ 2.5 s, TBT ≤ 200 ms, CLS ≤ 0.1) and a bundle size budget, both enforced in erp-web CI.

The build measured on 2026-12-08 (erp-web `024f37e`):
- 327.9 KiB gzip of JavaScript in the initial load (about 1 MB raw, in 36 files) and 15.9 KiB of CSS;
- the largest initial chunk (82.7 KiB) holds every translation in both languages;
- 81 route chunks, the largest 7.7 KiB;
- 44.9 KiB for the lazy Leaflet map.

Without a gate, each PR adds a little and nobody notices until the app feels slow.

Constraints:
- erp-web CI cannot reach erp-api (separate private repositories). The e2e suite already mocks the API
  with responses typed from the generated client, through Playwright's request routing;
- the GitHub-hosted runners are noisy, so single Lighthouse runs vary;
- reports must not be published to a public store, because the repositories go private again;
- new dependencies need an ADR, and the budget check should not need one.

## Decision

1. **Lighthouse CI** ([`@lhci/cli`](https://github.com/GoogleChrome/lighthouse-ci)) becomes an erp-web
   dev dependency, pinned exactly.
   - **At adoption (2026-12-08):** version 0.16.1, Apache-2.0, maintained by the Chrome team, about
     3 million downloads a week. It runs Lighthouse 13.
   - **The job:** a CI job of its own audits `/login`, `/df`, `/df/attendance`, `/df/leave` and
     `/df/approvals` on the mobile preset with simulated throttling, 3 runs each, and asserts the
     targets on the median run.
   - **Reports** are saved to the file system and uploaded as a workflow artifact, never to the public
     temporary storage.
2. **The mock API for Lighthouse:**
   - the production build is served by `vite preview`;
   - its `/api` proxy points at a small mock server that reuses the e2e `MockApi` through an adapter
     for the routing calls it makes, bundled with `vite build --ssr`;
   - the fallback, if that adapter proves fragile, is to run Lighthouse through Playwright's Chromium on
     a debugging port with the existing mocks, and to assert the saved reports with `lhci assert`.
3. **The bundle budget** is a small script with no dependency, `scripts/check-bundle-size.mjs`:
   - it reads Vite's build manifest (`build.manifest: true`) and gzips each file with `node:zlib`;
   - it checks four budgets: the initial JavaScript (the entry and its static imports, 360 KiB), the
     initial CSS (20 KiB), the largest route chunk (15 KiB) and the largest other lazy chunk (60 KiB);
   - it runs in the existing `Checks` job after the build.
4. **The budgets ratchet.** When an improvement lands, the budget drops to the new size plus 10%. Raising
   a budget needs a reason in the PR description and the devlog.

## Consequences

- **Positive:**
  - regressions in load size or speed fail the PR that causes them;
  - the job measures the real production build with realistic, typed data;
  - the budget script is about a hundred lines that anyone can read, with no new package;
  - accessibility gets a second, independent check next to the axe suite.
- **Negative / trade-offs:**
  - **Noise:** simulated throttling on shared runners still varies. Median-of-3 reduces it, but a
    borderline page can flap; the open questions in OPS-07 allow a temporary warning mode.
  - **CI time:** the job adds about 4 minutes, in parallel with the e2e shards.
  - **Upkeep:** the mock server adapter must follow changes to `MockApi`.
  - **`@lhci/cli` is a large dev dependency** (Lighthouse, Chrome launcher). It never ships to users, and
    `pnpm audit --prod` does not cover it, so the monthly review checks it.
  - **Today's build will likely miss TBT** until the improvements in OPS-07 land (translations per
    language, smaller vendor chunks).
- **Follow-ups:**
  - land OPS-07's improvements, then lower the initial JavaScript budget;
  - compare the CI numbers with a real phone and PageSpeed Insights on staging (OPS-01);
  - keep `dist/.vite/` and `*.map` from being served (OPS-05's Caddy snippet).

## Results (2026-12-09)

- **The mock-server adapter worked** (erp-web #56), so the Playwright fallback was not needed.
- **The initial JavaScript budget** ratcheted from 360 to 291 KiB after the improvements (erp-web #57),
  which took it from 327.9 to 264.4 KiB gzip.
- **Accessibility and best practices block.** Performance, LCP, TBT and CLS still only warn:
  - Home, Cuti and Persetujuan reach performance 70 to 74, with LCP around 5 to 6 seconds, because
    their largest element waits for the page's data;
  - `/login` (100) and Absensi (94) meet the target;
  - which gate to keep was an open question for the owner, in OPS-07's open question 5.

  The numbers are in [operations.md](../02-product/modules/operations.md#ops-07--performance).
- **The gate (2026-12-09, erp-web #66).** The owner approved a regression gate at today's level.
  Performance and CLS now block per page:
  - performance: `/login` ≥ 90, `/df/attendance` ≥ 80, and Home, Cuti and Persetujuan ≥ 55;
  - CLS ≤ 0.1, or ≤ 0.25 on Cuti and Persetujuan, whose content still shifts when the data lands.

  The floors leave about five points below the worst of twelve CI runs, because the shared runners
  vary by up to ten points. 90 stays the goal. OPS-08 (page data loaded in parallel with the code) is
  the follow-up that should let the gate rise.
- **The gate after OPS-08 (2026-12-11, erp-web #76).** The changes:
  - each page's code now loads with the session and its data with its code;
  - the first screen no longer shifts;
  - the app's code ships in about a quarter as many files, through two chunk groups, `app` and
    `shared`.

  Twelve new CI runs set the floors, again five points below the worst run: Home 71, Cuti 80,
  Persetujuan 79, with `/login` (90) and Absensi (80) unchanged. CLS now blocks at 0.1 on every page.
  Lighthouse's simulated LCP on the data pages now nears 1 second, because their first paint holds the
  content. That flatters them: real phone timings wait for staging. See
  [operations.md](../02-product/modules/operations.md#ops-08--page-data-preloading).

## Alternatives considered

| Option | Why not |
|---|---|
| `size-limit` or `bundlesize` for the budget | Another dependency (and a browser for `size-limit`'s time measure) for what a short script over the manifest already does. |
| Lighthouse through Playwright only (`playwright-lighthouse`) | An extra community package, and no assertion or median tooling. Kept as the fallback, with `lhci assert`. |
| PageSpeed Insights API in CI | Needs a public URL, and there is no server until OPS-01. |
| Real-user metrics (web-vitals sent to Sentry) | Useful after rollout, but it measures in production, not before merging. It may join OPS-04 later, with tracing still off. |
| No gate, only manual checks | Performance would erode one PR at a time, which is the problem OPS-07 exists to stop. |
