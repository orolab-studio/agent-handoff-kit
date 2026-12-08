---
name: roles
description: Delegate to the shared continuity roles. Use when planning, implementing, testing, reviewing, debugging, or handing off.
disable-model-invocation: true
---

The role prompts live once in `.agents/agents/`. Read the matching file and follow it.

| Role | File | When |
| --- | --- | --- |
| planner | `.agents/agents/planner.md` | The task is still unclear |
| implementer | `.agents/agents/implementer.md` | Doing the task in `NOW.md` |
| tester | `.agents/agents/tester.md` | Before handoff |
| reviewer | `.agents/agents/reviewer.md` | Before handoff |
| debugger | `.agents/agents/debugger.md` | A check is failing |
| handoff | `.agents/agents/handoff.md` | After tester and reviewer |

Claude Code and Cursor load the same files through `.claude/agents/` and `.cursor/agents/`. Codex has no project agent folder in this kit. When running in Codex, read the same markdown and spawn a subagent with those instructions. A copy-paste TOML shape is in `docs/SOURCES.md`.
