# Testing Strategy

## erp-api

| Level | Tooling | What |
|---|---|---|
| Unit | Vitest | Pure logic: schedule and lateness rules, working-day counting, accrual math, approver resolution |
| Integration | Vitest + Testcontainers (real PostgreSQL 18 and Redis) | Repositories, RLS policies, migrations, services with the DB, jobs |
| HTTP | Vitest + Fastify `inject` | Guards (auth, tenant, permission), validation, error shapes, endpoint contracts |

Required for every tenant table:
- **Isolation test**: rows created in company A are invisible and unmodifiable from company B, both via
  repositories (RLS) and via HTTP (`403`/`404`).
- A global test asserts that every table with a `company_id` column has RLS enabled and forced.

## erp-web

| Level | Tooling | What |
|---|---|---|
| Unit/component | Vitest + Testing Library + MSW | Components, hooks, form validation, state handling |
| E2E | Playwright (against the local API with seeded data) | Critical flows: login, switch company, clock in/out, submit and approve leave |
| Responsive | Playwright | Every route at 360, 768 and 1280 px: no horizontal overflow, key elements visible, screenshots |

## Seed data

A seed script (FND-05) creates a demo group with at least three companies, departments, positions,
managers and employees. It includes **one person employed by two companies** and one Group Super
Admin. E2E tests and local development use this seed.

## CI gates (per submodule)

Lint (Biome), typecheck, unit and integration tests, build, and in `erp-web` the Playwright e2e and
responsive checks. A PR cannot merge while any gate fails.

## Coverage

There is no fixed coverage target. Business rules (attendance status, leave counting, approvals,
permissions, tenant isolation) must have explicit tests for normal paths and edge cases.
