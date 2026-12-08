#!/usr/bin/env bash
# Block destructive commands and secret files. Arg: claude, cursor, or codex.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
exec python3 "$ROOT/.agents/hooks/hooklib.py" pre-tool "${1:-claude}"
