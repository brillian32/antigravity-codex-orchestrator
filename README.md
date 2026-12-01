# antigravity-codex-orchestrator

[![CI](https://github.com/brillian32/antigravity-codex-orchestrator/actions/workflows/ci.yml/badge.svg)](https://github.com/brillian32/antigravity-codex-orchestrator/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-22c55e.svg)](./LICENSE)
[![Agent Skills](https://img.shields.io/badge/Agent%20Skills-SKILL.md-3b82f6.svg)](https://agentskills.io)
[![Platform](https://img.shields.io/badge/Platform-macOS%20%7C%20Linux%20%7C%20Windows-64748b.svg)](#前置要求)

[简体中文](#简体中文) · [English](#english)

> **Antigravity-only global multi-agent Skill (macOS · Linux · Windows)**: Keep **Google Antigravity** (Gemini 4 Neon / Carbon) as your chief architect, high-level guide, explainer, and prose writer, while delegating **detailed engineering planning, concrete code execution, and independent code/security review** to your local **OpenAI Codex CLI (`codex exec`)** — with zero middleware, native Bash + PowerShell launchers, two-tier context retrieval, and strict anti-commit Git guardrails.

---

<a id="简体中文"></a>
## 简体中文

### 为什么做这个 Skill？

不同模型擅长软件工程的不同阶段：
* **Google Antigravity（Gemini 4 Neon / Carbon 等）** 擅长宏观架构设计、代码框架解读、与人沟通以及高质量中文/英文技术文案。
* **OpenAI Codex CLI** 擅长深挖代码库细节、拆解复杂任务实施计划、在沙盒中稳健编码，以及独立做代码 Review 与安全漏洞检查；但直接阅读其原始终端输出往往“AI 味”较重、信息冗长。

`antigravity-codex-orchestrator` 通过 **零中间件纯 Skill + 原生跨平台调度脚本（Bash + PowerShell）**，在 **macOS / Linux / Windows** 上建立一致的主从协作边界：

| 角色 | 承载者 | 核心职责 | 硬红线（禁止） |
| :--- | :--- | :--- | :--- |
| **主干模型（主）** | Antigravity 当前模型 | 顶层框架设计与结构维护、宏观方向指引、答疑与代码解读、**所有文档/文案撰写**、消化子代理结论并转述为人话 | 禁止列细粒度施工计划；禁止亲自改具体业务代码；禁止把 Codex 原始输出原样甩给用户 |
| **子代理（子）** | 本地 OpenAI Codex CLI (`codex exec`) | 1. 复杂/具体任务详细规划（`read-only`）<br>2. 复杂/具体代码施工与测试验证（`workspace-write`）<br>3. 最终独立 Code Review 与安全漏洞审计（新 `ephemeral` `read-only` 会话） | **严禁执行 `git commit` / `git push` / `git reset --hard` 等任何提交或改写 Git 历史的操作**；不负责面向用户的文案撰写 |

### 核心特性

1. **原生三端支持（零额外运行时依赖）**：
   * **macOS / Linux**：`scripts/run-codex.sh`（兼容 macOS 自带 Bash 3.2+ 与主流 Linux）。
   * **Windows**：`scripts/run-codex.ps1`（同时兼容系统自带 **Windows PowerShell 5.1** 与 **PowerShell 7+ `pwsh`**，无需 WSL / Python / Node.js，通过 `.NET Process` 无 BOM UTF-8 管道传参，彻底规避 Windows 中文乱码和参数转义坑）。
2. **两级渐进式结果回收（不撑爆主干上下文）**：
   ```text
   Antigravity (主干) ── 高层方向单 (UTF-8 stdin) ──▶ run-codex.sh / .ps1 ──▶ codex exec
                                                             │
                                               ┌─────────────┴─────────────┐
                                               ▼                           ▼
                                     *-summary.md (-o)              *-trace.log (静默落盘)
                                    [第 1 级：默认只读此文件]       [第 2 级：仅在总结难懂时定向查片段]
                                               │
                                               ▼
                              Antigravity 消化理解后，用自然易读的语言汇报给用户
   ```
3. **独立审查不污染返工会话**：`plan` 与 `review` 默认启用 `--ephemeral`（不落盘会话），`execute` 默认持久化会话；审查发现严重缺陷时，主干可直接通过 `--resume-last` / `-ResumeLast`（或指定 Session ID）无缝续接原施工会话精准返工（上限 2 轮）。
4. **Git 禁提交双保险**：任务模板内置硬禁令 + 调度脚本在执行前后校验 `git rev-parse HEAD`，一旦发生未授权提交立即报 `GIT_COMMIT_VIOLATION=true` 并以退出码 `3` 中止。
5. **零仓库污染**：任务单与日志默认存放在 `.codex-tasks/`，脚本自动将其写入本地 `.git/info/exclude`（支持 Git Worktree），不污染 `git status`，也不改动项目受追踪的 `.gitignore`。
6. **自动优选本机最新 Codex 二进制**：自动对比 `PATH` 与标准安装/桌面端路径（含 macOS `ChatGPT.app` 内置 CLI 与 Windows `.exe`/`.cmd`）的版本号，优先选用最新版本；也支持环境变量 `CODEX_BIN` 手动覆盖。

### 快速安装（推荐全局安装，所有 Antigravity 项目通用）

#### 前置要求
* Google Antigravity（IDE / 2.0 App / `agy` CLI）
* 本地已安装并登录 OpenAI Codex CLI（`codex login`，建议保持最新版本：`codex update`）
* **macOS / Linux**（Bash 3.2+）或 **Windows**（内置 Windows PowerShell 5.1 或 PowerShell 7+）

#### 方式一：全局安装（推荐）

**macOS / Linux：**
```bash
mkdir -p ~/.gemini/config/skills
git clone https://github.com/brillian32/antigravity-codex-orchestrator.git ~/.gemini/config/skills/codex-orchestrator
chmod +x ~/.gemini/config/skills/codex-orchestrator/scripts/run-codex.sh
```

**Windows (PowerShell)：**
```powershell
New-Item -ItemType Directory -Path "$HOME\.gemini\config\skills" -Force | Out-Null
git clone https://github.com/brillian32/antigravity-codex-orchestrator.git "$HOME\.gemini\config\skills\codex-orchestrator"
```

#### 方式二：仅对单个项目生效

**macOS / Linux：**
```bash
mkdir -p .agents/skills
git clone https://github.com/brillian32/antigravity-codex-orchestrator.git .agents/skills/codex-orchestrator
chmod +x .agents/skills/codex-orchestrator/scripts/run-codex.sh
```

**Windows (PowerShell)：**
```powershell
New-Item -ItemType Directory -Path ".agents\skills" -Force | Out-Null
git clone https://github.com/brillian32/antigravity-codex-orchestrator.git ".agents\skills\codex-orchestrator"
```

安装完成后重启或新开一个 Antigravity 对话即可自动识别 `codex-orchestrator`。

#### 后续更新
```bash
# macOS / Linux
git -C ~/.gemini/config/skills/codex-orchestrator pull
```
```powershell
# Windows (PowerShell)
git -C "$HOME\.gemini\config\skills\codex-orchestrator" pull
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

`antigravity-codex-orchestrator` is a zero-middleware Agent Skill built exclusively for **Google Antigravity** across **macOS, Linux, and Windows**. It pairs the active Antigravity model (e.g., Gemini 4 Neon / Carbon) with your local **OpenAI Codex CLI (`codex exec`)** under a strict separation of concerns:

* **Antigravity Main Model (Orchestrator)**: High-level architecture & structural stewardship, macro direction & boundaries, Q&A and codebase explanation, **all documentation & copywriting**, and human-friendly synthesis of Codex outputs. **Never writes detailed step-by-step plans, never directly modifies business source code for delegated tasks, and never dumps raw AI-like Codex logs to the user.**
* **Local Codex CLI (Sub-Agent)**:
  1. **Detailed Planning** (`plan` mode, `read-only` sandbox, `--ephemeral`) — especially for complex tasks.
  2. **Concrete Execution** (`execute` mode, `workspace-write` sandbox, persisted session) — coding, refactoring, bug fixing, and local test verification.
  3. **Final Code Review & Vulnerability Audit** (`review` mode, fresh `read-only` `--ephemeral` session) — independent defect & security audit without overwriting the execution session's resume pointer.

### Key Safeguards & Cross-Platform Mechanics

* **Native OS Runners (Zero Extra Runtimes)**:
  * `scripts/run-codex.sh` for **macOS & Linux** (Bash 3.2+ compatible).
  * `scripts/run-codex.ps1` for **Windows** (compatible with both stock **Windows PowerShell 5.1** and **PowerShell 7+ `pwsh`**, using direct `.NET` process streams for BOM-free UTF-8 stdin/stdout and Windows `.exe`/`.cmd` shim support).
* **Two-Tier Context Retrieval**: Full Codex stdout/stderr streams silently into `*-trace.log`, while `-o` writes a concise `*-summary.md`. Antigravity reads **only** the compact status header + `*-summary.md` by default, and selectively inspects slices of `*-trace.log` or `git diff` only if the summary is unclear.
* **No-Commit Git Invariant**: Prompt templates strictly forbid `git commit`, `git push`, `git reset --hard`, etc., and both runners verify `HEAD` before and after every run (`GIT_COMMIT_VIOLATION=true`, exit code `3`).
* **Clean Working Tree**: Task artifacts under `.codex-tasks/` are auto-registered in local `<git-common-dir>/info/exclude` without touching `.gitignore`.
* **Automatic Newest Binary Selection**: Picks the highest version across `PATH` and standard macOS/Linux/Windows install paths (or honors explicit `CODEX_BIN`).

### Repository Structure

```text
codex-orchestrator/
├── SKILL.md                        # Orchestration protocol, role boundaries & cross-OS rules
├── scripts/
│   ├── run-codex.sh                # macOS / Linux headless wrapper (Bash 3.2+)
│   └── run-codex.ps1               # Windows headless wrapper (PowerShell 5.1 & pwsh 7+)
├── resources/
│   ├── plan-task.md                # Read-only detailed planning template
│   ├── execute-task.md             # Workspace-write execution template (no-commit rules)
│   └── review-task.md              # Fresh ephemeral code review & security audit template
├── .github/                        # 3-OS CI workflow (Ubuntu, macOS, Windows), issue/PR templates
├── .gitattributes                  # Enforces LF for .sh and CRLF for .ps1 across platforms
├── CONTRIBUTING.md
├── SECURITY.md
├── CHANGELOG.md
└── LICENSE
```

### Runner CLI Reference

| macOS / Linux (`run-codex.sh`) | Windows (`run-codex.ps1`) | Required | Description |
| :--- | :--- | :---: | :--- |
| `--mode <plan\|execute\|review>` | `-Mode <plan\|execute\|review>` | Yes | Selects default sandbox (`read-only` vs `workspace-write`) and session persistence |
| `--work-dir <dir>` | `-WorkDir <dir>` | Yes | Target repository root directory |
| `--task-file <file>` | `-TaskFile <file>` | Yes | UTF-8 brief file piped to `codex exec` via `stdin` |
| `--summary-file <file>` | `-SummaryFile <file>` | Yes | Destination for Codex's final message (`-o`) |
| `--trace-file <file>` | `-TraceFile <file>` | No | Full trace log path (defaults to `<summary-stem>-trace.log`) |
| `--sandbox <read-only\|workspace-write>` | `-Sandbox <read-only\|workspace-write>` | No | Override mode default sandbox (`danger-full-access` rejected) |
| `--model <model>` | `-Model <model>` | No | Per-run model override (defaults to `~/.codex/config.toml`) |
| `--reasoning-effort <level>` | `-ReasoningEffort <level>` | No | Per-run `model_reasoning_effort` override (`minimal`..`max`) |
| `--resume-last` / `--session-id <uuid>` | `-ResumeLast` / `-SessionId <uuid>` | No | Resume an `execute` session for targeted rework |
| `--skip-git-check` | `-SkipGitCheck` | No | Allow running outside a Git repository |
| `--ephemeral` / `--persist` | `-Ephemeral` / `-Persist` | No | Override default session persistence |
| `--image <file>` (repeatable) | `-Image <file[]>` | No | Attach reference image(s) |

### Contributing & Security

* Contributions are welcome! See [CONTRIBUTING.md](./CONTRIBUTING.md) for cross-platform guidelines and local validation commands.
* For security design details and vulnerability reporting, see [SECURITY.md](./SECURITY.md).
* Release history is tracked in [CHANGELOG.md](./CHANGELOG.md).

### License

MIT — see [LICENSE](./LICENSE).
