<!-- continuity-protocol-canonical -->

# Continuity protocol

This file is the only copy of the protocol. Other instruction files either symlink here or point here. Edit this file, then update state under `docs/continuity/`.

A human may only say `continue` or `làm tiếp`. That is a complete assignment: run the session below.

Disk wins over chat memory, summaries, and tool "memory" features.

## Read first

Read these before editing anything else:

1. `docs/continuity/STATUS.md`
2. `docs/continuity/NOW.md`
3. `docs/continuity/BACKLOG.md`
4. The newest entry in `docs/continuity/HANDOFF.md`
5. `docs/continuity/VISION.md` when the task touches what the product is
6. `docs/continuity/DECISIONS.md` when the code and a decision disagree

## Next task

Tasks in `BACKLOG.md` look like this:

```markdown
### T12 - Short title
- status: ready
- priority: 20
- acceptance: What must be true when this is done.
```

`status` is `ready`, `doing`, `blocked`, or `done`. `priority` is an integer. Lower runs first.

Selection:

- If any task is `doing`, continue the one with the lowest priority. Do not start another task.
- Otherwise take the `ready` task with the lowest priority.
- Tie-break with the smaller task number.
- Ignore `blocked` and `done`.
- If nothing qualifies, invent no work. Say the backlog is empty.

`NOW.md` has `- task: T12` or `- task: none`. That id must match this rule. If it does not, fix `NOW.md` first, name the mismatch in the handoff, then do the task the rule selected.

`STATUS.md` field `active_task` must name that same id (`none` when the backlog has no next task).

## Session

### Start

- Read the files above.
- Run the `build`, `test`, and `lint` commands listed under Commands in `STATUS.md`. Skip a line that says `unknown` or `none`.
- If a command is missing, detect one from the repo (`package.json` scripts, `Makefile`, `pyproject.toml`, `Cargo.toml`, `go.mod`, `composer.json`) and record the command you actually ran.
- If there is no build or test, write that in `STATUS.md` and continue.
- If `health` is `red`, fix the failing check before product work, unless the selected task is that fix.

### During

- One logical change per commit. Mention the task id in the commit message.
- Set the task to `doing` when you start it and `done` only when its acceptance is true.
- Append a decision when you choose between real options or reverse an earlier decision. Mark the old one `superseded by D<n>`.
- If you are blocked, set `blocked`, write the blocker on the task and in the handoff, and stop. Do not jump to the next task unless the human told you to switch.

### End

Do this before you stop, including after a one-word `continue`:

- Run the tester role (`.agents/agents/tester.md`) on the `build`, `lint`, and `test` commands in `STATUS.md`.
- Run the reviewer role (`.agents/agents/reviewer.md`) on the diff. Do not mark the task done while a reviewer finding is still open.
- Prepend an entry to `HANDOFF.md` (newest at the top).
- Update `STATUS.md`: `updated`, `health`, `active_task`, `next_action`.
- Point `NOW.md` at the new next task, or `none`.
- Commit the state files with the work. If the work commit already exists, make a follow-up commit for the state.
- When you open a PR, fill the PR template (`.github/PULL_REQUEST_TEMPLATE.md`): `Reference / Ticket` is required (a link, an ID, or `none` with a reason), `Backlog link` names the task id (`T<n>`) and any decision (`D<n>`). `Screenshots / recordings` and `Evidence artifacts` (test reports, logs, CI run links, coverage, Playwright traces) are optional.

Handoff shape:

```markdown
## 2026-12-08T00:00Z - <tool name>

- did: What landed.
- half_done: What is partial, or none.
- blockers: What stopped the work, or none.
- exact_next: The same action as NOW.md.
- commits: short shas or none.
```

## Bootstrap

Run this when `phase` is `bootstrap`, or when `VISION.md` has a raw idea and the spec sections are still unwritten.

- Rewrite the raw idea into one-liner, audience, problem, outcome, non-goals, constraints, and open questions. Do not invent scope the idea does not support. Put guesses under open questions.
- Replace the backlog with small `ready` tasks. The first implementation task must be something a later session can finish on its own.
- Set `phase` to `building`, point `NOW.md` at the first ready task, and write a handoff.
- Do not write product code in the bootstrap step unless the human asked you to build in the same turn.

If the human pastes a new idea, put it under Raw idea and bootstrap.

## Seeded repos

When `phase` is `seeded`, the installer scan is unverified. The first task is to correct `VISION.md` and the Commands section against the repo. Do that before feature work.

## Stack

Match the repository. Do not add a framework, package manager, or service the repo does not already use. Do not overwrite an instruction file you did not create. If a native file already existed at install time, `STATUS.md` lists what was left untouched.

## Trigger words

These mean "run this protocol" when the human does not name different work: `continue`, `cont`, `làm tiếp`, `lam tiep`, `tiep tuc`, `next`, `keep going`.

`/continue`, `/handoff`, `/plan`, and `/bootstrap` are thin wrappers. The steps stay in this file.

Roles live once in `.agents/agents/` (planner, implementer, tester, reviewer, debugger, handoff). Claude Code loads them from `.claude/agents/`. Cursor loads them from `.cursor/agents/`. Codex has no `.codex` folder in this kit: read the same markdown, or use the TOML shape in `docs/SOURCES.md`. The `roles` skill points at those files.

- `/plan` updates vision, backlog, decisions, and `NOW.md` only. It does not change product code.
- `/handoff` stops implementation and writes the end-of-session updates.
- `/bootstrap` runs the bootstrap section.

## Do not

- Do not copy this protocol into another instruction file.
- Do not mark a task done when acceptance is still false.
- Do not leave `NOW.md` pointing at a done task.
- Do not delete prior handoff or decision entries. Supersede decisions. Prepend handoffs.

## Install

Primary install, without cloning:

```bash
npx --yes @orolab/agent-handoff-kit@latest setup [dir] [--tool claude,cursor,codex] [--idea "text"] [--force]
```

`setup` asks which tools to install for (or take `--tool`), prints a short summary, checks your tools, and ends with `Next: in the agent chat, type /continue`. `ahk check` and `ahk status` run inside a project later. The old form `agent-handoff-kit --target <dir>` still works and means `setup`.

From GitHub instead: `npx --yes github:orolab-studio/agent-handoff-kit setup [dir]`. That form needs git to be able to clone the repository. If git cannot read it, git exits 128 and the only text you see may be npm's upgrade notice.

Check access:

```bash
git ls-remote https://github.com/orolab-studio/agent-handoff-kit
```

If that fails, install without asking `npx` to clone:

```bash
gh repo clone orolab-studio/agent-handoff-kit
bash install.sh --target <dir> [--tool cursor]
```

Or take `orolab-agent-handoff-kit-<version>.tgz` from a GitHub release (or `npm pack` it) and on the other machine run `npx --yes ./orolab-agent-handoff-kit-<version>.tgz setup <dir>`. `bash install.sh` from a checkout does the same install.

The installer does not overwrite an existing file. An existing `AGENTS.md` keeps its text and gains the protocol once. An existing `.gitignore` keeps its lines and gains the missing local-state lines (`CLAUDE.local.md`, `.env`, `.local/`, ...) once, under one header. Other suggested lines are appended only with `--patch-gitignore`; otherwise they are printed and written to `.gitignore.continuity`. Setup removes the unedited kit files of tools you did not pick (edited ones are kept and listed); `--no-prune` skips that. `core.hooksPath` is set to `.githooks` only when it is empty. If it is already set, the installer prints `git -C <target> config core.hooksPath .githooks` and records that warning in the seeded STATUS and HANDOFF. `--chain-hooks` adds missing wrapper hooks in the existing hooks directory and does not replace hook files. Details are in `README.md`.

## Working in the kit repository itself

Applies only when the repository is `orolab-studio/agent-handoff-kit` (its `package.json` is named `@orolab/agent-handoff-kit`). Ignore it in any other repo.

- Branch from `develop`, open the PR with `gh pr create --base develop`, and squash-merge it once CI passes. `develop` is the default branch.
- Commit subjects and PR titles must be Conventional Commits (`feat:`, `fix:`, `perf:`, `docs:`, `chore:`, `ci:`, `test:`, `refactor:`). `feat` is a minor release, `fix` and `perf` are patch releases, `!` or `BREAKING CHANGE:` is major, the rest do not release.
- Do not push to `main`, tag, edit the version in `package.json`, edit `CHANGELOG.md`, or run `npm publish`. A merged `develop` -> `main` PR triggers `.github/workflows/release.yml`, which does all of that and syncs `main` back into `develop`. See `RELEASING.md`.
