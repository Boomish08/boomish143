# Keylogger (Windows)

This directory contains a Windows keystroke-capture utility and supporting scripts for authorized, controlled testing. While running, it writes captured input to local timestamped `.log` files under `Windows/logs/`. Use it only on your own device or a test system with the explicit, informed consent of everyone whose input may be recorded.

## Privacy and publication safeguards

- Do not use this utility to monitor anyone without their knowledge and consent. Stop collection if consent is withdrawn.
- Do not run it where passwords, payment details, health information, or other sensitive data may be entered. Captured input can contain highly personal information.
- Keep captured logs, built executables, credentials, and machine-specific configuration out of GitHub. The log files and generated executable are intentionally excluded from version control.
- Restrict access to local logs and remove them when they are no longer needed, following applicable retention requirements.

## Local logs

Store session `.log` files inside `setup/keylogger/Windows/logs/` (for example, `2026-12-10__14-05-33.log`). Logs are local runtime data and must not be committed or published.

The `/commit` skill (`.github/skills/commit/`) may note that a log file exists in its changelog report, but must never read, quote, or expose captured input.

## Scripts (in `Windows/`)

| Script | What it does |
|---|---|
| `build.ps1` | Compiles `klog_main.cpp` to `klog.exe` with MSVC (`cl.exe`). Reports clearly if no C++ toolchain is installed. |
| `run.ps1` | Starts `klog.exe` with the correct working directory (`logs/` is relative). |
| `check.ps1` | Read-only status report: `BUILT`, `RUNNING`, `LOGGING`, plus the newest log file. `-Start` launches it if stopped. |

`klog_main.cpp` is source only. Without Visual Studio Build Tools ("Desktop development with C++" workload) there is no `klog.exe`. The Keylogger Report must not claim a log exists unless one is present.
