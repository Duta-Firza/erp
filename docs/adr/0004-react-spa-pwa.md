# 0004. React SPA delivered as a PWA, Capacitor later

- **Status:** Accepted
- **Date:** 2026-12-01
- **Related:** FND-06, FND-08, ATT-04, ATT-06

## Context

Everything sits behind a login, so SEO and server rendering add little. Employees clock in from their
phones and need GPS and, later, the camera. The mobile experience must feel like an app (bottom
navigation, installable). Native-only capabilities (mock-location detection, background reminders,
stronger device APIs) may be needed later. There is a single developer.

## Decision

- Build `erp-web` as a **client-rendered React SPA** with Vite, TanStack Router and Query, Tailwind CSS 4
  and shadcn/ui.
- Deliver it as an installable **PWA**: manifest, service worker (app shell offline), background sync for
  offline clock events, and web push.
- Use the browser Geolocation API for attendance in v1.
- When native features are needed, wrap the same app with **Capacitor** (epic ATX) instead of writing a
  second app.

## Consequences

- **Positive:** a static deployment (files served by Caddy), one codebase for web and future native
  apps, fast development, and a clean API boundary.
- **Negative:** a PWA cannot detect mocked GPS or track location in the background. iOS PWA push needs
  iOS 16.4+ and an installed app. These are accepted for v1, which records and flags location without
  enforcing it.

## Alternatives considered

| Option | Why not |
|---|---|
| Next.js | The owner knows it well, but SSR is unnecessary behind a login and it is harder to wrap with Capacitor. |
| Web + separate Expo app from day one | Stronger device features, but doubles the UI work for one developer. |

## Amendments

- **2026-12-03 (ATT-06):** the page sends offline clock events itself, not service-worker Background
  Sync.
  - **When:** when the device comes online, when the page becomes visible, at app start, and every
    60 seconds while events are queued.
  - **Why:** Background Sync works only in Chromium-based browsers, not in iOS Safari.
  - Sending from the service worker while the app is closed is a later enhancement.
