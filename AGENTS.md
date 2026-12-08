# Agent Rules — Duta Firza Group ERP

These rules apply to every contributor, human or AI, working in this superproject and its submodules
(`erp-api`, `erp-web`). Each submodule has its own `AGENTS.md` with stack-specific rules. If the two
files conflict, this file wins.

## 1. The project in one paragraph

A multi-tenant ERP for Duta Firza Group, called **BILO by Duta Firza** (BILO is also its mascot). The **group** is the platform level and is managed by the Group
Super Admin. Each **company** (DF, DF18, DFT, DSAI, ADIGSI, …) is a tenant with its own rules, employees
and admins. A **user** is one real person with one login. That person can have **employee** records
(employments) in several companies. The first business features are GPS attendance for remote and field
workers (Phase 2) and leave requests with approvals (Phase 3), built on the platform foundation of
Phases 0–1. See [docs/00-overview/glossary.md](docs/00-overview/glossary.md) for the terms.

## 2. Language

- Everything committed is in **English**: code, identifiers, comments, commit messages, docs, devlogs,
  and PR titles and descriptions.
- Conversation with the owner may be in Bahasa Indonesia. Translate decisions into English when you
  write them down.
- End-user UI text goes through i18n (`id` is the default, `en` is secondary). Never hard-code UI strings.

## 3. Commits

- Follow [Conventional Commits](https://www.conventionalcommits.org/): `type(scope): summary`.
  - Types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`.
  - Scopes: a module (`iam`, `org`, `people`, `attendance`, `leave`, `approvals`, `platform`) or an area
    (`brand`, `docs`, `infra`, `ci`, `deps`, `submodules`).
  - Write the summary in the imperative mood and lower case, with no trailing period. The header must be
    100 characters or fewer.
- **Never** add `Co-Authored-By:` trailers, "Generated with …" lines or any other AI attribution, in
  commits or in PR descriptions.
- Make one logical change per commit, and reference the feature ID in the body (`Refs: ATT-04`).
- The `commit-msg` hook in `.githooks/` enforces these rules. Run `scripts/install-hooks.sh` after
  cloning. Never bypass a hook with `--no-verify`.

Details: [docs/04-engineering/git-conventions.md](docs/04-engineering/git-conventions.md).

## 4. Session workflow

**Start of session** (or run `/start-session`):
1. Read this file.
2. Read [docs/progress/PROGRESS.md](docs/progress/PROGRESS.md).
3. Read the three most recent entries in [docs/devlog/](docs/devlog/).
4. Read the module spec for the task in `docs/02-product/modules/` and any related ADRs in
   [docs/adr/](docs/adr/).
5. If the owner did not name a feature ID, propose one and wait for confirmation.

**During the session:**
- **Spec first.** Write no feature code until the feature has a spec in
  `docs/02-product/modules/<module>.md` and the owner has approved it. Use `/spec <ID>`.
- **Build order:** DB migration → API module and tests → regenerate OpenAPI → regenerate the web client
  → UI → e2e tests → docs.
- Record decisions in an ADR if they are architectural. Record open questions in the spec and in the
  devlog.

**End of session** (or run `/finish-session`):
1. Make sure the [Definition of Done](docs/04-engineering/definition-of-done.md) holds for any feature
   you mark `done`.
2. Update the status in `PROGRESS.md`.
3. Write a devlog entry with what was done, the decisions made, open questions and the next step.
4. In each changed submodule: work on a `feat/<ID>-<slug>` branch, open a PR, wait for CI to pass, then
   squash-merge to `main`.
5. In the superproject: make one commit on `main` that bumps the submodule pointers together with the
   docs, then push.

Details: [docs/04-engineering/workflow.md](docs/04-engineering/workflow.md).

## 5. Architecture guardrails

- **Tenant isolation.** A tenant is a company. Every tenant-owned table has `company_id` and a
  Row-Level Security policy. Every tenant query runs inside the tenant transaction opened by the tenant
  guard. Never disable RLS, and never connect the app as the DB owner.
- **Identity.** `users` are global, and `employees` belong to one company. Never copy person data per
  company.
- **Authorization** is enforced in the API. Hiding things in the UI is cosmetic only.
- **Audit.** Every mutation writes an audit log entry.
- **Time.** Store timestamps in UTC. Compute local dates with the employee's IANA timezone
  (`Asia/Jakarta`, `Asia/Makassar`, `Asia/Jayapura`).
- **API contract.** Zod schemas generate the OpenAPI spec, which generates the typed web client. Never
  hand-write API types in `erp-web`.
- **Decisions.** Any architectural choice or significant new dependency needs an ADR in
  [docs/adr/](docs/adr/).

Details: [docs/01-architecture/](docs/01-architecture/).

## 6. UI guardrails

- Design **mobile-first**. On mobile, use a bottom tab bar, cards and lists instead of tables, and
  bottom sheets instead of centered modals. Respect safe areas and keep touch targets at least 44 px.
- **No horizontal scrolling, ever.** CI checks every route at 360, 768 and 1280 px.
- Keep the look minimal, clean and consistent. Use the shared components from the design system
  instead of one-off styling.
- **BILO** appears where it helps (auth pages, Home, page-level empty, error, offline and no-access
  states, loading and success moments), never as decoration. Use the pose registry; never draw or
  recolor BILO ([bilo.md](docs/03-design/bilo.md)).
- **Voice:** friendly professional, addressing people as "kamu" in Indonesian. Important information
  stays precise ([voice-and-tone.md](docs/03-design/voice-and-tone.md)).

Details: [docs/03-design/](docs/03-design/).

## 7. Never

- Commit secrets or real `.env` files. Commit `.env.example` only.
- Bypass the tenant guard, query tenant tables outside a tenant transaction, or disable RLS.
- Use `any` in TypeScript, or silence type errors without a written reason.
- Edit a migration that has already been applied. Add a new one instead.
- Add AI attribution to commits or PRs, or use `git commit --no-verify`.
- Mark a feature `done` without meeting the Definition of Done.
- Leave `PROGRESS.md` or the devlog out of date at the end of a session.

## 8. Where things live

| What | Where |
|---|---|
| Vision, scope, glossary | [docs/00-overview/](docs/00-overview/) |
| Architecture | [docs/01-architecture/](docs/01-architecture/) |
| Feature catalog | [docs/02-product/feature-catalog.md](docs/02-product/feature-catalog.md) |
| Module specs | [docs/02-product/modules/](docs/02-product/modules/) |
| Design system and responsive rules | [docs/03-design/](docs/03-design/) |
| Engineering workflow, testing, security | [docs/04-engineering/](docs/04-engineering/) |
| Architecture decisions | [docs/adr/](docs/adr/) |
| Roadmap and phases | [docs/roadmap/ROADMAP.md](docs/roadmap/ROADMAP.md) |
| Live status of every feature | [docs/progress/PROGRESS.md](docs/progress/PROGRESS.md) |
| Session notes | [docs/devlog/](docs/devlog/) |
