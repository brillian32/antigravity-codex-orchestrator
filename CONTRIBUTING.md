# Contributing to antigravity-codex-orchestrator

Thank you for your interest in improving `antigravity-codex-orchestrator`!

## Guiding Principles

Before making changes, please keep the project's core invariants intact:
1. **Zero middleware**: Keep the skill lightweight (`SKILL.md` + native OS runners + Markdown templates) with no background daemons or third-party runtime dependencies.
2. **Clear role boundaries**: Antigravity stays the high-level architect, explainer, and prose writer; Codex CLI handles concrete/complex planning, code execution, and independent review/security auditing.
3. **Context hygiene**: Never flood the main agent's stdout with full Codex trace logs; preserve the two-tier summary/trace split.
4. **Safety first**: Never add `--dangerously-bypass-approvals-and-sandbox` or `danger-full-access`, and never allow sub-agents to run `git commit` / history-mutating Git commands.
5. **Cross-platform parity (macOS · Linux · Windows)**:
   - `scripts/run-codex.sh` must stay compatible with stock macOS `/bin/bash` (Bash 3.2) and Linux Bash, with `LF` line endings and executable bit (`100755`).
   - `scripts/run-codex.ps1` must stay pure ASCII (to avoid Windows PowerShell 5.1 BOM-less UTF-8 parsing issues), compatible with both **Windows PowerShell 5.1** (`powershell.exe`) and **PowerShell 7+** (`pwsh`), and preserve exact output parity with `run-codex.sh`.

## Local Validation

### macOS / Linux
```bash
# 1. Syntax check
bash -n scripts/run-codex.sh

# 2. ShellCheck (if installed)
shellcheck scripts/run-codex.sh

# 3. Verify executable bit & CLI help
test -x scripts/run-codex.sh && ./scripts/run-codex.sh --help

# 4. Verify disallowed sandbox guard
! ./scripts/run-codex.sh --mode execute --sandbox danger-full-access \
  --work-dir /tmp --task-file /tmp/a --summary-file /tmp/b 2>/dev/null
```

### Windows (PowerShell 5.1 & PowerShell 7+)
```powershell
# 1. AST syntax check
$t = $null; $e = $null
[void][System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path scripts\run-codex.ps1).Path, [ref]$t, [ref]$e)
if ($e.Count -gt 0) { $e; exit 1 }

# 2. PSScriptAnalyzer (if installed)
Invoke-ScriptAnalyzer -Path scripts\run-codex.ps1 -Severity Error, Warning

# 3. CLI help & disallowed sandbox guard
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run-codex.ps1 -Help
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\run-codex.ps1 -Mode execute -Sandbox danger-full-access -WorkDir $env:TEMP -TaskFile "$env:TEMP\a" -SummaryFile "$env:TEMP\b"
```

## Pull Request Process

1. Fork the repository and create a topic branch from `main`.
2. Keep PRs focused on a single improvement or bug fix.
3. Update `README.md` and `CHANGELOG.md` (under `Unreleased`) when changing flags, behavior, or templates.
4. Ensure GitHub Actions CI passes cleanly across all three runners (`ubuntu-latest`, `macos-latest`, and `windows-latest`).
