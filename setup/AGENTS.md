# AGENTS.md

## Commit workflow

Use the single `commit` skill at
[`.github/skills/commit/SKILL.md`](../.github/skills/commit/SKILL.md) for `/commit`.
It first performs a read-only audit of the requested folders, tool availability, and Git
state, then asks **"Commit these files?"**. Never modify, stage, commit, or push before the
user explicitly confirms. Never stage files automatically, expose credentials or secrets,
or force-push.

After confirmation, preserve the established workflow: ask for a commit message, commit only
already-staged files, prepend the progression entry to `CHANGELOG.md`, commit the changelog
separately as `docs(changelog): record progression for <hash>`, then push both commits to
`origin`. Never expose keylogger log contents; use only a non-sensitive report.

The helper is
[`.github/skills/commit/scripts/update_changelog.py`](../.github/skills/commit/scripts/update_changelog.py).
The root `opencode.json` points OpenCode at `.github/skills` and keeps its `/commit` command
entry. The skill is configured in GitHub Copilot's supported `.github/skills/` location.
