#!/usr/bin/env bash
# Install the kit into an empty directory and into a sample project, then check both.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

marker="continuity-protocol-""canonical"
fail() { echo "FAIL: $*" >&2; exit 1; }
RESULTS=()
pass() { echo "PASS: $1"; RESULTS+=("$1"); }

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
pass "select_next"

echo
echo "=== kit check ==="
bash scripts/check-continuity.sh
cmp -s .gitignore templates/gitignore.txt || fail "templates/gitignore.txt drifted from .gitignore"
pass "check-continuity"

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
[[ -f "$empty/templates/symlinks.txt" ]] || fail "installed kit is missing templates/symlinks.txt"
[[ -f "$empty/templates/install-files.txt" ]] || fail "installed kit is missing templates/install-files.txt"
pass "install empty directory"

echo
echo "=== installed copy can install elsewhere ==="
other="$(mktemp -d)"
bash "$empty/install.sh" --target "$other" >/dev/null
[[ -L "$other/.claude/agents/reviewer.md" ]] || fail "reinstall from copied kit did not link reviewer"
[[ -f "$other/.agents/agents/reviewer.md" ]] || fail "reinstall from copied kit did not copy reviewer"
pass "reinstall from copied kit"

echo
echo "=== empty directory, second install ==="
bash "$ROOT/install.sh" --target "$empty"
pass "install empty directory twice"

echo
echo "=== empty directory with an idea ==="
idea_dir="$(mktemp -d)"
bash "$ROOT/install.sh" --target "$idea_dir" --idea "a shared grocery list for one household"
grep -q "a shared grocery list for one household" "$idea_dir/docs/continuity/VISION.md" || fail "idea was not seeded"
grep -q "Turn the raw idea into a spec" "$idea_dir/docs/continuity/NOW.md" || fail "idea task was not selected"
bash "$idea_dir/scripts/check-continuity.sh"
pass "install with idea"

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
pass "install existing project"

echo
echo "=== existing project, second install ==="
bash "$ROOT/install.sh" --target "$sample"
count="$(grep -c "$marker" "$sample/AGENTS.md")"
[[ "$count" == "1" ]] || fail "second install appended the protocol again ($count)"
pass "install existing project twice"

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
pass "stale NOW.md fails check-continuity"

echo
echo "=== dry-run writes no kit files ==="
dry="$(mktemp -d)"
printf 'keep\n' > "$dry/keep.txt"
bash "$ROOT/install.sh" --dry-run --target "$dry" >/dev/null
[[ ! -e "$dry/AGENTS.md" ]] || fail "dry-run created AGENTS.md"
[[ "$(cat "$dry/keep.txt")" == "keep" ]] || fail "dry-run touched keep.txt"
pass "dry-run"

echo
echo "=== lint skips a missing JS toolchain ==="
lonely="$(mktemp -d)"
printf 'const x = 1\n' > "$lonely/a.js"
(cd "$lonely" && bash "$ROOT/scripts/lint.sh")
pass "lint skips missing JS toolchain"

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
pass "secret scan"

echo
echo "=== agent hooks ==="
session_out="$(printf '%s' '{}' | bash "$ROOT/.agents/hooks/session-start.sh" claude)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["hookSpecificOutput"]["additionalContext"]' "$session_out" \
  || fail "claude session hook did not return additionalContext"
cursor_out="$(printf '%s' '{}' | bash "$ROOT/.agents/hooks/session-start.sh" cursor)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["additional_context"]' "$cursor_out" \
  || fail "cursor session hook did not return additional_context"
deny_out="$(printf '%s' '{"command":"rm -rf /"}' | bash "$ROOT/.agents/hooks/pre-tool.sh" claude)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["hookSpecificOutput"]["permissionDecision"]=="deny"' "$deny_out" \
  || fail "destructive command was not denied"
cursor_deny="$(printf '%s' '{"command":"rm -rf /tmp/nope"}' | bash "$ROOT/.agents/hooks/pre-tool.sh" cursor)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["permission"]=="deny"' "$cursor_deny" \
  || fail "cursor did not deny rm -rf"
codex_deny="$(printf '%s' '{"tool_input":{"command":"rm -rf /"}}' | bash "$ROOT/.agents/hooks/pre-tool.sh" codex)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["hookSpecificOutput"]["permissionDecision"]=="deny"' "$codex_deny" \
  || fail "codex did not deny rm -rf"
allow_out="$(printf '%s' '{"command":"echo hi"}' | bash "$ROOT/.agents/hooks/pre-tool.sh" claude)"
[[ -z "$allow_out" ]] || fail "harmless command should produce no decision, got $allow_out"
secret_out="$(printf '%s' '{"file_path":"/tmp/project/.env"}' | bash "$ROOT/.agents/hooks/pre-tool.sh" cursor)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["permission"]=="deny"' "$secret_out" \
  || fail "secret file was not denied"
post_file="$(mktemp)"
printf 'plain\n' > "$post_file"
post_out="$(printf '%s' "{\"file_path\":\"$post_file\"}" | bash "$ROOT/.agents/hooks/post-edit.sh" claude)"
[[ -z "$post_out" ]] || fail "plain post-edit should be silent, got $post_out"
stop_out="$(printf '%s' '{}' | bash "$ROOT/.agents/hooks/stop-handoff.sh" claude || true)"
if [[ -n "$stop_out" ]]; then
  python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert "HANDOFF.md" in data.get("reason","")' "$stop_out" \
    || fail "stop hook JSON did not ask for a handoff, got $stop_out"
fi
codex_session="$(printf '%s' '{}' | bash "$ROOT/.agents/hooks/session-start.sh" codex)"
python3 -c 'import json,sys; data=json.loads(sys.argv[1]); assert data["hookSpecificOutput"]["additionalContext"]' "$codex_session" \
  || fail "codex session hook did not return additionalContext"
python3 -c 'import json,pathlib; json.loads(pathlib.Path("templates/codex-hooks.json").read_text())'
python3 -c 'import json,pathlib; json.loads(pathlib.Path(".claude/settings.json").read_text())'
python3 -c 'import json,pathlib; json.loads(pathlib.Path(".cursor/hooks.json").read_text())'
pass "agent hooks"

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
pass "commit-msg hook"

echo
echo "=== pre-push hook ==="
push_repo="$(mktemp -d)"
git -C "$push_repo" init -q
mkdir -p "$push_repo/docs/continuity"
printf -- '- test: true\n' > "$push_repo/docs/continuity/STATUS.md"
(cd "$push_repo" && bash "$ROOT/.githooks/pre-push")
printf -- '- test: false\n' > "$push_repo/docs/continuity/STATUS.md"
set +e
(cd "$push_repo" && bash "$ROOT/.githooks/pre-push" >/tmp/pre-push-fail.txt 2>&1)
push_code=$?
set -e
[[ "$push_code" -ne 0 ]] || fail "pre-push should fail when the test command fails"
printf -- '- test: none\n' > "$push_repo/docs/continuity/STATUS.md"
(cd "$push_repo" && bash "$ROOT/.githooks/pre-push")
CONTINUITY_SKIP_HOOKS=1 bash -c "cd \"$push_repo\" && bash \"$ROOT/.githooks/pre-push\""
pass "pre-push hook"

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
pass "git hooksPath"

echo
echo "=== commit in an installed repo ==="
commit_repo="$(mktemp -d)"
git -C "$commit_repo" init -q
git -C "$commit_repo" config user.email "test@example.com"
git -C "$commit_repo" config user.name "Continuity Test"
bash "$ROOT/install.sh" --target "$commit_repo" >/dev/null
printf 'note\n' > "$commit_repo/note.txt"
git -C "$commit_repo" add note.txt
set +e
git -C "$commit_repo" commit -q -m "wip" >/tmp/bad-commit.txt 2>&1
bad_commit=$?
set -e
[[ "$bad_commit" -ne 0 ]] || fail "bad commit message should fail"
git -C "$commit_repo" commit -q -m "feat: add note"
git -C "$commit_repo" log -1 --format='%s' | grep -q 'feat: add note' || fail "good commit did not land"
pass "git commit good and bad message"

echo
echo "=== npx pack ==="
command -v node >/dev/null || fail "node is required"
command -v npm >/dev/null || fail "npm is required"
node -e 'const major = Number(process.versions.node.split(".")[0]); if (!(major >= 18)) process.exit(1)' || fail "Node.js 18 or newer is required"
[[ "$(node "$ROOT/bin/cli.js" --version)" == "0.1.0" ]] || fail "cli --version was not 0.1.0"
node "$ROOT/bin/cli.js" --help | grep -q 'npx github:thiendev2109/agent-handoff-kit' || fail "cli --help does not show the npx command"
pack="$(mktemp -d)"
npm pack --pack-destination "$pack" --ignore-scripts --json > "$pack/pack.json"
tgz="$(python3 - "$pack/pack.json" "$pack" <<'PY'
import json, os, sys
data = json.load(open(sys.argv[1], encoding="utf-8"))
name = data[0]["filename"]
print(name if os.path.isabs(name) else os.path.join(sys.argv[2], name))
PY
)"
[[ -f "$tgz" ]] || fail "npm pack did not write a tarball"
tar -tzf "$tgz" > "$pack/list.txt"
for item in \
  package/bin/cli.js \
  package/install.sh \
  package/package.json \
  package/AGENTS.md \
  package/CLAUDE.md \
  package/templates/gitignore.txt \
  package/.markdownlint.yaml \
  package/.github/workflows/continuity.yml \
  package/.agents/skills/continue/SKILL.md \
  package/.agents/agents/reviewer.md \
  package/.agents/hooks/pre-tool.sh \
  package/.claude/settings.json \
  package/.cursor/hooks.json \
  package/.cursor/rules/continuity.mdc \
  package/.githooks/pre-commit \
  package/scripts/install.sh \
  package/scripts/seed_state.py \
  package/templates/symlinks.txt \
  package/templates/install-files.txt \
  package/docs/SOURCES.md \
  package/README.md
do
  grep -F -x -q "$item" "$pack/list.txt" || fail "tarball missing $item"
done
if tar -tvf "$tgz" | grep -q 'package/.claude/skills/continue ->'; then
  echo "tarball preserved skill symlink"
else
  echo "tarball stored skill path as a regular file; installer must recreate the symlink"
fi
pass "npm pack contents"

assert_installed_links() {
  local root="$1"
  local path target
  while read -r path target || [[ -n "${path:-}" ]]; do
    [[ -z "${path:-}" || "${path:0:1}" == "#" ]] && continue
    [[ -L "$root/$path" ]] || fail "$path was not a symlink in $root"
    [[ "$(readlink "$root/$path")" == "$target" ]] || fail "$path -> $(readlink "$root/$path") in $root"
    [[ -e "$root/$path" ]] || fail "$path is broken in $root"
  done < "$ROOT/templates/symlinks.txt"
  local role
  for role in planner implementer tester reviewer debugger handoff; do
    [[ -f "$root/.agents/agents/$role.md" ]] || fail "missing agent $role in $root"
  done
  [[ ! -e "$root/package.json" ]] || fail "installer wrote package.json into $root"
  [[ ! -e "$root/bin" ]] || fail "installer wrote bin/ into $root"
}

npx_install() {
  local tarball="$1"
  local dest="$2"
  shift 2
  local tarball_dir tarball_base
  tarball_dir="$(cd "$(dirname "$tarball")" && pwd)"
  tarball_base="$(basename "$tarball")"
  (
    cd "$tarball_dir"
    npx --yes "./$tarball_base" --target "$dest" "$@"
  )
}

echo
echo "=== npx into an empty directory ==="
empty_npx="$(mktemp -d)"
npx_install "$tgz" "$empty_npx"
assert_installed_links "$empty_npx"
grep -q "phase: bootstrap" "$empty_npx/docs/continuity/STATUS.md" || fail "npx empty install was not bootstrap"
bash "$empty_npx/scripts/check-continuity.sh"
pass "npx empty directory"

echo
echo "=== npx into a directory with existing files ==="
pre_npx="$(mktemp -d)"
printf '# Keep me\n\nOriginal agents.\n' > "$pre_npx/AGENTS.md"
cp "$pre_npx/AGENTS.md" "$pre_npx/AGENTS.md.before"
printf '# Claude local\nDo not clobber.\n' > "$pre_npx/CLAUDE.md"
cp "$pre_npx/CLAUDE.md" "$pre_npx/CLAUDE.md.before"
printf 'keep-me\n' > "$pre_npx/README.md"
cp "$pre_npx/README.md" "$pre_npx/README.md.before"
printf 'local-only\n' > "$pre_npx/.gitignore"
npx_install "$tgz" "$pre_npx"
cmp -s "$pre_npx/CLAUDE.md.before" "$pre_npx/CLAUDE.md" || fail "npx overwrote CLAUDE.md"
cmp -s "$pre_npx/README.md.before" "$pre_npx/README.md" || fail "npx overwrote README.md"
grep -q 'Original agents.' "$pre_npx/AGENTS.md" || fail "npx lost the original AGENTS.md text"
head -n 1 "$pre_npx/AGENTS.md" | grep -q '# Keep me' || fail "npx replaced the AGENTS.md heading"
count="$(grep -c "$marker" "$pre_npx/AGENTS.md")"
[[ "$count" == "1" ]] || fail "npx protocol count is $count"
grep -q 'local-only' "$pre_npx/.gitignore" || fail "npx lost the original gitignore line"
grep -q 'CLAUDE.local.md' "$pre_npx/.gitignore" || fail "npx did not merge gitignore patterns"
npx_install "$tgz" "$pre_npx" >/dev/null
count="$(grep -c "$marker" "$pre_npx/AGENTS.md")"
[[ "$count" == "1" ]] || fail "second npx install appended the protocol again ($count)"
cmp -s "$pre_npx/CLAUDE.md.before" "$pre_npx/CLAUDE.md" || fail "second npx overwrote CLAUDE.md"
assert_installed_links "$pre_npx"
pass "npx keeps existing AGENTS.md and CLAUDE.md"

echo
echo "=== npx hooksPath ==="
npx_git="$(mktemp -d)"
git -C "$npx_git" init -q
git -C "$npx_git" config user.email "test@example.com"
git -C "$npx_git" config user.name "Continuity Test"
npx_install "$tgz" "$npx_git" >/dev/null
[[ "$(git -C "$npx_git" config --get core.hooksPath)" == ".githooks" ]] || fail "npx did not set hooksPath"
npx_husky="$(mktemp -d)"
git -C "$npx_husky" init -q
git -C "$npx_husky" config user.email "test@example.com"
git -C "$npx_husky" config user.name "Continuity Test"
git -C "$npx_husky" config core.hooksPath .husky
npx_install "$tgz" "$npx_husky" >/tmp/npx-husky.txt
[[ "$(git -C "$npx_husky" config --get core.hooksPath)" == ".husky" ]] || fail "npx overwrote hooksPath"
grep -q "left unchanged" /tmp/npx-husky.txt || fail "npx missing hooksPath warning"
pass "npx hooksPath"

echo
echo "=== npx recreates symlinks from a flattened tarball ==="
flat_src="$(mktemp -d)"
tar -xzf "$tgz" -C "$flat_src"
python3 - "$flat_src/package" "$ROOT/templates/symlinks.txt" <<'PY'
import os, sys
root, manifest = sys.argv[1], sys.argv[2]
for line in open(manifest, encoding="utf-8"):
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    rel = line.split()[0]
    link = os.path.join(root, rel)
    if os.path.lexists(link):
        if os.path.islink(link) or os.path.isfile(link):
            os.remove(link)
        else:
            import shutil
            shutil.rmtree(link)
    os.makedirs(os.path.dirname(link), exist_ok=True)
    with open(link, "w", encoding="utf-8") as fh:
        fh.write("flattened-not-a-link\n")
PY
flat_tgz="$pack/flattened.tgz"
tar -C "$flat_src" -czf "$flat_tgz" package
flat_dest="$(mktemp -d)"
npx_install "$flat_tgz" "$flat_dest" >/dev/null
assert_installed_links "$flat_dest"
grep -q 'flattened-not-a-link' "$flat_dest/.claude/skills/continue/SKILL.md" && fail "flattened skill bytes were copied"
grep -q 'flattened-not-a-link' "$flat_dest/.claude/agents/reviewer.md" && fail "flattened agent bytes were copied"
pass "npx recreates symlinks when the tarball flattened them"

echo
echo "=== npx node fallback ==="
node_empty="$(mktemp -d)"
AGENT_HANDOFF_KIT_NO_BASH=1 npx_install "$tgz" "$node_empty" >/dev/null
assert_installed_links "$node_empty"
grep -q "phase: bootstrap" "$node_empty/docs/continuity/STATUS.md" || fail "node fallback was not bootstrap"
node_pre="$(mktemp -d)"
printf '# Keep me\n\nOriginal agents.\n' > "$node_pre/AGENTS.md"
printf '# Claude local\nDo not clobber.\n' > "$node_pre/CLAUDE.md"
cp "$node_pre/CLAUDE.md" "$node_pre/CLAUDE.md.before"
AGENT_HANDOFF_KIT_NO_BASH=1 npx_install "$tgz" "$node_pre" >/dev/null
cmp -s "$node_pre/CLAUDE.md.before" "$node_pre/CLAUDE.md" || fail "node fallback overwrote CLAUDE.md"
grep -q 'Original agents.' "$node_pre/AGENTS.md" || fail "node fallback lost AGENTS.md"
count="$(grep -c "$marker" "$node_pre/AGENTS.md")"
[[ "$count" == "1" ]] || fail "node fallback protocol count is $count"
assert_installed_links "$node_pre"
pass "npx node fallback skips existing files"

echo
echo "=== node fallback dry-run and hooksPath ==="
node_dry="$(mktemp -d)"
printf 'keep\n' > "$node_dry/keep.txt"
AGENT_HANDOFF_KIT_NO_BASH=1 node "$ROOT/bin/cli.js" --dry-run --target "$node_dry" >/dev/null
[[ ! -e "$node_dry/AGENTS.md" ]] || fail "node dry-run created AGENTS.md"
[[ "$(cat "$node_dry/keep.txt")" == "keep" ]] || fail "node dry-run touched keep.txt"
node_hooks="$(mktemp -d)"
git -C "$node_hooks" init -q
git -C "$node_hooks" config user.email "test@example.com"
git -C "$node_hooks" config user.name "Continuity Test"
AGENT_HANDOFF_KIT_NO_BASH=1 node "$ROOT/bin/cli.js" --target "$node_hooks" >/dev/null
[[ "$(git -C "$node_hooks" config --get core.hooksPath)" == ".githooks" ]] || fail "node fallback did not set hooksPath"
node_husky="$(mktemp -d)"
git -C "$node_husky" init -q
git -C "$node_husky" config user.email "test@example.com"
git -C "$node_husky" config user.name "Continuity Test"
git -C "$node_husky" config core.hooksPath .husky
AGENT_HANDOFF_KIT_NO_BASH=1 node "$ROOT/bin/cli.js" --target "$node_husky" >/tmp/node-husky.txt
[[ "$(git -C "$node_husky" config --get core.hooksPath)" == ".husky" ]] || fail "node fallback overwrote hooksPath"
pass "node fallback dry-run and hooksPath"

echo
echo "=== results ==="
for name in "${RESULTS[@]}"; do
  echo "PASS: $name"
done
echo "install tests passed"
