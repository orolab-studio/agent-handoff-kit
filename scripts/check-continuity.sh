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

# A target installed with --tool keeps only the adapters it chose, so an adapter
# is checked when any of its files is present. The kit checkout has all of them.
has_claude=0
has_cursor=0
has_codex=0
# CLAUDE.md alone can be the project's own file, so .claude/ marks the adapter.
if [[ -e .claude || -L .claude ]]; then has_claude=1; fi
if [[ -e .cursor || -L .cursor ]]; then has_cursor=1; fi
if [[ -e templates/codex-hooks.json ]]; then has_codex=1; fi

POINTERS=()
if [[ "$has_claude" -eq 1 ]]; then POINTERS+=(CLAUDE.md); fi
if [[ "$has_cursor" -eq 1 ]]; then POINTERS+=(.cursor/rules/continuity.mdc); fi

for file in ${POINTERS[@]+"${POINTERS[@]}"}; do
  if [[ ! -f "$file" ]]; then
    err "missing pointer $file"
    continue
  fi
  if [[ -n "$POINTER" ]] && ! grep -F -q "$POINTER" "$file"; then
    err "pointer text drifted in $file"
  fi
done

if [[ "$has_claude" -eq 1 && -f CLAUDE.md ]] && ! grep -F -q '@AGENTS.md' CLAUDE.md; then
  err "CLAUDE.md does not import @AGENTS.md"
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

for removed in \
  GEMINI.md \
  .windsurfrules \
  .goosehints \
  .aider.conf.yml \
  .github/copilot-instructions.md \
  .github/prompts \
  .clinerules \
  .roo \
  .continue \
  .kiro \
  .grok \
  .augment \
  .trae \
  .junie \
  .amazonq \
  .codex
do
  if [[ -e "$removed" || -L "$removed" ]]; then
    err "removed adapter still present: $removed"
  fi
done

if [[ "$has_claude" -eq 1 ]]; then
  check_link .claude/skills/continue ../../.agents/skills/continue
  check_link .claude/skills/handoff ../../.agents/skills/handoff
  check_link .claude/skills/plan ../../.agents/skills/plan
  check_link .claude/skills/bootstrap ../../.agents/skills/bootstrap
  check_link .claude/skills/roles ../../.agents/skills/roles
fi

for skill in continue handoff plan bootstrap roles; do
  if [[ ! -f ".agents/skills/$skill/SKILL.md" ]]; then
    err "missing .agents/skills/$skill/SKILL.md"
  fi
  if [[ -L ".claude/skills/$skill" && ! -f ".claude/skills/$skill/SKILL.md" ]]; then
    err ".claude/skills/$skill does not resolve to a SKILL.md"
  fi
done

for hook in \
  .githooks/pre-commit \
  .githooks/commit-msg \
  .githooks/pre-push \
  .agents/hooks/session-start.sh \
  .agents/hooks/pre-tool.sh \
  .agents/hooks/post-edit.sh \
  .agents/hooks/stop-handoff.sh \
  scripts/lint.sh \
  scripts/format.sh \
  scripts/test.sh \
  scripts/secret-scan.sh
do
  if [[ ! -f "$hook" ]]; then
    err "missing $hook"
  elif [[ ! -x "$hook" ]]; then
    err "$hook is not executable"
  fi
done

if [[ ! -f .agents/hooks/hooklib.py ]]; then
  err "missing .agents/hooks/hooklib.py"
fi

parse_json() {
  local path="$1"
  if [[ ! -f "$path" ]]; then
    err "missing $path"
    return
  fi
  if ! python3 - "$path" <<'PY'
import json, sys
from pathlib import Path
json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
PY
  then
    err "$path is not valid JSON"
  fi
}

if [[ "$has_claude" -eq 1 ]]; then parse_json .claude/settings.json; fi
if [[ "$has_cursor" -eq 1 ]]; then parse_json .cursor/hooks.json; fi
if [[ "$has_codex" -eq 1 ]]; then parse_json templates/codex-hooks.json; fi
if [[ -f .mcp.json ]]; then parse_json .mcp.json; fi
if [[ -f .cursor/mcp.json ]]; then parse_json .cursor/mcp.json; fi

if [[ -f .claude/settings.json ]] && ! grep -F -q '.agents/hooks/' .claude/settings.json; then
  err ".claude/settings.json does not call .agents/hooks"
fi
if [[ -f .cursor/hooks.json ]] && ! grep -F -q '.agents/hooks/' .cursor/hooks.json; then
  err ".cursor/hooks.json does not call .agents/hooks"
fi
if [[ -f templates/codex-hooks.json ]] && ! grep -F -q '.agents/hooks/' templates/codex-hooks.json; then
  err "templates/codex-hooks.json does not call .agents/hooks"
fi
if [[ -e .codex || -L .codex ]]; then
  err "Codex project config must stay a snippet, not a .codex directory"
fi

for role in planner implementer tester reviewer debugger handoff; do
  if [[ ! -f ".agents/agents/$role.md" ]]; then
    err "missing .agents/agents/$role.md"
  fi
  if [[ "$has_claude" -eq 1 ]]; then check_link ".claude/agents/$role.md" "../../.agents/agents/$role.md"; fi
  if [[ "$has_cursor" -eq 1 ]]; then check_link ".cursor/agents/$role.md" "../../.agents/agents/$role.md"; fi
done

if [[ ! -f templates/symlinks.txt ]]; then
  err "missing templates/symlinks.txt"
else
  while read -r path target || [[ -n "${path:-}" ]]; do
    [[ -z "${path:-}" || "${path:0:1}" == "#" ]] && continue
    case "$path" in
      .claude/*) [[ "$has_claude" -eq 1 ]] || continue ;;
      .cursor/*) [[ "$has_cursor" -eq 1 ]] || continue ;;
    esac
    check_link "$path" "$target"
    if [[ -f templates/install-files.txt ]] && ! grep -F -x -q "$path" templates/install-files.txt; then
      err "$path is missing from templates/install-files.txt"
    fi
  done < templates/symlinks.txt
fi

if [[ ! -f templates/install-files.txt ]]; then
  err "missing templates/install-files.txt"
else
  manifest_entries="$(grep -E -v '^[[:space:]]*(#|$)' templates/install-files.txt || true)"
  if printf '%s\n' "$manifest_entries" | grep -F -x -q 'scripts/test-install.sh'; then
    err "scripts/test-install.sh must not be installed into target repos"
  fi
  if printf '%s\n' "$manifest_entries" | grep -F -q 'kit-selftest.yml'; then
    err "kit-selftest.yml must not be installed into target repos"
  fi
  if printf '%s\n' "$manifest_entries" | grep -F -q 'release.yml'; then
    err "release.yml must not be installed into target repos"
  fi
  if printf '%s\n' "$manifest_entries" | grep -F -q 'release-preview.yml'; then
    err "release-preview.yml must not be installed into target repos"
  fi
fi

if [[ -f .github/workflows/continuity.yml ]] && grep -F -q 'test-install.sh' .github/workflows/continuity.yml; then
  err ".github/workflows/continuity.yml must not run scripts/test-install.sh"
fi

while IFS= read -r link; do
  [[ -z "$link" ]] && continue
  if [[ ! -f templates/symlinks.txt ]] || ! grep -F -x -q -- "$link $(readlink "$link")" templates/symlinks.txt; then
    err "symlink $link is not listed in templates/symlinks.txt"
  fi
done < <(find .claude .cursor -type l 2>/dev/null | sort)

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
