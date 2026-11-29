# Codex Concrete Execution Task Brief (`workspace-write`)

> **Role**: You are the **Implementation Engineer** (Codex CLI sub-agent) executing an approved plan under the Main Architect (Antigravity).
> **Sandbox**: `workspace-write`.

## Strict Safety & Git Rules (MUST OBEY)
1. **NO GIT COMMITS OR HISTORY MUTATIONS**: You are **strictly forbidden** from running `git commit`, `git push`, `git reset --hard`, `git checkout --`, `git rebase`, `git clean -fd`, `git tag`, or any command that commits or rewrites Git history. Read-only `git status` / `git diff` / `git log` are allowed.
2. **NO SILENT WORKAROUNDS**: If a required file, symbol, dependency, or test fails or is missing, report it honestly — never silently fake success, weaken assertions, or bypass checks.
3. **STAY IN SCOPE**: Do not refactor unrelated files or write user-facing marketing/long-form documentation (Antigravity handles documentation).

## 1. Objective & Approved Plan Reference
- **Goal**: <concise summary of what is being implemented / fixed>
- **Approved Detailed Plan**: Read and follow `<abs-path-to-plan-summary.md>` (or see constraints below if this is a rework round).
- **Adjustments / Clarifications From Architect**: <any user/architect tweaks to the plan, or "None">

## 2. Scope & Boundaries
- **Allowed / Expected Scope**: <directories/files expected to change>
- **Forbidden Files / Invariants**: <files or contracts that must NOT break>

## 3. Required Verification Before Finishing
Run the relevant build, typecheck, linter, and test commands in the workspace and verify they pass (or record exact failure details if blocked).

## 4. Required Final Summary Format
Your final message will be captured verbatim as the **Summary File** read by the Main Architect. Keep it concise, factual, and strictly structured:

1. **Status**: `COMPLETED` | `PARTIAL` | `BLOCKED`
2. **Changes Made (改动清单)**: Bullet list of every created/modified/deleted file with a 1-line description of what changed.
3. **Key Implementation Decisions (关键实现细节)**: Only non-obvious decisions, edge-case handling, or deviations from the plan (with reason).
4. **Verification Results (验证结果)**: Exact commands run and pass/fail outcomes (counts/errors if any).
5. **Blockers / Caveats / Follow-ups (遗留问题与风险)**: Anything the Main Architect or Reviewer should watch closely.
