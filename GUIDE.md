# agent-handoff-kit guide

A short guide for people who use the kit: what it installs in your repo, what each file does, and how to work with it day to day. The [README](README.md) has every option in full.

## What it is and why

AI coding sessions forget everything when they end. This kit puts the project's rules and state in plain files inside your repo, so any agent (Claude Code, Cursor, Codex, or another tool that reads `AGENTS.md`) can open the repo, type `/continue`, and pick up the next task where the last session stopped. State lives on disk, not in chat memory.

## How it works

![agent-handoff-kit overview](docs/diagrams/overview.svg)

*Editable source: [`docs/diagrams/overview.drawio`](docs/diagrams/overview.drawio) (open it in [diagrams.net](https://app.diagrams.net)).*

The diagram is the main loop: setup installs the rules and state files, the agent works from them, checks run, you open a PR and merge, and the next session continues from the updated state. The steps below add the detail; every file is listed in [Files the kit installs](#files-the-kit-installs).

1. **Setup.** `ahk setup` copies the kit into your repo, scans the repo (README, manifests, recent commits) to seed `docs/continuity/`, and sets `core.hooksPath` to `.githooks` if it is empty. It only installs the files for the tools you pick and never overwrites a file you already have.
2. **Agent session.** In the agent chat you type `/continue`. The agent reads `AGENTS.md` and the state files, runs the build, test, and lint commands from `STATUS.md`, does the one task in `NOW.md`, runs the tester and reviewer roles, and then writes the handoff (`/handoff`). Tool hooks inject the state at session start, block dangerous commands, lint each edited file, and ask for a handoff on stop.
3. **Commit and push.** Git hooks format and lint the staged files, scan for secrets, run the continuity check, require a Conventional Commits message, and run the tests before a push.
4. **Pull request.** The PR template asks for the ticket, the backlog task (`T<n>`), any decision (`D<n>`), the acceptance line, and optional screenshots and evidence.
5. **CI.** `.github/workflows/continuity.yml` runs the continuity check and lints the changed files on every PR.
6. **Merge, then the next session.** After merge, any agent runs `/continue` and starts from the updated state. How your own project releases is up to you; the kit does not add a release pipeline to your repo.

## Quick start

```bash
cd my-repo
npx --yes @orolab/agent-handoff-kit@latest setup      # pick tools with arrow keys, Space, Enter
# then, in the agent chat:
/continue
```

- New product from an idea: `npx --yes @orolab/agent-handoff-kit@latest setup ../my-app --idea "a shared grocery list for one household"`. The first task turns the idea into a spec and backlog.
- In CI or a script: add `--tool claude,cursor,codex` (no prompt) and `--yes`.
- Re-run the same command to update. Your files are kept.

Needs Node 18+, bash, Python 3 (to seed the state), and git. `ahk doctor` checks them.

## Commands reference

| Command | What it does | When to use it |
| --- | --- | --- |
| `ahk setup [DIR]` | Install or update the kit, prune the tools you dropped, then run `doctor` | First install, adding or dropping a tool, updating the kit |
| `ahk check [DIR] [--strict] [--git-range RANGE]` | Run `scripts/check-continuity.sh`: protocol files, skills, hooks, and `docs/continuity/` agree | Before a PR, or when something looks out of sync |
| `ahk status [DIR]` | Print phase, health, next task, and next action from `docs/continuity/` | To see where the project stands |
| `ahk doctor [DIR] [--tool LIST]` | Check bash, Python 3, git, the hooks path, and each tool's CLI | After install, or when hooks do not run |
| `/continue` | Run the session protocol in `AGENTS.md` and do the task in `NOW.md`. Also `continue`, `làm tiếp`, `next`, `keep going` | Every normal session |
| `/handoff` | Stop work, write the handoff, update `STATUS`, `BACKLOG`, `NOW` | Ending a session early or switching agents |
| `/plan` | Update vision, backlog, decisions, and `NOW.md` only. No product code | Re-planning, adding tasks |
| `/bootstrap` | Turn a plain-language idea into the spec and backlog | New product, or `phase: bootstrap` |
| `/roles` | Hand a step to the planner, implementer, tester, reviewer, debugger, or handoff role | When one step needs a focused role |

`agent-handoff-kit` is the same program as `ahk`. A chat that loads no skills can paste: `Read AGENTS.md and follow it. Then read docs/continuity/STATUS.md and docs/continuity/NOW.md and do that task.`

## Modules and options

The kit has no add-on modules. What you choose is the **tools** and a few setup flags.

| Choice | What it adds | Enable | Disable / change |
| --- | --- | --- | --- |
| Claude Code | `CLAUDE.md`, `.claude/settings.json` (hooks), `.claude/skills/`, `.claude/agents/` | Pick it in the prompt, or `--tool claude` | Untick it and re-run setup; unedited files are removed |
| Cursor | `.cursor/rules/continuity.mdc`, `.cursor/hooks.json`, `.cursor/agents/` | Pick it, or `--tool cursor` | Same as above |
| Codex | `templates/codex-hooks.json` (copy it to `.codex/hooks.json` to turn on hooks). Codex reads `AGENTS.md` and `.agents/skills/` | Pick it, or `--tool codex` | Same as above |
| Always installed | `AGENTS.md`, `.agents/`, `docs/continuity/`, `scripts/`, `.githooks/`, `.github/` | — | — |
| Idea seed | A bootstrap task instead of a README scan | `--idea "text"` | — |
| Git hooks | Sets `core.hooksPath=.githooks` when empty | Automatic | `CONTINUITY_SKIP_HOOKS=1` skips them once; if you already use another hooks path, `--chain-hooks` adds wrappers |
| `.gitignore` extras | Appends `node_modules/` and tool overrides | `--patch-gitignore` | Default: only local-state lines are appended |

**Pruning.** Tools picked in the prompt are final: setup removes the kit files of the tools you dropped, but only files it wrote that you have not edited (`.agents/handoff-kit-manifest.json` records their hashes). Edited files stay and are reported as `kept`. With `--tool` in a script, setup only adds; add `--exact` to prune the rest. `--no-prune` keeps everything, `--dry-run` shows what would happen.

```bash
# Switch a repo to Cursor only, removing unedited Claude and Codex files
npx --yes @orolab/agent-handoff-kit@latest setup --tool cursor --exact --dry-run   # preview
npx --yes @orolab/agent-handoff-kit@latest setup --tool cursor --exact
```

## Files the kit installs

**Edit?** says whether you are expected to change the file. "State" files are written by the agent as it works; you can edit them too. "Kit" files are best left alone so re-runs can update and prune them.

### Agent config (read by the agent at session start)

| Path | Purpose and what it does | Read by | Edit? | Brought by |
| --- | --- | --- | --- | --- |
| `AGENTS.md` | The one copy of the session protocol: what to read first, how to pick the next task, what to do before stopping, the handoff shape. If you already had one, your text stays and the protocol is appended once | Every agent (Codex and Cursor natively) | Add your own project rules above or below the protocol; do not copy the protocol elsewhere | Always |
| `CLAUDE.md` | Starts with `@AGENTS.md` so Claude Code imports the protocol. An existing `CLAUDE.md` is left alone (add `@AGENTS.md` as its first line yourself) | Claude Code | Rarely | Claude Code |
| `.cursor/rules/continuity.mdc` | Always-on Cursor rule that points to `AGENTS.md` | Cursor | No | Cursor |
| `README.md` | Copy of the kit README, only when your repo has none | People | Replace with your own | Always (if missing) |

### Skills and roles (slash commands and sub-agents)

| Path | Purpose and what it does | Read by | Edit? | Brought by |
| --- | --- | --- | --- | --- |
| `.agents/skills/{continue,handoff,plan,bootstrap,roles}/SKILL.md` | The slash commands. Each is a thin wrapper that points to a section of `AGENTS.md` | Codex, Cursor | No | Always |
| `.agents/agents/{planner,implementer,tester,reviewer,debugger,handoff}.md` | Role prompts. The tester and reviewer run before every handoff | Agents via `/roles` and the protocol | Tune if you want stricter review | Always |
| `.claude/skills/*`, `.claude/agents/*` | Symlinks to the `.agents/` files above | Claude Code | No | Claude Code |
| `.cursor/agents/*` | Symlinks to `.agents/agents/` | Cursor | No | Cursor |

### Project state: `docs/continuity/` (the memory between sessions)

| Path | Purpose and what it does | Read by | Edit? | Brought by |
| --- | --- | --- | --- | --- |
| `VISION.md` | Product spec: one-liner, audience, problem, outcome, non-goals. Holds the raw idea before bootstrap | Agent when a task touches scope | Yes, or via `/plan` and `/bootstrap` | Always (seeded) |
| `BACKLOG.md` | Tasks `T<n>` with `status` (ready, doing, blocked, done), `priority` (lower runs first), and `acceptance` | Agent, `ahk check` | Yes, or via `/plan` | Always (seeded) |
| `NOW.md` | The single next task. Must match the selection rule, or `ahk check` fails | Agent, `ahk status`, `ahk check` | Agent keeps it in sync | Always (seeded) |
| `STATUS.md` | Phase, health, `active_task`, `next_action`, and the build/test/lint commands the agent and `pre-push` run | Agent, session-start hook, `pre-push`, `ahk status` | Fix the commands if the scan guessed wrong | Always (seeded) |
| `HANDOFF.md` | Newest-first log: what was done, half done, blockers, exact next step, commits | Next agent | Agent prepends; never delete entries | Always (seeded) |
| `DECISIONS.md` | Decisions `D<n>`. Superseded, never deleted | Agent when code and a decision disagree | Yes | Always (seeded) |
| `README.md` | Explains the state files and phases | People | No | Always |

### Hooks

| Path | Purpose and what it does | Runs when | Edit? | Brought by |
| --- | --- | --- | --- | --- |
| `.agents/hooks/session-start.sh` | Injects `STATUS.md` and `NOW.md` into the new session | Agent session starts | No | Always |
| `.agents/hooks/pre-tool.sh` | Blocks destructive commands and reading secret files | Before a shell command or file read | No | Always |
| `.agents/hooks/post-edit.sh` | Formats and lints the file the agent just edited | After an edit | No | Always |
| `.agents/hooks/stop-handoff.sh` | Asks the agent to update `HANDOFF.md` when other files changed and the handoff did not | Agent stops | No | Always |
| `.agents/hooks/hooklib.py` | Shared helper for the hook scripts | — | No | Always |
| `.claude/settings.json` | Wires the four hooks into Claude Code | Claude Code | Add your own settings | Claude Code |
| `.cursor/hooks.json` | Wires the same hooks into Cursor | Cursor | Add your own hooks | Cursor |
| `templates/codex-hooks.json` | Hook config for Codex; copy to `.codex/hooks.json` to enable | Codex (after copy) | No | Codex |
| `.githooks/pre-commit` | Formats, lints, and secret-scans staged files (re-stages them), then runs the continuity check | `git commit` | No | Always |
| `.githooks/commit-msg` | Requires a Conventional Commits subject (`Merge`, `Revert`, `fixup!`, `squash!` allowed) | `git commit` | No | Always |
| `.githooks/pre-push` | Runs the `test` command from `STATUS.md` | `git push` | No | Always |

Skip all git hooks once with `CONTINUITY_SKIP_HOOKS=1 git commit ...`.

### GitHub

| Path | Purpose and what it does | Used by | Edit? | Brought by |
| --- | --- | --- | --- | --- |
| `.github/PULL_REQUEST_TEMPLATE.md` | PR body: ticket (required), backlog task and decision, summary, acceptance, optional screenshots and evidence, checklist. Skipped if your repo already has a PR template | PR author, reviewer | Adjust sections | Always |
| `.github/workflows/continuity.yml` | CI: runs `scripts/check-continuity.sh`, then `scripts/lint.sh` on changed files | GitHub Actions on PRs and pushes to `main` | Add jobs if you like | Always |

### Scripts (`scripts/`)

| Path | Purpose and what it does | Used by | Edit? |
| --- | --- | --- | --- |
| `check-continuity.sh` | The consistency check behind `ahk check`: protocol only in `AGENTS.md`, pointers intact, skill links resolve, no adapter of a removed tool, `NOW.md` matches the backlog. Warns when a diff skips `docs/continuity/` | `ahk check`, `pre-commit`, CI | No |
| `lint.sh`, `format.sh`, `quality.sh` | Detect the stack and run installed linters/formatters (eslint, prettier, biome, ruff, gofmt, rustfmt, dart/flutter, shellcheck, markdownlint). Missing tools are skipped. `--files` limits the run | Hooks, CI, you | No |
| `test.sh` | Runs the `test` command from `STATUS.md` | `pre-push`, you | No |
| `secret-scan.sh` | High-confidence secret scan. Allow a line with `secret-scan:allow`, skip paths in `.secretscanignore` | `pre-commit` | No |
| `select_next.py` | Prints the next task id from `BACKLOG.md` (the selection rule) | `check-continuity.sh` | No |
| `scan_repo.py`, `seed_state.py`, `install.sh` | Scan the repo and seed `docs/continuity/` (used by setup and re-runs) | Setup | No |

### Kit housekeeping (leave as is)

| Path | Purpose |
| --- | --- |
| `.agents/handoff-kit-manifest.json` | Hashes of installed files, so a re-run only removes files you have not edited |
| `templates/*.txt`, `templates/adapter-pointer.md` | Lists the installer and `check-continuity.sh` use: files to install, which tool owns which file, symlinks, `.gitignore` lines, the pointer paragraph |
| `install.sh` | Re-run the install from this repo without npm |
| `.gitignore` | Local and runtime state lines appended once (`CLAUDE.local.md`, `.env`, `.local/`, ...) |
| `.markdownlint.yaml` | Markdown lint settings used by `lint.sh` |
| `docs/SOURCES.md` | Which tool reads which file, with links to each tool's docs |

## Typical workflows

**New feature, end to end.** Add a task with `/plan` (or edit `BACKLOG.md`), so `NOW.md` points to it. Type `/continue`: the agent implements it, runs tests, the tester and reviewer roles, and writes the handoff. Commit (hooks run), push, open a PR, and fill the template with the ticket and `T<n>`. CI runs the continuity check. Squash-merge.

**Join an existing repo.** Run `npx --yes @orolab/agent-handoff-kit@latest setup` in it. The state starts in `phase: seeded` and the first task is "verify the seeded vision and commands". Type `/continue` so the agent fixes `VISION.md` and the commands in `STATUS.md` before any feature work.

**Start from an idea.** `setup ../my-app --idea "..."`, then `/continue` (or `/bootstrap`). The agent writes the spec and a small backlog, sets `phase: building`, and stops before product code.

**Switch tools mid-project.** Stop the current agent with `/handoff`. Open the repo in another tool and type `/continue`; it reads the same `AGENTS.md` and state. To drop the old tool's files, re-run setup and untick it (or `--tool <new> --exact`).

## Troubleshooting / FAQ

- **Git hooks do not run.** `ahk doctor` shows the hooks path. If `core.hooksPath` points elsewhere, run `git config core.hooksPath .githooks`, or re-run setup with `--chain-hooks`.
- **Claude Code ignores the protocol.** Your own `CLAUDE.md` was kept. Make its first line `@AGENTS.md`.
- **`ahk check` fails on `NOW.md`.** `NOW.md` must name the task the selection rule picks (a `doing` task first, else the lowest-priority `ready` task). Fix `NOW.md` or the backlog.
- **A file was `kept` instead of removed.** You edited it, so pruning left it. Delete it by hand if you do not need it.
- **`npx github:...` exits 128.** git could not read the repo; use the npm form `@orolab/agent-handoff-kit@latest`.
- **Windows.** Enable symlinks (`git config core.symlinks true`) so `.claude/skills/` and the agent links resolve. Bash comes from Git Bash.
- **Pre-push takes too long or a tool is missing.** Missing linters are skipped; `CONTINUITY_SKIP_HOOKS=1` skips the hooks for one command.
