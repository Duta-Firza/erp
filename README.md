# Duta Firza Group ERP

Multi-tenant ERP platform for Duta Firza Group and its companies (Duta Firza, Duta Firza Mulia / DF18,
Duta Firza Technology, DSAI / Analitika, ADIGSI, and more to come).

This repository is the **superproject**. It holds the documentation, the rules for AI agents, the
infrastructure files, and the application repositories, which are included as git submodules.

| Path | Repository | Purpose |
|---|---|---|
| `erp-api/` | [Duta-Firza/erp-api](https://github.com/Duta-Firza/erp-api) | Backend API (NestJS, PostgreSQL) |
| `erp-web/` | [Duta-Firza/erp-web](https://github.com/Duta-Firza/erp-web) | Web app and PWA (React, Vite) |
| `docs/` | — | Architecture, product specs, roadmap, progress board, devlog |
| `infra/` | — | Docker Compose for local development and production |
| `scripts/` | — | Bootstrap and maintenance scripts |

## Getting started

```bash
git clone --recurse-submodules https://github.com/Duta-Firza/erp.git
cd erp
./scripts/bootstrap.sh
```

`bootstrap.sh` initializes the submodules, installs the commit hooks in all three repositories, checks
the local toolchain and starts the local services (PostgreSQL, Redis, Garage and Mailpit) with
`scripts/services.sh up`. See [infra/README.md](infra/README.md) for ports and credentials. App
dependencies are added in FND-05 (`erp-api`) and FND-06 (`erp-web`).

## Working on this project

- Rules for every contributor, human or AI: [AGENTS.md](AGENTS.md)
- Documentation index: [docs/README.md](docs/README.md)
- Current status: [docs/progress/PROGRESS.md](docs/progress/PROGRESS.md)
- Roadmap: [docs/roadmap/ROADMAP.md](docs/roadmap/ROADMAP.md)

Open your editor or Claude Code at this root, not inside a submodule, so the root rules apply to every
task.
