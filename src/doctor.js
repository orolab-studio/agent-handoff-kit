'use strict';

// Checks what the kit needs on this machine: bash for the hooks and checks,
// Python 3 for the state scripts, git, the git hooks path, and the CLI of each
// tool in use. Returns lines in the "doctor: ..." style.

const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

const TOOL_CLI = {
  claude: { names: ['claude'], install: 'curl -fsSL https://claude.ai/install.sh | bash' },
  cursor: { names: ['cursor-agent', 'agent', 'cursor'], install: 'curl https://cursor.com/install -fsS | bash' },
  codex: { names: ['codex'], install: 'npm install -g @openai/codex' },
};

function onPath(name) {
  const dirs = (process.env.PATH || '').split(path.delimiter).filter(Boolean);
  const exts = process.platform === 'win32' ? ['', ...(process.env.PATHEXT || '.EXE;.CMD;.BAT').split(';')] : [''];
  for (const dir of dirs) {
    for (const ext of exts) {
      const file = path.join(dir, name + ext);
      try {
        fs.accessSync(file, fs.constants.X_OK);
        if (fs.statSync(file).isFile()) return true;
      } catch {
        // not here
      }
    }
  }
  return false;
}

function pythonAvailable() {
  for (const bin of ['python3', 'python']) {
    const result = spawnSync(bin, ['-c', 'import sys; raise SystemExit(0 if sys.version_info[0] >= 3 else 1)'], { stdio: 'ignore' });
    if (result.status === 0) return true;
  }
  return false;
}

function detectTools(dir) {
  const tools = [];
  const has = (rel) => {
    try {
      fs.lstatSync(path.join(dir, rel));
      return true;
    } catch {
      return false;
    }
  };
  if (has('CLAUDE.md') || has('.claude')) tools.push('claude');
  if (has('.cursor')) tools.push('cursor');
  return tools;
}

// tools: the tools whose CLI should be on PATH. Returns { lines, ok }.
function runDoctor(dir, tools, { hooks: checkHooks = true } = {}) {
  const lines = [];
  const missing = [];
  if (!onPath('bash')) {
    missing.push('bash');
    lines.push('doctor: missing bash. The git hooks and `ahk check` need it. Install it, or use Git Bash on Windows.');
  }
  if (!pythonAvailable()) {
    missing.push('python3');
    lines.push('doctor: missing python3. Needed to scan the repo and seed docs/continuity.');
  }
  const probe = spawnSync('git', ['-C', dir, 'rev-parse', '--is-inside-work-tree'], { encoding: 'utf8' });
  if (probe.error) {
    missing.push('git');
    lines.push('doctor: missing git. Install git so the hooks and handoff commits work.');
  } else if (probe.status !== 0 || probe.stdout.trim() !== 'true') {
    lines.push('warn: not a git repo, so the git hooks are off. Run git init, then setup again.');
  } else if (checkHooks) {
    const hooks = spawnSync('git', ['-C', dir, 'config', '--get', 'core.hooksPath'], { encoding: 'utf8' });
    const value = (hooks.stdout || '').trim();
    if (value && value !== '.githooks') lines.push(`warn: core.hooksPath is ${value}, so .githooks will not run. Use setup --chain-hooks.`);
  }
  for (const tool of tools) {
    const cli = TOOL_CLI[tool];
    if (!cli || cli.names.some(onPath)) continue;
    missing.push(cli.names[0]);
    lines.push(`doctor: missing ${cli.names[0]}. Install: ${cli.install}`);
  }
  lines.push(missing.length ? `doctor: missing ${missing.join(', ')}` : 'doctor: ok');
  return { lines, ok: missing.length === 0 };
}

module.exports = { runDoctor, detectTools, onPath, TOOL_CLI };
