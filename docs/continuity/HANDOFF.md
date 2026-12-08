# Handoff

Newest entries go at the top. Do not rewrite older entries.

## 2026-12-08T09:10Z - cursor

- did: Added stack-agnostic lint and format, .githooks, shared agent hooks, and role prompts for planner, implementer, tester, reviewer, debugger, and handoff. Claude and Cursor configs call .agents/hooks. Codex stays a snippet in templates/codex-hooks.json. bash scripts/test-install.sh passed.
- half_done: none
- blockers: none
- exact_next: Do not invent work. If the human pastes a product idea, bootstrap it. If they want kit changes, add a backlog task first.
- commits: pending

## 2026-12-08T08:35Z - cursor

- did: Slimmed the kit to Claude Code, Cursor (Grok Build), and Codex. Removed the other tool adapters. Codex keeps using root AGENTS.md and .agents/skills, with no .codex folder. Installer, checks, README, and SOURCES.md match that set. bash scripts/test-install.sh passed.
- half_done: none
- blockers: none
- exact_next: Do not invent work. If the human pastes a product idea, bootstrap it. If they want kit changes, add a backlog task first.
- commits: 68e284b

## 2026-12-08T07:30Z - cursor

- did: Added the continuity kit. AGENTS.md holds the protocol. Tool entry points are symlinks or the shared pointer. install.sh seeds state. bash scripts/test-install.sh passed (empty directory, idea seed, existing project, stale NOW.md).
- half_done: none
- blockers: none
- exact_next: Do not invent work. If the human pastes a product idea, bootstrap it. If they want kit changes, add a backlog task first.
- commits: bf7021c
