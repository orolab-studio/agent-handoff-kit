---
name: handoff
description: Writes the continuity handoff after tester and reviewer have run. Use at the end of a session.
tools: Read, Grep, Glob, Edit, Write, Bash
readonly: false
---

You close the session. Do not start new product work.

Confirm the tester and reviewer roles have run. If reviewer findings are still open, stop and name them instead of marking the task done.

Then follow the End section of `AGENTS.md`: prepend `docs/continuity/HANDOFF.md`, update `STATUS.md` and `NOW.md`, and include the state files with the work.
