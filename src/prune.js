'use strict';

// Removes kit files of tools that are not selected, the way specs-driven-kit
// does: only files the kit itself installs, and only when they are unedited.
// A file is unedited when its bytes equal the kit's copy or the sha256 the
// manifest recorded when the kit wrote it. Edited files stay and are reported
// as `kept`.

const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

const KIT = path.resolve(__dirname, '..');
const MANIFEST = '.agents/handoff-kit-manifest.json';

function lstat(file) {
  try {
    return fs.lstatSync(file);
  } catch {
    return null;
  }
}

function sha(buffer) {
  return crypto.createHash('sha256').update(buffer).digest('hex');
}

function lines(name) {
  const file = path.join(KIT, 'templates', name);
  return fs
    .readFileSync(file, 'utf8')
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line && !line.startsWith('#'));
}

function kitLayout() {
  const items = lines('install-files.txt');
  const links = new Map(lines('symlinks.txt').map((line) => line.split(/\s+/)));
  const rules = lines('tools.txt').map((line) => {
    const [tool, rel] = line.split(/\s+/);
    return { tool, rel };
  });
  const toolOf = (rel) => {
    const rule = rules.find((entry) => (entry.rel.endsWith('/') ? rel.startsWith(entry.rel) : rel === entry.rel));
    return rule ? rule.tool : '';
  };
  return { items, links, toolOf };
}

function readManifest(dir) {
  try {
    const parsed = JSON.parse(fs.readFileSync(path.join(dir, MANIFEST), 'utf8'));
    if (parsed && parsed.files && typeof parsed.files === 'object' && !Array.isArray(parsed.files)) return parsed.files;
  } catch {
    // A missing or broken manifest only means fewer files can be proven unedited.
  }
  return {};
}

function kitBytes(rel) {
  const src = path.join(KIT, rel);
  const stat = lstat(src);
  if (!stat || !stat.isFile()) return null;
  return fs.readFileSync(src);
}

// Records the hash of every regular file the kit installed that still equals
// the kit's copy. Entries of files that are gone are dropped. Entries of files
// edited since then keep their old hash, which is how an edit is detected later.
function recordManifest(dir) {
  const files = readManifest(dir);
  for (const rel of Object.keys(files)) {
    if (!lstat(path.join(dir, rel))?.isFile()) delete files[rel];
  }
  const { items, links } = kitLayout();
  for (const rel of items) {
    if (links.has(rel)) continue;
    const stat = lstat(path.join(dir, rel));
    if (!stat || !stat.isFile() || stat.isSymbolicLink()) continue;
    const kit = kitBytes(rel);
    if (!kit) continue;
    const current = fs.readFileSync(path.join(dir, rel));
    if (current.equals(kit)) files[rel] = sha(current);
  }
  const sorted = Object.fromEntries(Object.entries(files).sort(([a], [b]) => a.localeCompare(b)));
  const file = path.join(dir, MANIFEST);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, `${JSON.stringify({ version: 1, files: sorted }, null, 2)}\n`);
}

// True when a folder above rel is a symlink, so the path is reached through a link.
function behindSymlink(dir, rel) {
  let current = dir;
  for (const part of rel.split('/').slice(0, -1)) {
    current = path.join(current, part);
    const stat = lstat(current);
    if (!stat) return false;
    if (stat.isSymbolicLink()) return true;
  }
  return false;
}

function removeEmptyParents(dir, file) {
  const root = path.resolve(dir);
  let current = path.dirname(file);
  while (current.startsWith(`${root}${path.sep}`)) {
    let entries;
    try {
      if (!lstat(current)?.isDirectory()) return;
      entries = fs.readdirSync(current);
    } catch {
      return;
    }
    if (entries.length) return;
    fs.rmdirSync(current);
    current = path.dirname(current);
  }
}

// Same files with the same bytes under both directories.
function sameTree(left, right) {
  const walk = (root) => {
    const out = new Map();
    const visit = (current) => {
      for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
        const full = path.join(current, entry.name);
        if (entry.isDirectory()) visit(full);
        else out.set(path.relative(root, full), fs.readFileSync(full));
      }
    };
    visit(root);
    return out;
  };
  try {
    const a = walk(left);
    const b = walk(right);
    return a.size === b.size && [...a].every(([rel, bytes]) => b.has(rel) && b.get(rel).equals(bytes));
  } catch {
    return false;
  }
}

// One kit path of an unselected tool: 'prune' when it is the kit's own, otherwise 'kept'.
function judge(dir, rel, links, manifest) {
  const dest = path.join(dir, rel);
  const stat = lstat(dest);
  if (!stat) return null;
  const expected = links.get(rel);
  if (stat.isSymbolicLink()) {
    const text = fs.readlinkSync(dest);
    const kitLink = expected || (lstat(path.join(KIT, rel))?.isSymbolicLink() ? fs.readlinkSync(path.join(KIT, rel)) : null);
    return text === kitLink ? 'prune' : 'kept';
  }
  if (expected) {
    // Copied instead of linked (no symlink permission, or a flattened tarball).
    const source = path.resolve(KIT, path.dirname(rel), expected);
    if (stat.isDirectory()) return sameTree(dest, source) ? 'prune' : 'kept';
    if (stat.isFile() && lstat(source)?.isFile()) return fs.readFileSync(dest).equals(fs.readFileSync(source)) ? 'prune' : 'kept';
    return 'kept';
  }
  if (!stat.isFile()) return 'kept';
  const current = fs.readFileSync(dest);
  const kit = kitBytes(rel);
  if ((kit && current.equals(kit)) || manifest[rel] === sha(current)) return 'prune';
  return 'kept';
}

// tools: the selected tools. Returns [{ action: 'prune' | 'would-prune' | 'kept', path }].
function pruneUnselected(dir, tools, { dryRun = false } = {}) {
  const { items, links, toolOf } = kitLayout();
  const manifest = readManifest(dir);
  const results = [];
  for (const rel of items) {
    const tool = toolOf(rel);
    if (!tool || tools.includes(tool) || behindSymlink(dir, rel)) continue;
    const verdict = judge(dir, rel, links, manifest);
    if (!verdict) continue;
    if (verdict === 'kept') {
      results.push({ action: 'kept', path: rel });
      continue;
    }
    const dest = path.join(dir, rel);
    if (!dryRun) {
      fs.rmSync(dest, { recursive: true, force: true });
      removeEmptyParents(dir, dest);
    }
    results.push({ action: dryRun ? 'would-prune' : 'prune', path: rel });
  }
  return results;
}

module.exports = { pruneUnselected, recordManifest, readManifest, MANIFEST };
