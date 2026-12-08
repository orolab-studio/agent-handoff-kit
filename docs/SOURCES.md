# Sources

Checked 2026-12-08. "Fetched" means this session retrieved the page text. None of these tools were executed here, so auto-load behavior is from their docs, not from a live session.

The shared format overview is [AGENTS.md](https://agents.md/).

This kit ships entry points for Claude Code, Cursor (Grok Build), and Codex. Codex reads root `AGENTS.md` and the shared skills directory, so the kit does not add a `.codex` folder.

## Supported tools

| Tool | What this repo ships | What the docs say | Source |
| --- | --- | --- | --- |
| OpenAI Codex | Root `AGENTS.md`. Skills in `.agents/skills/`. | Reads `AGENTS.md` from the repo root down to the working directory. Later directories override earlier ones. | Fetched: [Codex prompting guide](https://developers.openai.com/cookbook/examples/gpt-5/codex_prompting_guide), [iterating workflows](https://developers.openai.com/cookbook/examples/codex/iterating-development-workflows-with-codex) |
| Cursor / Grok Build | Root `AGENTS.md` and `.cursor/rules/continuity.mdc`. Skills stay in `.agents/skills/` and are not copied into `.cursor/skills/`. | `AGENTS.md` in the project root is a plain-markdown alternative to `.cursor/rules`. Project rules are `.cursor/rules/*.mdc`. A plain `.md` in that folder is ignored. Cursor also scans `.agents/skills/` and `.claude/skills/`. | Fetched: [cursor.com/docs/rules](https://cursor.com/docs/rules) |
| Claude Code | `CLAUDE.md` starts with `@AGENTS.md`. `.claude/skills/` symlinks to `.agents/skills/`. | Claude reads `AGENTS.md` only when no `CLAUDE.md` is in the working directory or above. An `@` import is expanded. `@` inside backticks is not imported. Skills live in `.claude/skills/<name>/SKILL.md`. | Fetched: [code.claude.com/docs/en/memory](https://code.claude.com/docs/en/memory), [skills](https://code.claude.com/docs/en/skills) |

## Hooks

Checked 2026-12-08 against the pages below. The shared scripts are `.agents/hooks/*.sh`. Each config passes `claude`, `cursor`, or `codex` so the script emits that tool's JSON.

| Tool | Project file this kit ships | What the docs say | Source |
| --- | --- | --- | --- |
| Claude Code | `.claude/settings.json` | Command hooks live in project `.claude/settings.json`. `SessionStart` can return `hookSpecificOutput.additionalContext`. `PreToolUse` can return `permissionDecision: "deny"`. `PostToolUse` runs after a tool succeeds. `Stop` can return `decision: "block"` with a `reason`. Input arrives on stdin. | Fetched: [hooks reference](https://code.claude.com/docs/en/hooks), [hooks guide](https://code.claude.com/docs/en/hooks-guide) |
| Cursor | `.cursor/hooks.json` | Project hooks are `.cursor/hooks.json` with `"version": 1`. Commands run from the repo root, so paths look like `.agents/hooks/session-start.sh`. `sessionStart` accepts `additional_context`. `beforeShellExecution` and `beforeReadFile` accept `permission: "deny"`. `afterFileEdit` and `postToolUse` run after an edit. `stop` accepts `followup_message`. | Fetched: [cursor.com/docs/hooks](https://cursor.com/docs/hooks) |
| Codex | nothing under `.codex/` | Trusted projects can load `.codex/hooks.json`. `notify` in `config.toml` is user-level only and fires on turn complete, so this kit does not use it. Copy `templates/codex-hooks.json` to `.codex/hooks.json` and trust that folder. The commands call the same `.agents/hooks` scripts. `SessionStart` uses `additionalContext`. `PreToolUse` uses `permissionDecision`. `Stop` uses `decision: "block"`. | Fetched: [Codex hooks](https://learn.chatgpt.com/docs/hooks) |

## Subagents

| Tool | How this kit exposes the roles | What the docs say | Source |
| --- | --- | --- | --- |
| Claude Code | `.claude/agents/*.md` symlinks to `.agents/agents/` | A project subagent is markdown with `name` and `description` frontmatter in `.claude/agents/`. Unknown frontmatter keys are ignored. | Fetched: [subagents](https://code.claude.com/docs/en/sub-agents) |
| Cursor | `.cursor/agents/*.md` symlinks to the same files | A project subagent is markdown in `.cursor/agents/` with `name`, `description`, and optional `readonly`. Cursor also reads `.claude/agents/` and `.codex/agents/`; `.cursor/` wins on a name clash. | Fetched: [cursor.com/docs/subagents](https://cursor.com/docs/subagents) |
| Codex | referenced from `AGENTS.md` and the `roles` skill | Custom agents are TOML files in `.codex/agents/` with required `name`, `description`, and `developer_instructions`. Codex only spawns them when asked, including when `AGENTS.md` asks. This kit does not add `.codex/`. One file looks like this: | Fetched: [Codex subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents) |

```toml
name = "reviewer"
description = "Reviews the diff before handoff. Read-only."
developer_instructions = """
Read .agents/agents/reviewer.md and follow it. Do not edit files.
"""
```

Put that file at `.codex/agents/reviewer.toml` only if you want Codex's native agent list. Repeat it for `planner`, `implementer`, `tester`, `debugger`, and `handoff`, pointing each `developer_instructions` at the matching markdown file.

## Other tools

Tools that already auto-read root `AGENTS.md` (for example OpenCode, Amp, Cline, and Kilo) follow the protocol with no extra file in this kit. Anything that loads no project file can use the one-line paste in the README.

## Not verified by running the tool

- Claude Code, Cursor, and Codex were not started against this repo. The tests parse the hook JSON and run the shared scripts with sample payloads. They do not prove that a current build of each product loads those files.
- Codex project hooks and custom agents require a trusted `.codex/` directory. This kit documents that and does not create the directory.
- Codex skill discovery from `.agents/skills/` is the shared Agent Skills path this kit already uses for Cursor.
