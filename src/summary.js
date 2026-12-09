'use strict';

// Turns the action lines that install.sh (or the Node installer) prints into
// the short summary: "N created, M merged, K skipped (--verbose lists files)".
// Lines that are not file actions (warnings, notes, suggestions) pass through.

const CREATED = /^(copy|link|write|chain|create|overwrite|would copy|would link|would write|would chain|would replace) /;
const MERGED = /^(append|would append|gitignore add|would add gitignore pattern) /;
const SKIPPED = /^skip /;
// Skip lines that are about git settings, not files.
const NOT_A_FILE = /^skip (core\.hooksPath|--chain-hooks) /;
// Progress lines that only matter with --verbose.
const CHATTER = /^(kit|target|scan): |^install done$/;
// A skipped .gitignore carries the suggested lines that follow it, so keep it.
const KEEP = /^skip \.gitignore extras \(not appended\)/;

function summarize(lines, { verbose = false, dryRun = false, pruned = [] } = {}) {
  const merged = new Set();
  let created = 0;
  let skipped = 0;
  let hooks = '';
  const out = [];
  for (const line of lines) {
    if (/^set core\.hooksPath \.githooks$/.test(line)) {
      hooks = 'Installed git hooks: core.hooksPath=.githooks';
      if (verbose) out.push(line);
    } else if (/^would set core\.hooksPath \.githooks$/.test(line)) {
      hooks = 'Would install git hooks: core.hooksPath=.githooks';
      if (verbose) out.push(line);
    } else if (MERGED.test(line)) {
      merged.add(line.startsWith('append') || line.startsWith('would append') ? 'AGENTS.md' : '.gitignore');
      if (verbose) out.push(line);
    } else if (CREATED.test(line)) {
      created += 1;
      if (verbose) out.push(line);
    } else if (NOT_A_FILE.test(line)) {
      if (verbose) out.push(line);
    } else if (SKIPPED.test(line)) {
      skipped += 1;
      if (verbose || KEEP.test(line)) out.push(line);
    } else if (CHATTER.test(line)) {
      if (verbose) out.push(line);
    } else {
      out.push(line);
    }
  }
  let removed = 0;
  let kept = 0;
  for (const item of pruned) {
    if (item.action === 'kept') {
      kept += 1;
      out.push(`kept ${item.path} (edited, not selected; delete it by hand if you do not need it)`);
    } else {
      removed += 1;
      if (verbose || dryRun) out.push(`${dryRun ? 'would remove' : 'remove'} ${item.path}`);
    }
  }
  const verb = dryRun ? 'would be created' : 'created';
  const mergedVerb = dryRun ? 'would be merged' : 'merged';
  const removedVerb = dryRun ? 'would be removed' : 'removed';
  const prunedPart = removed || kept ? `, ${removed} ${removedVerb}${kept ? `, ${kept} kept (edited, not selected)` : ''}` : '';
  out.push(`${created} ${verb}, ${merged.size} ${mergedVerb}, ${skipped} skipped${prunedPart}${verbose ? '' : ' (--verbose lists files)'}`);
  return { text: out.join('\n'), hooks, counts: { created, merged: merged.size, skipped, removed, kept } };
}

module.exports = { summarize };
