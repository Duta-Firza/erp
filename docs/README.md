# Documentation Index

Read in this order if you are new to the project:

1. [00-overview/vision.md](00-overview/vision.md): why this platform exists and its principles
2. [00-overview/glossary.md](00-overview/glossary.md): company-structure and technical terms
3. [00-overview/scope.md](00-overview/scope.md): what the MVP includes and excludes
4. [roadmap/ROADMAP.md](roadmap/ROADMAP.md): the phases and their exit criteria
5. [progress/PROGRESS.md](progress/PROGRESS.md): the live status of every feature
6. [01-architecture/system-overview.md](01-architecture/system-overview.md): how the pieces fit together

## Sections

| Folder | Contents |
|---|---|
| [00-overview/](00-overview/) | Vision, glossary, scope |
| [01-architecture/](01-architecture/) | System overview, multi-tenancy, identity and access, data model, API conventions, frontend architecture |
| [02-product/](02-product/) | [Feature catalog](02-product/feature-catalog.md) and [module specs](02-product/modules/) |
| [03-design/](03-design/) | Design principles, responsive layout, component inventory |
| [04-engineering/](04-engineering/) | Workflow, git conventions, testing, Definition of Done, security, deployment |
| [adr/](adr/) | Architecture Decision Records |
| [roadmap/](roadmap/) | Phased roadmap |
| [progress/](progress/) | Status board |
| [devlog/](devlog/) | One entry per working session |

## Keeping docs healthy

- Docs describe intent and decisions. The code is the source of truth for exact schemas and endpoints,
  so update the docs in the same change whenever the two diverge.
- Run `node scripts/check-docs.mjs` from the repository root. It verifies relative links and checks that
  every feature ID in the catalog also appears in `PROGRESS.md` and the roadmap.
