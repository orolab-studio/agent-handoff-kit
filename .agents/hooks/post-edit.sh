#!/usr/bin/env bash
# Format and lint the edited file. Arg: claude, cursor, or codex.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
exec python3 "$ROOT/.agents/hooks/hooklib.py" post-edit "${1:-claude}"
