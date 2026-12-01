# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.1] - 2026-12-01

### Fixed
- **Security / Windows `.cmd` argument hardening (`scripts/run-codex.ps1`)**: Properly quote `cmd.exe` metacharacters (`&`, `|`, `<`, `>`, `^`, `%`, `()`, `;`, `,`, `=`), reject control characters (`\r`, `\n`, `\0`), and validate `-Model`, `-ReasoningEffort`, and `-SessionId` against strict character allowlists in both `.ps1` and `.sh`.
- **Relative path normalization (`scripts/run-codex.sh` & `scripts/run-codex.ps1`)**: Resolve `WorkDir`, `TaskFile`, `SummaryFile`, `TraceFile`, and `Image` paths relative to caller CWD before launching Codex inside `WorkDir`.
- **Accurate status on missing summary**: Emit `STATUS=MISSING_SUMMARY` instead of `STATUS=OK` when Codex exits `0` without writing `-o`.
- **Safe CLI parsing (`scripts/run-codex.sh`)**: Guard missing option values before `shift 2` and return a clear exit code `2` error.
- **Git exclude robustness & line-count parity**: Auto-create `<git-common-dir>/info` if missing (using OS-agnostic `Join-Path` on PowerShell) and align Unix `SUMMARY_LINES` / `TRACE_LINES` counting with Windows `ReadAllLines`.

### Changed
- Tightened `SKILL.md` to reduce conversation context footprint (~45% smaller) while preserving all role constraints, two-tier retrieval rules, and cross-platform dispatch commands.
- Expanded 3-OS CI tests to cover `cmd.exe` metacharacter paths (`R&D (v1)`), relative output paths, `--resume-last` / `--session-id` argument order, and missing-summary handling.

## [1.1.0] - 2026-12-01

### Added
- Native Windows runner (`scripts/run-codex.ps1`) compatible with both built-in Windows PowerShell 5.1 (`powershell.exe`) and PowerShell 7+ (`pwsh`), with zero external runtime dependencies.
  - Full contract parity with `scripts/run-codex.sh` (modes, sandbox guards, session persistence/resume, `.git/info/exclude`, pre/post `HEAD` anti-commit verification, and identical `[CODEX-ORCHESTRATOR]` status output).
  - Direct `.NET` `Process` I/O piping raw UTF-8 (no BOM) bytes for stdin and UTF-8 capture for stdout/stderr, preventing Chinese/Unicode encoding corruption on Windows PowerShell 5.1.
  - Native support for Windows `.exe` binaries and npm `.cmd`/`.bat` shims, plus automatic newest binary resolution across `PATH` and standard install paths.
- `.gitattributes` enforcing `LF` for `.sh`/`.md`/`.yml` and `CRLF` for `.ps1` across platforms.
- Expanded GitHub Actions CI matrix to validate `ubuntu-latest`, `macos-latest`, and `windows-latest` (including `PSScriptAnalyzer`, PowerShell 5.1 + 7 AST & guard checks, and mock end-to-end UTF-8 stdin and anti-commit violation tests on all three OSes).

### Changed
- Updated `SKILL.md`, `README.md`, `CONTRIBUTING.md`, `SECURITY.md`, and PR template with full macOS, Linux, and Windows instructions and flag parity tables.
- Hardened `scripts/run-codex.sh` to reject conflicting `--ephemeral` + `--persist` flags, handle missing `git` cleanly when `--skip-git-check` is set, and include `/opt/homebrew/bin/codex` and `/usr/local/bin/codex` in binary auto-discovery.

## [1.0.0] - 2026-11-30

### Added
- Global Antigravity `codex-orchestrator` skill (`SKILL.md`) enforcing strict role separation: Antigravity main model for high-level architecture, Q&A, macro framing, documentation, and human-friendly synthesis; local Codex CLI for detailed planning, code execution, and independent code/security review.
- Headless Bash runner (`scripts/run-codex.sh`, macOS Bash 3.2+ and Linux compatible) featuring:
  - Mode-aware sandbox & session defaults (`plan`/`review`: `read-only` + `--ephemeral`; `execute`: `workspace-write` + persisted session for `--resume-last` / `--session-id`).
  - Two-tier context retrieval separating compact final summaries (`-o`) from full trace logs (`*-trace.log`).
  - Automatic `.git/info/exclude` hygiene for `.codex-tasks/` (including Git worktrees) and pre/post `HEAD` anti-commit verification.
  - Automatic newest `codex` binary resolution across `PATH` and macOS app bundles, with `CODEX_BIN` override.
- Structured task templates in `resources/` (`plan-task.md`, `execute-task.md`, `review-task.md`).
- Bilingual `README.md`, `CONTRIBUTING.md`, `SECURITY.md`, GitHub issue/PR templates, and cross-platform CI workflow.
