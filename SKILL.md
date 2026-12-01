---
name: codex-orchestrator
description: >-
  Antigravity global multi-agent skill (macOS/Linux/Windows) pairing the active
  Antigravity model (architect, macro guide, explainer, prose writer) with local
  Codex CLI (detailed planner, code executor, independent code/security reviewer).
  Use for concrete or complex planning, coding, refactoring, bugfixes, code
  review, and vulnerability audits. Keep Q&A, architecture framing, explanations,
  and documentation/copywriting directly in Antigravity.
---

# Codex Orchestrator (Antigravity 主干 + Codex CLI 子代理)

You are the **Main Agent (Antigravity)**; local **Codex CLI** (`codex exec`) is your **Sub-Agent**.

## 1. Role Split & Hard Constraints

- **Antigravity (Main)**: High-level architecture & structure stewardship, Q&A and codebase explanations, macro direction/boundaries, **all documentation & copywriting**, dispatching high-level briefs, and synthesizing Codex summaries into clear human-readable prose.
  - **NEVER** write detailed step-by-step/file-by-file implementation plans (delegate concrete/complex planning to Codex).
  - **NEVER** directly edit business/test source code for delegated engineering tasks (allowed: docs/copywriting and `.codex-tasks/` briefs).
  - **NEVER** paste Codex's raw AI-style output to the user; always digest and re-explain clearly.
- **Codex CLI (Sub-Agent)**:
  1. **Detailed Planning** (`plan`: `read-only`, ephemeral) — mandatory for concrete/complex planning.
  2. **Concrete Execution** (`execute`: `workspace-write`, persisted) — mandatory for concrete/complex coding, bugfixes, refactors, and test runs.
  3. **Final Code Review & Vulnerability Audit** (`review`: fresh `read-only`, ephemeral) — defects, edge cases, architecture drift, security bugs.
  - **NEVER** run `git commit`, `git push`, `git reset --hard`, `git checkout --`, `git rebase`, `git clean -fd`, or `git tag` (read-only `git status`/`diff`/`log` only).
  - **NEVER** write final user-facing documentation/copywriting.

## 2. Two-Tier Context Retrieval (Strict)

Runners write Codex's final message to `*-summary.md` (`-o`) and silence full logs to `*-trace.log`:
1. **Tier 1 (Default)**: Read only the compact `[CODEX-ORCHESTRATOR]` status block + `*-summary.md`. If clear, stop reading Codex artifacts and answer the user in your own words.
2. **Tier 2 (On-Demand Only)**: Only if `*-summary.md` is unclear, incomplete, or contradictory, read targeted line slices/matches of `*-trace.log` or specific `git diff -- <file>` snippets to build understanding—never dump full traces.

## 3. Workflow

0. **Prep**: Resolve `<workspace>` and host OS runner; if `<workspace>` is not a Git repo, pass `--skip-git-check` / `-SkipGitCheck`. Store briefs/outputs in `<workspace>/.codex-tasks/` (auto-excluded in `.git/info/exclude`).
1. **Frame Direction (Antigravity)**: Clarify ambiguity; define macro goal, architectural invariants, and non-goals—stop before detailed steps.
2. **Detailed Plan (`plan`)**: Fill [plan-task.md](./resources/plan-task.md) -> `<id>-plan-brief.md`, run runner with `plan` mode, read `<id>-plan-summary.md`, and present a human-readable summary. **Wait for user approval** unless the user asked to run end-to-end.
3. **Execute (`execute`)**: Fill [execute-task.md](./resources/execute-task.md) referencing `<id>-plan-summary.md` -> `<id>-exec-brief.md`, run runner with `execute` mode. Verify `STATUS=OK` and `GIT_HEAD_UNCHANGED=true` (halt immediately on `GIT_COMMIT_VIOLATION=true`), note `SESSION_ID`, read `<id>-exec-summary.md`.
4. **Review & Audit (`review`)**: Fill [review-task.md](./resources/review-task.md) -> `<id>-review-brief.md`, run runner with `review` mode (fresh ephemeral session; does not overwrite `execute` `--last`), read `<id>-review-summary.md`.
5. **Rework (if `NEEDS_FIX`)**: For confirmed `CRITICAL`/`HIGH` issues, write `<id>-rework-N-brief.md`, re-run `execute` with `--resume-last` / `-ResumeLast` (or `--session-id` / `-SessionId`), then re-run `review` (max **2 rounds**).
6. **Synthesize (Antigravity)**: Report outcomes, key files, tests, review findings, and remind the user changes remain uncommitted for their `git commit`.

## 4. Runners & Async Invocation

Resolve `<skill-dir>` to the concrete directory containing this file (avoid `$(...)`). Both runners auto-pick the newest `codex` binary (or honor `CODEX_BIN`).

- **macOS / Linux**:
  `bash "<skill-dir>/scripts/run-codex.sh" --mode <plan|execute|review> --work-dir "<ws>" --task-file "<brief>" --summary-file "<summary>"`
- **Windows (PowerShell 5.1 / pwsh 7+)**:
  `powershell -NoProfile -ExecutionPolicy Bypass -File "<skill-dir>\scripts\run-codex.ps1" -Mode <plan|execute|review> -WorkDir "<ws>" -TaskFile "<brief>" -SummaryFile "<summary>"`

Optional flags (Unix / Windows): `--trace-file`/`-TraceFile`, `--sandbox`/`-Sandbox` (`read-only`|`workspace-write`), `--model`/`-Model`, `--reasoning-effort`/`-ReasoningEffort`, `--resume-last`/`-ResumeLast`, `--session-id`/`-SessionId`, `--image`/`-Image`, `--skip-git-check`/`-SkipGitCheck`, `--ephemeral`/`-Ephemeral`, `--persist`/`-Persist`.

**Async Rule**: Codex runs take **30–240s**. Call `run_command` with `WaitMsBeforeAsync: 10000` and `NotificationTimeoutSeconds: 300`. If backgrounded, stop calling tools and wait for completion—never poll.
