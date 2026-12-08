# Continuity state

Agents read this directory first and update it last. The session rules live only in the root `AGENTS.md`.

| File | What it holds |
| --- | --- |
| `VISION.md` | Who the product is for, the problem, the outcome, non-goals |
| `STATUS.md` | Phase, health, commands, and the active task |
| `BACKLOG.md` | Prioritized tasks. Lower `priority` runs first |
| `NOW.md` | The single next task. Must match the selection rule |
| `DECISIONS.md` | Choices worth keeping. Supersede, do not delete |
| `HANDOFF.md` | What the last session did, left unfinished, and what to do next |

`phase` is `bootstrap` (idea not turned into a spec yet), `seeded` (installer guessed from the repo), `building`, or `steady`.

A task is `ready`, `doing`, `blocked`, or `done`. At most one task should be `doing`.
