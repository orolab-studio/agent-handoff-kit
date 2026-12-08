#!/usr/bin/env bash
# Copy the continuity kit into a project without overwriting existing files.
# Seeds docs/continuity from a scan when that state is not already there.
set -euo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TARGET=""
IDEA=""
DRY=0
RESEED=0
FORCE=0

usage() {
  cat <<'EOF'
usage: install.sh [--target DIR] [--idea TEXT] [--reseed] [--force] [--dry-run]

  --target DIR   Project to install into. Default: current directory.
  --idea TEXT    Raw product idea. Seeds a bootstrap task instead of a README scan.
  --reseed       Replace docs/continuity state files. Kit files are still kept
                 unless you also pass --force.
  --force        Replace kit files that already exist. Never replaces AGENTS.md;
                 an existing AGENTS.md gets the protocol appended once.
  --dry-run      Print actions without writing.

Existing files are skipped. An existing AGENTS.md keeps its original text and
gains the protocol at the bottom if the protocol sentinel is missing.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      TARGET="${2:-}"
      shift 2
      ;;
    --idea)
      IDEA="${2:-}"
      shift 2
      ;;
    --reseed) RESEED=1; shift ;;
    --force) FORCE=1; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "unknown arg: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -z "$TARGET" ]]; then
  TARGET="$(pwd)"
fi
mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

if [[ "$TARGET" == "$KIT" && "$RESEED" -eq 0 ]]; then
  echo "Target is the kit checkout itself."
  echo "Install into another directory with --target, or replace this checkout's state with --reseed --idea \"...\"."
  exit 0
fi

ITEMS=(
  AGENTS.md
  CLAUDE.md
  .github/workflows/continuity.yml
  .cursor/rules/continuity.mdc
  .agents/skills/continue/SKILL.md
  .agents/skills/handoff/SKILL.md
  .agents/skills/plan/SKILL.md
  .agents/skills/bootstrap/SKILL.md
  .agents/skills/roles/SKILL.md
  .claude/skills/continue
  .claude/skills/handoff
  .claude/skills/plan
  .claude/skills/bootstrap
  .claude/skills/roles
  .claude/settings.json
  .claude/agents/planner.md
  .claude/agents/implementer.md
  .claude/agents/tester.md
  .claude/agents/reviewer.md
  .claude/agents/debugger.md
  .claude/agents/handoff.md
  .cursor/hooks.json
  .cursor/agents/planner.md
  .cursor/agents/implementer.md
  .cursor/agents/tester.md
  .cursor/agents/reviewer.md
  .cursor/agents/debugger.md
  .cursor/agents/handoff.md
  .agents/agents/planner.md
  .agents/agents/implementer.md
  .agents/agents/tester.md
  .agents/agents/reviewer.md
  .agents/agents/debugger.md
  .agents/agents/handoff.md
  .agents/hooks/hooklib.py
  .agents/hooks/session-start.sh
  .agents/hooks/pre-tool.sh
  .agents/hooks/post-edit.sh
  .agents/hooks/stop-handoff.sh
  .githooks/pre-commit
  .githooks/commit-msg
  .githooks/pre-push
  scripts/check-continuity.sh
  scripts/select_next.py
  scripts/scan_repo.py
  scripts/seed_state.py
  scripts/install.sh
  scripts/test-install.sh
  scripts/quality.sh
  scripts/lint.sh
  scripts/format.sh
  scripts/secret-scan.sh
  templates/adapter-pointer.md
  templates/codex-hooks.json
  .markdownlint.yaml
  docs/continuity/README.md
  docs/SOURCES.md
  install.sh
  README.md
)

had_claude=0
had_agents=0
[[ -f "$TARGET/CLAUDE.md" ]] && had_claude=1
[[ -f "$TARGET/AGENTS.md" ]] && had_agents=1

append_protocol() {
  local dest="$1"
  local src="$2"
  local sentinel="continuity-protocol-""canonical"
  if grep -q "$sentinel" "$dest"; then
    echo "skip AGENTS.md (protocol already present)"
    return
  fi
  if [[ "$DRY" -eq 1 ]]; then
    echo "would append protocol to AGENTS.md"
    return
  fi
  {
    printf '\n---\n\n'
    echo "<!-- continuity kit appended; original instructions above still apply -->"
    echo
    cat "$src"
  } >> "$dest"
  echo "append AGENTS.md (existing file kept, protocol added)"
}

copy_item() {
  local rel="$1"
  local src="$KIT/$rel"
  local dest="$TARGET/$rel"
  if [[ ! -e "$src" && ! -L "$src" ]]; then
    echo "error: kit is missing $rel" >&2
    exit 1
  fi
  if [[ "$rel" == "AGENTS.md" && ( -f "$dest" ) ]]; then
    append_protocol "$dest" "$src"
    return
  fi
  if [[ -e "$dest" || -L "$dest" ]]; then
    if [[ "$FORCE" -eq 0 ]]; then
      echo "skip $rel (exists)"
      return
    fi
    if [[ "$DRY" -eq 1 ]]; then
      echo "would replace $rel"
      return
    fi
    rm -rf "$dest"
  fi
  if [[ "$DRY" -eq 1 ]]; then
    if [[ -L "$src" ]]; then
      echo "would link $rel -> $(readlink "$src")"
    else
      echo "would copy $rel"
    fi
    return
  fi
  mkdir -p "$(dirname "$dest")"
  if [[ -L "$src" ]]; then
    ln -s "$(readlink "$src")" "$dest"
    echo "link $rel -> $(readlink "$src")"
  else
    cp "$src" "$dest"
    echo "copy $rel"
  fi
}

merge_gitignore() {
  local dest="$TARGET/.gitignore"
  local src="$KIT/.gitignore"
  if [[ ! -f "$dest" ]]; then
    if [[ "$DRY" -eq 1 ]]; then
      echo "would copy .gitignore"
    else
      cp "$src" "$dest"
      echo "copy .gitignore"
    fi
    return
  fi
  local added=0
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" == \#* ]] && continue
    if grep -F -x -q "$line" "$dest"; then
      continue
    fi
    if [[ "$DRY" -eq 1 ]]; then
      echo "would add gitignore pattern $line"
      added=1
      continue
    fi
    if [[ "$added" -eq 0 ]]; then
      printf '\n# continuity kit\n' >> "$dest"
    fi
    printf '%s\n' "$line" >> "$dest"
    echo "gitignore add $line"
    added=1
  done < "$src"
  if [[ "$added" -eq 0 ]]; then
    echo "skip .gitignore (patterns already present)"
  fi
}

enable_hooks() {
  if ! git -C "$TARGET" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "skip core.hooksPath (not a git repository)"
    return
  fi
  local current
  current="$(git -C "$TARGET" config --get core.hooksPath || true)"
  if [[ -z "$current" ]]; then
    if [[ "$DRY" -eq 1 ]]; then
      echo "would set core.hooksPath .githooks"
      return
    fi
    git -C "$TARGET" config core.hooksPath .githooks
    echo "set core.hooksPath .githooks"
    return
  fi
  if [[ "$current" == ".githooks" ]]; then
    echo "skip core.hooksPath (already .githooks)"
    return
  fi
  echo "warning: core.hooksPath is $current; left unchanged"
}

echo "kit: $KIT"
echo "target: $TARGET"

SCAN_JSON="$(mktemp)"
python3 "$KIT/scripts/scan_repo.py" "$TARGET" > "$SCAN_JSON"
echo "scan: wrote $(wc -c < "$SCAN_JSON" | tr -d ' ') bytes"

for rel in "${ITEMS[@]}"; do
  copy_item "$rel"
done
merge_gitignore
enable_hooks

if [[ -f "$TARGET/docs/continuity/STATUS.md" && "$RESEED" -eq 0 ]]; then
  echo "skip state (docs/continuity/STATUS.md exists; pass --reseed to replace the six state files)"
else
  if [[ "$DRY" -eq 1 ]]; then
    echo "would seed docs/continuity ($([[ -n "$IDEA" ]] && echo "idea" || echo "scan"))"
  else
    seed_args=(--target "$TARGET" --scan "$SCAN_JSON")
    if [[ -n "$IDEA" ]]; then
      seed_args+=(--idea "$IDEA")
    fi
    if [[ "$RESEED" -eq 1 ]]; then
      seed_args+=(--reseed)
    fi
    python3 "$KIT/scripts/seed_state.py" "${seed_args[@]}"
  fi
fi
rm -f "$SCAN_JSON"

if [[ "$had_claude" -eq 1 ]]; then
  if ! grep -F -q '@AGENTS.md' "$TARGET/CLAUDE.md" && ! grep -F -q '@./AGENTS.md' "$TARGET/CLAUDE.md"; then
    echo "warning: existing CLAUDE.md was left unchanged. Claude Code ignores AGENTS.md until the first line of CLAUDE.md is @AGENTS.md"
  fi
fi
if [[ "$had_agents" -eq 1 ]]; then
  echo "note: existing AGENTS.md was kept. The protocol was appended only if it was not already there."
fi

echo "install done"
