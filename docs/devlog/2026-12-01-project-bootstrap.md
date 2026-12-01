# 2026-12-01 — Project bootstrap

- **Phase:** 0 — Workspace and engineering foundation
- **Features:** FND-01 done, FND-02 done, FND-03 done
- **Repos touched:** erp, erp-api, erp-web

## Done
- Agreed the master plan with the owner: multi-tenant ERP for Duta Firza Group, a phased roadmap
  (Phases 0–4 for the MVP, Phase 5+ for business modules), with attendance and leave as the first
  business features.
- Created the private repos `Duta-Firza/erp` (superproject), `Duta-Firza/erp-api` and
  `Duta-Firza/erp-web`, and wired the latter two as submodules.
- Wrote the documentation skeleton: AGENTS.md, CLAUDE.md, overview (vision, glossary, scope),
  architecture (system overview, multi-tenancy, identity and access, data model, API conventions,
  frontend), the feature catalog with every feature ID, the module spec template, the design principles,
  responsive layout and component inventory, the engineering workflow, git conventions, testing, DoD,
  security and deployment docs, ADRs 0001–0007, the roadmap and the progress board.
- Added the `commit-msg` hook (Conventional Commits, no AI attribution) to all three repos,
  `scripts/install-hooks.sh`, `scripts/bootstrap.sh` and `scripts/check-docs.mjs`.
- Added the Claude Code project settings (attribution disabled) and the `/start-session`, `/spec` and
  `/finish-session` commands.

## Decisions
- Backend: NestJS + PostgreSQL 18 + Drizzle ([ADR 0002](../adr/0002-nestjs-postgresql-drizzle.md)).
- Frontend: React SPA + PWA, Capacitor later ([ADR 0004](../adr/0004-react-spa-pwa.md)).
- Attendance v1 records GPS coordinates and accuracy only. There is no selfie and no enforced geofence
  yet. Clock-ins outside a known location are flagged, not blocked.
- Hosting: one VPS with Docker Compose ([ADR 0006](../adr/0006-vps-docker-compose-hosting.md)).
- The UI is bilingual, with Indonesian as the default and English available. Every repo artifact is in
  English.
- Submodule bootstrap commits went directly to `main`. The PR flow applies from FND-04 onward.

## Open questions
- Company codes and legal names (DF, DF18, DFT, DSAI, ADIGSI): confirm in ORG-02.
- Whether the holding employs staff directly (if so, register it as a company, for example `DFG`).
- Domains, VPS provider, SMTP provider and backup destination (OPS-01 to OPS-03).
- Indonesian UI tone ("Anda" vs "kamu"): confirm in FND-08.

## Problems and notes
- Open Claude Code at the superproject root (`erp/`) so the root `CLAUDE.md` and commands load.
- The empty `erp-web/` placeholder folder was replaced by the submodule checkout.

## Next step
- FND-04: write `infra/docker-compose.dev.yml` (PostgreSQL 18, Redis, MinIO, Mailpit) and the
  `.env.example` files, then FND-05 (the API skeleton).
