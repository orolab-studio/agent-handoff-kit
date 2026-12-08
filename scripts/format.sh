#!/usr/bin/env bash
# Format the project with whatever stack tools are installed. Missing tools skip.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export QUALITY_MODE=format
exec bash "$ROOT/scripts/quality.sh" "$@"
