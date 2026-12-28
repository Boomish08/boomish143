---
name: commit
description: Run a read-only repository audit, show the complete file and Git status report, and ask for explicit approval before using the existing commit and changelog workflow. Use when the user invokes /commit.
user-invocable: true
disable-model-invocation: true
---

# Commit Audit and Progression Changelog

This skill provides the repository's `/commit` workflow. Its audit phase is strictly
read-only. Never modify, stage, commit, push, fetch, install, or build anything during the
audit. Do not print file contents, diffs, environment values, credential-bearing remote URLs,
or keylogger log contents. Show file names and Git state only.

## 1. Print the requested file inventory

From the repository root, list files (not directories) beneath `Source-Code/`, `apk/`,
`assets/`, and `setup/`. Exclude `.dart_tool/`, `build/`, `.idea/` at any depth, all `*.iml`
files, and any `android/local.properties`. Do not follow directory junctions or symlinks.
Print relative paths only. Report a requested root that is missing or unreadable rather than
silently omitting it.

On Windows, a read-only PowerShell listing can be produced with:

```powershell
$excludedDirs = @('.dart_tool', 'build', '.idea')
foreach ($root in @('Source-Code', 'apk', 'assets', 'setup')) {
    if (-not (Test-Path -LiteralPath $root -PathType Container)) {
        Write-Output "$root/ [MISSING]"
        continue
    }
    $base = (Resolve-Path -LiteralPath $root).Path.TrimEnd('\', '/')
    Get-ChildItem -LiteralPath $root -File -Recurse -Force |
        Where-Object {
            $relative = $_.FullName.Substring($base.Length).TrimStart('\', '/')
            $parts = $relative -split '[\\/]'
            $excludedDirectory = @($parts | Where-Object {
                $excludedDirs -contains $_
            }).Count -gt 0
            $excludedLocalProperties = $relative -match '(^|[\\/])android[\\/]local\.properties$'
            -not $excludedDirectory -and $_.Name -notlike '*.iml' -and
                -not $excludedLocalProperties
        } |
        ForEach-Object {
            $relative = $_.FullName.Substring($base.Length).TrimStart('\', '/')
            Write-Output "$root/$relative"
        }
}
```

Do not include files from excluded paths in any later file list in the audit report.

## 2. Check tools and configuration

Report a `PASS` or `MISSING` result for Flutter, Git, Python, ADB, and OpenCode. Check
installation using version commands only (`flutter --version`, `git --version`,
`python --version`, `adb version`, and `opencode --version`, using the available Python
launcher if needed). Report a concise version or the missing/error status; do not report
executable paths or unrelated command output. In particular, filter ADB output to its version
lines and never print its installation path.

Check OpenCode configuration without printing its contents: confirm `opencode.json` parses
as JSON, its configured skill directory exists, and its `commit` command is present. Report
this separately as `PASS` or `MISSING`. Do not print raw configuration values.

## 3. Verify audit scope

Confirm the current directory is the repository root (`git rev-parse --show-toplevel`).
If it is not, report the mismatch and stop rather than auditing a different repository.
Confirm excluded paths were not printed. Do not run checks that alter the worktree, Git
index, remote state, or installed tools.

## 4. Audit Git state

Report the current branch and whether an `origin` remote is configured, without showing the
remote URL. Check only the remote name, not its URL. Report staged, unstaged, and untracked
paths separately using Git's name-only
or porcelain status output. Filter the same excluded paths as in step 1. Do not run
`git diff` without a name-only/stat option, and never print patch contents. Do not fetch or
contact the remote.

If a command fails, report the failure plainly; do not infer a successful or clean state.

## 5. Present the complete audit report

Show:

1. The complete requested file inventory, grouped by root folder.
2. The tool and OpenCode configuration `PASS` / `MISSING` results.
3. Repository-root verification.
4. Branch, origin-configured status, and staged / unstaged / untracked paths.
5. Any errors or missing information.

The report must contain no file contents, diffs, credentials, secrets, raw remote URLs, or
keylogger data. State that contents were not inspected and remind the user to exclude secrets
before approval. Then ask exactly: **"Commit these files?"** Stop and wait for a clear,
explicit confirmation. A non-answer, ambiguity, or refusal is not approval.

## 6. After explicit confirmation only

If the user does not explicitly confirm, stop without changing anything. After confirmation:

1. If no files are staged, report that nothing can be committed and stop. Never stage files
   automatically.
2. Ask for the commit message and wait for the user's reply.
3. Summarize only staged filenames and `git diff --cached --stat`; never read or print staged
   file contents or patch text. If a staged path looks credential-bearing, stop and ask the
   user to review it locally. Do not claim the staged contents are free of secrets.
4. Do not unstage, reset, or otherwise alter the user's staged files. If `CHANGELOG.md` is
   staged, stop and ask the user to resolve that conflict manually before continuing.
5. After approval and message, commit only the files already staged with the user's message.
   Do not force-push.
6. Preserve the existing progression changelog workflow: prepend a progression entry with a
   3-4 line plain-English Progression Summary and a 3-4 line factual Keylogger Report,
   commit `CHANGELOG.md` separately as
   `docs(changelog): record progression for <hash>`, and push the two commits to `origin`.
   Do not fabricate a comparison with captured keystrokes. Never read, quote, or include
   keylogger log contents. If a log exists, say that the latest filename was detected, its
   contents were withheld, and no comparison is claimed. If none exists, say that no log
   was present and that no comparison is claimed. Use 3-4 non-sensitive lines in either case.
7. Use the existing helper from the repository root:

   ```powershell
   python .github/skills/commit/scripts/update_changelog.py `
     --changelog CHANGELOG.md `
     --from-git `
     --summary "<3-4 plain-English lines>" `
     --keylog-comparison "<non-sensitive report; do not include captured input>" `
     --auto-commit `
     --auto-push
   ```

   The helper's `--auto-commit` and `--auto-push` options are permitted only after the
   explicit confirmation and primary commit above. If the helper fails, report the failure;
   do not claim the changelog commit or push succeeded.
8. Report the primary commit hash, changelog commit hash, push result, and changelog section
   only after verifying their actual results.
