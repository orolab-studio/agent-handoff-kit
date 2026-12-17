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

### T5 - Fix the Flutter trial install bugs
- status: done
- priority: 50
- acceptance: Installing into a Flutter repo detects a `flutter build <target>` (apk, ios, or web by platform folder), `flutter test`, and `flutter analyze`. An existing `.gitignore` is not modified unless `--patch-gitignore` is set. A preset `core.hooksPath` is left in place, the enable command is printed and recorded, and `--chain-hooks` adds only missing wrappers. The workflow copied into a product repo runs continuity checks and does not run `scripts/test-install.sh`. The AWS example key is not stored contiguously, and `bash scripts/test-install.sh` passes.

### T4 - Add an npx installer
- status: done
- priority: 40
- acceptance: `npx --yes ./agent-handoff-kit-0.1.0.tgz --target <dir>` installs into an empty directory and into a directory that already has AGENTS.md and CLAUDE.md. Existing files are not overwritten. Symlinks are recreated when the tarball flattened them. core.hooksPath is set only when empty. bash scripts/test-install.sh passes. README lists the npx command first.

### T6 - Automate releases from main
- status: done
- priority: 60
- acceptance: PRs target develop. A push to main runs selftest and continuity, then semantic-release publishes @orolab/agent-handoff-kit to npm with provenance, tags vX.Y.Z, attaches the npm pack tarball to a GitHub Release, and syncs main back into develop. PRs into main show a release preview. RELEASING.md, PUBLISHING.md, README.md, and AGENTS.md describe the flow, and bash scripts/test-install.sh passes.

### T7 - Align the CLI and docs with specs-driven-kit
- status: done
- priority: 70
- acceptance: `ahk setup`, `check`, `status`, and `doctor` exist, old flags still install, `--tool` limits the files, README follows the specs-driven-kit order, and bash scripts/test-install.sh passes.

### T8 - Ship a PR template with ticket, backlog, screenshot, and evidence sections
- status: done
- priority: 80
- acceptance: Setup installs `.github/PULL_REQUEST_TEMPLATE.md` with a required `Reference / Ticket`, a `Backlog link` to the `T<n>` task, and optional `Screenshots / recordings (if any)` and `Evidence artifacts (if any)` sections, and skips it when the repo already has a PR template under another name. The reviewer role and AGENTS.md treat the ticket as required and the other two as optional. bash scripts/test-install.sh passes.

### T9 - Ship Context7 MCP for Claude Code, Cursor, and Codex
- status: done
- priority: 90
- acceptance: Setup installs .mcp.json, .cursor/mcp.json, and templates/codex-mcp.toml pointing at the hosted Context7 server, --tool prunes them with their tool, check-continuity parses the JSON configs, and bash scripts/test-install.sh passes.
