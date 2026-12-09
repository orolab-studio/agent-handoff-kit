'use strict';

// Pruning of unselected tools, like specs-driven-kit: only unedited kit files go.
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { PassThrough } = require('node:stream');
const { test } = require('node:test');

const ROOT = path.resolve(__dirname, '..');
const BIN = path.join(ROOT, 'bin', 'cli.js');
const { main } = require(path.join(ROOT, 'src', 'cli.js'));
const MANIFEST = '.agents/handoff-kit-manifest.json';

function tmp() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ahk-prune-'));
  spawnSync('git', ['init', '-q', dir]);
  return dir;
}

function ahk(args, env = {}) {
  const result = spawnSync(process.execPath, [BIN, ...args], { encoding: 'utf8', input: '', env: { ...process.env, ...env } });
  assert.equal(result.status, 0, result.stderr + result.stdout);
  return result.stdout;
}

const has = (dir, rel) => {
  try {
    fs.lstatSync(path.join(dir, rel));
    return true;
  } catch {
    return false;
  }
};

test('setup writes a manifest of the files the kit installed', () => {
  const dir = tmp();
  ahk(['setup', dir]);
  const manifest = JSON.parse(fs.readFileSync(path.join(dir, MANIFEST), 'utf8'));
  assert.equal(manifest.version, 1);
  assert.match(manifest.files['CLAUDE.md'], /^[0-9a-f]{64}$/);
  assert.ok(manifest.files['.cursor/hooks.json']);
  assert.equal(manifest.files['.claude/skills/plan'], undefined, 'symlinks are not hashed');
});

test('--exact removes the unedited files of the other tools and reports the count', () => {
  const dir = tmp();
  ahk(['setup', dir]);
  const out = ahk(['setup', dir, '--tool', 'cursor', '--exact']);
  assert.match(out, /, \d+ removed \(--verbose lists files\)$/m);
  for (const gone of ['CLAUDE.md', '.claude', 'templates/codex-hooks.json']) assert.equal(has(dir, gone), false, gone);
  for (const stays of ['AGENTS.md', '.cursor/hooks.json', '.agents/skills/continue/SKILL.md', 'docs/continuity/STATUS.md']) {
    assert.ok(has(dir, stays), stays);
  }
  assert.equal(JSON.parse(fs.readFileSync(path.join(dir, MANIFEST), 'utf8')).files['CLAUDE.md'], undefined);
  const check = spawnSync(process.execPath, [BIN, 'check', dir], { encoding: 'utf8' });
  assert.equal(check.status, 0, check.stdout);
});

test('edited files stay and are reported as kept', () => {
  const dir = tmp();
  ahk(['setup', dir]);
  fs.appendFileSync(path.join(dir, '.claude/settings.json'), '\n');
  fs.appendFileSync(path.join(dir, 'CLAUDE.md'), '\nMy own note.\n');
  const out = ahk(['setup', dir, '--tool', 'codex', '--exact']);
  assert.match(out, /^kept \.claude\/settings\.json \(edited, not selected/m);
  assert.match(out, /^kept CLAUDE\.md /m);
  assert.match(out, /\d+ removed, 2 kept \(edited, not selected\)/);
  assert.ok(has(dir, '.claude/settings.json'));
  assert.equal(has(dir, '.claude/agents/planner.md'), false);
  assert.equal(has(dir, '.cursor'), false);
});

test('a file that matches the manifest hash is removed even when the kit copy changed', () => {
  const dir = tmp();
  ahk(['setup', dir]);
  // Simulate a file written by an older kit version: new bytes, recorded hash.
  const file = path.join(dir, '.cursor/hooks.json');
  const older = '{"hooks": {}}\n';
  fs.writeFileSync(file, older);
  const manifestPath = path.join(dir, MANIFEST);
  const manifest = JSON.parse(fs.readFileSync(manifestPath, 'utf8'));
  manifest.files['.cursor/hooks.json'] = require('node:crypto').createHash('sha256').update(older).digest('hex');
  fs.writeFileSync(manifestPath, JSON.stringify(manifest));
  ahk(['setup', dir, '--tool', 'claude', '--exact']);
  assert.equal(has(dir, '.cursor/hooks.json'), false);
});

test('a link that points somewhere else is kept', () => {
  const dir = tmp();
  ahk(['setup', dir]);
  fs.unlinkSync(path.join(dir, '.cursor/agents/planner.md'));
  fs.symlinkSync('../../README.md', path.join(dir, '.cursor/agents/planner.md'));
  const out = ahk(['setup', dir, '--tool', 'claude', '--exact']);
  assert.match(out, /^kept \.cursor\/agents\/planner\.md /m);
  assert.equal(has(dir, '.cursor/agents/tester.md'), false);
});

test('--dry-run lists the removals and deletes nothing', () => {
  const dir = tmp();
  ahk(['setup', dir]);
  const out = ahk(['setup', dir, '--tool', 'cursor', '--exact', '--dry-run']);
  assert.match(out, /^would remove CLAUDE\.md$/m);
  assert.match(out, /^would remove \.claude\/skills\/plan$/m);
  assert.match(out, /\d+ would be removed/);
  assert.ok(has(dir, 'CLAUDE.md'));
  assert.ok(has(dir, '.claude/skills/plan'));
});

test('--no-prune and a plain --tool keep the other tools', () => {
  const dir = tmp();
  ahk(['setup', dir]);
  const plain = ahk(['setup', dir, '--tool', 'cursor']);
  assert.doesNotMatch(plain, /removed/);
  assert.ok(has(dir, 'CLAUDE.md'));
  const kept = ahk(['setup', dir, '--tool', 'cursor', '--exact', '--no-prune']);
  assert.doesNotMatch(kept, /removed/);
  assert.ok(has(dir, '.claude/settings.json'));
});

test('the Node installer prunes the same way', () => {
  const dir = tmp();
  ahk(['setup', dir], { AGENT_HANDOFF_KIT_NO_BASH: '1' });
  ahk(['setup', dir, '--tool', 'codex', '--exact'], { AGENT_HANDOFF_KIT_NO_BASH: '1' });
  assert.equal(has(dir, '.claude'), false);
  assert.equal(has(dir, '.cursor'), false);
  assert.ok(has(dir, 'templates/codex-hooks.json'));
});

test('the tool prompt is exact: dropping a tool removes its files', async () => {
  const dir = tmp();
  ahk(['setup', dir]);
  const stdin = new PassThrough();
  const stdout = new PassThrough();
  let text = '';
  stdout.on('data', (chunk) => {
    text += chunk;
  });
  const done = main(['setup', dir], { stdin, stdout, stderr: new PassThrough(), isTTY: true, cwd: dir });
  // Claude and Cursor are detected and preselected. Toggle Cursor off.
  stdin.write('\u001b[B');
  stdin.write(' ');
  stdin.write('\r');
  assert.equal(await done, 0);
  assert.match(text, /✔ Tool: Claude Code/);
  assert.match(text, /\d+ removed/);
  assert.equal(has(dir, '.cursor'), false);
  assert.ok(has(dir, '.claude/settings.json'));
});

test('local state lines go into .gitignore once and own lines stay first', () => {
  const dir = tmp();
  fs.writeFileSync(path.join(dir, '.gitignore'), 'dist/\n.env');
  ahk(['setup', dir]);
  const first = fs.readFileSync(path.join(dir, '.gitignore'), 'utf8');
  assert.ok(first.startsWith('dist/\n.env\n'));
  assert.equal(first.split('\n').filter((line) => line === '.env').length, 1);
  for (const line of ['CLAUDE.local.md', '.claude/settings.local.json', '.local/', '!.env.example']) assert.ok(first.split('\n').includes(line), line);
  assert.ok(!first.includes('node_modules/'), 'the extras stay opt-in');
  ahk(['setup', dir]);
  assert.equal(fs.readFileSync(path.join(dir, '.gitignore'), 'utf8'), first);
});
