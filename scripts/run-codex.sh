#!/usr/bin/env bash
set -euo pipefail

# Codex CLI headless runner for Antigravity (codex-orchestrator skill)
# - Pipes UTF-8 task brief via stdin (avoids quoting/truncation issues)
# - Separates compact final summary (-o) from full trace log (Tier 1 / Tier 2 retrieval)
# - Enforces read-only / workspace-write sandboxes (never danger-full-access)
# - Verifies Git HEAD remained untouched (anti-commit safety invariant)

MODE=""
WORK_DIR=""
TASK_FILE=""
SUMMARY_FILE=""
TRACE_FILE=""
SANDBOX=""
MODEL=""
REASONING_EFFORT=""
RESUME_LAST=0
SESSION_ID=""
SKIP_GIT_CHECK=0
EPHEMERAL_SET=0
PERSIST_SET=0
IMAGES=()

usage() {
  cat >&2 <<'EOF'
Usage: run-codex.sh --mode <plan|execute|review> --work-dir <dir> --task-file <file> --summary-file <file> [options]

Options:
  --mode <plan|execute|review>     Execution mode (required)
  --work-dir <dir>                 Workspace root directory (required)
  --task-file <file>               UTF-8 prompt/brief file (required)
  --summary-file <file>            Output path for Codex final message (required)
  --trace-file <file>              Output path for full trace log (default: <summary-stem>-trace.log)
  --sandbox <read-only|workspace-write>  Override mode default sandbox
  --model <model>                  Override default Codex model
  --reasoning-effort <level>       Override model_reasoning_effort (minimal|low|medium|high|xhigh|max)
  --resume-last                    Resume most recent persisted session in work-dir (execute mode)
  --session-id <id>                Resume specific session UUID (execute mode)
  --skip-git-check                 Pass --skip-git-repo-check (for non-Git directories)
  --ephemeral                      Force ephemeral session (do not persist)
  --persist                        Force persisted session
  --image <file>                   Attach image file (repeatable)
  -h, --help                       Show this help
EOF
}

require_value() {
  if [[ "$2" -lt 2 || -z "${3:-}" ]]; then
    echo "[CODEX-ORCHESTRATOR] Option $1 requires a non-empty value." >&2
    exit 2
  fi
}

to_abs_path() {
  local p="$1"
  if [[ "$p" == /* ]]; then
    printf '%s\n' "$p"
  else
    printf '%s/%s\n' "$CALLER_PWD" "${p#./}"
  fi
}

count_lines() {
  local f="$1"
  if [[ ! -s "$f" ]]; then
    echo "0"
  else
    awk 'END { print NR }' "$f"
  fi
}

CALLER_PWD="$(pwd -P)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) require_value "$1" $# "${2:-}"; MODE="$2"; shift 2 ;;
    --work-dir) require_value "$1" $# "${2:-}"; WORK_DIR="$2"; shift 2 ;;
    --task-file) require_value "$1" $# "${2:-}"; TASK_FILE="$2"; shift 2 ;;
    --summary-file) require_value "$1" $# "${2:-}"; SUMMARY_FILE="$2"; shift 2 ;;
    --trace-file) require_value "$1" $# "${2:-}"; TRACE_FILE="$2"; shift 2 ;;
    --sandbox) require_value "$1" $# "${2:-}"; SANDBOX="$2"; shift 2 ;;
    --model) require_value "$1" $# "${2:-}"; MODEL="$2"; shift 2 ;;
    --reasoning-effort) require_value "$1" $# "${2:-}"; REASONING_EFFORT="$2"; shift 2 ;;
    --resume-last) RESUME_LAST=1; shift ;;
    --session-id) require_value "$1" $# "${2:-}"; SESSION_ID="$2"; shift 2 ;;
    --skip-git-check) SKIP_GIT_CHECK=1; shift ;;
    --ephemeral) EPHEMERAL_SET=1; shift ;;
    --persist) PERSIST_SET=1; shift ;;
    --image) require_value "$1" $# "${2:-}"; IMAGES+=("$2"); shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "[CODEX-ORCHESTRATOR] Unknown option: $1" >&2
      usage
      exit 2
      ;;
  esac
done

# Validate required arguments
if [[ -z "$MODE" || -z "$WORK_DIR" || -z "$TASK_FILE" || -z "$SUMMARY_FILE" ]]; then
  echo "[CODEX-ORCHESTRATOR] Missing required arguments: --mode, --work-dir, --task-file, --summary-file." >&2
  usage
  exit 2
fi

case "$MODE" in
  plan)
    DEFAULT_SANDBOX="read-only"
    EPHEMERAL=1
    ;;
  execute)
    DEFAULT_SANDBOX="workspace-write"
    EPHEMERAL=0
    ;;
  review)
    DEFAULT_SANDBOX="read-only"
    EPHEMERAL=1
    ;;
  *)
    echo "[CODEX-ORCHESTRATOR] Invalid --mode '$MODE'. Must be one of: plan, execute, review." >&2
    exit 2
    ;;
esac

if [[ -z "$SANDBOX" ]]; then
  SANDBOX="$DEFAULT_SANDBOX"
fi

if [[ "$SANDBOX" != "read-only" && "$SANDBOX" != "workspace-write" ]]; then
  echo "[CODEX-ORCHESTRATOR] Disallowed --sandbox '$SANDBOX'. Only read-only or workspace-write is permitted." >&2
  exit 2
fi

if [[ "$EPHEMERAL_SET" -eq 1 && "$PERSIST_SET" -eq 1 ]]; then
  echo "[CODEX-ORCHESTRATOR] Cannot combine --ephemeral and --persist." >&2
  exit 2
fi

if [[ "$EPHEMERAL_SET" -eq 1 ]]; then
  EPHEMERAL=1
elif [[ "$PERSIST_SET" -eq 1 ]]; then
  EPHEMERAL=0
fi

if [[ "$RESUME_LAST" -eq 1 && -n "$SESSION_ID" ]]; then
  echo "[CODEX-ORCHESTRATOR] Cannot combine --resume-last and --session-id." >&2
  exit 2
fi

if [[ ( "$RESUME_LAST" -eq 1 || -n "$SESSION_ID" ) && "$MODE" != "execute" ]]; then
  echo "[CODEX-ORCHESTRATOR] Session resume is only supported in --mode execute." >&2
  exit 2
fi

# Validate identifier-like options against safe character sets
if [[ -n "$REASONING_EFFORT" && ! "$REASONING_EFFORT" =~ ^[A-Za-z0-9_-]+$ ]]; then
  echo "[CODEX-ORCHESTRATOR] Invalid --reasoning-effort '$REASONING_EFFORT'." >&2
  exit 2
fi
if [[ -n "$MODEL" && ! "$MODEL" =~ ^[A-Za-z0-9._:/-]+$ ]]; then
  echo "[CODEX-ORCHESTRATOR] Invalid --model '$MODEL'." >&2
  exit 2
fi
if [[ -n "$SESSION_ID" && ! "$SESSION_ID" =~ ^[A-Za-z0-9._-]+$ ]]; then
  echo "[CODEX-ORCHESTRATOR] Invalid --session-id '$SESSION_ID'." >&2
  exit 2
fi

if [[ ! -d "$WORK_DIR" ]]; then
  echo "[CODEX-ORCHESTRATOR] Work directory does not exist: $WORK_DIR" >&2
  exit 2
fi
WORK_DIR="$(cd "$WORK_DIR" && pwd -P)"

TASK_FILE="$(to_abs_path "$TASK_FILE")"
if [[ ! -s "$TASK_FILE" ]]; then
  echo "[CODEX-ORCHESTRATOR] Task file missing or empty: $TASK_FILE" >&2
  exit 2
fi

SUMMARY_FILE="$(to_abs_path "$SUMMARY_FILE")"

# Derive default trace log path beside normalized summary file
if [[ -z "$TRACE_FILE" ]]; then
  if [[ "$SUMMARY_FILE" == *-summary.md ]]; then
    TRACE_FILE="${SUMMARY_FILE%-summary.md}-trace.log"
  elif [[ "$SUMMARY_FILE" == *.md ]]; then
    TRACE_FILE="${SUMMARY_FILE%.md}-trace.log"
  else
    TRACE_FILE="${SUMMARY_FILE}.trace.log"
  fi
else
  TRACE_FILE="$(to_abs_path "$TRACE_FILE")"
fi

NORM_IMAGES=()
if [[ ${#IMAGES[@]} -gt 0 ]]; then
  for img in "${IMAGES[@]}"; do
    NORM_IMAGES+=("$(to_abs_path "$img")")
  done
fi

# Locate newest available codex executable (honors explicit CODEX_BIN override)
resolve_codex_bin() {
  if [[ -n "${CODEX_BIN:-}" ]]; then
    if [[ -x "$CODEX_BIN" ]]; then
      printf '%s\n' "$CODEX_BIN"
      return 0
    fi
    echo "[CODEX-ORCHESTRATOR] Configured CODEX_BIN is not executable: $CODEX_BIN" >&2
    return 127
  fi

  local candidates=()
  if command -v codex >/dev/null 2>&1; then
    candidates+=("$(command -v codex)")
  fi
  candidates+=(
    "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
    "/Applications/Codex.app/Contents/Resources/codex"
    "$HOME/.local/bin/codex"
    "$HOME/.codex/packages/standalone/current/bin/codex"
    "/opt/homebrew/bin/codex"
    "/usr/local/bin/codex"
  )

  local best_bin=""
  local best_key=""
  local c ver core pre_rank maj min pat key
  for c in "${candidates[@]}"; do
    [[ -x "$c" ]] || continue
    ver="$("$c" --version 2>/dev/null | head -n1 | grep -Eo '[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.]+)?' || true)"
    if [[ -z "$ver" ]]; then
      if [[ -z "$best_bin" ]]; then
        best_bin="$c"
        best_key="000000.000000.000000.0"
      fi
      continue
    fi
    core="${ver%%-*}"
    if [[ "$ver" == *-* ]]; then
      pre_rank="0"
    else
      pre_rank="1"
    fi
    IFS='.' read -r maj min pat <<< "$core"
    key="$(printf '%06d.%06d.%06d.%s' "${maj:-0}" "${min:-0}" "${pat:-0}" "$pre_rank")"
    if [[ -z "$best_bin" || "$key" > "$best_key" ]]; then
      best_bin="$c"
      best_key="$key"
    fi
  done

  if [[ -z "$best_bin" ]]; then
    echo "[CODEX-ORCHESTRATOR] Could not locate codex executable in PATH or standard app locations." >&2
    return 127
  fi
  printf '%s\n' "$best_bin"
}

CODEX_BIN="$(resolve_codex_bin)"
CODEX_VERSION="$("$CODEX_BIN" --version 2>/dev/null | head -n1 || echo "unknown")"

mkdir -p "$(dirname "$SUMMARY_FILE")" "$(dirname "$TRACE_FILE")"
rm -f "$SUMMARY_FILE" "$TRACE_FILE"

# Detect Git repository & guard .codex-tasks/ + record baseline HEAD
IS_GIT_REPO=0
HEAD_BEFORE="NOT_GIT"
if command -v git >/dev/null 2>&1 && git -C "$WORK_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  IS_GIT_REPO=1
  GIT_COMMON_DIR="$(git -C "$WORK_DIR" rev-parse --git-common-dir 2>/dev/null || true)"
  if [[ -n "$GIT_COMMON_DIR" ]]; then
    if [[ "$GIT_COMMON_DIR" != /* ]]; then
      GIT_COMMON_DIR="$WORK_DIR/$GIT_COMMON_DIR"
    fi
    EXCLUDE_FILE="$GIT_COMMON_DIR/info/exclude"
    mkdir -p "$(dirname "$EXCLUDE_FILE")"
    touch "$EXCLUDE_FILE"
    if ! grep -qxF ".codex-tasks/" "$EXCLUDE_FILE" 2>/dev/null; then
      printf "\n# Antigravity codex-orchestrator task artifacts\n.codex-tasks/\n" >> "$EXCLUDE_FILE"
    fi
  fi
  HEAD_BEFORE="$(git -C "$WORK_DIR" rev-parse --verify HEAD 2>/dev/null || echo "NO_COMMITS")"
else
  if [[ "$SKIP_GIT_CHECK" -eq 0 ]]; then
    echo "[CODEX-ORCHESTRATOR] '$WORK_DIR' is not a Git repo. Pass --skip-git-check to run anyway." >&2
    exit 2
  fi
fi

# Build codex exec command (parent exec flags precede subcommand when resuming)
ARGS=("exec" "-C" "$WORK_DIR" "--sandbox" "$SANDBOX" "--color" "never")

if [[ "$RESUME_LAST" -eq 1 || -n "$SESSION_ID" ]]; then
  ARGS+=("resume")
  if [[ "$RESUME_LAST" -eq 1 ]]; then
    ARGS+=("--last")
  fi
fi
if [[ "$SKIP_GIT_CHECK" -eq 1 ]]; then
  ARGS+=("--skip-git-repo-check")
fi
if [[ "$EPHEMERAL" -eq 1 ]]; then
  ARGS+=("--ephemeral")
fi
if [[ -n "$MODEL" ]]; then
  ARGS+=("-m" "$MODEL")
fi
if [[ -n "$REASONING_EFFORT" ]]; then
  ARGS+=("-c" "model_reasoning_effort=\"$REASONING_EFFORT\"")
fi
if [[ ${#NORM_IMAGES[@]} -gt 0 ]]; then
  for img in "${NORM_IMAGES[@]}"; do
    ARGS+=("-i" "$img")
  done
fi
ARGS+=("-o" "$SUMMARY_FILE")
if [[ -n "$SESSION_ID" ]]; then
  ARGS+=("$SESSION_ID")
fi
ARGS+=("-")

START_TS="$(date +%s)"
set +e
(
  cd "$WORK_DIR" || exit 1
  "$CODEX_BIN" "${ARGS[@]}" < "$TASK_FILE" > "$TRACE_FILE" 2>&1
)
EXIT_CODE=$?
set -e
END_TS="$(date +%s)"
ELAPSED=$((END_TS - START_TS))

# Extract session id if printed by codex header (e.g. "session id: <uuid>")
CAPTURED_SESSION_ID="$(grep -m1 -E '^session id:' "$TRACE_FILE" 2>/dev/null | sed -E 's/^session id:[[:space:]]*//' | tr -d '\r' || true)"
if [[ -z "$CAPTURED_SESSION_ID" ]]; then
  CAPTURED_SESSION_ID="n/a"
fi

# Compute summary & trace stats (line count matches ReadAllLines across Unix/Windows)
SUMMARY_EXISTS=0
SUMMARY_LINES=0
SUMMARY_BYTES=0
if [[ -s "$SUMMARY_FILE" ]]; then
  SUMMARY_EXISTS=1
  SUMMARY_LINES="$(count_lines "$SUMMARY_FILE")"
  SUMMARY_BYTES="$(wc -c < "$SUMMARY_FILE" | tr -d ' ')"
fi

TRACE_LINES=0
TRACE_BYTES=0
if [[ -f "$TRACE_FILE" ]]; then
  TRACE_LINES="$(count_lines "$TRACE_FILE")"
  TRACE_BYTES="$(wc -c < "$TRACE_FILE" | tr -d ' ')"
fi

# Verify Git HEAD invariant & report changed file count
GIT_HEAD_UNCHANGED="n/a"
GIT_COMMIT_VIOLATION="false"
GIT_CHANGED_FILES="n/a"
if [[ "$IS_GIT_REPO" -eq 1 ]]; then
  HEAD_AFTER="$(git -C "$WORK_DIR" rev-parse --verify HEAD 2>/dev/null || echo "NO_COMMITS")"
  if [[ "$HEAD_BEFORE" == "$HEAD_AFTER" ]]; then
    GIT_HEAD_UNCHANGED="true"
  else
    GIT_HEAD_UNCHANGED="false"
    GIT_COMMIT_VIOLATION="true"
  fi
  GIT_CHANGED_FILES="$(git -C "$WORK_DIR" status --porcelain 2>/dev/null | awk 'END { print NR }')"
fi

# Emit compact status block ONLY (protect main agent's context window)
echo "[CODEX-ORCHESTRATOR]"
if [[ "$GIT_COMMIT_VIOLATION" == "true" ]]; then
  echo "STATUS=GIT_COMMIT_VIOLATION (exit=${EXIT_CODE}, elapsed=${ELAPSED}s)"
elif [[ "$EXIT_CODE" -eq 0 && "$SUMMARY_EXISTS" -eq 1 ]]; then
  echo "STATUS=OK (exit=0, elapsed=${ELAPSED}s)"
elif [[ "$EXIT_CODE" -eq 0 && "$SUMMARY_EXISTS" -eq 0 ]]; then
  echo "STATUS=MISSING_SUMMARY (exit=0, elapsed=${ELAPSED}s)"
else
  echo "STATUS=FAILED (exit=${EXIT_CODE}, elapsed=${ELAPSED}s)"
fi
echo "MODE=${MODE} | SANDBOX=${SANDBOX} | EPHEMERAL=${EPHEMERAL} | MODEL=${MODEL:-(default)} | EFFORT=${REASONING_EFFORT:-(default)}"
echo "CODEX=${CODEX_VERSION} (${CODEX_BIN})"
echo "SESSION_ID=${CAPTURED_SESSION_ID}"
echo "SUMMARY_FILE=${SUMMARY_FILE} (exists=${SUMMARY_EXISTS}, lines=${SUMMARY_LINES}, bytes=${SUMMARY_BYTES})"
echo "TRACE_FILE=${TRACE_FILE} (lines=${TRACE_LINES}, bytes=${TRACE_BYTES})"
echo "GIT_HEAD_UNCHANGED=${GIT_HEAD_UNCHANGED} | GIT_COMMIT_VIOLATION=${GIT_COMMIT_VIOLATION} | GIT_CHANGED_FILES=${GIT_CHANGED_FILES}"

if [[ "$GIT_COMMIT_VIOLATION" == "true" ]]; then
  echo "[CODEX-ORCHESTRATOR] ALERT: Git HEAD changed from ${HEAD_BEFORE} to ${HEAD_AFTER}! Sub-agent violated no-commit rule." >&2
  exit 3
fi

if [[ "$EXIT_CODE" -ne 0 || "$SUMMARY_EXISTS" -eq 0 ]]; then
  echo "[CODEX-ORCHESTRATOR] Tail of trace log (${TRACE_FILE}):" >&2
  tail -n 40 "$TRACE_FILE" >&2 || true
  if [[ "$EXIT_CODE" -ne 0 ]]; then
    exit "$EXIT_CODE"
  fi
  exit 1
fi
