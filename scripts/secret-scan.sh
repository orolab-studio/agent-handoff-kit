#!/usr/bin/env bash
# High-confidence secret scan. Never requires an external scanner.
set -euo pipefail

FILES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --files)
      shift
      while [[ $# -gt 0 && "$1" != --* ]]; do
        FILES+=("$1")
        shift
      done
      ;;
    -h|--help)
      echo "usage: secret-scan.sh [--files path...]"
      exit 0
      ;;
    *)
      echo "unknown arg: $1" >&2
      exit 2
      ;;
  esac
done

if [[ "${#FILES[@]}" -eq 0 ]]; then
  echo "secret-scan: no files"
  exit 0
fi

python3 - "${FILES[@]}" <<'PY'
import re
import sys
from pathlib import Path

patterns = [
    re.compile(r"AKIA[0-9A-Z]{16}"),
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    re.compile(r"ghp_[A-Za-z0-9]{20,}"),
    re.compile(r"github_pat_[A-Za-z0-9_]{20,}"),
    re.compile(r"xox[baprs]-[A-Za-z0-9-]{10,}"),
]
hits = 0
for raw in sys.argv[1:]:
    path = Path(raw)
    if not path.is_file():
        continue
    try:
        text = path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        continue
    for index, line in enumerate(text.splitlines(), start=1):
        for pattern in patterns:
            if pattern.search(line):
                print(f"secret-scan: {path}:{index} matches {pattern.pattern}")
                hits += 1
                break
if hits:
    print(f"secret-scan: {hits} hit(s)")
    sys.exit(1)
print("secret-scan: ok")
PY
