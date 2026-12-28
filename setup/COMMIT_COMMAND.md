Use the `commit` skill in `.github/skills/commit/SKILL.md`.

First complete its read-only audit and ask exactly **"Commit these files?"**. Do not modify,
stage, commit, push, fetch, install, or build anything during the audit. Do not print file
contents, diffs, credentials, secrets, raw remote URLs, or keylogger log contents.

Wait for my explicit confirmation. Only then ask for the commit message, commit already
staged files without staging anything automatically, generate the progression entry using
`.github/skills/commit/scripts/update_changelog.py`, commit `CHANGELOG.md` separately, and
push both commits to `origin`. Preserve the existing changelog workflow; never force-push.
