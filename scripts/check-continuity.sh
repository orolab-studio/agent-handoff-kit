#!/usr/bin/env bash
# Fail on broken continuity invariants. Warn when a diff changes the repo
# without touching docs/continuity. --strict turns warnings into errors.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

STRICT=0
RANGE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --strict) STRICT=1; shift ;;
    --git-range)
      RANGE="${2:-}"
      shift 2
      ;;
    -h|--help)
      echo "usage: check-continuity.sh [--strict] [--git-range <git-diff-range>]"
      exit 0
      ;;
    *)
      echo "unknown arg: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$RANGE" && "${GITHUB_EVENT_NAME:-}" == "pull_request" && -n "${GITHUB_BASE_REF:-}" ]]; then
  RANGE="origin/${GITHUB_BASE_REF}...HEAD"
fi

errors=0
warnings=0
err() { echo "error: $*"; errors=$((errors + 1)); }
warn() { echo "warning: $*"; warnings=$((warnings + 1)); }

if [[ ! -f templates/adapter-pointer.md ]]; then
  err "missing templates/adapter-pointer.md"
  POINTER=""
else
  POINTER="$(sed -n '1p' templates/adapter-pointer.md)"
fi

POINTERS=(
  CLAUDE.md
  GEMINI.md
  .goosehints
  .cursor/rules/continuity.mdc
  .clinerules/continuity.md
  .roo/rules/continuity.md
  .continue/rules/continuity.md
  .kiro/steering/continuity.md
  .grok/rules/continuity.md
  .augment/rules/continuity.md
  .trae/rules/continuity.md
)

for file in "${POINTERS[@]}"; do
  if [[ ! -f "$file" ]]; then
    err "missing pointer $file"
    continue
  fi
  if [[ -n "$POINTER" ]] && ! grep -F -q "$POINTER" "$file"; then
    err "pointer text drifted in $file"
  fi
done

if [[ -f CLAUDE.md ]] && ! grep -F -q '@AGENTS.md' CLAUDE.md; then
  err "CLAUDE.md does not import @AGENTS.md"
fi
if [[ -f GEMINI.md ]] && ! grep -F -q '@./AGENTS.md' GEMINI.md; then
  err "GEMINI.md does not import @./AGENTS.md"
fi

# Split so this script does not itself contain the sentinel token.
sentinel="continuity-protocol-""canonical"
if command -v grep >/dev/null 2>&1; then
  while IFS= read -r file; do
    [[ -z "$file" || "$file" == "./AGENTS.md" || "$file" == "AGENTS.md" ]] && continue
    err "protocol sentinel leaked into ${file#./}"
  done < <(grep -rIl --exclude-dir=.git "$sentinel" . || true)
fi

check_link() {
  local path="$1"
  local expect="$2"
  if [[ ! -L "$path" ]]; then
    err "$path is not a symlink"
    return
  fi
  local got
  got="$(readlink "$path")"
  if [[ "$got" != "$expect" ]]; then
    err "$path -> $got (expected $expect)"
  fi
  if [[ ! -e "$path" ]]; then
    err "$path is a broken symlink"
  fi
}

check_link .windsurfrules AGENTS.md
check_link .github/copilot-instructions.md ../AGENTS.md
check_link .junie/AGENTS.md ../AGENTS.md
check_link .amazonq/rules/continuity.md ../../AGENTS.md
check_link .claude/skills/continue ../../.agents/skills/continue
check_link .claude/skills/handoff ../../.agents/skills/handoff
check_link .claude/skills/plan ../../.agents/skills/plan
check_link .claude/skills/bootstrap ../../.agents/skills/bootstrap

for skill in continue handoff plan bootstrap; do
  if [[ ! -f ".agents/skills/$skill/SKILL.md" ]]; then
    err "missing .agents/skills/$skill/SKILL.md"
  fi
  if [[ -L ".claude/skills/$skill" && ! -f ".claude/skills/$skill/SKILL.md" ]]; then
    err ".claude/skills/$skill does not resolve to a SKILL.md"
  fi
done

for file in \
  docs/continuity/VISION.md \
  docs/continuity/STATUS.md \
  docs/continuity/BACKLOG.md \
  docs/continuity/DECISIONS.md \
  docs/continuity/HANDOFF.md \
  docs/continuity/NOW.md
do
  [[ -f "$file" ]] || err "missing $file"
done

field() {
  local file="$1"
  local key="$2"
  sed -n "s/^- ${key}: //p" "$file" | head -n 1
}

if [[ -f docs/continuity/BACKLOG.md && -f docs/continuity/NOW.md && -f docs/continuity/STATUS.md ]]; then
  if ! next="$(python3 scripts/select_next.py docs/continuity/BACKLOG.md)"; then
    err "could not select a next task"
    next=""
  fi
  now_task="$(field docs/continuity/NOW.md task)"
  active="$(field docs/continuity/STATUS.md active_task)"
  if [[ -z "$now_task" ]]; then
    err "NOW.md has no task field"
  elif [[ -n "$next" && "$now_task" != "$next" ]]; then
    err "NOW.md task is ${now_task}, selection rule picks ${next}"
  fi
  if [[ -z "$active" ]]; then
    err "STATUS.md has no active_task"
  elif [[ -n "$now_task" && "$active" != "$now_task" ]]; then
    err "STATUS.md active_task is ${active}, NOW.md task is ${now_task}"
  fi
  for key in updated phase health next_action; do
    if [[ -z "$(field docs/continuity/STATUS.md "$key")" ]]; then
      err "STATUS.md missing ${key}"
    fi
  done
fi

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  names=""
  if [[ -n "$RANGE" ]]; then
    if ! names="$(git diff --name-only "$RANGE" 2>/dev/null)"; then
      warn "could not diff $RANGE"
      names=""
    fi
  else
    names="$(git diff --name-only HEAD 2>/dev/null || true)"
  fi
  state_changed=0
  work_changed=0
  while IFS= read -r name; do
    [[ -z "$name" ]] && continue
    case "$name" in
      docs/continuity/*) state_changed=1 ;;
      *) work_changed=1 ;;
    esac
  done <<< "$names"
  if [[ "$work_changed" -eq 1 && "$state_changed" -eq 0 ]]; then
    warn "diff changes files outside docs/continuity/ without updating continuity state"
  fi
fi

if [[ "$warnings" -gt 0 ]]; then
  echo "warnings: $warnings"
  if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then
    echo "::warning::continuity check reported ${warnings} warning(s)"
  fi
fi

if [[ "$errors" -gt 0 ]]; then
  echo "errors: $errors"
  exit 1
fi

if [[ "$STRICT" -eq 1 && "$warnings" -gt 0 ]]; then
  echo "strict mode treats warnings as errors"
  exit 1
fi

echo "continuity check ok"
