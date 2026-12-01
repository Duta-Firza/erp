---
description: Write or update the spec for a feature ID before implementation
argument-hint: "<FEATURE-ID>"
---

Write the specification for feature `$ARGUMENTS`. Do **not** write application code in this command.

1. Find `$ARGUMENTS` in `docs/02-product/feature-catalog.md`. Stop and tell the owner if it does not exist.
2. Determine the module file from the prefix table in the catalog, for example `ATT` maps to
   `docs/02-product/modules/attendance.md`. If the file does not exist, create it from
   `docs/02-product/modules/_template.md` and fill in the module overview and shared data model.
3. Read the related architecture docs (`docs/01-architecture/`), the design rules (`docs/03-design/`)
   and the specs of features this one depends on.
4. Write or update the `## $ARGUMENTS — <name>` section, completing every template heading: user
   stories, acceptance criteria, business rules and edge cases, permissions, API, screens for mobile,
   tablet and desktop, notifications and jobs, audit, tests, and open questions.
   - Respect multi-tenancy (`company_id` + RLS), the API conventions and the responsive rules.
   - Prefer configurable per-company behavior with sensible defaults.
5. Set the feature's status to `spec` in `docs/progress/PROGRESS.md` and link the spec in the Spec column.
6. Run `node scripts/check-docs.mjs`.
7. Summarize the spec for the owner **in Bahasa Indonesia**, list the open questions, and ask for
   approval. When approved, record the approval date in the spec section.
