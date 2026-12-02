# Development Workflow

This project is built by one developer working through AI agents. The workflow keeps each session
self-contained: an agent with no memory of earlier sessions can resume from the repository alone.

## Feature lifecycle

```
todo ──▶ spec ──(owner approves)──▶ in-progress ──▶ review ──▶ done
                                         │
                                         └──▶ deferred (with a note explaining why)
```

| Status | Meaning | Who moves it |
|---|---|---|
| `todo` | In the catalog, not started | — |
| `spec` | The spec is being written or waits for approval | Agent (`/spec`) |
| `in-progress` | The spec is approved and implementation has started | Agent |
| `review` | The PR is open and the owner is reviewing or testing it | Agent |
| `done` | Merged, Definition of Done met, docs updated | Agent, after the owner confirms |
| `deferred` | Postponed or dropped | Owner decision |

## Steps for one feature

1. **Pick** a feature ID from [PROGRESS.md](../progress/PROGRESS.md), respecting phase order and
   dependencies.
2. **Spec**: write the feature section in `docs/02-product/modules/<module>.md` from the
   [template](../02-product/modules/_template.md). Set the status to `spec`. Ask the owner to approve.
3. **Branch** in each affected submodule: `feat/<ID>-<short-slug>` (for example `feat/ATT-04-clock-in`).
4. **Implement** in this order: migration → API module + unit/integration tests → OpenAPI regeneration
   → web client regeneration → UI → e2e tests.
5. **Verify** locally against the [Definition of Done](definition-of-done.md).
6. **Open PRs** in the submodules (see the template in [git-conventions.md](git-conventions.md)) and
   set the status to `review`.
7. **Merge** with a squash merge once CI passes. The owner has given a standing approval (2026-12-02)
   for the agent to merge its own PRs once every check passes. Spec approval is still required before
   implementation starts.
8. **Superproject**: bump the submodule pointers and update `PROGRESS.md` (`done`), the spec (approved
   date and any changes) and the devlog in **one** commit on `main`.

Small fixes that do not change behavior (typos, refactors, dependency bumps) skip the spec step but
still go through a PR.

Foundation features (`FND-xx`) set up tooling and infrastructure and have no end-user behavior. Their
row in the [feature catalog](../02-product/feature-catalog.md) is their spec, so they skip the spec step
and have no module file. Record their details in the devlog, and architectural choices in an ADR. Their
changes in the superproject (for example `infra/` or `scripts/`) are committed directly to `main`.
Their changes in a submodule still go through a PR.

## Working in parallel

A session should move several features forward, not just one:

- Work in `erp-api` and `erp-web` can run at the same time (for example in separate agents), because
  they are separate repositories. Within one repository, chain features: merge one PR, then branch the
  next from the updated `main`.
- While implementation runs, draft the specs for the next features so the owner can approve them
  without blocking the build.
- Stop only for owner decisions: spec approval, product questions, and outward-facing actions outside
  the PR flow.

## Sessions

- **Start:** run `/start-session`. It reads the rules, the progress board and the recent devlogs, checks
  for uncommitted work, and proposes the next step.
- **End:** run `/finish-session`. It verifies, updates the progress board, writes the devlog entry,
  commits and pushes.
- A devlog entry is written for **every** session that changes anything, even if the work is unfinished.
  Name it `docs/devlog/YYYY-MM-DD-<slug>.md`, and add a suffix such as `-2` for a second session on the
  same day.

## Handling decisions and questions

- **Architectural decision:** write a new ADR (copy [0000-template.md](../adr/0000-template.md)) and
  link it from the relevant docs.
- **Product question for the owner:** add it to the spec's "Open questions", ask it in chat, and record
  the answer in the spec.
- **Scope change:** update the [feature catalog](../02-product/feature-catalog.md),
  [roadmap](../roadmap/ROADMAP.md) and [PROGRESS.md](../progress/PROGRESS.md) together, then run
  `node scripts/check-docs.mjs`.
