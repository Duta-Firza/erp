---
description: Close a working session — verify, update progress and devlog, commit and push
---

Close the current working session cleanly.

1. **Verify.** For each submodule with changes, run its lint, typecheck, tests and build (see that
   submodule's `AGENTS.md`). Report failures to the owner and do not mark anything `done` while they
   fail.
2. **Definition of Done.** For every feature you intend to mark `done`, walk through
   `docs/04-engineering/definition-of-done.md` and state any item that is not met.
3. **Progress.** Update `docs/progress/PROGRESS.md`: feature statuses, the API and Web columns, notes,
   the summary counts, "Current phase" and "Last updated".
4. **Devlog.** Create `docs/devlog/YYYY-MM-DD-<slug>.md` from `docs/devlog/_template.md` (add `-2`, `-3`, …
   for additional sessions on the same day). Cover what was done, decisions, open questions, problems
   and the concrete next step.
5. **Docs.** Update specs, architecture docs and ADRs if behavior or decisions changed. Run
   `node scripts/check-docs.mjs`.
6. **Commit the submodules first.** In each changed submodule: commit on the feature branch
   (Conventional Commits, `Refs: <ID>` in the body, **no AI attribution**), push, and open or update the
   PR with `gh pr create`. Merge only if CI passes and the owner approved.
7. **Commit the superproject.** Stage the submodule pointers (only if they point to commits on the
   submodule's `main`) and the docs, commit on `main` (for example
   `chore(submodules): bump erp-api for ATT-04` or `docs(progress): update after ATT-04 session`), then
   push.
8. Report to the owner **in Bahasa Indonesia**: what changed, the PR links, and the next step.
