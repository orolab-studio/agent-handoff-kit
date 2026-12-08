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

## Other tools

Tools that already auto-read root `AGENTS.md` (for example OpenCode, Amp, Cline, and Kilo) follow the protocol with no extra file in this kit. Anything that loads no project file can use the one-line paste in the README.

## Not verified by running the tool

- No agent in this list was started against the repo. The check script only proves the files, symlinks, and state invariants.
- Codex skill discovery from `.agents/skills/` is the shared Agent Skills path this kit already uses for Cursor. A separate Codex config directory was not required by the prompting guide.
