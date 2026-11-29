# Contributing to antigravity-codex-orchestrator

Thank you for your interest in improving `antigravity-codex-orchestrator`!

## Guiding Principles

Before making changes, please keep the project's core invariants intact:
1. **Zero middleware**: Keep the skill lightweight (`SKILL.md` + POSIX/Bash runner + Markdown templates) with no background daemons or third-party runtime dependencies.
2. **Clear role boundaries**: Antigravity stays the high-level architect, explainer, and prose writer; Codex CLI handles concrete/complex planning, code execution, and independent review/security auditing.
3. **Context hygiene**: Never flood the main agent's stdout with full Codex trace logs; preserve the two-tier summary/trace split.
4. **Safety first**: Never add `--dangerously-bypass-approvals-and-sandbox` or `danger-full-access`, and never allow sub-agents to run `git commit` / history-mutating Git commands.
5. **macOS Bash 3.2 compatibility**: `scripts/run-codex.sh` must run cleanly under stock macOS `/bin/bash` (Bash 3.2) as well as modern Linux Bash.

## Local Validation

Run these checks before opening a Pull Request:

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

## Pull Request Process

1. Fork the repository and create a topic branch from `main`.
2. Keep PRs focused on a single improvement or bug fix.
3. Update `README.md` and `CHANGELOG.md` (under `Unreleased`) when changing flags, behavior, or templates.
4. Ensure GitHub Actions CI passes cleanly on both Linux and macOS.
