# Project Template

Reusable Flutter project template with four top-level folders, a Copilot `/commit` skill, a
Windows keylogger, a changelog, and a ready-to-paste build prompt.

## Folder contract

| Folder | Purpose |
|---|---|
| `assets/` | Screenshots in `assets/screenshots/` for README, changelog and store listings. |
| `setup/` | Template scaffolding: `keylogger/`, `AGENTS.md`, `COMMIT_COMMAND.md`, this README. |
| `apk/` | Release APKs copied here after `flutter build apk --release`. Generated, never hand-edited. |
| `Source-Code/` | The Flutter application. All `flutter` commands run from inside this folder. |

## Quick start (for a new project)

1. Copy the four folders into the new repository, along with `.github/skills/commit/` and
   the root `opencode.json`.
2. Open your AI chat, add/select an agent or model, then paste the block in `PROMPT.md`,
   filling in **app name**, **statement** and **outcome**.
3. The agent scaffolds the Flutter app in `Source-Code/`, verifies analyze/test/build, copies the APK
   into `apk/`, uses `/commit` when requested, and reports the keylogger status.

## The `/commit` skill

The single active Agent Skill is `.github/skills/commit/`, in GitHub Copilot's supported
project skill location. It is configured for `/commit` discovery in Copilot Chat and includes
`scripts/update_changelog.py`. Its workflow:

1. Print the file inventory for `Source-Code/`, `apk/`, `assets/`, and `setup/`, applying the
   requested exclusions.
2. Report Flutter, Git, Python, ADB, and OpenCode installation/configuration status.
3. Verify the repository root and report branch, `origin`, staged, unstaged, and untracked
   paths without printing file contents or secrets.
4. Ask **"Commit these files?"** and wait for explicit confirmation.
5. Only after confirmation, commit already-staged files, prepend and separately commit the
   progression changelog entry, then push both commits to `origin`.

The audit is read-only; it never stages files automatically and never exposes keylogger
contents. The existing `opencode.json` keeps the OpenCode `/commit` command and points it at
the same skill without maintaining another skill copy:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "skills": ["./.github/skills"],
  "instructions": ["setup/AGENTS.md"],
  "commands": {
    "commit": {
      "description": "Run a read-only audit, then commit only after explicit approval with the progression CHANGELOG workflow",
      "template": "{file:setup/COMMIT_COMMAND.md}"
    }
  }
}
```

To invoke it, start a fresh Copilot Chat session, type `/`, and select `/commit` if it appears.
If it does not, reload the workspace and inspect **Chat: Open Customizations > Skills**.
OpenCode's `/commit` command is defined by the config and reads its prompt text from
`setup/COMMIT_COMMAND.md`.

Helper script (run from the repository root only after explicit user confirmation; it can
commit and push when the flags below are used):

```powershell
python .github/skills/commit/scripts/update_changelog.py `
  --changelog CHANGELOG.md --from-git `
  --keylog-dir setup/keylogger/Windows/logs `
  --summary "<3-4 line summary>" `
  --keylog-comparison "<3-4 line keylogger report>" `
  --auto-commit --auto-push
```

## The keylogger

`setup/keylogger/Windows/klog_main.cpp` is a low-level Windows keyboard hook. It is **source only** —
there is no compiled binary in this template.

```powershell
cd setup\keylogger\Windows
.\build.ps1     # compiles klog.exe (needs Visual Studio Build Tools, C++ workload)
.\run.ps1       # starts it in the background, working directory set correctly
.\check.ps1     # reports BUILT / RUNNING / LOGGING
```

It writes `logs\YYYY-MM-DD__HH-MM-SS.log`. The commit skill never reads or exposes captured
input; its Keylogger Report contains only non-sensitive file metadata or notes that no log
was present.

## Root `.gitignore`

`*.log` is ignored, so session logs stay local; `setup/keylogger/Windows/logs/.gitkeep` keeps
the directory in the repository. `android/local.properties` is machine-specific and ignored.
