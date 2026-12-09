#!/usr/bin/env bash
# Run the test command recorded in docs/continuity/STATUS.md.
# Skips with a message when that command is none/unknown, or when it starts
# with flutter or dart and that tool is not installed.
set -euo pipefail

if [[ -n "${CONTINUITY_SKIP_HOOKS:-}" ]]; then
  echo "continuity hooks skipped"
  exit 0
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

status="docs/continuity/STATUS.md"
if [[ ! -f "$status" ]]; then
  echo "test: no STATUS.md, skipping tests"
  exit 0
fi

cmd="$(sed -n 's/^- test: //p' "$status" | head -n 1)"
if [[ -z "$cmd" || "$cmd" == "none" || "$cmd" == "unknown" ]]; then
  echo "test: no test command, skipping"
  exit 0
fi

tool="${cmd%% *}"
case "$tool" in
  flutter|dart)
    if ! command -v "$tool" >/dev/null 2>&1; then
      echo "test: skip ($tool is not installed); command was: $cmd"
      exit 0
    fi
    ;;
esac

echo "test: $cmd"
bash -lc "$cmd"
