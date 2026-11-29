## Summary
<!-- Briefly describe what this PR changes and why. -->

## Changes
-

## Verification Checklist
- [ ] `bash -n scripts/run-codex.sh` passes
- [ ] `shellcheck scripts/run-codex.sh` passes with no warnings
- [ ] `scripts/run-codex.sh` remains compatible with macOS Bash 3.2 and retains executable permission (`100755`)
- [ ] Safety invariants preserved (no `danger-full-access`, no sub-agent `git commit`, no hardcoded personal paths)
- [ ] Documentation (`README.md` / `CHANGELOG.md`) updated if applicable
