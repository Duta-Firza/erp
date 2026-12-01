---
description: Load project context, check repo state and propose the next task
argument-hint: "[FEATURE-ID]"
---

Start a working session on the Duta Firza ERP.

1. Read `AGENTS.md` (and the submodule `AGENTS.md` files if the task touches code).
2. Check the repository state:
   - `git status` and `git submodule status` in the superproject
   - `git -C erp-api status -sb` and `git -C erp-web status -sb`
   - Report uncommitted changes, unpushed commits, or submodules not on `main`.
3. Read `docs/progress/PROGRESS.md` and the three most recent files in `docs/devlog/` (ignore `_template.md`).
4. If a feature ID was given (`$ARGUMENTS`), read its row in `docs/02-product/feature-catalog.md`, its
   module spec in `docs/02-product/modules/` (if it exists) and the related ADRs.
5. Report to the owner **in Bahasa Indonesia**:
   - the current phase and progress (done / total)
   - what the last session did and its "Next step"
   - open questions that block work
   - the recommended next feature ID(s), with the reason
6. Wait for the owner to confirm before writing a spec or code.
