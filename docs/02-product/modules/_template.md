# <Module name>

> Status of each feature lives in [PROGRESS.md](../../progress/PROGRESS.md). This file holds the agreed
> behavior.

## Module overview

What this module does, who uses it, and how it relates to other modules.

## Shared data model

Tables owned by this module (columns, constraints, indexes, RLS). Link to
[data-model.md](../../01-architecture/data-model.md) for conventions.

---

## <FEATURE-ID> — <Feature name>

**Status:** spec · **Owner approval:** pending · **Approved on:** —

### User stories
- As a <role>, I want <capability> so that <benefit>.

### Acceptance criteria
- [ ] Given … when … then …

### Business rules and edge cases
- …

### Permissions
| Action | Permission | Data scope |
|---|---|---|
| … | `module.resource.action` | self / team / department / company |

### API
| Method | Path | Purpose |
|---|---|---|
| GET | `/api/v1/...` | … |

### Screens
| Screen | Mobile (<768) | Tablet (768–1023) | Desktop (≥1024) |
|---|---|---|---|
| … | … | … | … |

### Notifications and jobs
- …

### Audit
- Which mutations are logged and with which entity type.

### Tests
- Unit: …
- Integration (incl. tenant isolation): …
- E2E: …

### Open questions
- …
