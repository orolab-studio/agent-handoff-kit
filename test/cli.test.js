'use strict';

// Tests for the ahk command line. Run with: node --test test/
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
const { summarize } = require(path.join(ROOT, 'src', 'summary.js'));
const { reduce, initialState, tokenize } = require(path.join(ROOT, 'src', 'select.js'));

const VERSION = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8')).version;

function tmp() {
  return fs.mkdtempSync(path.join(os.tmpdir(), 'ahk-test-'));
}

function run(args, options = {}) {
  const result = spawnSync(process.execPath, [BIN, ...args], {
    encoding: 'utf8',
    input: '',
    env: { ...process.env, ...options.env },
    cwd: options.cwd,
  });
  return { code: result.status, out: result.stdout, err: result.stderr };
}

// A PATH with real bash, git, and python3 plus fake tool CLIs.
function fakePath(extra = []) {
  const dir = tmp();
  for (const name of ['bash', 'sh', 'git', 'python3', 'env', 'sed', 'grep', 'find', 'sort', 'head', 'tail', 'dirname', 'basename', 'cat', 'mktemp', 'wc', 'tr', 'cp', 'mv', 'ln', 'rm', 'mkdir', 'chmod', 'readlink', 'date', 'uname', 'awk', 'cut', 'tee', 'ls', 'rmdir']) {
    const found = spawnSync('sh', ['-c', `command -v ${name}`], { encoding: 'utf8' }).stdout.trim();
    if (found) fs.symlinkSync(found, path.join(dir, name));
  }
  for (const name of extra) {
    fs.writeFileSync(path.join(dir, name), '#!/bin/sh\nexit 0\n', { mode: 0o755 });
  }
  return dir;
}

test('--help prints the short command list', () => {
  const { code, out } = run(['--help']);
  assert.equal(code, 0);
  assert.equal(
    out,
    [
      'ahk setup    Install agent-handoff-kit and check your tools',
      'ahk check    Check the continuity state and the protocol files',
      'ahk status   Show the phase, health, and next task',
      '',
      'In the agent chat, type /continue',
      '',
    ].join('\n'),
  );
});

test('setup --help keeps the install and fallback instructions', () => {
  const { out } = run(['setup', '--help']);
  assert.match(out, /npx --yes @orolab\/agent-handoff-kit@latest setup/);
  assert.match(out, /npx github:orolab-studio\/agent-handoff-kit setup/);
  assert.match(out, /git ls-remote https:\/\/github.com\/orolab-studio\/agent-handoff-kit/);
  for (const flag of ['--tool', '--idea', '--reseed', '--force', '--patch-gitignore', '--chain-hooks', '--dry-run', '--verbose']) {
    assert.ok(out.includes(flag), `setup --help is missing ${flag}`);
  }
});

test('--version prints the package version', () => {
  assert.equal(run(['--version']).out.trim(), VERSION);
  assert.equal(run(['-v']).out.trim(), VERSION);
});

test('package bins are agent-handoff-kit and ahk', () => {
  const pkg = JSON.parse(fs.readFileSync(path.join(ROOT, 'package.json'), 'utf8'));
  assert.deepEqual(pkg.bin, { 'agent-handoff-kit': 'bin/cli.js', ahk: 'bin/cli.js' });
  assert.ok(pkg.files.includes('src'));
});

test('an unknown command exits 2 and suggests one', () => {
  const { code, err } = run(['chek']);
  assert.equal(code, 2);
  assert.match(err, /Unknown command: chek/);
  assert.match(err, /Did you mean: ahk check/);
});

test('an unknown flag exits 2', () => {
  assert.equal(run(['--nope']).code, 2);
  assert.equal(run(['check', '--idea', 'x']).code, 2);
  assert.equal(run(['setup', '--tool', 'vim']).code, 2);
});

test('setup prints the summary, doctor, and the next step', () => {
  const dir = tmp();
  const { code, out } = run(['setup', dir, '--tool', 'codex'], { env: { PATH: fakePath(['codex']) } });
  assert.equal(code, 0);
  const lines = out.trim().split('\n');
  assert.match(lines[0], /^\d+ created, 0 merged, 0 skipped \(--verbose lists files\)$/);
  assert.ok(lines.includes('doctor: ok') || lines.some((line) => line.startsWith('warn: not a git repo')));
  assert.equal(lines[lines.length - 1], 'Next: in the agent chat, type /continue');
  assert.equal(lines.filter((line) => line.startsWith('copy ')).length, 0);
});

test('bare flags behave as setup', () => {
  const viaFlags = tmp();
  const viaCommand = tmp();
  const env = { PATH: fakePath() };
  const a = run(['--target', viaFlags, '--idea', 'a shared grocery list'], { env });
  const b = run(['setup', '--target', viaCommand, '--idea', 'a shared grocery list'], { env });
  assert.equal(a.code, 0);
  assert.equal(a.out, b.out);
  assert.match(fs.readFileSync(path.join(viaFlags, 'docs/continuity/VISION.md'), 'utf8'), /a shared grocery list/);
});

test('the Node installer prints the same summary as bash', () => {
  const withBash = run(['setup', tmp(), '--tool', 'claude,cursor']);
  const withNode = run(['setup', tmp(), '--tool', 'claude,cursor'], { env: { AGENT_HANDOFF_KIT_NO_BASH: '1' } });
  assert.equal(withNode.code, 0);
  assert.equal(withNode.out, withBash.out);
  assert.match(withNode.err, /bash was not found/);
});

test('--verbose lists every file and a second run skips them all', () => {
  const dir = tmp();
  run(['setup', dir]);
  const again = run(['setup', dir, '--verbose']);
  assert.match(again.out, /^skip CLAUDE\.md \(exists\)$/m);
  assert.match(again.out, /^0 created, 0 merged, \d+ skipped$/m);
  assert.doesNotMatch(again.out, /--verbose lists files/);
});

test('--dry-run writes nothing and says so', () => {
  const dir = tmp();
  const { out } = run(['setup', dir, '--dry-run']);
  assert.match(out, /would be created/);
  assert.match(out, /Dry run: nothing was written\./);
  assert.deepEqual(fs.readdirSync(dir), []);
});

test('an existing AGENTS.md counts as merged', () => {
  const dir = tmp();
  fs.writeFileSync(path.join(dir, 'AGENTS.md'), '# Mine\n');
  const { out } = run(['setup', dir]);
  assert.match(out, /^\d+ created, 1 merged, \d+ skipped/m);
});

test('--tool installs only the files of that tool', () => {
  const dir = tmp();
  run(['setup', dir, '--tool', 'cursor']);
  assert.ok(fs.existsSync(path.join(dir, '.cursor/hooks.json')));
  assert.ok(fs.existsSync(path.join(dir, 'AGENTS.md')));
  assert.ok(fs.existsSync(path.join(dir, '.agents/skills/continue/SKILL.md')));
  assert.ok(!fs.existsSync(path.join(dir, 'CLAUDE.md')));
  assert.ok(!fs.existsSync(path.join(dir, '.claude')));
  assert.ok(!fs.existsSync(path.join(dir, 'templates/codex-hooks.json')));
  assert.equal(run(['check', dir]).code, 0);
});

test('check runs the continuity script and fails on a stale NOW.md', () => {
  const dir = tmp();
  run(['setup', dir]);
  const ok = run(['check', dir]);
  assert.equal(ok.code, 0);
  assert.match(ok.out, /continuity check ok/);
  const now = path.join(dir, 'docs/continuity/NOW.md');
  fs.writeFileSync(now, fs.readFileSync(now, 'utf8').replace('- task: T1', '- task: T9'));
  assert.equal(run(['check', dir]).code, 1);
});

test('check and status ask for setup when the kit is missing', () => {
  const dir = tmp();
  assert.equal(run(['check', dir]).code, 1);
  assert.match(run(['check', dir]).err, /Run: ahk setup/);
  assert.equal(run(['status', dir]).code, 1);
});

test('status prints the phase, health, and next task', () => {
  const dir = tmp();
  run(['setup', dir]);
  const { code, out } = run(['status', dir]);
  assert.equal(code, 0);
  assert.match(out, /^phase: bootstrap$/m);
  assert.match(out, /^next task: T1 /m);
  assert.match(out, /Next: in the agent chat, type \/continue/);
});

test('doctor passes with the tool CLI on PATH and names a missing one', () => {
  const dir = tmp();
  const present = run(['doctor', dir, '--tool', 'claude'], { env: { PATH: fakePath(['claude']) } });
  assert.equal(present.code, 0);
  assert.equal(present.out.trim().split('\n').pop(), 'doctor: ok');
  const missing = run(['doctor', dir, '--tool', 'claude'], { env: { PATH: fakePath() } });
  assert.equal(missing.code, 1);
  assert.match(missing.out, /doctor: missing claude\. Install: /);
});

test('the tool prompt installs what was picked', async () => {
  const dir = tmp();
  const stdin = new PassThrough();
  const stdout = new PassThrough();
  const stderr = new PassThrough();
  let text = '';
  stdout.on('data', (chunk) => {
    text += chunk;
  });
  const done = main(['setup', dir], { stdin, stdout, stderr, isTTY: true, cwd: dir });
  // Nothing is detected in an empty directory, so all three start selected.
  // Move to Claude Code, toggle it and Cursor off, and confirm: Codex only.
  stdin.write(' ');
  stdin.write('\u001b[B');
  stdin.write(' ');
  stdin.write('\r');
  const code = await done;
  assert.equal(code, 0);
  assert.match(text, /agent-handoff-kit setup/);
  assert.match(text, /✔ Tool: Codex/);
  assert.match(text, /Next: in the agent chat, type \/continue/);
  assert.ok(!fs.existsSync(path.join(dir, 'CLAUDE.md')));
  assert.ok(!fs.existsSync(path.join(dir, '.cursor')));
  assert.ok(fs.existsSync(path.join(dir, 'templates/codex-hooks.json')));
});

test('aborting the prompt writes nothing', async () => {
  const dir = tmp();
  const stdin = new PassThrough();
  const stdout = new PassThrough();
  const stderr = new PassThrough();
  stdout.resume();
  const done = main(['setup', dir], { stdin, stdout, stderr, isTTY: true, cwd: dir });
  stdin.write('\u0003');
  assert.equal(await done, 130);
  assert.deepEqual(fs.readdirSync(dir), []);
});

test('summarize counts actions and passes warnings through', () => {
  const lines = [
    'kit: /k',
    'target: /t',
    'copy AGENTS.md',
    'link .claude/skills/plan -> ../../.agents/skills/plan',
    'append AGENTS.md (existing file kept, protocol added)',
    'gitignore add .env',
    'gitignore add .venv',
    'skip README.md (exists)',
    'skip core.hooksPath (already .githooks)',
    'warning: core.hooksPath is \'.husky\'; left unchanged.',
    '  Enable them with:',
    'set core.hooksPath .githooks',
    'create VISION.md',
    'install done',
  ];
  const short = summarize(lines);
  assert.deepEqual(short.counts, { created: 3, merged: 2, skipped: 1, removed: 0, kept: 0 });
  assert.equal(short.hooks, 'Installed git hooks: core.hooksPath=.githooks');
  assert.match(short.text, /warning: core\.hooksPath/);
  assert.match(short.text, /^ {2}Enable them with:$/m);
  assert.doesNotMatch(short.text, /^copy /m);
  assert.match(short.text, /3 created, 2 merged, 1 skipped \(--verbose lists files\)$/);
  const long = summarize(lines, { verbose: true });
  assert.match(long.text, /^copy AGENTS\.md$/m);
  assert.match(long.text, /^kit: \/k$/m);
});

test('the select reducer toggles, moves, and requires one choice', () => {
  let state = initialState([{ value: 'a' }, { value: 'b' }], ['a']);
  state = reduce(state, 'down');
  state = reduce(state, 'space');
  assert.deepEqual([...state.selected].sort(), ['a', 'b']);
  state = reduce(reduce(state, 'space'), 'up');
  state = reduce(state, 'space');
  state = reduce(state, 'enter');
  assert.equal(state.done, false);
  assert.match(state.error, /Select at least one/);
  assert.deepEqual(tokenize('\u001b[A\u001b[B \r'), ['up', 'down', 'space', 'enter']);
});

test('every tool file in the install list has a tool entry and symlinks stay listed', () => {
  const read = (name) =>
    fs
      .readFileSync(path.join(ROOT, 'templates', name), 'utf8')
      .split('\n')
      .filter((line) => line.trim() && !line.startsWith('#'));
  const items = read('install-files.txt');
  const rules = read('tools.txt').map((line) => line.split(/\s+/));
  assert.ok(items.includes('templates/tools.txt'));
  for (const mcpConfig of ['.mcp.json', '.cursor/mcp.json', 'templates/codex-mcp.toml']) {
    assert.ok(items.includes(mcpConfig), `${mcpConfig} in install list`);
    assert.match(fs.readFileSync(path.join(ROOT, mcpConfig), 'utf8'), /mcp\.context7\.com\/mcp/);
  }
  for (const item of items) {
    const isToolPath = item === 'CLAUDE.md' || item === '.mcp.json' || item.startsWith('.claude/') || item.startsWith('.cursor/') || item === 'templates/codex-hooks.json' || item === 'templates/codex-mcp.toml';
    const owner = rules.find(([, rule]) => (rule.endsWith('/') ? item.startsWith(rule) : item === rule));
    assert.equal(Boolean(owner), isToolPath, `${item} tool entry`);
  }
});

test('setup installs the PR template with ticket, backlog, screenshot, and evidence sections', () => {
  const kit = fs.readFileSync(path.join(ROOT, '.github/PULL_REQUEST_TEMPLATE.md'), 'utf8');
  assert.deepEqual(kit.match(/^## .+$/gm), [
    '## Reference / Ticket',
    '## Backlog link',
    '## Summary',
    '## Acceptance',
    '## Screenshots / recordings (if any)',
    '## Evidence artifacts (if any)',
    '## Checklist',
  ]);
  const section = (name) => kit.split(`## ${name}`)[1].split('\n## ')[0];
  assert.match(section('Reference / Ticket'), /<!-- Required\./);
  assert.match(section('Backlog link'), /docs\/continuity\/BACKLOG\.md/);
  assert.match(section('Backlog link'), /T7/);
  assert.match(section('Screenshots / recordings (if any)'), /<!-- Optional\..*before and after/);
  assert.match(section('Evidence artifacts (if any)'), /<!-- Optional\..*Playwright traces/);
  for (const env of [{}, { AGENT_HANDOFF_KIT_NO_BASH: '1' }]) {
    const dir = tmp();
    assert.equal(run(['setup', dir, '--tool', 'codex'], { env }).code, 0);
    assert.equal(fs.readFileSync(path.join(dir, '.github/PULL_REQUEST_TEMPLATE.md'), 'utf8'), kit);
  }
});

test('setup leaves a PR template the repo already has under another name', () => {
  for (const env of [{}, { AGENT_HANDOFF_KIT_NO_BASH: '1' }]) {
    for (const own of ['.github/pull_request_template.md', 'docs/PULL_REQUEST_TEMPLATE.md', '.github/PULL_REQUEST_TEMPLATE/feature.md']) {
      const dir = tmp();
      fs.mkdirSync(path.dirname(path.join(dir, own)), { recursive: true });
      fs.writeFileSync(path.join(dir, own), '# Ours\n');
      const { code, out } = run(['setup', dir, '--tool', 'codex', '--verbose'], { env });
      assert.equal(code, 0);
      assert.match(out, /^skip \.github\/PULL_REQUEST_TEMPLATE\.md \(repo has its own PR template: /m);
      assert.equal(fs.readFileSync(path.join(dir, own), 'utf8'), '# Ours\n');
      const names = fs.existsSync(path.join(dir, '.github')) ? fs.readdirSync(path.join(dir, '.github')) : [];
      assert.ok(!names.includes('PULL_REQUEST_TEMPLATE.md'));
    }
  }
});
