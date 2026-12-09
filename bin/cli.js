#!/usr/bin/env node
'use strict';

// Installs the continuity kit. When bash is on PATH this delegates to
// install.sh. Otherwise it copies the same files with Node. Both paths skip
// existing files and recreate the symlinks listed in templates/symlinks.txt.

const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const KIT = path.resolve(__dirname, '..');
const VERSION = JSON.parse(fs.readFileSync(path.join(KIT, 'package.json'), 'utf8')).version;
const SENTINEL = 'continuity-protocol-' + 'canonical';

function helpText() {
  return `agent-handoff-kit ${VERSION}

usage: agent-handoff-kit [--target DIR] [--idea TEXT] [--reseed] [--force]
                       [--patch-gitignore] [--chain-hooks] [--dry-run]

  --target DIR        Project to install into. Default: current directory.
  --idea TEXT         Raw product idea. Seeds a bootstrap task instead of a README scan.
  --reseed            Replace docs/continuity state files. Kit files are still kept
                      unless you also pass --force.
  --force             Replace kit files that already exist. Never replaces AGENTS.md;
                      an existing AGENTS.md gets the protocol appended once.
  --patch-gitignore   Append kit patterns to an existing .gitignore. Without this
                      flag an existing .gitignore is not modified.
  --chain-hooks       When core.hooksPath already points at a directory, write
                      missing wrapper hooks there that call .githooks/*. Never
                      overwrites an existing hook file.
  --dry-run           Print actions without writing.
  --help              Show this help.
  --version           Print the package version.

Existing files are skipped. The one intentional edit of an existing file is
AGENTS.md: its original text stays, and the protocol is appended once when the
sentinel is missing. An existing .gitignore is left untouched unless
--patch-gitignore is set. core.hooksPath is set to .githooks only when that
git setting is empty. If it is already set, this prints the command to switch
or to chain hooks.

Without cloning, from a machine that can git-read the private repository:

  npx github:thiendev2109/agent-handoff-kit --target <dir> [--idea "text"] [--force]

Add --yes in a script so npx does not ask first. The package is private and
is not on the npm registry (see PUBLISHING.md). There is no build step.

If npx exits 128, git could not read the private repository. This program
has not started, so the only text may be npm's upgrade notice. Check with:

  git ls-remote https://github.com/thiendev2109/agent-handoff-kit

Fallbacks: gh repo clone thiendev2109/agent-handoff-kit, then bash install.sh,
or npx --yes ./agent-handoff-kit-<version>.tgz --target <dir>. From a checkout,
bash install.sh does the same install. When bash is missing, this program
copies the kit with Node and still refuses to overwrite an existing file.
`;
}

function fail(message, code) {
  console.error(message);
  process.exit(code);
}

function bashAvailable() {
  if (process.env.AGENT_HANDOFF_KIT_NO_BASH === '1') return false;
  const result = spawnSync('bash', ['-c', 'exit 0'], { stdio: 'ignore' });
  return result.status === 0;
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

function parseArgs(argv) {
  const opts = {
    target: '',
    idea: '',
    reseed: false,
    force: false,
    dryRun: false,
    patchGitignore: false,
    chainHooks: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--target' || arg === '--idea') {
      if (i + 1 >= argv.length) fail(`error: missing value for ${arg}`, 2);
      const value = argv[i + 1];
      i += 1;
      if (arg === '--target') opts.target = value;
      else opts.idea = value;
    } else if (arg === '--reseed') opts.reseed = true;
    else if (arg === '--force') opts.force = true;
    else if (arg === '--dry-run') opts.dryRun = true;
    else if (arg === '--patch-gitignore') opts.patchGitignore = true;
    else if (arg === '--chain-hooks') opts.chainHooks = true;
    else if (arg === '--') continue;
    else {
      console.error(`unknown arg: ${arg}`);
      console.error('usage: agent-handoff-kit [--target DIR] [--idea TEXT] [--reseed] [--force] [--patch-gitignore] [--chain-hooks] [--dry-run]');
      process.exit(2);
    }
  }
  return opts;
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
    console.log(`link ${rel} -> ${linkTarget}`);
  } catch (err) {
    const code = err && err.code;
    if (code !== 'EPERM' && code !== 'ENOTSUP' && code !== 'EACCES') throw err;
    console.log(`warning: could not symlink ${rel} (${code}); copied the target instead`);
    copyFallback(resolved, dest);
  }
}

function appendProtocol(dest, src, dryRun) {
  const body = fs.readFileSync(dest, 'utf8');
  if (body.includes(SENTINEL)) {
    console.log('skip AGENTS.md (protocol already present)');
    return;
  }
  if (dryRun) {
    console.log('would append protocol to AGENTS.md');
    return;
  }
  const protocol = fs.readFileSync(src, 'utf8');
  fs.appendFileSync(
    dest,
    `\n---\n\n<!-- continuity kit appended; original instructions above still apply -->\n\n${protocol}`,
  );
  console.log('append AGENTS.md (existing file kept, protocol added)');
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
        console.log(`skip ${rel} (exists)`);
        return;
      }
      if (dryRun) {
        console.log(`would replace ${rel}`);
        return;
      }
      fs.rmSync(dest, { recursive: true, force: true });
    }
    if (dryRun) {
      console.log(`would link ${rel} -> ${linkTarget}`);
      return;
    }
    installSymlink(rel, linkTarget, dest);
    return;
  }
  if (!exists(src)) fail(`error: kit is missing ${rel}`, 1);
  if (rel === 'AGENTS.md' && isFile(dest)) {
    appendProtocol(dest, src, dryRun);
    return;
  }
  if (exists(dest)) {
    if (!force) {
      console.log(`skip ${rel} (exists)`);
      return;
    }
    if (dryRun) {
      console.log(`would replace ${rel}`);
      return;
    }
    fs.rmSync(dest, { recursive: true, force: true });
  }
  const listed = fs.lstatSync(src);
  if (dryRun) {
    if (listed.isSymbolicLink()) console.log(`would link ${rel} -> ${fs.readlinkSync(src)}`);
    else console.log(`would copy ${rel}`);
    return;
  }
  if (listed.isSymbolicLink()) {
    const text = fs.readlinkSync(src);
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.symlinkSync(text, dest);
    console.log(`link ${rel} -> ${text}`);
    return;
  }
  if (listed.isDirectory()) {
    fail(`error: kit path is a directory and not a symlink manifest entry: ${rel}`, 1);
  }
  copyFile(src, dest);
  console.log(`copy ${rel}`);
}

function shellQuote(value) {
  if (/^[A-Za-z0-9_./:-]+$/.test(value)) return value;
  return `'${String(value).replace(/'/g, `'\\''`)}'`;
}

function mergeGitignore(target, opts) {
  const dest = path.join(target, '.gitignore');
  const suggestion = path.join(target, '.gitignore.continuity');
  // npm install renames a packed .gitignore to .npmignore, so the patterns
  // live in a normal file that survives npx.
  const src = path.join(KIT, 'templates', 'gitignore.txt');
  if (!isFile(src)) fail('error: kit is missing templates/gitignore.txt', 1);
  if (!exists(dest)) {
    if (opts.dryRun) {
      console.log('would copy .gitignore');
      return;
    }
    copyFile(src, dest);
    console.log('copy .gitignore');
    return;
  }
  const have = new Set(fs.readFileSync(dest, 'utf8').split(/\r?\n/));
  const missing = [];
  for (const line of fs.readFileSync(src, 'utf8').split(/\r?\n/)) {
    if (!line || line.startsWith('#')) continue;
    if (have.has(line)) continue;
    missing.push(line);
  }
  if (missing.length === 0) {
    console.log('skip .gitignore (patterns already present)');
    return;
  }
  if (opts.patchGitignore) {
    if (opts.dryRun) {
      for (const line of missing) console.log(`would add gitignore pattern ${line}`);
      return;
    }
    let extra = '\n# continuity kit\n';
    for (const line of missing) {
      extra += `${line}\n`;
      console.log(`gitignore add ${line}`);
    }
    fs.appendFileSync(dest, extra);
    return;
  }
  console.log('skip .gitignore (exists; not modified). Suggested lines:');
  for (const line of missing) console.log(`  ${line}`);
  console.log('Re-run with --patch-gitignore to append them.');
  if (exists(suggestion)) {
    console.log('skip .gitignore.continuity (exists)');
    return;
  }
  if (opts.dryRun) {
    console.log('would write .gitignore.continuity');
    return;
  }
  const body = [
    '# Suggested .gitignore lines from the continuity kit.',
    '# The existing .gitignore was not modified.',
    '# Append these yourself, or re-run the installer with --patch-gitignore.',
    '',
    ...missing,
    '',
  ].join('\n');
  fs.writeFileSync(suggestion, body);
  console.log('write .gitignore.continuity');
}

function chainHooks(target, current, opts) {
  const hookDir = path.isAbsolute(current) ? current : path.join(target, current);
  if (!exists(hookDir) || !fs.statSync(hookDir).isDirectory()) {
    console.log(`warning: --chain-hooks: hooks directory ${hookDir} does not exist; no wrapper was written`);
    return ' The hooks directory does not exist, so --chain-hooks wrote nothing.';
  }
  const chained = [];
  for (const hook of ['pre-commit', 'commit-msg', 'pre-push']) {
    const dest = path.join(hookDir, hook);
    if (exists(dest)) {
      console.log(`skip chain ${hook} (exists)`);
      continue;
    }
    if (opts.dryRun) {
      console.log(`would chain ${hook} -> .githooks/${hook}`);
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
    console.log(`chain ${hook} -> .githooks/${hook}`);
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
    console.log('skip core.hooksPath (git was not found)');
    return '';
  }
  if (probe.status !== 0 || probe.stdout.trim() !== 'true') {
    console.log('skip core.hooksPath (not a git repository)');
    return '';
  }
  const current = spawnSync('git', ['-C', target, 'config', '--get', 'core.hooksPath'], { encoding: 'utf8' });
  const value = (current.stdout || '').trim();
  const quoted = shellQuote(target);
  if (!value) {
    if (opts.dryRun) {
      console.log('would set core.hooksPath .githooks');
    } else {
      const set = spawnSync('git', ['-C', target, 'config', 'core.hooksPath', '.githooks'], { encoding: 'utf8' });
      if (set.status !== 0) {
        process.stderr.write(set.stderr || '');
        process.exit(set.status === null ? 1 : set.status);
      }
      console.log('set core.hooksPath .githooks');
    }
    if (opts.chainHooks) console.log('skip --chain-hooks (core.hooksPath is .githooks)');
    return '';
  }
  if (value === '.githooks') {
    console.log('skip core.hooksPath (already .githooks)');
    if (opts.chainHooks) console.log('skip --chain-hooks (core.hooksPath is .githooks)');
    return '';
  }
  console.log(`warning: core.hooksPath is '${value}'; left unchanged. Hooks in .githooks will not run.`);
  console.log('  Enable them with:');
  console.log(`    git -C ${quoted} config core.hooksPath .githooks`);
  console.log('  Or chain them without overwriting existing hook files:');
  console.log(`    bash install.sh --target ${quoted} --chain-hooks`);
  if (opts.chainHooks) {
    return `core.hooksPath is '${value}' and was left unchanged. Enable: git -C ${quoted} config core.hooksPath .githooks.${chainHooks(target, value, opts)}`;
  }
  return `core.hooksPath is '${value}' and was left unchanged, so .githooks will not run. Enable: git -C ${quoted} config core.hooksPath .githooks. Chain without overwriting hook files: bash install.sh --target ${quoted} --chain-hooks.`;
}

function installWithNode(opts) {
  let target = opts.target || process.cwd();
  fs.mkdirSync(target, { recursive: true });
  target = fs.realpathSync(target);
  const kit = fs.realpathSync(KIT);
  if (target === kit && !opts.reseed) {
    console.log('Target is the kit checkout itself.');
    console.log('Install into another directory with --target, or replace this checkout\'s state with --reseed --idea "...".');
    return;
  }
  const items = loadItems();
  const links = loadLinks();
  const hadClaude = isFile(path.join(target, 'CLAUDE.md'));
  const hadAgents = isFile(path.join(target, 'AGENTS.md'));
  console.log(`kit: ${kit}`);
  console.log(`target: ${target}`);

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
  console.log(`scan: wrote ${Buffer.byteLength(scan.stdout)} bytes`);

  for (const rel of items) copyItem(rel, links, target, opts.force, opts.dryRun);
  mergeGitignore(target, opts);
  const hooksNote = enableHooks(target, opts);

  const status = path.join(target, 'docs', 'continuity', 'STATUS.md');
  if (isFile(status) && !opts.reseed) {
    console.log('skip state (docs/continuity/STATUS.md exists; pass --reseed to replace the six state files)');
  } else if (opts.dryRun) {
    console.log(`would seed docs/continuity (${opts.idea ? 'idea' : 'scan'})`);
  } else {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'continuity-scan-'));
    try {
      const scanPath = path.join(tmp, 'scan.json');
      fs.writeFileSync(scanPath, scan.stdout);
      const args = [path.join(KIT, 'scripts', 'seed_state.py'), '--target', target, '--scan', scanPath];
      if (opts.idea) args.push('--idea', opts.idea);
      if (hooksNote) args.push('--hooks-note', hooksNote);
      if (opts.reseed) args.push('--reseed');
      const seeded = spawnSync(py, args, { stdio: 'inherit' });
      if (seeded.status !== 0) process.exit(seeded.status === null ? 1 : seeded.status);
    } finally {
      fs.rmSync(tmp, { recursive: true, force: true });
    }
  }

  if (hadClaude) {
    const text = fs.readFileSync(path.join(target, 'CLAUDE.md'), 'utf8');
    if (!text.includes('@AGENTS.md') && !text.includes('@./AGENTS.md')) {
      console.log('warning: existing CLAUDE.md was left unchanged. Claude Code ignores AGENTS.md until the first line of CLAUDE.md is @AGENTS.md');
    }
  }
  if (hadAgents) {
    console.log('note: existing AGENTS.md was kept. The protocol was appended only if it was not already there.');
  }
  console.log('install done');
}

function main() {
  const major = Number(process.versions.node.split('.')[0]);
  if (!(major >= 18)) {
    fail(`error: Node.js 18 or newer is required (this is ${process.versions.node})`, 1);
  }
  let raw = process.argv.slice(2);
  if (raw[0] === '--') raw = raw.slice(1);
  if (raw.includes('-h') || raw.includes('--help')) {
    process.stdout.write(helpText());
    process.exit(0);
  }
  if (raw.includes('-v') || raw.includes('--version')) {
    console.log(VERSION);
    process.exit(0);
  }
  if (bashAvailable()) {
    const result = spawnSync('bash', [path.join(KIT, 'install.sh'), ...raw], { stdio: 'inherit' });
    if (result.error) fail(result.error.message, 1);
    process.exit(result.status === null ? 1 : result.status);
  }
  console.error('bash was not found; installing with Node');
  installWithNode(parseArgs(raw));
}

main();
