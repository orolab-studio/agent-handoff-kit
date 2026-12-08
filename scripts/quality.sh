#!/usr/bin/env bash
# Stack-detecting lint and format. Missing tools are skipped.
# Invoked by scripts/lint.sh and scripts/format.sh.
set -euo pipefail

MODE="${QUALITY_MODE:-lint}"
if [[ "$MODE" != "lint" && "$MODE" != "format" ]]; then
  echo "quality: unknown mode $MODE" >&2
  exit 2
fi

if git rev-parse --show-toplevel >/dev/null 2>&1; then
  cd "$(git rev-parse --show-toplevel)"
fi

FILES=()
FULL=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --files)
      shift
      FULL=0
      while [[ $# -gt 0 && "$1" != --* ]]; do
        FILES+=("$1")
        shift
      done
      ;;
    -h|--help)
      echo "usage: lint.sh|format.sh [--files path...]"
      exit 0
      ;;
    *)
      echo "unknown arg: $1" >&2
      exit 2
      ;;
  esac
done

if [[ "$FULL" -eq 1 ]]; then
  while IFS= read -r path; do
    FILES+=("$path")
  done < <(find . -type f \
    -not -path './.git/*' \
    -not -path './node_modules/*' \
    -not -path './.venv/*' \
    -not -path './venv/*' \
    -not -path './dist/*' \
    -not -path './build/*' \
    -not -path './target/*' \
    -not -path './__pycache__/*' \
    | sed 's|^\./||' | sort)
fi

note() { printf '%s: %s\n' "$MODE" "$*"; }

have() { command -v "$1" >/dev/null 2>&1; }

local_bin() {
  local name="$1"
  if [[ -x "node_modules/.bin/$name" ]]; then
    printf 'node_modules/.bin/%s' "$name"
    return 0
  fi
  if have "$name"; then
    command -v "$name"
    return 0
  fi
  return 1
}

matches() {
  local pattern="$1"
  local path
  for path in "${FILES[@]}"; do
    # shellcheck disable=SC2254
    case "$path" in
      $pattern) return 0 ;;
    esac
  done
  return 1
}

collect() {
  local pattern="$1"
  local path
  for path in "${FILES[@]}"; do
    # shellcheck disable=SC2254
    case "$path" in
      $pattern) printf '%s\n' "$path" ;;
    esac
  done
}

fail=0
run() {
  note "run $*"
  if ! "$@"; then
    fail=1
  fi
}

run_files() {
  local bin="$1"
  shift
  local list=()
  local path
  while IFS= read -r path; do
    [[ -n "$path" ]] && list+=("$path")
  done
  if [[ "${#list[@]}" -eq 0 ]]; then
    return 0
  fi
  run "$bin" "$@" "${list[@]}"
}

config_exists() {
  local name
  for name in "$@"; do
    [[ -e "$name" ]] && return 0
  done
  return 1
}

js_files() { collect '*.js' && collect '*.jsx' && collect '*.ts' && collect '*.tsx' && collect '*.mjs' && collect '*.cjs'; }
py_files() { collect '*.py'; }
go_files() { collect '*.go'; }
rs_files() { collect '*.rs'; }
sh_files() { collect '*.sh' && collect '.githooks/*'; }
md_files() { collect '*.md'; }

if [[ "${#FILES[@]}" -eq 0 ]]; then
  note "no files"
  exit 0
fi

if matches '*.js' || matches '*.jsx' || matches '*.ts' || matches '*.tsx' || matches '*.mjs' || matches '*.cjs'; then
  if config_exists biome.json biome.jsonc; then
    if bin="$(local_bin biome)"; then
      if [[ "$MODE" == "format" ]]; then
        run_files "$bin" check --write < <(js_files)
      else
        run_files "$bin" check < <(js_files)
      fi
    else
      note "skip biome (not installed)"
    fi
  else
    if bin="$(local_bin eslint)"; then
      if [[ "$MODE" == "format" ]]; then
        run_files "$bin" --fix < <(js_files)
      else
        run_files "$bin" < <(js_files)
      fi
    else
      note "skip eslint (not installed)"
    fi
    if bin="$(local_bin prettier)"; then
      if [[ "$MODE" == "format" ]]; then
        run_files "$bin" --write < <(js_files)
      else
        run_files "$bin" --check < <(js_files)
      fi
    else
      note "skip prettier (not installed)"
    fi
  fi
fi

if matches '*.py'; then
  if bin="$(local_bin ruff)"; then
    if [[ "$MODE" == "format" ]]; then
      run_files "$bin" format < <(py_files)
    else
      run_files "$bin" check < <(py_files)
    fi
  else
    note "skip ruff (not installed)"
  fi
fi

if matches '*.go'; then
  if have gofmt; then
    if [[ "$MODE" == "format" ]]; then
      run_files gofmt -w < <(go_files)
    else
      dirty=""
      while IFS= read -r path; do
        [[ -z "$path" ]] && continue
        changed="$(gofmt -l "$path" || true)"
        if [[ -n "$changed" ]]; then
          dirty="${dirty}${changed}"$'\n'
        fi
      done < <(go_files)
      if [[ -n "$dirty" ]]; then
        note "gofmt would change:"
        printf '%s' "$dirty"
        fail=1
      fi
    fi
  else
    note "skip gofmt (not installed)"
  fi
  if [[ "$MODE" == "lint" && "$FULL" -eq 1 ]]; then
    if have golangci-lint; then
      run golangci-lint run
    else
      note "skip golangci-lint (not installed)"
    fi
  fi
fi

if matches '*.rs' || [[ -f Cargo.toml && "$FULL" -eq 1 ]]; then
  if have rustfmt; then
    if [[ "$MODE" == "format" ]]; then
      run_files rustfmt < <(rs_files)
    else
      run_files rustfmt --check < <(rs_files)
    fi
  elif have cargo && [[ -f Cargo.toml ]]; then
    if [[ "$MODE" == "format" ]]; then
      run cargo fmt --all
    else
      run cargo fmt --all -- --check
    fi
  else
    note "skip rustfmt (not installed)"
  fi
  if [[ "$MODE" == "lint" && "$FULL" -eq 1 && -f Cargo.toml ]]; then
    if have cargo; then
      run cargo clippy --quiet -- -D warnings
    else
      note "skip cargo clippy (not installed)"
    fi
  fi
fi

if [[ "$MODE" == "lint" ]] && { matches '*.sh' || matches '.githooks/*'; }; then
  if have shellcheck; then
    run_files shellcheck < <(sh_files)
  else
    note "skip shellcheck (not installed)"
  fi
fi

if [[ "$MODE" == "lint" ]] && matches '*.md'; then
  if bin="$(local_bin markdownlint)"; then
    run_files "$bin" < <(md_files)
  else
    note "skip markdownlint (not installed)"
  fi
fi

if [[ "$fail" -ne 0 ]]; then
  note "failed"
  exit 1
fi
note "ok"
exit 0
