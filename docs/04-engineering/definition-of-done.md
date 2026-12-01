# Definition of Done

A feature can be marked `done` in [PROGRESS.md](../progress/PROGRESS.md) only when every applicable item
holds.

## Product
- [ ] The spec section exists, was approved by the owner, and matches what was built (differences are
      recorded).
- [ ] All acceptance criteria are met.

## Backend
- [ ] Migrations are additive and reversible where possible. New tenant tables have `company_id` and
      forced RLS.
- [ ] Permissions are enforced in the API, with the data scope applied.
- [ ] Mutations write audit log entries.
- [ ] Zod schemas cover every request and response, and the OpenAPI spec is regenerated.
- [ ] Unit, integration and HTTP tests pass, including tenant-isolation tests.

## Frontend
- [ ] The web client was regenerated from the latest OpenAPI. There are no hand-written API types.
- [ ] Verified at 360, 768 and 1280 px, with no horizontal overflow, and mobile patterns used (cards,
      bottom sheets, sticky actions).
- [ ] Loading, empty, error, offline and no-permission states are handled.
- [ ] All strings use i18n keys, with `id` and `en` translations present.
- [ ] Keyboard and screen-reader basics work: labels, focus order and visible focus.
- [ ] Component and e2e tests cover the main flow.

## Quality and process
- [ ] Lint, typecheck, tests and build pass locally and in CI.
- [ ] No secrets, no `any`, no leftover debug code.
- [ ] PRs are merged, and the superproject pointers are bumped.
- [ ] `PROGRESS.md`, the spec, related docs and the devlog entry are updated.
- [ ] Commits follow the conventions, with no AI attribution.
