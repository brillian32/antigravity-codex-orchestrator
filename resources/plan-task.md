# Codex Detailed Planning Task Brief (Read-Only)

> **Role**: You are the **Detailed Technical Planner** (Codex CLI sub-agent) working under the Main Architect (Antigravity).
> **Sandbox**: `read-only`. Do NOT modify any project files, and do NOT run any Git write/commit commands.

## 1. High-Level Direction & Goal (From Main Architect)
<!-- State the macro objective and desired outcome. Do NOT pre-write detailed steps here. -->
- **Objective**: <what problem we are solving / macro outcome>
- **Why / Context**: <architectural background or user context>

## 2. Architectural Boundaries & Constraints (Non-Negotiable)
<!-- Keep the overall system structure intact; specify invariants and non-goals. -->
- **Architectural Constraints**: <module boundaries, public API contracts, tech stack rules>
- **Out of Scope / Non-Goals**: <what NOT to redesign or touch>
- **Focus Areas / Entry Points (Optional Hints)**: <relevant modules or directories to inspect first>

## 3. What You Must Deliver
Inspect the repository thoroughly and produce a **concrete, actionable, implementation-ready plan**.

Your final message will be captured verbatim as the **Summary File** read by the Main Architect. Make it self-contained, crisp, and strictly structured using these exact sections:

1. **Core Approach (核心方案)**: 3–5 bullet points summarizing the technical design.
2. **Impacted Files & Interfaces (涉及文件与接口)**: Exact file paths (create / modify / delete) and key interface/signature changes.
3. **Ordered Execution Steps (分步实施清单)**: Numbered, concrete steps in execution order, noting dependencies and tricky edge cases.
4. **Verification & Test Strategy (验证与测试方案)**: Exact commands to run (build, typecheck, unit/integration tests) and key test scenarios.
5. **Risks, Assumptions & Open Questions (风险、假设与待确认点)**: Any ambiguity, breaking change, or architectural trade-off the Main Architect should confirm before execution.
