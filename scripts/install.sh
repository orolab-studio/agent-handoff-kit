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

ITEMS=()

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

load_items() {
  local file="$KIT/templates/install-files.txt"
  local line
  if [[ ! -f "$file" ]]; then
    echo "error: kit is missing templates/install-files.txt" >&2
    exit 1
  fi
  ITEMS=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    line="${line%"${line##*[![:space:]]}"}"
    [[ -z "$line" || "${line:0:1}" == "#" ]] && continue
    ITEMS+=("$line")
  done < "$file"
  if [[ "${#ITEMS[@]}" -eq 0 ]]; then
    echo "error: templates/install-files.txt is empty" >&2
    exit 1
  fi
}

# Lexical normalizer. Intermediate directories do not need to exist, which
# matters when npm pack omitted a symlink and left no directory behind.
normalize_path() {
  (
    set -f
    local p="$1"
    local -a stack=()
    local part
    local IFS=/
    # shellcheck disable=SC2086
    for part in $p; do
      case "$part" in
        ''|.) ;;
        ..)
          if [[ ${#stack[@]} -gt 0 ]]; then
            unset 'stack[${#stack[@]}-1]'
          fi
          ;;
        *) stack+=("$part") ;;
      esac
    done
    if [[ ${#stack[@]} -eq 0 ]]; then
      printf '/\n'
      return
    fi
    IFS=/
    printf '/%s\n' "${stack[*]}"
  )
}

expected_symlink() {
  local rel="$1"
  local file="$KIT/templates/symlinks.txt"
  local path target
  [[ -f "$file" ]] || return 1
  while read -r path target || [[ -n "${path:-}" ]]; do
    [[ -z "${path:-}" || "${path:0:1}" == "#" ]] && continue
    if [[ "$path" == "$rel" ]]; then
      printf '%s\n' "$target"
      return 0
    fi
  done < "$file"
  return 1
}

copy_item() {
  local rel="$1"
  local src="$KIT/$rel"
  local dest="$TARGET/$rel"
  local link_target=""
  if link_target="$(expected_symlink "$rel")"; then
    case "$link_target" in
      /*)
        echo "error: symlink target for $rel must be relative" >&2
        exit 1
        ;;
    esac
    local resolved
    resolved="$(normalize_path "$KIT/$(dirname "$rel")/$link_target")"
    case "$resolved" in
      "$KIT"/*) ;;
      *)
        echo "error: symlink target for $rel escapes the kit" >&2
        exit 1
        ;;
    esac
    if [[ ! -e "$resolved" ]]; then
      echo "error: kit is missing symlink target for $rel ($link_target)" >&2
      exit 1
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
      echo "would link $rel -> $link_target"
      return
    fi
    mkdir -p "$(dirname "$dest")"
    ln -s "$link_target" "$dest"
    echo "link $rel -> $link_target"
    return
  fi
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
  # npm install renames a packed .gitignore to .npmignore, so the patterns
  # live in a normal file that survives npx.
  local src="$KIT/templates/gitignore.txt"
  if [[ ! -f "$src" ]]; then
    echo "error: kit is missing templates/gitignore.txt" >&2
    exit 1
  fi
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

if [[ ! -f "$KIT/templates/symlinks.txt" ]]; then
  echo "error: kit is missing templates/symlinks.txt" >&2
  exit 1
fi
load_items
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
