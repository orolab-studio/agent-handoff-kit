#!/usr/bin/env bash
# Copy the continuity kit into a project without overwriting existing files.
# Seeds docs/continuity from a scan when that state is not already there.
set -euo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TARGET=""
TOOLS=""
IDEA=""
DRY=0
RESEED=0
FORCE=0
PATCH_GITIGNORE=0
CHAIN=0
HOOKS_NOTE=""

usage() {
  cat <<'EOF'
usage: install.sh [--target DIR] [--tool LIST] [--idea TEXT] [--reseed] [--force]
                  [--patch-gitignore] [--chain-hooks] [--dry-run]

  --target DIR        Project to install into. Default: current directory.
  --tool LIST         Comma-separated tools to install files for: claude, cursor,
                      codex. Default: all. AGENTS.md, .agents/, docs/continuity/
                      and scripts/ are always installed.
  --idea TEXT         Raw product idea. Seeds a bootstrap task instead of a README scan.
  --reseed            Replace docs/continuity state files. Kit files are still kept
                      unless you also pass --force.
  --force             Replace kit files that already exist. Never replaces AGENTS.md;
                      an existing AGENTS.md gets the protocol appended once.
  --patch-gitignore   Also append the suggested extras (node_modules/, tool
                      overrides) to an existing .gitignore. Local-state lines
                      are always appended, once.
  --chain-hooks       When core.hooksPath already points at a directory, write
                      missing wrapper hooks there that call .githooks/*. Never
                      overwrites an existing hook file.
  --dry-run           Print actions without writing.

Existing files are skipped. The one intentional edit of an existing file is
AGENTS.md: its original text stays, and the protocol is appended once when the
sentinel is missing. An existing .gitignore keeps its lines and gains the
missing local-state lines (templates/gitignore-local.txt) under one header;
the other suggestions need --patch-gitignore. core.hooksPath is set to .githooks only when that
setting is empty.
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
    --tool)
      TOOLS="${2:-}"
      shift 2
      ;;
    --reseed) RESEED=1; shift ;;
    --force) FORCE=1; shift ;;
    --patch-gitignore) PATCH_GITIGNORE=1; shift ;;
    --chain-hooks) CHAIN=1; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *)
      echo "unknown arg: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ -n "$TOOLS" ]]; then
  TOOLS=",${TOOLS//[[:space:]]/},"
  for name in ${TOOLS//,/ }; do
    case "$name" in
      claude|cursor|codex) ;;
      *)
        echo "error: unknown tool: $name (choose claude, cursor, codex)" >&2
        exit 2
        ;;
    esac
  done
fi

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

# Prints the tool an item belongs to (claude, cursor, codex) or nothing for
# shared files. templates/tools.txt maps a path or a directory prefix (ends in /).
item_tool() {
  local rel="$1"
  local file="$KIT/templates/tools.txt"
  local tool path
  [[ -f "$file" ]] || return 0
  while read -r tool path || [[ -n "${tool:-}" ]]; do
    [[ -z "${tool:-}" || "${tool:0:1}" == "#" ]] && continue
    if [[ "$path" == */ ]]; then
      if [[ "$rel" == "$path"* ]]; then
        printf '%s\n' "$tool"
        return 0
      fi
    elif [[ "$rel" == "$path" ]]; then
      printf '%s\n' "$tool"
      return 0
    fi
  done < "$file"
  return 0
}

tool_selected() {
  local tool
  tool="$(item_tool "$1")"
  [[ -z "$TOOLS" || -z "$tool" || "$TOOLS" == *",$tool,"* ]]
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

# Print the path of a PR template the target already has under another name
# (GitHub reads any of these), so the kit does not add a second one.
other_pr_template() {
  # Names are compared exactly, so a case-insensitive file system does not
  # mistake the kit's own file for another template.
  local dir name entry
  for dir in "" ".github/" "docs/"; do
    [[ -d "$TARGET/$dir" ]] || continue
    for name in pull_request_template.md PULL_REQUEST_TEMPLATE.md; do
      [[ "$dir$name" == ".github/PULL_REQUEST_TEMPLATE.md" ]] && continue
      for entry in "$TARGET/$dir"*; do
        if [[ "${entry##*/}" == "$name" && -f "$entry" ]]; then
          echo "$dir$name"
          return 0
        fi
      done
    done
  done
  if [[ -d "$TARGET/.github/PULL_REQUEST_TEMPLATE" ]]; then
    echo ".github/PULL_REQUEST_TEMPLATE/"
    return 0
  fi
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
  local own_pr=""
  if [[ "$rel" == ".github/PULL_REQUEST_TEMPLATE.md" ]] && own_pr="$(other_pr_template)"; then
    echo "skip $rel (repo has its own PR template: $own_pr)"
    return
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

LOCAL_HEADER="# agent-handoff-kit: local and runtime state"

# Appends the local and runtime state lines from templates/gitignore-local.txt
# that .gitignore does not list yet. Idempotent; existing lines are not touched.
append_local_gitignore() {
  local quiet="${1:-}"
  local dest="$TARGET/.gitignore"
  local -a add=()
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" == \#* ]] && continue
    grep -F -x -q -- "$line" "$dest" || add+=("$line")
  done < "$KIT/templates/gitignore-local.txt"
  [[ "${#add[@]}" -eq 0 ]] && return 0
  if [[ "$DRY" -eq 1 ]]; then
    for line in "${add[@]}"; do
      echo "would add gitignore pattern $line"
    done
    return 0
  fi
  if [[ -s "$dest" && -n "$(tail -c 1 "$dest")" ]]; then
    printf '\n' >> "$dest"
  fi
  if ! grep -F -x -q -- "$LOCAL_HEADER" "$dest"; then
    printf '\n%s\n' "$LOCAL_HEADER" >> "$dest"
  fi
  for line in "${add[@]}"; do
    printf '%s\n' "$line" >> "$dest"
    [[ -n "$quiet" ]] || echo "gitignore add $line"
  done
}

# Patterns live in templates/gitignore.txt because npm pack renames a packed
# .gitignore to .npmignore. Creating .gitignore is fine. Appending to one that
# already exists is not, unless --patch-gitignore is set.
merge_gitignore() {
  local dest="$TARGET/.gitignore"
  local src="$KIT/templates/gitignore.txt"
  local suggestion="$TARGET/.gitignore.continuity"
  if [[ ! -f "$src" ]]; then
    echo "error: kit is missing templates/gitignore.txt" >&2
    exit 1
  fi
  if [[ ! -f "$KIT/templates/gitignore-local.txt" ]]; then
    echo "error: kit is missing templates/gitignore-local.txt" >&2
    exit 1
  fi
  if [[ ! -f "$dest" ]]; then
    if [[ "$DRY" -eq 1 ]]; then
      echo "would copy .gitignore"
    else
      cp "$src" "$dest"
      append_local_gitignore quiet
      echo "copy .gitignore"
    fi
    return
  fi
  append_local_gitignore
  local -a missing=()
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" == \#* ]] && continue
    if grep -F -x -q -- "$line" "$dest"; then
      continue
    fi
    missing+=("$line")
  done < "$src"
  if [[ "${#missing[@]}" -eq 0 ]]; then
    echo "skip .gitignore (patterns already present)"
    return
  fi
  if [[ "$PATCH_GITIGNORE" -eq 1 ]]; then
    if [[ "$DRY" -eq 1 ]]; then
      local pattern
      for pattern in "${missing[@]}"; do
        echo "would add gitignore pattern $pattern"
      done
      return
    fi
    printf '\n# continuity kit\n' >> "$dest"
    local pattern
    for pattern in "${missing[@]}"; do
      printf '%s\n' "$pattern" >> "$dest"
      echo "gitignore add $pattern"
    done
    return
  fi
  echo "skip .gitignore extras (not appended). Suggested lines:"
  local pattern
  for pattern in "${missing[@]}"; do
    echo "  $pattern"
  done
  echo "Re-run with --patch-gitignore to append them."
  if [[ -e "$suggestion" || -L "$suggestion" ]]; then
    echo "skip .gitignore.continuity (exists)"
    return
  fi
  if [[ "$DRY" -eq 1 ]]; then
    echo "would write .gitignore.continuity"
    return
  fi
  {
    echo "# Suggested .gitignore lines from the continuity kit."
    echo "# These lines were not appended to .gitignore."
    echo "# Append these yourself, or re-run the installer with --patch-gitignore."
    echo
    for pattern in "${missing[@]}"; do
      printf '%s\n' "$pattern"
    done
  } > "$suggestion"
  echo "write .gitignore.continuity"
}

chain_hooks() {
  local current="$1"
  local hook_dir
  if [[ "$current" == /* ]]; then
    hook_dir="$current"
  else
    hook_dir="$TARGET/$current"
  fi
  if [[ ! -d "$hook_dir" ]]; then
    echo "warning: --chain-hooks: hooks directory ${hook_dir} does not exist; no wrapper was written"
    HOOKS_NOTE="${HOOKS_NOTE} The hooks directory does not exist, so --chain-hooks wrote nothing."
    return
  fi
  local hook dest chained=""
  for hook in pre-commit commit-msg pre-push; do
    dest="$hook_dir/$hook"
    if [[ -e "$dest" || -L "$dest" ]]; then
      echo "skip chain $hook (exists)"
      continue
    fi
    if [[ "$DRY" -eq 1 ]]; then
      echo "would chain $hook -> .githooks/$hook"
      chained="${chained:+$chained, }$hook"
      continue
    fi
    sed "s/__HOOK__/${hook}/g" <<'EOF' > "$dest"
#!/usr/bin/env bash
# Continuity kit chain wrapper. Calls the versioned hook.
set -euo pipefail
root="$(git rev-parse --show-toplevel)"
exec bash "$root/.githooks/__HOOK__" "$@"
EOF
    chmod +x "$dest"
    echo "chain $hook -> .githooks/$hook"
    chained="${chained:+$chained, }$hook"
  done
  if [[ -n "$chained" ]]; then
    HOOKS_NOTE="${HOOKS_NOTE} Wrapper hooks were added for: ${chained}. Those call .githooks. Hook files that already existed were left unchanged and do not call .githooks."
  else
    HOOKS_NOTE="${HOOKS_NOTE} --chain-hooks found no missing hook files to wrap, so .githooks will not run until core.hooksPath is .githooks."
  fi
}

enable_hooks() {
  if ! git -C "$TARGET" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "skip core.hooksPath (not a git repository)"
    return
  fi
  local current quoted
  current="$(git -C "$TARGET" config --get core.hooksPath || true)"
  quoted="$(printf '%q' "$TARGET")"
  if [[ -z "$current" ]]; then
    if [[ "$DRY" -eq 1 ]]; then
      echo "would set core.hooksPath .githooks"
    else
      git -C "$TARGET" config core.hooksPath .githooks
      echo "set core.hooksPath .githooks"
    fi
    if [[ "$CHAIN" -eq 1 ]]; then
      echo "skip --chain-hooks (core.hooksPath is .githooks)"
    fi
    return
  fi
  if [[ "$current" == ".githooks" ]]; then
    echo "skip core.hooksPath (already .githooks)"
    if [[ "$CHAIN" -eq 1 ]]; then
      echo "skip --chain-hooks (core.hooksPath is .githooks)"
    fi
    return
  fi
  echo "warning: core.hooksPath is '${current}'; left unchanged. Hooks in .githooks will not run."
  echo "  Enable them with:"
  printf '    git -C %s config core.hooksPath .githooks\n' "$quoted"
  echo "  Or chain them without overwriting existing hook files:"
  printf '    bash install.sh --target %s --chain-hooks\n' "$quoted"
  if [[ "$CHAIN" -eq 1 ]]; then
    HOOKS_NOTE="core.hooksPath is '${current}' and was left unchanged. Enable: git -C ${quoted} config core.hooksPath .githooks."
    chain_hooks "$current"
  else
    HOOKS_NOTE="core.hooksPath is '${current}' and was left unchanged, so .githooks will not run. Enable: git -C ${quoted} config core.hooksPath .githooks. Chain without overwriting hook files: bash install.sh --target ${quoted} --chain-hooks."
  fi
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
  tool_selected "$rel" || continue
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
    if [[ -n "$HOOKS_NOTE" ]]; then
      seed_args+=(--hooks-note "$HOOKS_NOTE")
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
