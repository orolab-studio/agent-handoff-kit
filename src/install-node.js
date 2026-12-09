'use strict';

// Installs the continuity kit with Node when bash is not available. It prints
// the same action lines as scripts/install.sh, skips existing files, and
// recreates the symlinks listed in templates/symlinks.txt.

const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const KIT = path.resolve(__dirname, '..');
let log = console.log;
const TOOL_NAMES = ['claude', 'cursor', 'codex'];
const SENTINEL = 'continuity-protocol-' + 'canonical';

function fail(message, code) {
  console.error(message);
  process.exit(code);
}

function readManifest(name) {
  const file = path.join(KIT, 'templates', name);
  if (!fs.existsSync(file)) {
    fail(`error: kit is missing templates/${name}`, 1);
  }
  return fs.readFileSync(file, 'utf8').split(/\r?\n/);
}

function loadItems() {
  const items = [];
  for (const raw of readManifest('install-files.txt')) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    items.push(line);
  }
  if (items.length === 0) fail('error: templates/install-files.txt is empty', 1);
  return items;
}

function loadLinks() {
  const links = new Map();
  for (const raw of readManifest('symlinks.txt')) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const parts = line.split(/\s+/);
    if (parts.length < 2) fail(`error: bad symlink entry: ${line}`, 1);
    links.set(parts[0], parts[1]);
  }
  return links;
}

function loadToolRules() {
  const rules = [];
  for (const raw of readManifest('tools.txt')) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const parts = line.split(/\s+/);
    if (parts.length < 2) fail(`error: bad tools entry: ${line}`, 1);
    rules.push({ tool: parts[0], path: parts[1] });
  }
  return rules;
}

// The tool an item belongs to, or '' for a shared file.
function itemTool(rules, rel) {
  for (const rule of rules) {
    if (rule.path.endsWith('/') ? rel.startsWith(rule.path) : rel === rule.path) return rule.tool;
  }
  return '';
}

function exists(filePath) {
  try {
    fs.lstatSync(filePath);
    return true;
  } catch (err) {
    if (err && err.code === 'ENOENT') return false;
    throw err;
  }
}

function isFile(filePath) {
  try {
    return fs.statSync(filePath).isFile();
  } catch (err) {
    if (err && err.code === 'ENOENT') return false;
    throw err;
  }
}

function findPython() {
  for (const bin of ['python3', 'python']) {
    const result = spawnSync(bin, ['-c', 'import sys; raise SystemExit(0 if sys.version_info[0] >= 3 else 1)'], {
      stdio: 'ignore',
    });
    if (result.status === 0) return bin;
  }
  return null;
}

function resolvedLink(rel, linkTarget) {
  if (path.isAbsolute(linkTarget)) {
    fail(`error: symlink target for ${rel} must be relative`, 1);
  }
  const resolved = path.resolve(KIT, path.normalize(path.join(path.dirname(rel), linkTarget)));
  const root = path.resolve(KIT) + path.sep;
  if (resolved !== path.resolve(KIT) && !resolved.startsWith(root)) {
    fail(`error: symlink target for ${rel} escapes the kit`, 1);
  }
  return resolved;
}

function copyFile(src, dest) {
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  fs.copyFileSync(src, dest);
  fs.chmodSync(dest, fs.statSync(src).mode & 0o777);
}

function copyFallback(resolved, dest) {
  fs.cpSync(resolved, dest, { recursive: true, dereference: true });
  if (fs.statSync(resolved).isFile()) {
    fs.chmodSync(dest, fs.statSync(resolved).mode & 0o777);
  }
}

function installSymlink(rel, linkTarget, dest) {
  const resolved = resolvedLink(rel, linkTarget);
  if (!exists(resolved)) {
    fail(`error: kit is missing symlink target for ${rel} (${linkTarget})`, 1);
  }
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  const type = fs.statSync(resolved).isDirectory() ? 'dir' : 'file';
  try {
    fs.symlinkSync(linkTarget, dest, type);
    log(`link ${rel} -> ${linkTarget}`);
  } catch (err) {
    const code = err && err.code;
    if (code !== 'EPERM' && code !== 'ENOTSUP' && code !== 'EACCES') throw err;
    log(`warning: could not symlink ${rel} (${code}); copied the target instead`);
    copyFallback(resolved, dest);
  }
}

function appendProtocol(dest, src, dryRun) {
  const body = fs.readFileSync(dest, 'utf8');
  if (body.includes(SENTINEL)) {
    log('skip AGENTS.md (protocol already present)');
    return;
  }
  if (dryRun) {
    log('would append protocol to AGENTS.md');
    return;
  }
  const protocol = fs.readFileSync(src, 'utf8');
  fs.appendFileSync(
    dest,
    `\n---\n\n<!-- continuity kit appended; original instructions above still apply -->\n\n${protocol}`,
  );
  log('append AGENTS.md (existing file kept, protocol added)');
}

const PR_TEMPLATE = '.github/PULL_REQUEST_TEMPLATE.md';

// A PR template the target already has under another name (GitHub reads any
// of these), so the kit does not add a second one. Names are compared exactly,
// so a case-insensitive file system does not hide the kit's own file.
function otherPrTemplate(target) {
  for (const dir of ['', '.github/', 'docs/']) {
    let names;
    try {
      names = fs.readdirSync(path.join(target, dir));
    } catch {
      continue;
    }
    for (const name of ['pull_request_template.md', 'PULL_REQUEST_TEMPLATE.md']) {
      if (dir + name === PR_TEMPLATE) continue;
      if (names.includes(name)) return dir + name;
    }
  }
  try {
    if (fs.statSync(path.join(target, '.github/PULL_REQUEST_TEMPLATE')).isDirectory()) return '.github/PULL_REQUEST_TEMPLATE/';
  } catch {
    // none
  }
  return '';
}

function copyItem(rel, links, target, force, dryRun) {
  const src = path.join(KIT, rel);
  const dest = path.join(target, rel);
  const linkTarget = links.get(rel);
  if (linkTarget) {
    const resolved = resolvedLink(rel, linkTarget);
    if (!exists(resolved)) {
      fail(`error: kit is missing symlink target for ${rel} (${linkTarget})`, 1);
    }
    if (exists(dest)) {
      if (!force) {
        log(`skip ${rel} (exists)`);
        return;
      }
      if (dryRun) {
        log(`would replace ${rel}`);
        return;
      }
      fs.rmSync(dest, { recursive: true, force: true });
    }
    if (dryRun) {
      log(`would link ${rel} -> ${linkTarget}`);
      return;
    }
    installSymlink(rel, linkTarget, dest);
    return;
  }
  if (!exists(src)) fail(`error: kit is missing ${rel}`, 1);
  if (rel === PR_TEMPLATE) {
    const own = otherPrTemplate(target);
    if (own) {
      log(`skip ${rel} (repo has its own PR template: ${own})`);
      return;
    }
  }
  if (rel === 'AGENTS.md' && isFile(dest)) {
    appendProtocol(dest, src, dryRun);
    return;
  }
  if (exists(dest)) {
    if (!force) {
      log(`skip ${rel} (exists)`);
      return;
    }
    if (dryRun) {
      log(`would replace ${rel}`);
      return;
    }
    fs.rmSync(dest, { recursive: true, force: true });
  }
  const listed = fs.lstatSync(src);
  if (dryRun) {
    if (listed.isSymbolicLink()) log(`would link ${rel} -> ${fs.readlinkSync(src)}`);
    else log(`would copy ${rel}`);
    return;
  }
  if (listed.isSymbolicLink()) {
    const text = fs.readlinkSync(src);
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.symlinkSync(text, dest);
    log(`link ${rel} -> ${text}`);
    return;
  }
  if (listed.isDirectory()) {
    fail(`error: kit path is a directory and not a symlink manifest entry: ${rel}`, 1);
  }
  copyFile(src, dest);
  log(`copy ${rel}`);
}

function shellQuote(value) {
  if (/^[A-Za-z0-9_./:-]+$/.test(value)) return value;
  return `'${String(value).replace(/'/g, `'\\''`)}'`;
}

const LOCAL_HEADER = '# agent-handoff-kit: local and runtime state';

// Appends the lines of templates/gitignore-local.txt that .gitignore lacks.
// Idempotent; existing lines are not touched. Same output as install.sh.
function appendLocalGitignore(dest, opts, quiet) {
  const text = fs.readFileSync(dest, 'utf8');
  const have = new Set(text.split(/\r?\n/));
  const add = fs
    .readFileSync(path.join(KIT, 'templates', 'gitignore-local.txt'), 'utf8')
    .split(/\r?\n/)
    .filter((line) => line && !line.startsWith('#') && !have.has(line));
  if (!add.length) return;
  if (opts.dryRun) {
    for (const line of add) log(`would add gitignore pattern ${line}`);
    return;
  }
  let extra = text.length && !text.endsWith('\n') ? '\n' : '';
  if (!have.has(LOCAL_HEADER)) extra += `\n${LOCAL_HEADER}\n`;
  for (const line of add) {
    extra += `${line}\n`;
    if (!quiet) log(`gitignore add ${line}`);
  }
  fs.appendFileSync(dest, extra);
}

function mergeGitignore(target, opts) {
  const dest = path.join(target, '.gitignore');
  const suggestion = path.join(target, '.gitignore.continuity');
  // npm install renames a packed .gitignore to .npmignore, so the patterns
  // live in a normal file that survives npx.
  const src = path.join(KIT, 'templates', 'gitignore.txt');
  if (!isFile(src)) fail('error: kit is missing templates/gitignore.txt', 1);
  if (!isFile(path.join(KIT, 'templates', 'gitignore-local.txt'))) fail('error: kit is missing templates/gitignore-local.txt', 1);
  if (!exists(dest)) {
    if (opts.dryRun) {
      log('would copy .gitignore');
      return;
    }
    copyFile(src, dest);
    appendLocalGitignore(dest, opts, true);
    log('copy .gitignore');
    return;
  }
  appendLocalGitignore(dest, opts, false);
  const have = new Set(fs.readFileSync(dest, 'utf8').split(/\r?\n/));
  const missing = [];
  for (const line of fs.readFileSync(src, 'utf8').split(/\r?\n/)) {
    if (!line || line.startsWith('#')) continue;
    if (have.has(line)) continue;
    missing.push(line);
  }
  if (missing.length === 0) {
    log('skip .gitignore (patterns already present)');
    return;
  }
  if (opts.patchGitignore) {
    if (opts.dryRun) {
      for (const line of missing) log(`would add gitignore pattern ${line}`);
      return;
    }
    let extra = '\n# continuity kit\n';
    for (const line of missing) {
      extra += `${line}\n`;
      log(`gitignore add ${line}`);
    }
    fs.appendFileSync(dest, extra);
    return;
  }
  log('skip .gitignore extras (not appended). Suggested lines:');
  for (const line of missing) log(`  ${line}`);
  log('Re-run with --patch-gitignore to append them.');
  if (exists(suggestion)) {
    log('skip .gitignore.continuity (exists)');
    return;
  }
  if (opts.dryRun) {
    log('would write .gitignore.continuity');
    return;
  }
  const body = [
    '# Suggested .gitignore lines from the continuity kit.',
    '# These lines were not appended to .gitignore.',
    '# Append these yourself, or re-run the installer with --patch-gitignore.',
    '',
    ...missing,
    '',
  ].join('\n');
  fs.writeFileSync(suggestion, body);
  log('write .gitignore.continuity');
}

function chainHooks(target, current, opts) {
  const hookDir = path.isAbsolute(current) ? current : path.join(target, current);
  if (!exists(hookDir) || !fs.statSync(hookDir).isDirectory()) {
    log(`warning: --chain-hooks: hooks directory ${hookDir} does not exist; no wrapper was written`);
    return ' The hooks directory does not exist, so --chain-hooks wrote nothing.';
  }
  const chained = [];
  for (const hook of ['pre-commit', 'commit-msg', 'pre-push']) {
    const dest = path.join(hookDir, hook);
    if (exists(dest)) {
      log(`skip chain ${hook} (exists)`);
      continue;
    }
    if (opts.dryRun) {
      log(`would chain ${hook} -> .githooks/${hook}`);
      chained.push(hook);
      continue;
    }
    const body = `#!/usr/bin/env bash
# Continuity kit chain wrapper. Calls the versioned hook.
set -euo pipefail
root="$(git rev-parse --show-toplevel)"
exec bash "$root/.githooks/${hook}" "$@"
`;
    fs.writeFileSync(dest, body);
    fs.chmodSync(dest, 0o755);
    log(`chain ${hook} -> .githooks/${hook}`);
    chained.push(hook);
  }
  if (chained.length > 0) {
    return ` Wrapper hooks were added for: ${chained.join(', ')}. Those call .githooks. Hook files that already existed were left unchanged and do not call .githooks.`;
  }
  return ' --chain-hooks found no missing hook files to wrap, so .githooks will not run until core.hooksPath is .githooks.';
}

function enableHooks(target, opts) {
  const probe = spawnSync('git', ['-C', target, 'rev-parse', '--is-inside-work-tree'], { encoding: 'utf8' });
  if (probe.error && probe.error.code === 'ENOENT') {
    log('skip core.hooksPath (git was not found)');
    return '';
  }
  if (probe.status !== 0 || probe.stdout.trim() !== 'true') {
    log('skip core.hooksPath (not a git repository)');
    return '';
  }
  const current = spawnSync('git', ['-C', target, 'config', '--get', 'core.hooksPath'], { encoding: 'utf8' });
  const value = (current.stdout || '').trim();
  const quoted = shellQuote(target);
  if (!value) {
    if (opts.dryRun) {
      log('would set core.hooksPath .githooks');
    } else {
      const set = spawnSync('git', ['-C', target, 'config', 'core.hooksPath', '.githooks'], { encoding: 'utf8' });
      if (set.status !== 0) {
        process.stderr.write(set.stderr || '');
        process.exit(set.status === null ? 1 : set.status);
      }
      log('set core.hooksPath .githooks');
    }
    if (opts.chainHooks) log('skip --chain-hooks (core.hooksPath is .githooks)');
    return '';
  }
  if (value === '.githooks') {
    log('skip core.hooksPath (already .githooks)');
    if (opts.chainHooks) log('skip --chain-hooks (core.hooksPath is .githooks)');
    return '';
  }
  log(`warning: core.hooksPath is '${value}'; left unchanged. Hooks in .githooks will not run.`);
  log('  Enable them with:');
  log(`    git -C ${quoted} config core.hooksPath .githooks`);
  log('  Or chain them without overwriting existing hook files:');
  log(`    bash install.sh --target ${quoted} --chain-hooks`);
  if (opts.chainHooks) {
    return `core.hooksPath is '${value}' and was left unchanged. Enable: git -C ${quoted} config core.hooksPath .githooks.${chainHooks(target, value, opts)}`;
  }
  return `core.hooksPath is '${value}' and was left unchanged, so .githooks will not run. Enable: git -C ${quoted} config core.hooksPath .githooks. Chain without overwriting hook files: bash install.sh --target ${quoted} --chain-hooks.`;
}

function installWithNode(opts, io = {}) {
  if (io.log) log = io.log;
  const tools = opts.tools && opts.tools.length ? opts.tools : null;
  if (tools) {
    for (const name of tools) {
      if (!TOOL_NAMES.includes(name)) fail(`error: unknown tool: ${name} (choose ${TOOL_NAMES.join(', ')})`, 2);
    }
  }
  let target = opts.target || process.cwd();
  fs.mkdirSync(target, { recursive: true });
  target = fs.realpathSync(target);
  const kit = fs.realpathSync(KIT);
  if (target === kit && !opts.reseed) {
    log('Target is the kit checkout itself.');
    log('Install into another directory with --target, or replace this checkout\'s state with --reseed --idea "...".');
    return;
  }
  const rules = loadToolRules();
  const items = loadItems().filter((rel) => {
    const tool = itemTool(rules, rel);
    return !tools || !tool || tools.includes(tool);
  });
  const links = loadLinks();
  const hadClaude = isFile(path.join(target, 'CLAUDE.md'));
  const hadAgents = isFile(path.join(target, 'AGENTS.md'));
  log(`kit: ${kit}`);
  log(`target: ${target}`);

  const py = findPython();
  if (!py) fail('error: python3 is required to seed docs/continuity', 1);
  const scan = spawnSync(py, [path.join(KIT, 'scripts', 'scan_repo.py'), target], {
    encoding: 'utf8',
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  if (scan.status !== 0) {
    if (scan.stdout) process.stdout.write(scan.stdout);
    process.exit(scan.status === null ? 1 : scan.status);
  }
  log(`scan: wrote ${Buffer.byteLength(scan.stdout)} bytes`);

  for (const rel of items) copyItem(rel, links, target, opts.force, opts.dryRun);
  mergeGitignore(target, opts);
  const hooksNote = enableHooks(target, opts);

  const status = path.join(target, 'docs', 'continuity', 'STATUS.md');
  if (isFile(status) && !opts.reseed) {
    log('skip state (docs/continuity/STATUS.md exists; pass --reseed to replace the six state files)');
  } else if (opts.dryRun) {
    log(`would seed docs/continuity (${opts.idea ? 'idea' : 'scan'})`);
  } else {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'continuity-scan-'));
    try {
      const scanPath = path.join(tmp, 'scan.json');
      fs.writeFileSync(scanPath, scan.stdout);
      const args = [path.join(KIT, 'scripts', 'seed_state.py'), '--target', target, '--scan', scanPath];
      if (opts.idea) args.push('--idea', opts.idea);
      if (hooksNote) args.push('--hooks-note', hooksNote);
      if (opts.reseed) args.push('--reseed');
      const seeded = spawnSync(py, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'] });
      for (const line of (seeded.stdout || '').split(/\r?\n/)) if (line) log(line);
      if (seeded.status !== 0) process.exit(seeded.status === null ? 1 : seeded.status);
    } finally {
      fs.rmSync(tmp, { recursive: true, force: true });
    }
  }

  if (hadClaude) {
    const text = fs.readFileSync(path.join(target, 'CLAUDE.md'), 'utf8');
    if (!text.includes('@AGENTS.md') && !text.includes('@./AGENTS.md')) {
      log('warning: existing CLAUDE.md was left unchanged. Claude Code ignores AGENTS.md until the first line of CLAUDE.md is @AGENTS.md');
    }
  }
  if (hadAgents) {
    log('note: existing AGENTS.md was kept. The protocol was appended only if it was not already there.');
  }
  log('install done');
}

module.exports = { installWithNode, TOOL_NAMES };
