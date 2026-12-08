# Git Conventions

## Repositories

| Repo | Default branch | Contains |
|---|---|---|
| `Duta-Firza/erp` | `main` | Superproject: docs, agent rules, infra, scripts, submodule pointers |
| `Duta-Firza/erp-api` | `main` | Backend |
| `Duta-Firza/erp-web` | `main` | Frontend |

All repositories are private.

## Commit messages

Commits follow the Conventional Commits format:

```
<type>(<scope>): <summary in imperative mood, lower case, no period>

<optional body: what and why, wrapped at ~72 chars>

Refs: ATT-04
```

- **Types:** `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`,
  `revert`. Add `!` after the type or scope for breaking changes (`feat(api)!: …`).
- **Scopes:** `iam`, `org`, `people`, `platform`, `attendance`, `approvals`, `leave`, `brand` (BILO,
  the palette and the voice), `docs`, `infra`, `ci`, `deps`, `submodules`.
- The header is at most 100 characters.
- **Forbidden:** `Co-Authored-By:` trailers, "Generated with/by <AI tool>" lines, the robot emoji and
  any other AI attribution.

Examples:

```
feat(attendance): add clock-in endpoint with idempotency key
fix(leave): exclude company holidays from working-day count
docs(adr): record decision on session-based authentication
chore(submodules): bump erp-api and erp-web for ATT-04
```

### Enforcement

`.githooks/commit-msg` exists in every repository and checks the rules above. `scripts/install-hooks.sh`
(run by `scripts/bootstrap.sh`) sets `core.hooksPath=.githooks` in the superproject and both submodules.
Claude Code attribution is also disabled in `.claude/settings.json`. Never use `--no-verify`.

## Branches and pull requests (submodules)

- Branch from `main`: `feat/<ID>-<slug>`, `fix/<ID or short-desc>`, `chore/<desc>`.
- Keep branches short-lived: one feature, or a slice of one.
- The PR title uses the commit format (it becomes the squash commit message).
- The PR description covers:
  - **Summary**: what changed and why
  - **Feature**: `ATT-04`, with a link to the spec section
  - **Testing**: what was run (unit, integration, e2e) and the manual checks
  - **Screenshots**: for UI changes, 360 / 768 / 1280 px
  - **Notes**: migrations, config changes, follow-ups
  - No AI attribution lines.
- Merge only when CI passes, using **squash merge**, then delete the branch. The agent may merge its own
  PRs under the owner's standing approval (see [workflow](workflow.md)).
- Branch protection and rulesets are not available for private repositories on the current GitHub
  plan, so "merge only when CI passes" is enforced by process (`gh pr checks <n> --watch`). The
  submodules allow squash merges only and delete head branches on merge.

## Superproject

- Commit directly to `main`. It only holds docs, infra, scripts and submodule pointer bumps.
- Bump pointers only to commits that are on the submodule's `main`.

```bash
# After a submodule PR is merged
git -C erp-api switch main && git -C erp-api pull --ff-only
git -C erp-web switch main && git -C erp-web pull --ff-only
git add erp-api erp-web docs/
git commit -m "chore(submodules): bump erp-api and erp-web for ATT-04"
git push

# Getting the latest of everything
git pull --ff-only && git submodule update --init --recursive
```

## Bootstrap exception

Initial repository creation (FND-01) committed directly to `main` in the submodules, because there was
nothing to review yet. From FND-04 onward, the PR flow applies.
