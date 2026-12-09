# Vision

- status: current

## Raw idea

A reusable starter so any coding agent can open a project and continue the work without the human re-explaining it.

## One-liner

Continuity kit: one protocol, one living state directory, and thin per-tool entry points.

## Who it is for

Orolab (GitHub orolab-studio) and anyone who switches between coding agents in the same repository.

## Problem

Each agent looks for a different instruction filename. Session notes stay in the chat, so the next agent starts cold.

## Outcome

Drop the kit into a new or existing repo. The next agent, whichever tool it is, reads `AGENTS.md` and `docs/continuity/`, does the next backlog task, and writes a handoff.

## Non-goals

- A hosted service, account, or database.
- A framework or application stack. The kit is files, a small Node installer, and shell scripts.
- Publishing to npm by hand. CI publishes from `main`; see `RELEASING.md`.
- Replacing a product's own README or an instruction file the project already had.

## Constraints

- `AGENTS.md` is the only copy of the protocol.
- Install does not overwrite an existing file. An existing `AGENTS.md` keeps its text and receives the protocol once, at the bottom. An existing `.gitignore` keeps its lines and gains only the missing local-state lines; other suggestions need `--patch-gitignore`. Setup removes only unedited kit files of unselected tools.
- Shipped adapters are Claude Code (`CLAUDE.md` plus `.claude/skills` symlinks), Cursor (`.cursor/rules`), and Codex (root `AGENTS.md` only). Other tools that already read `AGENTS.md` get no extra file.
- Lint and format skip tools the project does not have. Git hooks and agent hooks call shared scripts and do not add a tool folder beyond `.claude`, `.cursor`, `.agents`, and `.github`.
- The primary install command is `npx --yes @orolab/agent-handoff-kit@latest setup` (short bin: `ahk`). The command shape mirrors specs-driven-kit: `setup`, `check`, `status`, `doctor`, a tool prompt, a summary line, and a `Next:` line. The old flag form (`--target DIR`) still means `setup`. If a GitHub clone fails (`npx github:...` exits 128), the fallbacks are in `README.md`: `git ls-remote`, `gh repo clone` plus `bash install.sh`, or `npx --yes ./orolab-agent-handoff-kit-<version>.tgz setup <dir>`. There is no build step. Releases are automatic from `main` (`RELEASING.md`).

## Open questions

- Which draft name to publish this repository under.
