#!/usr/bin/env bash
# One-liner entry point. The files it copies live next to this script.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec bash "$ROOT/scripts/install.sh" "$@"
