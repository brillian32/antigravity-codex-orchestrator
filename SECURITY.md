# Security Policy

## Security Model

`antigravity-codex-orchestrator` delegates commands to your local OpenAI Codex CLI under explicit safety boundaries:

- **Sandbox enforcement**: Both `scripts/run-codex.sh` and `scripts/run-codex.ps1` only allow `read-only` (default for `plan` and `review`) and `workspace-write` (default for `execute`). `danger-full-access` and `--dangerously-bypass-approvals-and-sandbox` are explicitly rejected.
- **No Git commits by sub-agents**: Task briefs forbid Git commits and history mutations (`git commit`, `git push`, `git reset --hard`, `git rebase`, etc.), and the runner compares `git rev-parse HEAD` before and after each run to detect violations.
- **Credential isolation**: This skill never reads, prints, or copies `~/.codex/auth.json` or API keys. Authentication relies solely on your existing `codex login` session.
- **No hardcoded user paths**: Keep personal paths, secrets, and workspace-specific data out of committed templates and configs.

## Reporting a Vulnerability

If you discover a security issue (such as shell/argument injection in `scripts/run-codex.sh` or `scripts/run-codex.ps1`, sandbox bypass, or unsafe path handling):

1. **Do not** open a public issue with exploit details.
2. Report it privately using GitHub's **Security Advisories** ("Report a vulnerability" under the repository's **Security** tab).
3. Include affected files, reproduction steps, and potential impact. We aim to acknowledge reports within 72 hours.
