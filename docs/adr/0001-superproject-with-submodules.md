# 0001. Superproject with git submodules

- **Status:** Accepted
- **Date:** 2026-12-01
- **Related:** FND-01, FND-02

## Context

The owner wants the platform split into separate repositories (backend and frontend now, possibly more
later), while working on everything from one place as a single developer. All work is done by AI
agents, which need one entry point holding the rules, roadmap, progress and history.

## Decision

- Create a superproject `Duta-Firza/erp` that holds documentation, agent rules, infrastructure and
  scripts.
- Include `Duta-Firza/erp-api` and `Duta-Firza/erp-web` as git submodules.
- Docs, ADRs, the progress board and the devlog live **only** in the superproject. Submodules hold code
  plus a short `AGENTS.md` with stack-specific rules that defers to the superproject.
- The superproject's commits on `main` record which submodule commits belong together.

## Consequences

- **Positive:** clear separation of code bases and CI. One place for planning documents. The pointer
  bumps make a reproducible "platform version".
- **Negative:** submodules add workflow steps (commit in the submodule, then bump the pointer) and are
  easy to get wrong. This is mitigated by the documented workflow, the `/finish-session` command and
  `scripts/bootstrap.sh`.
- **Follow-ups:** API types are shared through OpenAPI generation, not a shared package
  ([0007](0007-openapi-driven-typed-client.md)).

## Alternatives considered

| Option | Why not |
|---|---|
| Single monorepo (pnpm workspaces) | Simpler, but the owner explicitly wants separate repositories. |
| Separate repos without a superproject | No single home for docs and progress, and no coordinated versions. |
