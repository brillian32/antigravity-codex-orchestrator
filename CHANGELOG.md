# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
