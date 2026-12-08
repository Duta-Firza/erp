# 0015. Sentry for error tracking

- **Status:** Accepted
- **Date:** 2026-12-08
- **Related:** OPS-04, OPS-05, [0006](0006-vps-docker-compose-hosting.md),
  [0012](0012-reverse-geocoding-provider.md), [0013](0013-web-push-notifications.md)

## Context

OPS-04 needs error tracking for three processes: the API, the worker and the browser. Today an
unexpected error is only a pino log line on stdout. Nobody reads those lines until a user complains, and
a failing scheduled job (an accrual tick, a reminder, a purge) can stop without anyone noticing.

What we need:
- errors grouped into issues, with the release, the environment and the request ID;
- alerts by email for new issues, regressions and spikes;
- a heartbeat for each scheduled job, with an alert when a run is missed or fails;
- readable browser stack traces (source maps);
- no personal data in the events, because employee data is protected by UU 27/2022 (UU PDP).

Constraints:
- one developer and no operations team, so the tool must need almost no upkeep;
- everything runs locally until OPS-01, on one small VPS after that ([ADR 0006](0006-vps-docker-compose-hosting.md));
- one image per commit, promoted from staging to production unchanged, so the browser's settings cannot
  be baked in at build time;
- erp-api is CommonJS on Node.js 24, and erp-web is a Vite SPA with a strict CSP (`script-src 'self'`).

The owner chose Sentry SaaS on 2026-12-08.

## Decision

1. **Sentry SaaS**, in the **EU data region**, with two projects:
   - `bilo-api`, for the API and the worker, told apart by a `service` tag;
   - `bilo-web`, for the browser.

   Staging and production share the projects, separated by environment.
2. **The SDKs:**
   - `@sentry/node` in erp-api (both processes), pinned exactly;
   - `@sentry/react` in erp-web, pinned exactly, and loaded with a dynamic `import()` only when a DSN is
     configured.
   
   Both are pinned at 11.17.0 (released 2026-11-23), the newest release at least two weeks old on
   2026-12-08 (11.24.0 was a day old). They are under the MIT licence, with about 63 million and
   45 million downloads a week.
3. **Off unless configured:**
   - no `SENTRY_DSN` means the API and the worker never initialise the SDK;
   - no `SENTRY_WEB_DSN` means the browser never loads it;
   - development has no DSN.
4. **The browser gets its settings at runtime** from a public `GET /api/v1/client-config`: the DSN, the
   environment and the sample rate. The same build therefore works in every environment. The release is
   baked in at build time (`erp-web@<git SHA>`), because it belongs to the build.
5. **Privacy by default:**
   - `sendDefaultPii: false`, and the user is identified by their UUID only;
   - a scrubber in each repo removes request bodies, cookies, the `Authorization` and `Cookie` headers,
     query strings and URL fragments (where reset tokens live). It also masks email addresses, phone
     numbers, coordinates and long tokens in messages;
   - console and DOM breadcrumbs are off;
   - session replay, profiling, screenshots and local variables are never enabled;
   - tracing is off by default (`SENTRY_TRACES_SAMPLE_RATE=0`);
   - Sentry's server-side scrubbing and "Prevent Storing of IP Addresses" are on, as a second layer.
6. **What is captured:**
   - unexpected `5xx` errors in the API, not expected problems;
   - jobs that fail on their last attempt;
   - uncaught browser errors and route error pages;
   - service worker errors, forwarded through an open window.
7. **Cron monitoring:** every BullMQ scheduled job sends check-ins (`in_progress`, `ok`, `error`), with
   its schedule upserted from code. A local record in Redis feeds the in-app status page even without
   Sentry.
8. **Source maps:** the web build emits hidden source maps. They are uploaded to Sentry by the deploy
   workflow at OPS-01, and never served.

## Consequences

- **Positive:**
  - nothing to host or upgrade; a free plan is enough for the pilot;
  - one tool for errors, cron heartbeats and possibly uptime checks, with email alerts;
  - releases and request IDs connect an event to the logs and the audit log;
  - the browser SDK costs nothing in the initial bundle, and nothing at all without a DSN.
- **Negative / trade-offs:**
  - **Data leaves Indonesia.** Events are scrubbed and pseudonymous, but they are personal data in the
    wide sense (a user UUID, a browser, a route). The EU region and Sentry's data processing agreement
    are the proposed basis under UU 27/2022 Pasal 56. Sentry is listed as a processor in the privacy
    notes (OPS-05).
  - **Scrubbing is ours to keep right.** A name in an error message cannot be detected by a pattern, so
    the rule "never put user text in errors" is a code review item, backed by tests of the scrubber.
  - **A vendor dependency:** the plan, the pricing of cron monitors and the retention depend on Sentry.
    Leaving means replacing two SDK initialisations and the check-in calls.
  - **Without uploaded source maps,** browser stack traces stay minified until OPS-01.
- **Follow-ups:**
  - add the new variables to both `.env.example` files and to the OPS-01 secrets list;
  - add `SENTRY_AUTH_TOKEN` to the deploy workflow at OPS-01;
  - create the projects, the alert rules and the server-side scrubbing settings at OPS-01;
  - add Sentry to `docs/04-engineering/privacy.md` and to the in-app privacy page (OPS-05);
  - add the ingest host to the CSP `connect-src` (OPS-05's Caddy snippet).

## Alternatives considered

| Option | Why not |
|---|---|
| GlitchTip, self-hosted (accepts the Sentry SDKs) | The data would stay on our VPS, but we would run, back up and upgrade another web app with its own PostgreSQL and Redis on a small server. Its cron and alerting features are thinner. It remains the fallback if keeping data in Indonesia becomes a hard requirement: the SDKs and the scrubber stay the same. |
| Logs only (pino to journald, grep when needed) | No grouping, no alerts, no browser errors, and no heartbeat for missed jobs. Nobody watches logs on a one-person project. |
| Sentry self-hosted | Needs far more memory and upkeep than the VPS can give. |
| `@sentry/nestjs` instead of `@sentry/node` | It adds a Nest module and its own exception filter. We already have one global filter, where a single `captureException` call is enough. |
| A build-time `VITE_SENTRY_DSN` | Simpler, but it ties the build to one environment and breaks the promote-the-same-image rule. |
