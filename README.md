# antigravity-codex-orchestrator

专为 **Google Antigravity** 打造的全局多 Agent 协作 Skill：以 Antigravity 当前模型（如 Gemini 4 Neon / Carbon）作为**主干架构师与唯一对外表达窗口**，调度本地 **OpenAI Codex CLI (`codex exec`)** 承担**详细工程规划、具体代码施工、最终 Code Review 与安全漏洞检查**。

> **English summary**: An Antigravity-only global Agent Skill that pairs the active Antigravity model (chief architect, high-level guide, explainer, and writer) with the local OpenAI Codex CLI (detailed planner, sandboxed code executor, and independent code/security reviewer) — featuring two-tier context retrieval and strict anti-commit Git safeguards.

---

## 核心设计原则 / Core Design

### 1. 清晰的主从分工与硬红线

| 角色 | 承载者 | 核心职责 | 硬约束（禁止） |
| :--- | :--- | :--- | :--- |
| **主干模型（主）** | Antigravity 当前模型（Gemini 4 Neon / Carbon 等） | 顶层框架设计、架构维护、宏观方向指引、答疑与框架解读、**所有文档/文案撰写**、汇总消化并向人类汇报 | 禁止列细粒度实施计划；禁止直接写/改具体业务代码；禁止把 Codex 的原始 AI 味输出直接甩给用户 |
| **子代理（子）** | 本地 OpenAI Codex CLI (`codex exec`) | 1. 复杂/具体任务详细规划（`read-only`）<br>2. 复杂/具体代码实现与验证（`workspace-write`）<br>3. 最终独立 Code Review 与漏洞检查（新 `ephemeral` `read-only` 会话） | **严禁执行 `git commit` / `git push` / `git reset --hard` 等任何提交或改写历史操作**；不负责面向用户的文案写作 |

### 2. 两级渐进式结果回收（防上下文污染）

```text
Antigravity (主干) ── 高层方向单 (stdin) ──▶ run-codex.sh ──▶ codex exec
                                                  │
                                    ┌─────────────┴─────────────┐
                                    ▼                           ▼
                          *-summary.md (-o)              *-trace.log (静默落盘)
                         [第 1 级：默认只读此文件]       [第 2 级：仅在读不懂总结时按需查片段]
                                    │
                                    ▼
                   Antigravity 消化理解后，用自然易读的中文呈现给用户
```

* **默认第 1 级**：脚本把 Codex 冗长的终端流静默写入 `*-trace.log`，仅通过 `--output-last-message` 单独导出精简版 `*-summary.md`，终端只回显约 8 行状态头。主干默认**只看最终总结**。
* **按需第 2 级**：只有当主干读取最终总结后发现逻辑模糊、细节缺失或存疑时，才定向读取 `*-trace.log` 局部片段或对应文件的 `git diff` 来增强理解。

### 3. 工程安全护栏

* **独立 Review 不污染返工会话**：`plan` 与 `review` 模式默认启用 `--ephemeral`（不落盘会话），确保 `execute` 后的独立审查不会覆盖 `--resume-last` 指针，发现漏洞时可直接续接原施工会话精准返工（最多 2 轮）。
* **Git 防提交双保险**：任务模板写死禁提交红线 + 脚本执行前后自动核验 `git rev-parse HEAD`，一旦变化立即标红告警并返回非零退出码。
* **不脏项目仓库**：临时任务单与日志写入 `.codex-tasks/`，脚本自动将其追加到当前仓库本地 `.git/info/exclude`，既不出现在 `git status`，也不改动项目 `.gitignore`。
* **自动优选最新 Codex 二进制**：自动对比 `PATH` 与 macOS 客户端内置路径（如 `/Applications/ChatGPT.app/.../codex`）的版本号，始终优先调用最新版本；也可通过环境变量 `CODEX_BIN` 手动指定。

---

## 目录结构 / Repository Structure

```text
codex-orchestrator/
├── SKILL.md                     # 主从协作协议、任务路由表、两级回收与转述规范
├── scripts/
│   └── run-codex.sh             # macOS / Linux 无头调度脚本（Bash 3.2+ 兼容）
├── resources/
│   ├── plan-task.md             # 详细工程规划模板（read-only）
│   ├── execute-task.md          # 具体代码施工模板（workspace-write，禁 git commit）
│   └── review-task.md           # 独立代码审查与漏洞审计模板（fresh ephemeral read-only）
├── README.md
└── LICENSE
```

---

## 安装方式 / Installation

### 前置依赖 / Prerequisites
* **Google Antigravity**（IDE / Desktop App / `agy` CLI）
* **OpenAI Codex CLI**（已安装并完成 `codex login`，建议更新到最新版本：`codex update`）
* **macOS / Linux**（兼容 macOS 自带 Bash 3.2+）

### 安装到 Antigravity 全局 Skill 目录（所有项目通用）

```bash
mkdir -p ~/.gemini/config/skills
git clone https://github.com/brillian32/antigravity-codex-orchestrator.git ~/.gemini/config/skills/codex-orchestrator
chmod +x ~/.gemini/config/skills/codex-orchestrator/scripts/run-codex.sh
```

重启或新开一个 Antigravity 对话即可在任意项目中自动生效。

### 更新 / Update

```bash
git -C ~/.gemini/config/skills/codex-orchestrator pull
```

---

## 日常使用示例 / Usage Examples

* **规划 + 确认 + 施工闭环**：
  > “我想重构这个服务的鉴权层，大方向是把 token 校验和业务 Handler 解耦。你先定好架构边界，让 Codex 出详细实施计划给我看。”
* **复杂任务端到端推进**：
  > “用 codex-orchestrator 规划并实现这个并发调度需求，改完让 Codex 独立做一轮代码 Review 和安全漏洞检查，然后按你的理解整理结论告诉我。”
* **框架解读与文档写作（留在 Antigravity 主干）**：
  > “帮我梳理整个项目的核心架构并更新 README 文档。”

---

## License

MIT — see [LICENSE](./LICENSE).
