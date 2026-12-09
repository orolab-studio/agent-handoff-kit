'use strict';

// ahk: the command line of agent-handoff-kit.
//   ahk setup   install the kit and check your tools
//   ahk check   run the continuity checks in a project
//   ahk status  show the phase, health, and next task
//   ahk doctor  check what the kit needs on this machine
// Bare `agent-handoff-kit --target DIR ...` is `setup`, as before.

const { spawnSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const { runDoctor, detectTools, onPath } = require('./doctor.js');
const { installWithNode, TOOL_NAMES } = require('./install-node.js');
const { KeyReader, multiSelect } = require('./select.js');
const { summarize } = require('./summary.js');
const { pruneUnselected, recordManifest } = require('./prune.js');

const KIT = path.resolve(__dirname, '..');
const VERSION = JSON.parse(fs.readFileSync(path.join(KIT, 'package.json'), 'utf8')).version;

const TOOL_LABELS = { claude: 'Claude Code', cursor: 'Cursor', codex: 'Codex' };
const NEXT_STEP = 'Next: in the agent chat, type /continue';

const ALIASES = { setup: 'setup', install: 'setup', check: 'check', status: 'status', doctor: 'doctor', help: 'help' };

const BOOLEAN_FLAGS = new Set(['reseed', 'force', 'dry-run', 'patch-gitignore', 'chain-hooks', 'verbose', 'yes', 'exact', 'no-prune', 'strict', 'help', 'version']);
const VALUE_FLAGS = new Set(['target', 'dir', 'idea', 'tool', 'git-range']);
const SETUP_ONLY = ['idea', 'reseed', 'force', 'dry-run', 'patch-gitignore', 'chain-hooks', 'verbose', 'yes', 'exact', 'no-prune'];
const CHECK_ONLY = ['strict', 'git-range'];

class UsageError extends Error {
  constructor(message) {
    super(message);
    this.code = 2;
  }
}

function helpText() {
  return [
    'ahk setup    Install agent-handoff-kit and check your tools',
    'ahk check    Check the continuity state and the protocol files',
    'ahk status   Show the phase, health, and next task',
    '',
    'In the agent chat, type /continue',
  ].join('\n');
}

function setupHelpText() {
  return `ahk setup [DIR] [--tool claude,cursor,codex] [--exact] [--idea TEXT] [--force]
          [--verbose] [--reseed] [--patch-gitignore] [--chain-hooks] [--no-prune]
          [--dry-run] [--yes]

  Install the kit into DIR (default: the current directory), then check your tools.
  Pick tools with the arrow keys, Space, and Enter. Only the files of the tools
  you pick are installed, and the kit files of the others are removed when they
  are unedited (.agents/handoff-kit-manifest.json records their hashes). Edited
  files stay and are listed as kept. AGENTS.md, .agents/, docs/continuity/, and
  scripts/ are always installed.

  --tool LIST         Skip the tool question (CI, scripts): claude, cursor, codex.
                      Default without a terminal: all three.
  --dir DIR           Project to install into. Same as --target DIR, or a path
                      as the last argument. Default: current directory.
  --idea TEXT         Raw product idea. Seeds a bootstrap task instead of a README scan.
  --reseed            Replace docs/continuity state files. Kit files are still kept
                      unless you also pass --force.
  --force             Replace kit files that already exist. Never replaces AGENTS.md;
                      an existing AGENTS.md gets the protocol appended once.
  --patch-gitignore   Also append the suggested extras (node_modules/, tool
                      overrides) to an existing .gitignore. Local-state lines
                      are always appended, once.
  --chain-hooks       When core.hooksPath already points at a directory, write
                      missing wrapper hooks there that call .githooks/*. Never
                      overwrites an existing hook file.
  --exact             With --tool: remove the unedited files of the other tools,
                      as the prompt does. Without it, --tool only adds.
  --no-prune          Keep the files of tools that are not selected.
  --dry-run           Print actions without writing, including what would be removed.
  --verbose           List every file instead of the summary line.
  --yes               Do not ask questions; use the defaults.

Existing files are skipped. The one intentional edit of an existing file is
AGENTS.md: its original text stays, and the protocol is appended once when the
sentinel is missing. An existing .gitignore keeps its lines and gains the
missing local-state lines (templates/gitignore-local.txt) under one header;
the other suggestions need --patch-gitignore. core.hooksPath is set to .githooks only when that
git setting is empty. If it is already set, this prints the command to switch
or to chain hooks.

Old flag form still works: agent-handoff-kit --target <dir> [--idea "text"] is
the same as ahk setup <dir> [--idea "text"].

Without cloning, from the npm registry:

  npx --yes @orolab/agent-handoff-kit@latest setup [dir] [--idea "text"] [--force]

From GitHub instead:

  npx github:orolab-studio/agent-handoff-kit setup [dir] [--idea "text"] [--force]

There is no build step.

If npx exits 128, git could not read the repository. This program
has not started, so the only text may be npm's upgrade notice. Check with:

  git ls-remote https://github.com/orolab-studio/agent-handoff-kit

Fallbacks: gh repo clone orolab-studio/agent-handoff-kit, then bash install.sh,
or npx --yes ./orolab-agent-handoff-kit-<version>.tgz setup <dir>. From a checkout,
bash install.sh does the same install. When bash is missing, this program
copies the kit with Node and still refuses to overwrite an existing file.`;
}

function checkHelpText() {
  return `ahk check [DIR] [--strict] [--git-range RANGE]

  Run scripts/check-continuity.sh in DIR (default: the current directory):
  the protocol files, skills, hooks, and docs/continuity agree with each other.
  --strict            Treat warnings as errors.
  --git-range RANGE   Warn when RANGE changes files without touching docs/continuity.

  The same checks run from a terminal with: bash scripts/check-continuity.sh`;
}

function statusHelpText() {
  return 'ahk status [DIR]\n\n  Print the phase, health, and next task from docs/continuity.';
}

function doctorHelpText() {
  return 'ahk doctor [DIR] [--tool claude,cursor,codex]\n\n  Check bash, Python 3, git, the git hooks path, and the CLI of each tool in use.';
}

const COMMAND_HELP = { setup: setupHelpText, check: checkHelpText, status: statusHelpText, doctor: doctorHelpText };

function parseArgs(argv) {
  const flags = {};
  const positionals = [];
  for (let i = 0; i < argv.length; i += 1) {
    const token = argv[i];
    if (token === '--') continue;
    if (token === '-h') {
      flags.help = true;
      continue;
    }
    if (token === '-v') {
      flags.version = true;
      continue;
    }
    if (!token.startsWith('--')) {
      positionals.push(token);
      continue;
    }
    const eq = token.indexOf('=');
    const key = token.slice(2, eq === -1 ? undefined : eq);
    if (BOOLEAN_FLAGS.has(key)) {
      flags[key] = true;
      continue;
    }
    if (!VALUE_FLAGS.has(key)) throw new UsageError(`unknown arg: ${token}`);
    let value;
    if (eq !== -1) value = token.slice(eq + 1);
    else {
      if (i + 1 >= argv.length) throw new UsageError(`missing value for --${key}`);
      i += 1;
      value = argv[i];
    }
    flags[key] = value;
  }
  return { flags, positionals };
}

function distance(left, right) {
  const row = Array.from({ length: right.length + 1 }, (_, index) => index);
  for (let i = 1; i <= left.length; i += 1) {
    let prev = i - 1;
    row[0] = i;
    for (let j = 1; j <= right.length; j += 1) {
      const next = left[i - 1] === right[j - 1] ? prev : Math.min(prev, row[j], row[j - 1]) + 1;
      prev = row[j];
      row[j] = next;
    }
  }
  return row[right.length];
}

function suggestCommand(command) {
  let best = 'setup';
  let score = 99;
  for (const name of ['setup', 'check', 'status']) {
    const next = distance(command, name);
    if (next < score) {
      score = next;
      best = name;
    }
  }
  return best;
}

function parseTools(text) {
  const list = [...new Set(String(text).split(',').map((name) => name.trim().toLowerCase()).filter(Boolean))];
  if (!list.length) throw new UsageError('missing value for --tool');
  for (const name of list) {
    if (!TOOL_NAMES.includes(name)) throw new UsageError(`Unsupported tool: ${name}. Choose claude, cursor, or codex.`);
  }
  return TOOL_NAMES.filter((name) => list.includes(name));
}

function resolveDir(flags, positionals, cwd) {
  const given = flags.target || flags.dir;
  if (given) return { dir: path.resolve(cwd, given), rest: positionals };
  const rest = [...positionals];
  if (rest.length) {
    const last = rest[rest.length - 1];
    if (last === '.' || last === '..' || last.includes('/') || last.includes(path.sep) || last.startsWith('.')) {
      rest.pop();
      return { dir: path.resolve(cwd, last), rest };
    }
  }
  return { dir: cwd, rest };
}

function bashAvailable() {
  if (process.env.AGENT_HANDOFF_KIT_NO_BASH === '1') return false;
  return spawnSync('bash', ['-c', 'exit 0'], { stdio: 'ignore' }).status === 0;
}

function write(stream, text) {
  if (text) stream.write(text.endsWith('\n') ? text : `${text}\n`);
}

// Runs the installer and returns its action lines. bash first, Node when bash is missing.
function runInstaller(dir, flags, tools, stderr) {
  if (bashAvailable()) {
    const args = [path.join(KIT, 'install.sh'), '--target', dir];
    if (flags.idea) args.push('--idea', flags.idea);
    if (tools) args.push('--tool', tools.join(','));
    for (const name of ['reseed', 'force', 'patch-gitignore', 'chain-hooks', 'dry-run']) if (flags[name]) args.push(`--${name}`);
    const result = spawnSync('bash', args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'], maxBuffer: 64 * 1024 * 1024 });
    if (result.error) throw new Error(result.error.message);
    const lines = (result.stdout || '').split(/\r?\n/);
    if (lines[lines.length - 1] === '') lines.pop();
    return { code: result.status === null ? 1 : result.status, lines };
  }
  write(stderr, 'bash was not found; installing with Node');
  const lines = [];
  installWithNode(
    {
      target: dir,
      idea: flags.idea || '',
      reseed: Boolean(flags.reseed),
      force: Boolean(flags.force),
      dryRun: Boolean(flags['dry-run']),
      patchGitignore: Boolean(flags['patch-gitignore']),
      chainHooks: Boolean(flags['chain-hooks']),
      tools,
    },
    { log: (line) => lines.push(String(line)) },
  );
  return { code: 0, lines };
}

async function setup({ flags, dir, io }) {
  const { stdout, stderr, stdin } = io;
  let tools = flags.tool ? parseTools(flags.tool) : null;
  const interactive = io.isTTY && !flags.yes && !tools;
  if (interactive) {
    stdout.write('agent-handoff-kit setup\n');
    const detected = detectTools(dir);
    const keys = new KeyReader(stdin);
    try {
      tools = await multiSelect({
        title: 'Tool',
        options: TOOL_NAMES.map((value) => ({ value, label: TOOL_LABELS[value] })),
        selected: detected.length ? detected : TOOL_NAMES,
        keys,
        output: stdout,
      });
    } finally {
      keys.close();
    }
    if (!tools) {
      write(stderr, 'Cancelled. Nothing was written.');
      return 130;
    }
  }
  const subset = tools && tools.length < TOOL_NAMES.length ? tools : null;
  const result = runInstaller(dir, flags, subset, stderr);
  if (result.code !== 0) {
    write(stdout, result.lines.join('\n'));
    return result.code;
  }
  if (result.lines.includes('Target is the kit checkout itself.')) {
    write(stdout, result.lines.join('\n'));
    return 0;
  }
  const dryRun = Boolean(flags['dry-run']);
  // The picked tools are final in the prompt and with --exact: remove the unedited
  // kit files of the others. A plain --tool only adds, like specs-driven-kit.
  const exact = interactive || Boolean(flags.exact);
  const pruned = exact && subset && !flags['no-prune'] ? pruneUnselected(dir, subset, { dryRun }) : [];
  if (!dryRun && path.resolve(dir) !== KIT) recordManifest(dir);
  const summary = summarize(result.lines, { verbose: Boolean(flags.verbose), dryRun, pruned });
  write(stdout, summary.text);
  write(stdout, summary.hooks);
  if (!dryRun) write(stdout, runDoctor(dir, tools || [], { hooks: false }).lines.join('\n'));
  write(stdout, dryRun ? 'Dry run: nothing was written.' : NEXT_STEP);
  return 0;
}

function check({ flags, dir, io }) {
  const script = path.join(dir, 'scripts', 'check-continuity.sh');
  if (!fs.existsSync(script)) {
    write(io.stderr, `No scripts/check-continuity.sh in ${dir}. Run: ahk setup`);
    return 1;
  }
  if (!onPathBash()) {
    write(io.stderr, 'bash was not found. The continuity check is a bash script; install bash or Git Bash.');
    return 1;
  }
  const args = [script];
  if (flags.strict) args.push('--strict');
  if (flags['git-range']) args.push('--git-range', flags['git-range']);
  const result = spawnSync('bash', args, { cwd: dir, stdio: 'inherit' });
  if (result.error) throw new Error(result.error.message);
  return result.status === null ? 1 : result.status;
}

function onPathBash() {
  return onPath('bash');
}

function field(file, key) {
  if (!fs.existsSync(file)) return '';
  const match = fs.readFileSync(file, 'utf8').match(new RegExp(`^- ${key}: (.*)$`, 'm'));
  return match ? match[1].trim() : '';
}

function status({ dir, io }) {
  const state = path.join(dir, 'docs', 'continuity');
  if (!fs.existsSync(path.join(state, 'STATUS.md'))) {
    write(io.stderr, `No docs/continuity/STATUS.md in ${dir}. Run: ahk setup`);
    return 1;
  }
  const task = field(path.join(state, 'NOW.md'), 'task');
  const title = field(path.join(state, 'NOW.md'), 'title');
  const lines = [
    `phase: ${field(path.join(state, 'STATUS.md'), 'phase') || 'unknown'}`,
    `health: ${field(path.join(state, 'STATUS.md'), 'health') || 'unknown'}`,
    `next task: ${task && task !== 'none' ? `${task} ${title}`.trim() : 'none'}`,
    `next action: ${field(path.join(state, 'STATUS.md'), 'next_action') || 'unknown'}`,
    NEXT_STEP,
  ];
  write(io.stdout, lines.join('\n'));
  return 0;
}

function doctor({ flags, dir, io }) {
  const tools = flags.tool ? parseTools(flags.tool) : detectTools(dir);
  const result = runDoctor(dir, tools);
  write(io.stdout, result.lines.join('\n'));
  return result.ok ? 0 : 1;
}

const RUNNERS = { setup, check, status, doctor };

async function main(argv, io = {}) {
  const stdout = io.stdout || process.stdout;
  const stderr = io.stderr || process.stderr;
  const stdin = io.stdin || process.stdin;
  const context = {
    stdout,
    stderr,
    stdin,
    isTTY: io.isTTY !== undefined ? io.isTTY : Boolean(stdin.isTTY && stdout.isTTY),
  };
  const cwd = io.cwd || process.cwd();
  try {
    const { flags, positionals } = parseArgs(argv);
    const named = positionals.length ? ALIASES[positionals[0]] : undefined;
    if (positionals.length && !named) {
      throw new UsageError(`Unknown command: ${positionals[0]}\nDid you mean: ahk ${suggestCommand(positionals[0])}`);
    }
    if (flags.version) {
      write(stdout, VERSION);
      return 0;
    }
    // `ahk help [command]` and `--help` show the short list; `ahk <command> --help` shows that command.
    if (named === 'help' || (flags.help && !named)) {
      const topic = named === 'help' && positionals[1] ? ALIASES[positionals[1]] : '';
      write(stdout, COMMAND_HELP[topic] ? COMMAND_HELP[topic]() : helpText());
      return 0;
    }
    if (flags.help) {
      write(stdout, COMMAND_HELP[named]());
      return 0;
    }
    const command = named || 'setup';
    if (command !== 'setup') {
      for (const name of SETUP_ONLY) if (flags[name]) throw new UsageError(`--${name} only applies to setup`);
    }
    if (command !== 'check') {
      for (const name of CHECK_ONLY) if (flags[name]) throw new UsageError(`--${name} only applies to check`);
    }
    if (flags.tool && command !== 'setup' && command !== 'doctor') throw new UsageError('--tool only applies to setup and doctor');
    const { dir, rest } = resolveDir(flags, positionals.slice(named ? 1 : 0), cwd);
    if (rest.length) throw new UsageError(`unknown arg: ${rest[0]}`);
    if (command === 'setup') fs.mkdirSync(dir, { recursive: true });
    else if (!fs.existsSync(dir)) throw new UsageError(`No such directory: ${dir}`);
    return await RUNNERS[command]({ flags, dir, io: context });
  } catch (error) {
    if (error instanceof UsageError) {
      write(stderr, error.message);
      return error.code;
    }
    throw error;
  }
}

module.exports = { main, helpText, parseArgs, parseTools, VERSION };
