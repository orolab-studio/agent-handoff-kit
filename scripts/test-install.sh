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
echo "=== lint skips a missing JS toolchain ==="
lonely="$(mktemp -d)"
printf 'const x = 1\n' > "$lonely/a.js"
(cd "$lonely" && bash "$ROOT/scripts/lint.sh")

echo
echo "=== secret scan ==="
leak="$(mktemp -d)"
printf 'key=AKIAIOSFODNN7EXAMPLE\n' > "$leak/leak.txt"
printf 'hello\n' > "$leak/ok.txt"
set +e
bash "$ROOT/scripts/secret-scan.sh" --files "$leak/leak.txt" >/tmp/secret-hit.txt
secret_code=$?
set -e
[[ "$secret_code" -ne 0 ]] || fail "example AWS key should fail the secret scan"
bash "$ROOT/scripts/secret-scan.sh" --files "$leak/ok.txt" >/dev/null

echo
echo "=== agent hooks ==="
session_out="$(printf '%s' '{}' | bash "$ROOT/.agents/hooks/session-start.sh" claude)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["hookSpecificOutput"]["additionalContext"]' "$session_out" \
  || fail "claude session hook did not return additionalContext"
cursor_out="$(printf '%s' '{}' | bash "$ROOT/.agents/hooks/session-start.sh" cursor)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["additional_context"]' "$cursor_out" \
  || fail "cursor session hook did not return additional_context"
deny_out="$(printf '%s' '{"command":"rm -rf /tmp/nope"}' | bash "$ROOT/.agents/hooks/pre-tool.sh" claude)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["hookSpecificOutput"]["permissionDecision"]=="deny"' "$deny_out" \
  || fail "destructive command was not denied"
allow_out="$(printf '%s' '{"command":"echo hi"}' | bash "$ROOT/.agents/hooks/pre-tool.sh" claude)"
[[ -z "$allow_out" ]] || fail "harmless command should produce no decision, got $allow_out"
secret_out="$(printf '%s' '{"file_path":"/tmp/project/.env"}' | bash "$ROOT/.agents/hooks/pre-tool.sh" cursor)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["permission"]=="deny"' "$secret_out" \
  || fail "secret file was not denied"
python3 -c 'import json,pathlib; json.loads(pathlib.Path("templates/codex-hooks.json").read_text())'
python3 -c 'import json,pathlib; json.loads(pathlib.Path(".claude/settings.json").read_text())'
python3 -c 'import json,pathlib; json.loads(pathlib.Path(".cursor/hooks.json").read_text())'

echo
echo "=== commit-msg hook ==="
msg="$(mktemp)"
printf 'feat: add export\n' > "$msg"
bash "$ROOT/.githooks/commit-msg" "$msg"
printf 'wip\n' > "$msg"
set +e
bash "$ROOT/.githooks/commit-msg" "$msg" >/tmp/commit-msg.txt 2>&1
msg_code=$?
set -e
[[ "$msg_code" -ne 0 ]] || fail "non-conventional subject should fail"
CONTINUITY_SKIP_HOOKS=1 bash "$ROOT/.githooks/commit-msg" "$msg"

echo
echo "=== git hooks path ==="
hook_repo="$(mktemp -d)"
git -C "$hook_repo" init -q
git -C "$hook_repo" config user.email "test@example.com"
git -C "$hook_repo" config user.name "Continuity Test"
bash "$ROOT/install.sh" --target "$hook_repo" >/tmp/hook-install.txt
[[ "$(git -C "$hook_repo" config --get core.hooksPath)" == ".githooks" ]] || fail "hooksPath was not set"
[[ -x "$hook_repo/.githooks/pre-commit" ]] || fail "pre-commit was not installed executable"
[[ -L "$hook_repo/.claude/agents/reviewer.md" ]] || fail "reviewer was not installed as a symlink"
python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$hook_repo/.claude/settings.json"
python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$hook_repo/.cursor/hooks.json"
grep -q '.agents/hooks/' "$hook_repo/.claude/settings.json" || fail "installed Claude settings do not call shared hooks"
grep -q '.agents/hooks/' "$hook_repo/.cursor/hooks.json" || fail "installed Cursor hooks do not call shared hooks"
bash "$hook_repo/scripts/check-continuity.sh"
preset="$(mktemp -d)"
git -C "$preset" init -q
git -C "$preset" config user.email "test@example.com"
git -C "$preset" config user.name "Continuity Test"
git -C "$preset" config core.hooksPath .husky
bash "$ROOT/install.sh" --target "$preset" >/tmp/preset-hooks.txt
[[ "$(git -C "$preset" config --get core.hooksPath)" == ".husky" ]] || fail "existing hooksPath was overwritten"
grep -q "left unchanged" /tmp/preset-hooks.txt || fail "missing hooksPath warning"

echo
echo "install tests passed"
