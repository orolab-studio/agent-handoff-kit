# Backlog

Selection rule lives in AGENTS.md. Lower priority runs first. A `doing` task beats every `ready` task. Equal priority breaks to the smaller task number.

## Tasks

### T1 - Ship the continuity kit
- status: done
- priority: 10
- acceptance: The installer, adapters, and checks exist, and bash scripts/test-install.sh passes.

### T2 - Slim adapters to Claude, Cursor, and Codex
- status: done
- priority: 20
- acceptance: Extra tool adapters are gone. The installer and checks cover Claude Code, Cursor, Codex via AGENTS.md, and .agents/. bash scripts/test-install.sh passes.

### T3 - Add lint, git hooks, and agent roles
- status: done
- priority: 30
- acceptance: install.sh copies lint, .githooks, agent hooks, and role symlinks without overwriting files. check-continuity.sh parses the hook configs. bash scripts/test-install.sh passes.

### T4 - Add an npx installer
- status: done
- priority: 40
- acceptance: `npx --yes ./agent-handoff-kit-0.1.0.tgz --target <dir>` installs into an empty directory and into a directory that already has AGENTS.md and CLAUDE.md. Existing files are not overwritten. Symlinks are recreated when the tarball flattened them. core.hooksPath is set only when empty. bash scripts/test-install.sh passes. README lists the npx command first.
