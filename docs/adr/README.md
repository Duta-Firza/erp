# Architecture Decision Records

An ADR records one significant decision: its context, the decision itself and its consequences. ADRs
are immutable once accepted. To change a decision, write a new ADR that **supersedes** the old one, and
update the old one's status line.

| # | Decision | Status |
|---|---|---|
| [0001](0001-superproject-with-submodules.md) | Superproject with git submodules | Accepted |
| [0002](0002-nestjs-postgresql-drizzle.md) | NestJS + PostgreSQL + Drizzle for the backend | Accepted |
| [0003](0003-shared-schema-multi-tenancy-with-rls.md) | Shared-schema multi-tenancy with Row-Level Security | Accepted |
| [0004](0004-react-spa-pwa.md) | React SPA delivered as a PWA, Capacitor later | Accepted |
| [0005](0005-session-based-authentication.md) | Server-side session authentication | Accepted |
| [0006](0006-vps-docker-compose-hosting.md) | Single VPS with Docker Compose | Accepted (MinIO choice superseded by 0008) |
| [0007](0007-openapi-driven-typed-client.md) | OpenAPI-driven typed client | Accepted |
| [0008](0008-garage-object-storage.md) | Garage for S3-compatible object storage | Accepted |
| [0009](0009-rls-session-contexts.md) | RLS session contexts: tenant, self and group | Accepted |
| [0010](0010-module-boundaries-and-cross-tenant-counters.md) | Module boundaries: lookup ports, display joins and cross-tenant counters | Accepted |
| [0011](0011-spreadsheet-import-libraries.md) | Spreadsheet and CSV libraries for employee import | Accepted |
| [0012](0012-reverse-geocoding-provider.md) | Geoapify for reverse geocoding | Accepted |
| [0013](0013-web-push-notifications.md) | Web Push for notifications: the `web-push` library and an `injectManifest` service worker | Accepted |
| [0014](0014-bilo-illustrations-as-svg-components.md) | BILO illustrations as SVG components, and the product name in one place | Accepted |
| [0015](0015-sentry-error-tracking.md) | Sentry for error tracking | Accepted |
| [0016](0016-totp-2fa-and-qr-library.md) | TOTP 2FA and the QR library | Accepted |
| [0017](0017-lighthouse-ci-and-bundle-budget.md) | Lighthouse CI and the bundle budget | Accepted |
| [0018](0018-money-as-integer-rupiah.md) | Money as integer rupiah | Proposed |
| [0019](0019-field-encryption-for-identity-numbers.md) | Field encryption for identity numbers | Proposed |

New ADRs copy [0000-template.md](0000-template.md) and take the next number.
