## Summary
<!-- Briefly describe what this PR changes and why. -->

## Changes
-

## Verification Checklist
- [ ] `bash -n scripts/run-codex.sh` and `shellcheck scripts/run-codex.sh` pass (macOS Bash 3.2 compatible, executable bit `100755`)
- [ ] `scripts/run-codex.ps1` passes AST parse & `PSScriptAnalyzer` with zero warnings, remains pure ASCII, and preserves parity on Windows PowerShell 5.1 & PowerShell 7+
- [ ] Safety invariants preserved (no `danger-full-access`, no sub-agent `git commit`, no hardcoded personal paths)
- [ ] Documentation (`SKILL.md` / `README.md` / `CHANGELOG.md`) updated if applicable
