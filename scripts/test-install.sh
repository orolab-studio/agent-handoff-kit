#!/usr/bin/env bash
# Install the kit into an empty directory and into a sample project, then check both.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

marker="continuity-protocol-""canonical"
fail() { echo "FAIL: $*" >&2; exit 1; }

echo "=== select_next ==="
tmp="$(mktemp)"
cat > "$tmp" <<'EOF'
# Backlog

### T2 - Later
- status: ready
- priority: 20

### T1 - First
- status: ready
- priority: 5

### T3 - Busy
- status: doing
- priority: 50
EOF
got="$(python3 scripts/select_next.py "$tmp")"
[[ "$got" == "T3" ]] || fail "doing should win, got $got"

cat > "$tmp" <<'EOF'
### T4 - High number low priority
- status: ready
- priority: 1

### T2 - Same priority earlier id
- status: ready
- priority: 5

### T9 - Blocked
- status: blocked
- priority: 0
EOF
got="$(python3 scripts/select_next.py "$tmp")"
[[ "$got" == "T4" ]] || fail "lowest priority should win, got $got"

cat > "$tmp" <<'EOF'
### T8 - Tie higher id
- status: ready
- priority: 3

### T3 - Tie lower id
- status: ready
- priority: 3

### T1 - Done
- status: done
- priority: 1
EOF
got="$(python3 scripts/select_next.py "$tmp")"
[[ "$got" == "T3" ]] || fail "tie should break to T3, got $got"

cat > "$tmp" <<'EOF'
### T1 - Finished
- status: done
- priority: 1
EOF
got="$(python3 scripts/select_next.py "$tmp")"
[[ "$got" == "none" ]] || fail "empty ready set should be none, got $got"
rm -f "$tmp"
echo "select_next ok"

echo
echo "=== kit check ==="
bash scripts/check-continuity.sh

echo
echo "=== empty directory ==="
empty="$(mktemp -d)"
bash "$ROOT/install.sh" --target "$empty"
echo "----- empty install tree -----"
(cd "$empty" && find . -print | sort)
echo "----- empty symlinks -----"
for link in .claude/skills/continue .claude/skills/handoff .claude/skills/plan .claude/skills/bootstrap; do
  [[ -L "$empty/$link" ]] || fail "$link was not installed as a symlink"
  [[ -f "$empty/$link/SKILL.md" ]] || fail "$link does not resolve to a SKILL.md"
done
for gone in GEMINI.md .windsurfrules .goosehints .aider.conf.yml .github/copilot-instructions.md .github/prompts .clinerules .roo .continue .kiro .grok .augment .trae .junie .amazonq .codex; do
  [[ ! -e "$empty/$gone" && ! -L "$empty/$gone" ]] || fail "removed adapter was installed: $gone"
done
grep -q "Capture the product idea" "$empty/docs/continuity/BACKLOG.md" || fail "empty backlog was not bootstrapped"
grep -q "phase: bootstrap" "$empty/docs/continuity/STATUS.md" || fail "empty phase was not bootstrap"
bash "$empty/scripts/check-continuity.sh"

echo
echo "=== empty directory, second install ==="
bash "$ROOT/install.sh" --target "$empty"

echo
echo "=== empty directory with an idea ==="
idea_dir="$(mktemp -d)"
bash "$ROOT/install.sh" --target "$idea_dir" --idea "a shared grocery list for one household"
grep -q "a shared grocery list for one household" "$idea_dir/docs/continuity/VISION.md" || fail "idea was not seeded"
grep -q "Turn the raw idea into a spec" "$idea_dir/docs/continuity/NOW.md" || fail "idea task was not selected"
bash "$idea_dir/scripts/check-continuity.sh"

echo
echo "=== existing project ==="
sample="$(mktemp -d)"
cat > "$sample/README.md" <<'EOF'
# Sample shop

A tiny shop that tracks jars on a shelf.
EOF
cat > "$sample/package.json" <<'EOF'
{
  "name": "sample-shop",
  "scripts": {
    "build": "node src/index.js",
    "test": "node src/index.js"
  }
}
EOF
mkdir -p "$sample/src"
printf 'console.log("jar")\n' > "$sample/src/index.js"
printf '# Project Claude notes. Do not clobber.\n' > "$sample/CLAUDE.md"
cp "$sample/CLAUDE.md" "$sample/CLAUDE.md.before"
printf '# Existing agent notes\n\nKeep jar counts in src/jars.js.\n' > "$sample/AGENTS.md"
printf 'node_modules\n' > "$sample/.gitignore"
git -C "$sample" init -q
git -C "$sample" config user.email "test@example.com"
git -C "$sample" config user.name "Continuity Test"
git -C "$sample" add README.md package.json src/index.js
git -C "$sample" commit -q -m "initial shop"

bash "$ROOT/install.sh" --target "$sample"
cmp -s "$sample/CLAUDE.md.before" "$sample/CLAUDE.md" || fail "CLAUDE.md was overwritten"
grep -q "Keep jar counts in src/jars.js." "$sample/AGENTS.md" || fail "original AGENTS.md text was lost"
count="$(grep -c "$marker" "$sample/AGENTS.md")"
[[ "$count" == "1" ]] || fail "protocol appended $count times"
grep -q "npm run test" "$sample/docs/continuity/STATUS.md" || fail "package.json test script was not seeded"
grep -q "Sample shop" "$sample/docs/continuity/VISION.md" || fail "README title was not seeded"
grep -q "node_modules" "$sample/.gitignore" || fail "existing gitignore line was lost"
grep -q "CLAUDE.local.md" "$sample/.gitignore" || fail "gitignore patterns were not merged"
grep -q "phase: seeded" "$sample/docs/continuity/STATUS.md" || fail "existing repo was not marked seeded"
echo "----- seeded STATUS.md -----"
cat "$sample/docs/continuity/STATUS.md"
echo "----- AGENTS.md head and tail -----"
head -n 8 "$sample/AGENTS.md"
echo "..."
tail -n 12 "$sample/AGENTS.md"
set +e
sample_check="$(bash "$sample/scripts/check-continuity.sh" 2>&1)"
sample_code=$?
set -e
echo "$sample_check"
[[ "$sample_code" -ne 0 ]] || fail "preserved CLAUDE.md should fail the check until it imports AGENTS.md"
echo "$sample_check" | grep -q "CLAUDE.md does not import" || fail "missing CLAUDE.md import error"
if echo "$sample_check" | grep -q "NOW.md"; then
  fail "seeded state should still satisfy the selection rule"
fi

echo
echo "=== existing project, second install ==="
bash "$ROOT/install.sh" --target "$sample"
count="$(grep -c "$marker" "$sample/AGENTS.md")"
[[ "$count" == "1" ]] || fail "second install appended the protocol again ($count)"

echo
echo "=== stale NOW.md fails the check ==="
broken="$(mktemp -d)"
cp -a "$empty/." "$broken/"
python3 - "$broken/docs/continuity/NOW.md" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
path.write_text(path.read_text().replace("- task: T1", "- task: T9"), encoding="utf-8")
PY
set +e
bash "$broken/scripts/check-continuity.sh"
code=$?
set -e
[[ "$code" -ne 0 ]] || fail "stale NOW.md should fail the check"

echo
echo "=== dry-run writes no kit files ==="
dry="$(mktemp -d)"
printf 'keep\n' > "$dry/keep.txt"
bash "$ROOT/install.sh" --dry-run --target "$dry" >/dev/null
[[ ! -e "$dry/AGENTS.md" ]] || fail "dry-run created AGENTS.md"
[[ "$(cat "$dry/keep.txt")" == "keep" ]] || fail "dry-run touched keep.txt"

echo
echo "install tests passed"
