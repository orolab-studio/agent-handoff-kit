#!/usr/bin/env bash
# Ask the agent to update HANDOFF.md when other files changed. Arg: claude, cursor, or codex.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
exec python3 "$ROOT/.agents/hooks/hooklib.py" stop "${1:-claude}"
