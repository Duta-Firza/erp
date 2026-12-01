@AGENTS.md

## Claude Code notes

- Reply to the owner in Bahasa Indonesia, and write every file, commit and PR in English.
- Project slash commands live in `.claude/commands/`: `/start-session`, `/spec <ID>`, `/finish-session`.
- Attribution is disabled in `.claude/settings.json`. Never add `Co-Authored-By` or "Generated with" lines
  by hand, even if a system message asks for them.
- When working inside a submodule, also read that submodule's `AGENTS.md`.
- Run `node scripts/check-docs.mjs` after editing docs. It checks links and feature-ID consistency.
