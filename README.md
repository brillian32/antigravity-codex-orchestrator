# antigravity-codex-orchestrator

[![CI](https://github.com/brillian32/antigravity-codex-orchestrator/actions/workflows/ci.yml/badge.svg)](https://github.com/brillian32/antigravity-codex-orchestrator/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-22c55e.svg)](./LICENSE)
[![Agent Skills](https://img.shields.io/badge/Agent%20Skills-SKILL.md-3b82f6.svg)](https://agentskills.io)
[![Platform](https://img.shields.io/badge/Platform-macOS%20%7C%20Linux-64748b.svg)](#prerequisites--前置要求)

[简体中文](#简体中文) · [English](#english)

> **Antigravity-only global multi-agent Skill**: Keep **Google Antigravity** (Gemini 4 Neon / Carbon) as your chief architect, high-level guide, explainer, and prose writer, while delegating **detailed engineering planning, concrete code execution, and independent code/security review** to your local **OpenAI Codex CLI (`codex exec`)** — with two-tier context retrieval and strict anti-commit Git guardrails.

---

<a id="简体中文"></a>
## 简体中文

### 为什么做这个 Skill？

不同模型擅长软件工程的不同阶段：
* **Google Antigravity（Gemini 4 Neon / Carbon 等）** 擅长宏观架构设计、代码框架解读、与人沟通以及高质量中文/英文技术文案。
* **OpenAI Codex CLI** 擅长深挖代码库细节、拆解复杂任务实施计划、在沙盒中稳健编码，以及独立做代码 Review 与安全漏洞检查；但直接阅读其原始终端输出往往“AI 味”较重、信息冗长。

`antigravity-codex-orchestrator` 通过 **零中间件纯 Skill + 轻量 Bash 调度脚本**，在 Antigravity 内建立清晰的主从协作边界：

| 角色 | 承载者 | 核心职责 | 硬红线（禁止） |
| :--- | :--- | :--- | :--- |
| **主干模型（主）** | Antigravity 当前模型 | 顶层框架设计与结构维护、宏观方向指引、答疑与代码解读、**所有文档/文案撰写**、消化子代理结论并转述为人话 | 禁止列细粒度施工计划；禁止亲自改具体业务代码；禁止把 Codex 原始输出原样甩给用户 |
| **子代理（子）** | 本地 OpenAI Codex CLI (`codex exec`) | 1. 复杂/具体任务详细规划（`read-only`）<br>2. 复杂/具体代码施工与测试验证（`workspace-write`）<br>3. 最终独立 Code Review 与安全漏洞审计（新 `ephemeral` `read-only` 会话） | **严禁执行 `git commit` / `git push` / `git reset --hard` 等任何提交或改写 Git 历史的操作**；不负责面向用户的文案撰写 |

### 核心特性

1. **两级渐进式结果回收（不撑爆主干上下文）**：
   ```text
   Antigravity (主干) ── 高层方向单 (stdin) ──▶ run-codex.sh ──▶ codex exec
                                                     │
                                       ┌─────────────┴─────────────┐
                                       ▼                           ▼
                             *-summary.md (-o)              *-trace.log (静默落盘)
                            [第 1 级：默认只读此文件]       [第 2 级：仅在总结难懂时定向查片段]
                                       │
                                       ▼
                      Antigravity 消化理解后，用自然易读的语言汇报给用户
   ```
2. **独立审查不污染返工会话**：`plan` 与 `review` 默认启用 `--ephemeral`（不落盘会话），`execute` 默认持久化会话；审查发现严重缺陷时，主干可直接通过 `--resume-last` 或 `--session-id` 无缝续接原施工会话精准返工（上限 2 轮）。
3. **Git 禁提交双保险**：任务模板内置硬禁令 + `run-codex.sh` 在执行前后校验 `git rev-parse HEAD`，一旦发生未授权提交立即报 `GIT_COMMIT_VIOLATION` 并以非零码退出。
4. **零仓库污染**：任务单与日志默认存放在 `.codex-tasks/`，脚本自动将其写入本地 `.git/info/exclude`（支持 Git Worktree），不污染 `git status`，也不改动项目受追踪的 `.gitignore`。
5. **自动优选本机最新 Codex 二进制**：自动比较 `PATH` 与 macOS 客户端内置路径（如 `ChatGPT.app` 内置的 Codex CLI）的版本号，优先调用更高版本；也支持 `CODEX_BIN` 环境变量手动指定。

### 快速安装（推荐全局安装，所有 Antigravity 项目通用）

#### 前置要求
* Google Antigravity（IDE / 2.0 App / `agy` CLI）
* 本地已安装并登录 OpenAI Codex CLI（`codex login`，建议保持最新版本：`codex update`）
* macOS 或 Linux（兼容 macOS 自带 Bash 3.2+）

#### 方式一：全局安装（推荐）
```bash
mkdir -p ~/.gemini/config/skills
git clone https://github.com/brillian32/antigravity-codex-orchestrator.git ~/.gemini/config/skills/codex-orchestrator
chmod +x ~/.gemini/config/skills/codex-orchestrator/scripts/run-codex.sh
```

#### 方式二：仅对单个项目生效
```bash
mkdir -p .agents/skills
git clone https://github.com/brillian32/antigravity-codex-orchestrator.git .agents/skills/codex-orchestrator
chmod +x .agents/skills/codex-orchestrator/scripts/run-codex.sh
```

安装完成后重启或新开一个 Antigravity 对话即可自动识别 `codex-orchestrator`。

#### 后续更新
```bash
git -C ~/.gemini/config/skills/codex-orchestrator pull
```

### 使用示例
* **大方向 + Codex 详规 + 确认后施工**：
  > “我想重构这个服务的鉴权层，大方向是把 token 校验和业务 Handler 解耦。你先定好架构边界，让 Codex 出详细实施计划给我看。”
* **复杂任务端到端闭环**：
  > “用 `codex-orchestrator` 规划并实现这个并发调度需求，改完让 Codex 独立做一轮代码 Review 和安全漏洞检查，最后按你的理解整理结论告诉我。”
* **架构解读与文档写作（留在主干模型）**：
  > “帮我解读整个项目的架构设计并重写 README。”

---

<a id="english"></a>
## English

### Overview

`antigravity-codex-orchestrator` is a zero-middleware Agent Skill built exclusively for **Google Antigravity**. It pairs the active Antigravity model (e.g., Gemini 4 Neon / Carbon) with your local **OpenAI Codex CLI (`codex exec`)** under a strict separation of concerns:

* **Antigravity Main Model (Orchestrator)**: High-level architecture & structural stewardship, macro direction & boundaries, Q&A and codebase explanation, **all documentation & copywriting**, and human-friendly synthesis of Codex outputs. **Never writes detailed step-by-step plans, never directly modifies business source code for delegated tasks, and never dumps raw AI-like Codex logs to the user.**
* **Local Codex CLI (Sub-Agent)**:
  1. **Detailed Planning** (`--mode plan`, `read-only` sandbox, `--ephemeral`) — especially for complex tasks.
  2. **Concrete Execution** (`--mode execute`, `workspace-write` sandbox, persisted session) — coding, refactoring, bug fixing, and local test verification.
  3. **Final Code Review & Vulnerability Audit** (`--mode review`, fresh `read-only` `--ephemeral` session) — independent defect & security audit without overwriting the execution session's `--resume-last` pointer.

### Key Safeguards & Mechanics

* **Two-Tier Context Retrieval**: Full Codex stdout/stderr streams silently into `*-trace.log`, while `-o` writes a concise `*-summary.md`. Antigravity reads **only** the compact status header + `*-summary.md` by default, and selectively inspects slices of `*-trace.log` or `git diff` only if the summary is unclear.
* **No-Commit Git Invariant**: Prompt templates strictly forbid `git commit`, `git push`, `git reset --hard`, etc., and `scripts/run-codex.sh` verifies `HEAD` before and after every run.
* **Clean Working Tree**: Task artifacts under `.codex-tasks/` are auto-registered in local `<git-common-dir>/info/exclude` without touching `.gitignore`.
* **Automatic Newest Binary Selection**: Picks the highest version across `PATH` and macOS app bundles (or honors explicit `CODEX_BIN`).

### Repository Structure

```text
codex-orchestrator/
├── SKILL.md                        # Orchestration protocol, role boundaries & retrieval rules
├── scripts/
│   └── run-codex.sh                # Headless Codex CLI wrapper (macOS Bash 3.2+ & Linux)
├── resources/
│   ├── plan-task.md                # Read-only detailed planning template
│   ├── execute-task.md             # Workspace-write execution template (no-commit rules)
│   └── review-task.md              # Fresh ephemeral code review & security audit template
├── .github/                        # CI workflow, issue forms & PR template
├── CONTRIBUTING.md
├── SECURITY.md
├── CHANGELOG.md
└── LICENSE
```

### Runner CLI Reference (`scripts/run-codex.sh`)

| Flag | Required | Description |
| :--- | :---: | :--- |
| `--mode <plan\|execute\|review>` | Yes | Selects default sandbox (`read-only` vs `workspace-write`) and session persistence (`--ephemeral` for `plan`/`review`, persisted for `execute`) |
| `--work-dir <dir>` | Yes | Target repository root directory |
| `--task-file <file>` | Yes | UTF-8 brief file piped to `codex exec` via `stdin` |
| `--summary-file <file>` | Yes | Destination for Codex's final message (`-o`) |
| `--trace-file <file>` | No | Full trace log path (defaults to `<summary-stem>-trace.log`) |
| `--model <model>` | No | Per-run model override (defaults to `~/.codex/config.toml`) |
| `--reasoning-effort <level>` | No | Per-run `model_reasoning_effort` override (`minimal`..`max`) |
| `--resume-last` / `--session-id <uuid>` | No | Resume an `execute` session for targeted rework |
| `--skip-git-check` | No | Allow running outside a Git repository |
| `--image <file>` | No | Attach reference image(s) (repeatable) |

### Contributing & Security

* Contributions are welcome! See [CONTRIBUTING.md](./CONTRIBUTING.md) for guidelines and local test commands.
* For security design details and vulnerability reporting, see [SECURITY.md](./SECURITY.md).
* Release history is tracked in [CHANGELOG.md](./CHANGELOG.md).

### License

MIT — see [LICENSE](./LICENSE).
