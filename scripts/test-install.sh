#!/usr/bin/env bash
# Install the kit into an empty directory and into a sample project, then check both.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

marker="continuity-protocol-""canonical"
fail() { echo "FAIL: $*" >&2; exit 1; }
RESULTS=()

# An existing .gitignore keeps its own lines first and gains the local-state
# block exactly once.
assert_gitignore_kept() {
  local before="$1"
  local file="$2"
  local size
  size="$(wc -c < "$before" | tr -d ' ')"
  [[ "$(head -c "$size" "$file")" == "$(cat "$before")" ]] || fail "$file lost or reordered its own lines"
  [[ "$(grep -c -F -x 'CLAUDE.local.md' "$file")" == "1" ]] || fail "$file does not list CLAUDE.local.md once"
  [[ "$(grep -c -F -x '# agent-handoff-kit: local and runtime state' "$file")" == "1" ]] || fail "$file local-state header is not there once"
}
pass() { echo "PASS: $1"; RESULTS+=("$1"); }

# A PATH that can run the kit scripts and does not include dart or flutter.
isolate_path() {
  local dest tool src
  dest="$(mktemp -d)"
  for tool in bash git find sed sort grep head dirname; do
    src="$(command -v "$tool" || true)"
    if [[ -n "$src" ]]; then
      ln -s "$src" "$dest/$tool"
    fi
  done
  printf '%s\n' "$dest"
}

hash_tree() {
  local root="$1"
  local out="$2"
  python3 - "$root" "$out" <<'PY'
import hashlib
import os
import sys

root, out = sys.argv[1], sys.argv[2]
rows = []
for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = [name for name in dirnames if name != ".git"]
    for name in filenames:
        path = os.path.join(dirpath, name)
        rel = os.path.relpath(path, root)
        digest = hashlib.sha256()
        with open(path, "rb") as handle:
            digest.update(handle.read())
        rows.append(rel + "\t" + digest.hexdigest())
rows.sort()
with open(out, "w", encoding="utf-8") as handle:
    handle.write("\n".join(rows) + ("\n" if rows else ""))
PY
}

assert_same_files() {
  local before="$1"
  local root="$2"
  python3 - "$before" "$root" <<'PY'
import hashlib
import os
import sys

before, root = sys.argv[1], sys.argv[2]
failed = False
for line in open(before, encoding="utf-8"):
    line = line.rstrip("\n")
    if not line:
        continue
    rel, digest = line.split("\t", 1)
    path = os.path.join(root, rel)
    if not os.path.isfile(path):
        print(f"missing {rel}")
        failed = True
        continue
    current = hashlib.sha256()
    with open(path, "rb") as handle:
        current.update(handle.read())
    if current.hexdigest() != digest:
        print(f"modified {rel}")
        failed = True
if failed:
    sys.exit(1)
PY
}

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
while IFS= read -r pattern; do
  grep -F -x -q -- "$pattern" .gitignore || fail "kit .gitignore is missing $pattern from the gitignore templates"
done < <(grep -h -E -v '^[[:space:]]*(#|$)' templates/gitignore.txt templates/gitignore-local.txt)
[[ -f .github/workflows/kit-selftest.yml ]] || fail "kit self-test workflow is missing"
grep -q 'scripts/test-install.sh' .github/workflows/kit-selftest.yml || fail "kit self-test does not run test-install.sh"
if grep -E -v '^[[:space:]]*(#|$)' templates/install-files.txt | grep -F -x -q 'scripts/test-install.sh'; then
  fail "install manifest still ships test-install.sh"
fi
if grep -E -v '^[[:space:]]*(#|$)' templates/install-files.txt | grep -F -q 'kit-selftest.yml'; then
  fail "install manifest ships kit-selftest.yml"
fi

# Release pipeline: semantic-release config and the workflows that drive it.
[[ -f .releaserc.json ]] || fail ".releaserc.json is missing"
node -e '
const rc = JSON.parse(require("fs").readFileSync(".releaserc.json", "utf8"));
const names = rc.plugins.map((p) => (Array.isArray(p) ? p[0] : p));
for (const n of ["commit-analyzer", "release-notes-generator", "changelog", "npm", "git", "github"]) {
  if (!names.includes("@semantic-release/" + n)) { console.error("missing plugin " + n); process.exit(1); }
}
if (JSON.stringify(rc.branches) !== JSON.stringify(["main"])) { console.error("branches must be [main]"); process.exit(1); }
const git = rc.plugins.find((p) => Array.isArray(p) && p[0] === "@semantic-release/git");
if (!/\[skip ci\]/.test(git[1].message)) { console.error("release commit must carry [skip ci]"); process.exit(1); }
' || fail ".releaserc.json does not describe the release pipeline"
grep -q 'branches: \[main\]' .github/workflows/release.yml || fail "release.yml must run on main"
grep -q 'id-token: write' .github/workflows/release.yml || fail "release.yml needs id-token: write"
grep -q 'contents: write' .github/workflows/release.yml || fail "release.yml needs contents: write"
grep -q 'NPM_CONFIG_PROVENANCE' .github/workflows/release.yml || fail "release.yml must publish with provenance"
# shellcheck disable=SC2016
grep -q 'NODE_AUTH_TOKEN: ${{ secrets.NPM_TOKEN }}' .github/workflows/release.yml || fail "release.yml must read secrets.NPM_TOKEN"
grep -q 'kit-selftest.yml' .github/workflows/release.yml || fail "release.yml must gate on the selftest"
grep -q 'continuity.yml' .github/workflows/release.yml || fail "release.yml must gate on continuity"
grep -q 'dry-run' .github/workflows/release-preview.yml || fail "release-preview.yml must be a dry run"
grep -q 'branches: \[develop, main\]' .github/workflows/kit-selftest.yml || fail "kit-selftest must run on PRs to develop and main"
if grep -E -v '^[[:space:]]*(#|$)' templates/install-files.txt | grep -F -q 'release-preview.yml'; then
  fail "install manifest ships release-preview.yml"
fi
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
[[ -x "$empty/scripts/test.sh" ]] || fail "scripts/test.sh was not installed executable"
[[ ! -e "$empty/scripts/test-install.sh" ]] || fail "test-install.sh was copied into the target"
[[ ! -e "$empty/.github/workflows/kit-selftest.yml" ]] || fail "kit-selftest.yml was copied into the target"
[[ ! -e "$empty/.github/workflows/release.yml" ]] || fail "release.yml was copied into the target"
grep -q 'mcp.context7.com' "$empty/.mcp.json" || fail "Context7 MCP missing from installed .mcp.json"
grep -q 'mcp.context7.com' "$empty/.cursor/mcp.json" || fail "Context7 MCP missing from installed .cursor/mcp.json"
grep -q 'mcp.context7.com' "$empty/templates/codex-mcp.toml" || fail "Context7 MCP missing from installed codex snippet"
grep -q 'check-continuity.sh' "$empty/.github/workflows/continuity.yml" || fail "installed workflow does not check continuity"
if grep -q 'test-install.sh' "$empty/.github/workflows/continuity.yml"; then
  fail "installed workflow runs test-install.sh"
fi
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
cp "$sample/.gitignore" "$sample/.gitignore.before"
git -C "$sample" init -q
git -C "$sample" config user.email "test@example.com"
git -C "$sample" config user.name "Continuity Test"
git -C "$sample" add README.md package.json src/index.js
git -C "$sample" commit -q -m "initial shop"

bash "$ROOT/install.sh" --target "$sample" | tee /tmp/sample-install.txt
cmp -s "$sample/CLAUDE.md.before" "$sample/CLAUDE.md" || fail "CLAUDE.md was overwritten"
grep -q "Keep jar counts in src/jars.js." "$sample/AGENTS.md" || fail "original AGENTS.md text was lost"
count="$(grep -c "$marker" "$sample/AGENTS.md")"
[[ "$count" == "1" ]] || fail "protocol appended $count times"
grep -q "npm run test" "$sample/docs/continuity/STATUS.md" || fail "package.json test script was not seeded"
grep -q "Sample shop" "$sample/docs/continuity/VISION.md" || fail "README title was not seeded"
assert_gitignore_kept "$sample/.gitignore.before" "$sample/.gitignore"
grep -q "node_modules/" /tmp/sample-install.txt || fail "gitignore suggestions were not printed"
[[ -f "$sample/.gitignore.continuity" ]] || fail "gitignore suggestion file was not written"
grep -q "node_modules/" "$sample/.gitignore.continuity" || fail "suggestion file missing a pattern"
if grep -q "CRUSH.local.md" "$sample/.gitignore"; then
  fail "existing .gitignore got the extras without --patch-gitignore"
fi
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
# The AWS documentation example is assembled at runtime so this file has no
# contiguous key for secret-scan.sh or a pre-commit hook to flag.
key_prefix="AKIA"
key_rest="IOSFODNN7EXAMPLE"
printf 'key=%s%s\n' "$key_prefix" "$key_rest" > "$leak/leak.txt"
printf 'hello\n' > "$leak/ok.txt"
printf 'key=%s%s secret-scan:allow\n' "$key_prefix" "$key_rest" > "$leak/allowed.txt"
printf 'key=%s%s\n' "$key_prefix" "$key_rest" > "$leak/ignored.txt"
printf '%s\n' 'ignored.txt' > "$leak/.secretscanignore"
set +e
bash "$ROOT/scripts/secret-scan.sh" --files "$leak/leak.txt" >/tmp/secret-hit.txt
secret_code=$?
set -e
[[ "$secret_code" -ne 0 ]] || fail "example AWS key should fail the secret scan"
bash "$ROOT/scripts/secret-scan.sh" --files "$leak/ok.txt" >/dev/null
bash "$ROOT/scripts/secret-scan.sh" --files "$leak/allowed.txt" >/dev/null
(cd "$leak" && bash "$ROOT/scripts/secret-scan.sh" --files ignored.txt >/dev/null)
set +e
grep -R -n -F --exclude-dir=.git -- "${key_prefix}${key_rest}" "$ROOT" >/tmp/secret-source.txt
secret_source=$?
set -e
if [[ "$secret_source" -eq 0 ]]; then
  cat /tmp/secret-source.txt >&2
  fail "kit source contains the AWS example key"
elif [[ "$secret_source" -ne 1 ]]; then
  fail "search for the AWS example key failed"
fi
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
printf -- '- test: flutter test\n' > "$push_repo/docs/continuity/STATUS.md"
tool_path="$(isolate_path)"
(cd "$push_repo" && PATH="$tool_path" bash "$ROOT/.githooks/pre-push" > /tmp/pre-push-flutter.txt)
grep -q "not installed" /tmp/pre-push-flutter.txt || fail "pre-push should skip a missing flutter"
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
grep -q "config core.hooksPath .githooks" /tmp/preset-hooks.txt || fail "missing command to enable hooks"
grep -q "core.hooksPath is '.husky'" "$preset/docs/continuity/STATUS.md" || fail "STATUS did not record the hooks warning"
grep -q "core.hooksPath is '.husky'" "$preset/docs/continuity/HANDOFF.md" || fail "HANDOFF did not record the hooks warning"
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
pkg_version="$(node -p 'require(process.argv[1]).version' "$ROOT/package.json")"
[[ "$(node "$ROOT/bin/cli.js" --version)" == "$pkg_version" ]] || fail "cli --version was not $pkg_version"
node "$ROOT/bin/cli.js" --help | grep -q '^ahk setup ' || fail "cli --help does not list setup"
node "$ROOT/bin/cli.js" --help | grep -q '^ahk check ' || fail "cli --help does not list check"
node "$ROOT/bin/cli.js" --help | grep -q 'In the agent chat, type /continue' || fail "cli --help does not name the agent command"
node "$ROOT/bin/cli.js" setup --help | grep -q 'npx github:orolab-studio/agent-handoff-kit' || fail "setup --help does not show the npx command"
node "$ROOT/bin/cli.js" setup --help | grep -q 'git ls-remote https://github.com/orolab-studio/agent-handoff-kit' || fail "setup --help missing the git access check"
node "$ROOT/bin/cli.js" setup --help | grep -q -- '--patch-gitignore' || fail "setup --help missing --patch-gitignore"
node "$ROOT/bin/cli.js" setup --help | grep -q -- '--tool' || fail "setup --help missing --tool"
bash "$ROOT/install.sh" --help | grep -q -- '--chain-hooks' || fail "install.sh --help missing --chain-hooks"
bash "$ROOT/install.sh" --help | grep -q -- '--tool' || fail "install.sh --help missing --tool"
[[ "$(node -p 'Object.keys(require(process.argv[1]).bin).sort().join(",")' "$ROOT/package.json")" == "agent-handoff-kit,ahk" ]] || fail "package bins are not agent-handoff-kit and ahk"
pack="$(mktemp -d)"; echo "{}" > "$pack/package.json"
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
  package/src/cli.js \
  package/src/install-node.js \
  package/src/select.js \
  package/src/summary.js \
  package/src/doctor.js \
  package/templates/tools.txt \
  package/scripts/check-continuity.sh \
  package/install.sh \
  package/package.json \
  package/AGENTS.md \
  package/CLAUDE.md \
  package/templates/gitignore.txt \
  package/templates/gitignore-local.txt \
  package/src/prune.js \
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
  package/scripts/test.sh \
  package/PUBLISHING.md \
  package/.github/workflows/kit-selftest.yml \
  package/.github/workflows/release.yml \
  package/templates/symlinks.txt \
  package/templates/install-files.txt \
  package/docs/SOURCES.md \
  package/README.md
do
  grep -F -x -q "$item" "$pack/list.txt" || fail "tarball missing $item"
done
tar -xOf "$tgz" package/templates/install-files.txt > "$pack/manifest.txt"
if grep -E -v '^[[:space:]]*(#|$)' "$pack/manifest.txt" | grep -F -x -q 'scripts/test-install.sh'; then
  fail "packed manifest installs test-install.sh"
fi
if grep -E -v '^[[:space:]]*(#|$)' "$pack/manifest.txt" | grep -F -q 'kit-selftest.yml'; then
  fail "packed manifest installs kit-selftest.yml"
fi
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
[[ ! -e "$empty_npx/scripts/test-install.sh" ]] || fail "npx copied test-install.sh"
[[ ! -e "$empty_npx/.github/workflows/kit-selftest.yml" ]] || fail "npx copied kit-selftest.yml"
[[ -x "$empty_npx/scripts/test.sh" ]] || fail "npx did not install scripts/test.sh"
if grep -q 'test-install.sh' "$empty_npx/.github/workflows/continuity.yml"; then
  fail "npx workflow runs test-install.sh"
fi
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
cp "$pre_npx/.gitignore" "$pre_npx/.gitignore.before"
npx_install "$tgz" "$pre_npx" | tee /tmp/npx-gi.txt
cmp -s "$pre_npx/CLAUDE.md.before" "$pre_npx/CLAUDE.md" || fail "npx overwrote CLAUDE.md"
cmp -s "$pre_npx/README.md.before" "$pre_npx/README.md" || fail "npx overwrote README.md"
grep -q 'Original agents.' "$pre_npx/AGENTS.md" || fail "npx lost the original AGENTS.md text"
head -n 1 "$pre_npx/AGENTS.md" | grep -q '# Keep me' || fail "npx replaced the AGENTS.md heading"
count="$(grep -c "$marker" "$pre_npx/AGENTS.md")"
[[ "$count" == "1" ]] || fail "npx protocol count is $count"
assert_gitignore_kept "$pre_npx/.gitignore.before" "$pre_npx/.gitignore"
grep -q 'node_modules/' /tmp/npx-gi.txt || fail "npx did not print gitignore suggestions"
[[ -f "$pre_npx/.gitignore.continuity" ]] || fail "npx did not write .gitignore.continuity"
grep -q 'node_modules/' "$pre_npx/.gitignore.continuity" || fail "npx suggestion file missing a pattern"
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
grep -q "config core.hooksPath .githooks" /tmp/npx-husky.txt || fail "npx missing command to enable hooks"
grep -q "core.hooksPath is '.husky'" "$npx_husky/docs/continuity/STATUS.md" || fail "npx STATUS did not record the hooks warning"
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
grep -q "left unchanged" /tmp/node-husky.txt || fail "node fallback missing hooksPath warning"
grep -q "config core.hooksPath .githooks" /tmp/node-husky.txt || fail "node fallback missing command to enable hooks"
grep -q "core.hooksPath is '.husky'" "$node_husky/docs/continuity/HANDOFF.md" || fail "node fallback HANDOFF did not record the hooks warning"
pass "node fallback dry-run and hooksPath"

echo
echo "=== scan manifests ==="
python3 - "$ROOT" <<'PY'
import json
import subprocess
import tempfile
import textwrap
from pathlib import Path
import sys

root = Path(sys.argv[1])
script = str(root / "scripts" / "scan_repo.py")
base = Path(tempfile.mkdtemp())

def scan(path: Path) -> dict:
    out = subprocess.check_output(["python3", script, str(path)], text=True)
    return json.loads(out)

def expect(path: Path, build: str, test: str, lint: str, note: str) -> None:
    data = scan(path)
    cmds = data["commands"]
    assert cmds["build"] == build, (path.name, cmds)
    assert cmds["test"] == test, (path.name, cmds)
    assert cmds["lint"] == lint, (path.name, cmds)
    assert note in data["command_note"], (path.name, data["command_note"])

flutter = base / "flutter"
(flutter / "lib").mkdir(parents=True)
(flutter / "pubspec.yaml").write_text(textwrap.dedent("""\
    name: daily_logic
    environment:
      sdk: ^3.5.0
    dependencies:
      flutter:
        sdk: flutter
    dev_dependencies:
      flutter_test:
        sdk: flutter
    """), encoding="utf-8")
(flutter / "lib" / "main.dart").write_text("void main() {}\n", encoding="utf-8")
expect(flutter, "none", "flutter test", "flutter analyze", "Flutter")
assert scan(flutter)["commands"]["format"] == "dart format"
for platform, build in (("android", "flutter build apk"), ("ios", "flutter build ios --no-codesign"), ("web", "flutter build web")):
    (flutter / platform).mkdir()
    expect(flutter, build, "flutter test", "flutter analyze", "Flutter")
    (flutter / platform).rmdir()

pure = base / "dart_pkg"
pure.mkdir()
(pure / "pubspec.yaml").write_text("name: flutter_utils\nenvironment:\n  sdk: ^3.5.0\n", encoding="utf-8")
expect(pure, "none", "dart test", "dart analyze", "Dart")

ruby = base / "ruby"
ruby.mkdir()
(ruby / "Gemfile").write_text('gem "rspec"\ngem "rubocop"\n', encoding="utf-8")
expect(ruby, "none", "bundle exec rspec", "bundle exec rubocop", "Gemfile")

gradle = base / "gradle"
gradle.mkdir()
(gradle / "build.gradle.kts").write_text("plugins {}\n", encoding="utf-8")
(gradle / "gradlew").write_text("#!/bin/sh\n", encoding="utf-8")
expect(gradle, "./gradlew build", "./gradlew test", "none", "build.gradle.kts")

maven = base / "maven"
maven.mkdir()
(maven / "pom.xml").write_text("<project></project>\n", encoding="utf-8")
expect(maven, "mvn -q -DskipTests package", "mvn -q test", "none", "pom.xml")

both = base / "bothjvm"
both.mkdir()
(both / "build.gradle").write_text("// gradle\n", encoding="utf-8")
(both / "pom.xml").write_text("<project></project>\n", encoding="utf-8")
both_data = scan(both)
assert both_data["commands"]["build"] == "gradle build", both_data
assert "pom.xml also present" in both_data["command_note"], both_data

cs = base / "dotnet"
cs.mkdir()
(cs / "App.csproj").write_text("<Project></Project>\n", encoding="utf-8")
expect(cs, "dotnet build", "dotnet test", "none", "App.csproj")

swift = base / "swift"
swift.mkdir()
(swift / "Package.swift").write_text("// swift-tools-version:5.9\n", encoding="utf-8")
expect(swift, "swift build", "swift test", "none", "Package.swift")

php = base / "php"
php.mkdir()
(php / "composer.json").write_text(json.dumps({"scripts": {"test": "phpunit"}}), encoding="utf-8")
expect(php, "none", "composer test", "none", "composer.json")

go = base / "go"
go.mkdir()
(go / "go.mod").write_text("module example.com/demo\n\ngo 1.22\n", encoding="utf-8")
expect(go, "go build ./...", "go test ./...", "none", "go.mod")

cargo = base / "cargo"
cargo.mkdir()
(cargo / "Cargo.toml").write_text('[package]\nname = "demo"\nversion = "0.1.0"\n', encoding="utf-8")
expect(cargo, "cargo build", "cargo test", "none", "Cargo.toml")

py = base / "py"
(py / "tests").mkdir(parents=True)
(py / "pyproject.toml").write_text("[project]\nname = 'demo'\n", encoding="utf-8")
expect(py, "none", "python -m pytest", "none", "Python")

node_app = base / "nodeapp"
node_app.mkdir()
(node_app / "package.json").write_text(json.dumps({"scripts": {"test": "vitest", "build": "tsc"}}), encoding="utf-8")
(node_app / "pubspec.yaml").write_text("name: side\n", encoding="utf-8")
node_data = scan(node_app)
assert node_data["commands"]["test"] == "npm run test", node_data
assert node_data["commands"]["build"] == "npm run build", node_data
assert any("pubspec.yaml" in item for item in node_data["also_detected"]), node_data

empty = base / "empty"
empty.mkdir()
empty_data = scan(empty)
assert empty_data["commands"] == {"build": "none", "test": "none", "lint": "none"}, empty_data
print("scan manifests ok")
PY
pass "scan manifests"

echo
echo "=== dart lint skips when the tools are missing ==="
dart_repo="$(mktemp -d)"
git -C "$dart_repo" init -q
mkdir -p "$dart_repo/lib"
printf 'void main() {}\n' > "$dart_repo/lib/main.dart"
cat > "$dart_repo/pubspec.yaml" <<'EOF'
name: daily_logic
dependencies:
  flutter:
    sdk: flutter
EOF
tool_path="$(isolate_path)"
(cd "$dart_repo" && PATH="$tool_path" bash "$ROOT/scripts/lint.sh" > /tmp/dart-lint.txt)
grep -q "skip dart format (not installed)" /tmp/dart-lint.txt || fail "lint did not skip dart format"
grep -q "skip flutter analyze (not installed)" /tmp/dart-lint.txt || fail "lint did not skip flutter analyze"
grep -q "skip dart analyze (not installed)" /tmp/dart-lint.txt || fail "lint did not skip dart analyze"
(cd "$dart_repo" && PATH="$tool_path" bash "$ROOT/scripts/format.sh" > /tmp/dart-format.txt)
grep -q "skip dart format (not installed)" /tmp/dart-format.txt || fail "format did not skip dart format"
pure_dart="$(mktemp -d)"
git -C "$pure_dart" init -q
printf 'void main() {}\n' > "$pure_dart/main.dart"
(cd "$pure_dart" && PATH="$tool_path" bash "$ROOT/scripts/lint.sh" > /tmp/pure-dart-lint.txt)
grep -q "skip dart analyze (not installed)" /tmp/pure-dart-lint.txt || fail "pure dart lint did not skip dart analyze"
if grep -q "skip flutter analyze" /tmp/pure-dart-lint.txt; then
  fail "pure dart lint mentioned flutter analyze"
fi
pass "dart lint skips missing tools"

echo
echo "=== scripts/test.sh ==="
test_repo="$(mktemp -d)"
mkdir -p "$test_repo/scripts" "$test_repo/docs/continuity"
cp "$ROOT/scripts/test.sh" "$test_repo/scripts/test.sh"
chmod +x "$test_repo/scripts/test.sh"
printf -- '- test: none\n' > "$test_repo/docs/continuity/STATUS.md"
bash "$test_repo/scripts/test.sh" > /tmp/test-none.txt
grep -q "no test command" /tmp/test-none.txt || fail "test.sh did not skip none"
printf -- '- test: flutter test\n' > "$test_repo/docs/continuity/STATUS.md"
PATH="$tool_path" bash "$test_repo/scripts/test.sh" > /tmp/test-flutter.txt
grep -q "not installed" /tmp/test-flutter.txt || fail "test.sh did not skip a missing flutter"
printf -- '- test: false\n' > "$test_repo/docs/continuity/STATUS.md"
set +e
bash "$test_repo/scripts/test.sh" >/tmp/test-false.txt 2>&1
test_false=$?
set -e
[[ "$test_false" -ne 0 ]] || fail "test.sh should fail when the command fails"
pass "scripts/test.sh"

echo
echo "=== gitignore is not patched unless asked ==="
gi="$(mktemp -d)"
printf 'local-only\n' > "$gi/.gitignore"
cp "$gi/.gitignore" /tmp/gi-before.txt
bash "$ROOT/install.sh" --dry-run --target "$gi" > /tmp/gi-dry.txt
cmp -s /tmp/gi-before.txt "$gi/.gitignore" || fail "dry-run modified .gitignore"
[[ ! -e "$gi/.gitignore.continuity" ]] || fail "dry-run wrote .gitignore.continuity"
grep -q "would write .gitignore.continuity" /tmp/gi-dry.txt || fail "dry-run did not mention the suggestion file"
bash "$ROOT/install.sh" --target "$gi" > /tmp/gi-install.txt
assert_gitignore_kept /tmp/gi-before.txt "$gi/.gitignore"
cp "$gi/.gitignore" /tmp/gi-after.txt
bash "$ROOT/install.sh" --target "$gi" >/dev/null
cmp -s /tmp/gi-after.txt "$gi/.gitignore" || fail "a second install changed .gitignore again"
[[ -f "$gi/.gitignore.continuity" ]] || fail "suggestion file missing"
grep -q "node_modules/" "$gi/.gitignore.continuity" || fail "suggestion missing pattern"
patched="$(mktemp -d)"
printf 'local-only\n' > "$patched/.gitignore"
bash "$ROOT/install.sh" --target "$patched" --patch-gitignore >/tmp/gi-patch.txt
grep -q "local-only" "$patched/.gitignore" || fail "patch dropped the original line"
grep -q "CRUSH.local.md" "$patched/.gitignore" || fail "patch did not append"
[[ ! -e "$patched/.gitignore.continuity" ]] || fail "patch also wrote a suggestion file"
pass "gitignore left intact unless patched"

echo
echo "=== chain hooks without overwriting ==="
chain="$(mktemp -d)"
git -C "$chain" init -q
git -C "$chain" config user.email "test@example.com"
git -C "$chain" config user.name "Continuity Test"
mkdir -p "$chain/.husky"
printf '#!/bin/sh\necho original\n' > "$chain/.husky/pre-commit"
chmod +x "$chain/.husky/pre-commit"
cp "$chain/.husky/pre-commit" "$chain/.husky/pre-commit.before"
git -C "$chain" config core.hooksPath .husky
bash "$ROOT/install.sh" --target "$chain" --chain-hooks > /tmp/chain.txt
cmp -s "$chain/.husky/pre-commit.before" "$chain/.husky/pre-commit" || fail "chain overwrote pre-commit"
[[ -x "$chain/.husky/commit-msg" ]] || fail "commit-msg wrapper missing"
[[ -x "$chain/.husky/pre-push" ]] || fail "pre-push wrapper missing"
grep -q '.githooks/commit-msg' "$chain/.husky/commit-msg" || fail "commit-msg wrapper does not call .githooks"
grep -q '.githooks/pre-push' "$chain/.husky/pre-push" || fail "pre-push wrapper does not call .githooks"
[[ "$(git -C "$chain" config --get core.hooksPath)" == ".husky" ]] || fail "chain changed hooksPath"
msg="$(mktemp)"
printf 'wip\n' > "$msg"
set +e
(cd "$chain" && bash .husky/commit-msg "$msg" >/tmp/chain-msg.txt 2>&1)
chain_code=$?
set -e
[[ "$chain_code" -ne 0 ]] || fail "chained commit-msg should reject a bad subject"
bash "$ROOT/install.sh" --target "$chain" --chain-hooks >/tmp/chain2.txt
grep -q "skip chain pre-commit" /tmp/chain2.txt || fail "second chain did not skip existing pre-commit"
grep -q "skip chain commit-msg" /tmp/chain2.txt || fail "second chain did not skip existing commit-msg"
cmp -s "$chain/.husky/pre-commit.before" "$chain/.husky/pre-commit" || fail "second chain overwrote pre-commit"
missing="$(mktemp -d)"
git -C "$missing" init -q
git -C "$missing" config user.email "test@example.com"
git -C "$missing" config user.name "Continuity Test"
git -C "$missing" config core.hooksPath .missing-hooks
bash "$ROOT/install.sh" --target "$missing" --chain-hooks > /tmp/chain-missing.txt
grep -q "does not exist" /tmp/chain-missing.txt || fail "missing hooks dir was not reported"
[[ ! -d "$missing/.missing-hooks" ]] || fail "chain created a missing hooks directory"
pass "chain hooks"

echo
echo "=== node fallback gitignore and chain ==="
node_gi="$(mktemp -d)"
printf 'keep-local\n' > "$node_gi/.gitignore"
cp "$node_gi/.gitignore" /tmp/node-gi-before.txt
AGENT_HANDOFF_KIT_NO_BASH=1 node "$ROOT/bin/cli.js" --target "$node_gi" >/tmp/node-gi.txt
assert_gitignore_kept /tmp/node-gi-before.txt "$node_gi/.gitignore"
grep -q "node_modules/" "$node_gi/.gitignore.continuity" || fail "node fallback did not write suggestions"
node_chain="$(mktemp -d)"
git -C "$node_chain" init -q
git -C "$node_chain" config user.email "test@example.com"
git -C "$node_chain" config user.name "Continuity Test"
mkdir -p "$node_chain/.husky"
printf '#!/bin/sh\necho original\n' > "$node_chain/.husky/pre-commit"
chmod +x "$node_chain/.husky/pre-commit"
cp "$node_chain/.husky/pre-commit" /tmp/node-hook-before.txt
git -C "$node_chain" config core.hooksPath .husky
AGENT_HANDOFF_KIT_NO_BASH=1 node "$ROOT/bin/cli.js" --target "$node_chain" --chain-hooks >/tmp/node-chain.txt
cmp -s /tmp/node-hook-before.txt "$node_chain/.husky/pre-commit" || fail "node chain overwrote pre-commit"
grep -q '.githooks/commit-msg' "$node_chain/.husky/commit-msg" || fail "node chain did not wrap commit-msg"
grep -q "left unchanged" /tmp/node-chain.txt || fail "node chain missing warning"
grep -q "config core.hooksPath .githooks" "$node_chain/docs/continuity/STATUS.md" || fail "node seed did not record hooks"
[[ "$(git -C "$node_chain" config --get core.hooksPath)" == ".husky" ]] || fail "node chain changed hooksPath"
pass "node fallback gitignore and chain"

echo
echo "=== ahk commands ==="
node --test "$ROOT"/test/*.test.js || fail "node --test test/*.test.js failed"
tool_dir="$(mktemp -d)"
bash "$ROOT/install.sh" --target "$tool_dir" --tool cursor >/dev/null
[[ -f "$tool_dir/.cursor/hooks.json" ]] || fail "--tool cursor did not install .cursor/hooks.json"
[[ ! -e "$tool_dir/.claude" && ! -e "$tool_dir/CLAUDE.md" ]] || fail "--tool cursor installed Claude files"
[[ -f "$tool_dir/AGENTS.md" && -f "$tool_dir/.agents/skills/continue/SKILL.md" ]] || fail "--tool cursor dropped shared files"
bash "$tool_dir/scripts/check-continuity.sh" >/dev/null || fail "check failed for a cursor-only install"
set +e
bash "$ROOT/install.sh" --target "$(mktemp -d)" --tool vim >/dev/null 2>&1
tool_code=$?
set -e
[[ "$tool_code" -eq 2 ]] || fail "unknown --tool exited $tool_code, expected 2"
pack_dir="$(dirname "$tgz")"
pack_base="$(basename "$tgz")"
ahk_dir="$(mktemp -d)"
(cd "$pack_dir" && npx --yes "./$pack_base" setup "$ahk_dir" --tool codex) | tee /tmp/ahk-setup.txt
grep -q 'Next: in the agent chat, type /continue' /tmp/ahk-setup.txt || fail "npx setup did not end with the next step"
[[ -f "$ahk_dir/templates/codex-hooks.json" && ! -e "$ahk_dir/.cursor" ]] || fail "npx setup --tool codex installed the wrong files"
(cd "$pack_dir" && npx --yes -p "./$pack_base" ahk check "$ahk_dir") | grep -q 'continuity check ok' || fail "ahk check failed after npx setup"
(cd "$pack_dir" && npx --yes -p "./$pack_base" ahk --help) | grep -q '^ahk setup ' || fail "the ahk bin did not print help"
pass "ahk commands"

echo
echo "=== flutter repo via npm pack ==="
flutter="$(mktemp -d)"
mkdir -p "$flutter/lib" "$flutter/.husky" "$flutter/android"
cat > "$flutter/pubspec.yaml" <<'EOF'
name: daily_logic
environment:
  sdk: ^3.5.0
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  flutter_test:
    sdk: flutter
EOF
printf 'void main() {}\n' > "$flutter/lib/main.dart"
printf 'build/\n' > "$flutter/.gitignore"
printf '# Daily Logic\n\nA flutter app.\n' > "$flutter/README.md"
printf '#!/bin/sh\necho husky\n' > "$flutter/.husky/pre-commit"
chmod +x "$flutter/.husky/pre-commit"
git -C "$flutter" init -q
git -C "$flutter" config user.email "test@example.com"
git -C "$flutter" config user.name "Continuity Test"
git -C "$flutter" config core.hooksPath .husky
hash_tree "$flutter" /tmp/flutter-before.txt
# .gitignore is expected to gain the local-state block; it is checked on its own below.
awk -F '\t' '$1 != ".gitignore"' /tmp/flutter-before.txt > /tmp/flutter-before-files.txt
cp "$flutter/.gitignore" /tmp/flutter-gitignore-before.txt
npx_install "$tgz" "$flutter" > /tmp/flutter-install.txt
assert_same_files /tmp/flutter-before-files.txt "$flutter"
assert_gitignore_kept /tmp/flutter-gitignore-before.txt "$flutter/.gitignore"
grep -q '^- build: flutter build apk$' "$flutter/docs/continuity/STATUS.md" || fail "flutter build apk was not seeded"
grep -q '^- test: flutter test$' "$flutter/docs/continuity/STATUS.md" || fail "flutter test was not seeded"
grep -q '^- lint: flutter analyze$' "$flutter/docs/continuity/STATUS.md" || fail "flutter analyze was not seeded"
grep -q "left unchanged" /tmp/flutter-install.txt || fail "flutter install did not warn about hooksPath"
grep -q "config core.hooksPath .githooks" /tmp/flutter-install.txt || fail "flutter install missing enable command"
grep -q "core.hooksPath is '.husky'" "$flutter/docs/continuity/STATUS.md" || fail "STATUS missing hooks warning"
grep -q "core.hooksPath is '.husky'" "$flutter/docs/continuity/HANDOFF.md" || fail "HANDOFF missing hooks warning"
[[ "$(git -C "$flutter" config --get core.hooksPath)" == ".husky" ]] || fail "flutter hooksPath changed"
grep -q 'check-continuity.sh' "$flutter/.github/workflows/continuity.yml" || fail "installed workflow missing continuity check"
if grep -q 'test-install.sh' "$flutter/.github/workflows/continuity.yml"; then
  fail "installed workflow runs test-install.sh"
fi
if grep -E -q 'bash scripts/lint\.sh[[:space:]]*$' "$flutter/.github/workflows/continuity.yml"; then
  fail "installed workflow lints the whole tree"
fi
[[ ! -e "$flutter/.github/workflows/kit-selftest.yml" ]] || fail "kit-selftest.yml was installed"
[[ ! -e "$flutter/.github/workflows/release.yml" ]] || fail "release.yml was installed"
[[ ! -e "$flutter/scripts/test-install.sh" ]] || fail "test-install.sh was installed"
[[ -f "$flutter/.gitignore.continuity" ]] || fail "flutter suggestion file missing"
if grep -q 'CRUSH.local.md' "$flutter/.gitignore"; then
  fail "flutter .gitignore got the extras without --patch-gitignore"
fi
flutter_files=()
while IFS= read -r path; do
  [[ -n "$path" ]] && flutter_files+=("$path")
done < <(cd "$flutter" && find . -type f -not -path './.git/*' -printf '%P\n')
(cd "$flutter" && bash scripts/secret-scan.sh --files "${flutter_files[@]}")
set +e
grep -R -n -F --exclude-dir=.git -- "${key_prefix}${key_rest}" "$flutter" >/tmp/flutter-secret.txt
flutter_secret=$?
set -e
if [[ "$flutter_secret" -eq 0 ]]; then
  cat /tmp/flutter-secret.txt >&2
  fail "installed flutter tree contains the AWS example key"
elif [[ "$flutter_secret" -ne 1 ]]; then
  fail "search of the installed tree failed"
fi
pass "flutter repo via npm pack"

echo
echo "=== results ==="
for name in "${RESULTS[@]}"; do
  echo "PASS: $name"
done
echo "install tests passed"
