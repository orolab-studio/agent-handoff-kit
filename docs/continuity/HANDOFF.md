# Handoff

Newest entries go at the top. Do not rewrite older entries.

## 2026-12-17T21:50+07:00 - Muse

- did: Added Context7 MCP (T9, D12). Claude Code gets .mcp.json, Cursor gets .cursor/mcp.json, Codex gets templates/codex-mcp.toml; all point at the hosted https://mcp.context7.com/mcp with no committed key. Installer manifests, tools.txt pruning, package.json files, check-continuity JSON parsing, test-install assertions, and the README MCP section updated.
- half_done: none
- blockers: none
- exact_next: Do not invent work. A develop to main PR releases the next version.
- commits: see the feat PR on develop

## 2026-12-09T08:10Z - grok-bot

- did: Added a PR template (T8, D11). `.github/PULL_REQUEST_TEMPLATE.md` has a required `Reference / Ticket`, a `Backlog link` to the `T<n>` task and any `D<n>` decision, `Summary`, `Acceptance`, optional `Screenshots / recordings (if any)` and `Evidence artifacts (if any)`, and a checklist. HTML comments carry the guidance. Setup installs it (both `scripts/install.sh` and the Node installer) and skips it when the repo already has a PR template under another name. AGENTS.md (End) and the reviewer role treat the ticket as required and the other two as optional. Tests in `test/cli.test.js`.
- half_done: none
- blockers: none
- exact_next: Do not invent work. A develop to main PR releases the next minor version.
- commits: see the feat PR on develop

## 2026-12-09T07:34Z - grok-bot

- did: Gave the CLI the same shape as specs-driven-kit (T7, D10). `ahk` (and `agent-handoff-kit`) now has `setup`, `check`, `status`, and `doctor`. `setup` asks which tools to install for (Claude Code, Cursor, Codex), installs only their files (`--tool`, `templates/tools.txt`), prints "N created, M merged, K skipped (--verbose lists files)", runs a doctor, and ends with "Next: in the agent chat, type /continue". Bare `agent-handoff-kit --target DIR` and every old flag still mean `setup`. The code moved to `src/` (cli, install-node, select, summary, doctor). `check-continuity.sh` checks only the adapters that are present. Setup prunes the unedited files of unselected tools (prompt or `--exact`; `--no-prune`, `--dry-run`), writes `.agents/handoff-kit-manifest.json`, and appends local-state lines to `.gitignore` once. README, AGENTS.md, PUBLISHING.md, and the Vietnamese section follow the specs-driven-kit order. Added `test/cli.test.js`, `test/prune.test.js` and an "ahk commands" section in `scripts/test-install.sh`.
- half_done: none
- blockers: none
- exact_next: Do not invent work. A develop to main PR releases the next minor version.
- commits: see the feat PR on develop

## 2026-12-09T06:50Z - cursor

- did: Added the CI/CD pipeline for the develop/main branch model (T6, D9). `release.yml` now runs on pushes to `main`: selftest and continuity gates, semantic-release (`.releaserc.json`, Node 24, devDependencies pinned in package-lock.json) with npm provenance, tag, CHANGELOG.md, GitHub Release with the npm pack tarball, then a merge of main back into develop. `release-preview.yml` dry-runs the next version on PRs into main. `kit-selftest.yml` runs on PRs into develop and main, adds actionlint and a PR-title check, and is reusable. `continuity.yml` gained workflow_call. test-install.sh reads the expected CLI version from package.json and asserts the pipeline files. Baseline tag v0.1.0 was pushed at afe0f04. RELEASING.md (operator guide, merged with the earlier draft) and PUBLISHING.md (tarball install) cross-link; README.md, AGENTS.md, and these state files describe the model. Also fixed `flutter build` seeding: scan_repo.py now seeds `flutter build apk|ios|web` from the platform folders, or `none`, because a bare `flutter build` fails.
- half_done: none
- blockers: none
- exact_next: Do not invent work. Merge develop into main through a PR with a merge commit when a release is wanted. The first release is computed from commits after v0.1.0.
- commits: see the squash commit of the CI/CD PR on develop

## 2026-12-09T01:41Z - cursor

- did: Prepared the npm publish as @orolab/agent-handoff-kit. Removed private from package.json, set the license to MIT (owner's choice) and added LICENSE. README, AGENTS.md, PUBLISHING.md, and the CLI help list npx --yes @orolab/agent-handoff-kit as the primary install and keep the GitHub form as a secondary option. The release workflow tarball glob now matches the scoped tarball name orolab-agent-handoff-kit-<version>.tgz. The npm publish itself is still pending: the npm token was refused with 403 because it cannot bypass 2FA.
- half_done: npm publish of @orolab/agent-handoff-kit 0.1.0
- blockers: npm token needs "Bypass 2FA" enabled, or the owner publishes with 2FA.
- exact_next: Publish @orolab/agent-handoff-kit 0.1.0 once an npm token that can bypass 2FA is available, then verify with npm view and npx --yes @orolab/agent-handoff-kit --help.
- commits: pending

## 2026-12-09T00:38Z - cursor

- did: Fixed the Flutter trial install bugs (T5). Root manifests now include pubspec.yaml (Flutter vs Dart), Gemfile, Gradle/Maven, .NET projects, and Package.swift. Lint, format, scripts/test.sh, and pre-push skip missing Dart/Flutter tools. An existing .gitignore is not modified unless --patch-gitignore; suggestions go to .gitignore.continuity. A preset core.hooksPath is warned with the enable command, recorded in seeded STATUS and HANDOFF, and --chain-hooks adds only missing wrappers. Product repos get a continuity workflow that does not run the kit self-test. The self-test, release tarball workflow, and scripts/test-install.sh stay out of the install manifest. The AWS example key is built at runtime, and secret-scan honors secret-scan:allow and .secretscanignore. README, AGENTS.md, and PUBLISHING.md document the npx exit 128 fallbacks. package.json stays private.
- half_done: none
- blockers: none
- exact_next: Do not invent work. The kit installs with npx github:orolab-studio/agent-handoff-kit. If that clone fails, use the fallbacks in README.md. If the human pastes a product idea, bootstrap it.
- commits: 8fff514

## 2026-12-08T15:05Z - cursor

- did: Added an npx installer (`bin/cli.js`, private `package.json` 0.1.0, no prepare script). It runs `install.sh` when bash exists and copies with Node otherwise. Symlinks are recreated from `templates/symlinks.txt` because npm pack stores them as regular files. Ignore patterns ship in `templates/gitignore.txt` because npm renames a packed `.gitignore` to `.npmignore`. Existing files are still skipped, and `core.hooksPath` is set only when empty. README lists `npx github:orolab-studio/agent-handoff-kit` first. `bash scripts/test-install.sh` passed, including pack, empty-dir install, existing AGENTS.md/CLAUDE.md, flattened symlinks, and the Node fallback. No claude, cursor-agent, or codex binary was on PATH, so there was no headless agent session.
- half_done: none
- blockers: none
- exact_next: Do not invent work. The kit installs with npx github:orolab-studio/agent-handoff-kit. If the human pastes a product idea, bootstrap it.
- commits: f900eec

## 2026-12-08T09:10Z - cursor

- did: Added stack-agnostic lint and format, .githooks, shared agent hooks, and role prompts for planner, implementer, tester, reviewer, debugger, and handoff. Claude and Cursor configs call .agents/hooks. Codex stays a snippet in templates/codex-hooks.json. bash scripts/test-install.sh passed.
- half_done: none
- blockers: none
- exact_next: Do not invent work. If the human pastes a product idea, bootstrap it. If they want kit changes, add a backlog task first.
- commits: 84b55d3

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
