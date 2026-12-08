#!/usr/bin/env bash
# Inject docs/continuity/STATUS.md and NOW.md. Arg: claude, cursor, or codex.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
exec python3 "$ROOT/.agents/hooks/hooklib.py" session-start "${1:-claude}"
