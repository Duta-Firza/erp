# 0007. OpenAPI-driven typed client

- **Status:** Accepted
- **Date:** 2026-12-01
- **Related:** FND-05, FND-07, [api-conventions.md](../01-architecture/api-conventions.md)

## Context

The API and the web app live in separate repositories ([0001](0001-superproject-with-submodules.md)),
so they cannot import shared TypeScript types directly. Drift between them is a common source of bugs,
especially when AI agents edit one side at a time.

## Decision

- Zod schemas in `erp-api` are the single source of truth for request and response shapes.
- `erp-api` generates `openapi.json` (a script and a CI artifact, committed in `erp-api`).
- `erp-web` generates a typed client and TanStack Query hooks with **orval**, reading
  `../erp-api/openapi.json` inside the superproject (`pnpm gen:api`). The generated code is committed and
  never edited by hand.
- CI in `erp-api` fails if `openapi.json` is stale. CI in `erp-web` fails if the generated client does
  not match the committed spec.

## Consequences

- **Positive:** compile-time safety across repos, API docs for free, and less boilerplate.
- **Negative:** adds a generation step to the workflow, and is tied to orval and OpenAPI's
  expressiveness.

## Alternatives considered

| Option | Why not |
|---|---|
| Shared types package | Needs a registry or a third repo, and duplicates what OpenAPI already gives. |
| tRPC / ts-rest | Couples both apps to TypeScript-only RPC and gives weaker public API docs. |
| Hand-written types | They drift. |
