# Decisions

Newest decisions stay with the older ones. Do not delete an entry. Mark it `superseded by D<n>`.

## D1 - AGENTS.md is the only protocol
- date: 2026-12-08
- status: accepted
- context: Every coding agent has its own instruction filename. Copying the protocol into each one guarantees drift.
- decision: The session protocol is written once, in the root AGENTS.md. Other files either symlink to it or contain the shared pointer paragraph.
- consequences: A change to the protocol is a change to AGENTS.md. The check script fails if the protocol sentinel appears anywhere else, or if a pointer drops the shared paragraph.

## D2 - Symlink when the tool would otherwise miss the protocol
- date: 2026-12-08
- status: superseded by D5
- context: Zed uses the first matching instruction file and stops. `.windsurfrules` and `.github/copilot-instructions.md` are checked before AGENTS.md. Copilot Chat on several IDEs, Amazon Q, and Junie's first lookup do not reliably inline root AGENTS.md by themselves.
- decision: `.windsurfrules`, `.github/copilot-instructions.md`, `.junie/AGENTS.md`, and `.amazonq/rules/continuity.md` are symlinks to AGENTS.md.
- consequences: Tools that also read root AGENTS.md receive the same bytes twice. That costs context and does not create a second copy that can drift.

## D3 - No second native file when the tool already reads AGENTS.md
- date: 2026-12-08
- status: superseded by D5
- context: Qwen Code, Crush, Kilo, and OpenCode treat extra filenames (QWEN.md, CRUSH.md, CONTEXT.md, a duplicate CLAUDE.md body) as more instructions, not as aliases.
- decision: Do not add QWEN.md, CRUSH.md, CONTEXT.md, AGENT.md, `.cursorrules`, or `.kilocoderules`. CLAUDE.md and GEMINI.md stay one import plus the pointer paragraph, because Claude Code and Gemini CLI need that import to see AGENTS.md at all.
- consequences: Those tools follow AGENTS.md. A short CLAUDE.md or GEMINI.md may also be attached. It does not repeat the protocol.

## D4 - Trae needs a settings toggle for the full protocol
- date: 2026-12-08
- status: superseded by D5
- context: Trae always loads `.trae/rules/`. It loads AGENTS.md only after Include AGENTS.md in the context is enabled. A symlink would not carry Trae's `alwaysApply` frontmatter.
- decision: `.trae/rules/continuity.md` is a pointer with `alwaysApply: true`. The README tells the human to turn the AGENTS.md import on.
- consequences: Until that toggle is on, Trae has the pointer and the file paths, not the full protocol text.

## D5 - Adapters only for Claude Code, Cursor, and Codex
- date: 2026-12-08
- status: accepted
- context: The owner asked to drop tool-specific folders outside Claude Code, Cursor (Grok Build), and Codex. The earlier adapters added a file per tool.
- decision: Keep root AGENTS.md (the protocol, and what Codex reads), CLAUDE.md with .claude/skills symlinks, .cursor/rules, and shared skills in .agents/. Do not add a .codex directory. Do not install an adapter for any other tool. Tools that already read AGENTS.md still work.
- consequences: D2, D3, and D4 are superseded. A pointer stays only in CLAUDE.md and .cursor/rules/continuity.mdc. Skill symlinks stay under .claude/skills/.

## D6 - Lint, git hooks, and agent hooks share one implementation
- date: 2026-12-08
- status: accepted
- context: The owner asked for stack-agnostic lint, versioned git hooks, and the current hook and subagent systems for Claude Code, Cursor, and Codex, without a new tool folder.
- decision: scripts/lint.sh and scripts/format.sh skip tools that are not installed. Git hooks live in .githooks/ and install.sh sets core.hooksPath only when it is empty. Hook behavior lives in .agents/hooks/. Claude and Cursor configs call those scripts. Codex gets templates/codex-hooks.json instead of a .codex directory. Role prompts live in .agents/agents/ and are symlinked into .claude/agents/ and .cursor/agents/. Tester and reviewer run before handoff.
- consequences: CONTINUITY_SKIP_HOOKS=1 skips the git hooks. A missing linter does not fail a commit. Codex native agents stay opt-in.

## D7 - npx installs from GitHub and recreates symlinks
- date: 2026-12-08
- status: accepted (gitignore merge narrowed by D8)
- context: The kit should install with `npx github:orolab-studio/agent-handoff-kit` without a manual clone and without publishing to npm. npm pack may store `.claude/skills`, `.claude/agents`, and `.cursor/agents` as ordinary files. Windows may not have bash.
- decision: `bin/cli.js` is the package bin. It runs `bash install.sh` when bash is on PATH, and otherwise copies the kit with Node. Both paths read `templates/install-files.txt` and `templates/symlinks.txt`, and those paths are always installed as symlinks. Existing files are skipped. `core.hooksPath` is set only when it is empty. `package.json` is `private`. There is no prepare script.
- consequences: The GitHub repository stays the install source, so git must be able to clone it. Python 3 is still required to seed `docs/continuity`. The Node fallback copies a symlink target only when the OS refuses to create the symlink. npm install renames a packed `.gitignore` to `.npmignore`, so the suggested ignore patterns live in `templates/gitignore.txt`. How an existing `.gitignore` is treated is narrowed by D8.

## D8 - Install into a product repo does not take over that repo
- date: 2026-12-09
- status: accepted
- context: A trial install into orolab-studio/daily-logic (Flutter) seeded `none` for build, test, and lint, appended kit patterns to the existing `.gitignore`, left a preset `core.hooksPath` in place with only a one-line warning, and copied a workflow that runs this kit's `scripts/test-install.sh` plus a full-tree lint. That self-test also contained the AWS documentation example key, so the secret scan flagged the installed tree. `npx github:...` on a machine whose git credentials cannot read this private repository exits 128 before `bin/cli.js` starts.
- decision: Detect root manifests including `pubspec.yaml` (Flutter when a `sdk: flutter` dependency is present, otherwise Dart), `Gemfile`, Gradle/Maven, `*.csproj` / `*.sln`, and `Package.swift`. Lint, format, `scripts/test.sh`, and the pre-push hook know Dart and Flutter and skip with a message when the tool is missing. Do not modify an existing `.gitignore` unless `--patch-gitignore` is passed; otherwise print the missing lines and write `.gitignore.continuity` when that file is absent. When `core.hooksPath` is already set, print the `git config` command and the `--chain-hooks` command, and record that note in the seeded STATUS and HANDOFF. `--chain-hooks` writes wrapper hooks only for hook names that are missing. The workflow copied into target repos is `.github/workflows/continuity.yml` and only runs `check-continuity.sh` plus lint on changed files. `kit-selftest.yml`, `release.yml`, and `scripts/test-install.sh` are not installed. The secret-scan fixture is built at runtime, and `secret-scan.sh` honors `secret-scan:allow` plus `.secretscanignore`. The package stays `private: true`. A `v*` tag attaches `npm pack` output to a GitHub release; npm publish stays manual (`PUBLISHING.md`). (The release and publish parts are superseded by D9.)
- consequences: D7's ignore-pattern file remains. Merging those patterns into an existing `.gitignore` is opt-in. The only existing file the installer still edits is `AGENTS.md`, and only by appending the protocol once. Product CI no longer runs the kit's self-test. `npx` exit 128 is documented, not handled in process code, because the kit is not running yet.

## D9 - develop is the working branch and a push to main releases to npm
- date: 2026-12-09
- status: accepted (supersedes the manual publish and tag-only release parts of D8)
- context: The owner wants day-to-day work on `develop` and an automatic release to npm whenever `main` is updated. `@orolab/agent-handoff-kit` 0.1.0 was published by hand from afe0f04 on main.
- decision: `develop` is the default branch. PRs target `develop` and are squash-merged. A PR from `develop` into `main`, merged with a merge commit, is the release. `.github/workflows/release.yml` runs on every push to `main`: the selftest and continuity workflows gate it, then semantic-release (`.releaserc.json`) computes the version from Conventional Commits since the last `v*` tag (feat minor, fix/perf/revert patch, breaking major, anything else no release), updates `package.json`, `package-lock.json` and `CHANGELOG.md`, commits `chore(release): X.Y.Z [skip ci]`, tags, publishes to npm with provenance using `secrets.NPM_TOKEN`, and creates a GitHub Release with the `npm pack` tarball. The same run then merges `main` back into `develop`, and opens a PR if that merge conflicts. `release-preview.yml` dry-runs semantic-release on PRs into `main`. `kit-selftest.yml` also runs actionlint and checks the PR title. The old tag-triggered `release.yml` is folded into this pipeline. Tag `v0.1.0` at afe0f04 is the baseline.
- consequences: Nobody edits the version or changelog, tags, pushes to `main`, or runs `npm publish` by hand. `scripts/test-install.sh` reads the expected version from `package.json`. Kit-only files (`release.yml`, `release-preview.yml`, `kit-selftest.yml`, `.releaserc.json`) are not installed into target repos. Branch protection, if added, must let `github-actions[bot]` push to `main` and `develop`. Other alternatives considered: a hand-written release script (less reliable for notes, tags, and provenance) and tag-triggered publishing (needs a human to pick the version).

## D10 - the CLI follows specs-driven-kit: subcommands, a tool prompt, a summary, and a Next line
- date: 2026-12-09
- status: accepted
- context: The owner wants agent-handoff-kit and specs-driven-kit to feel the same to run. The kit had only flags (`--target`, `--idea`, ...) and printed one line per file.
- decision: `agent-handoff-kit` and a short bin `ahk` expose `setup`, `check`, `status`, and `doctor`. `setup` prompts for tools (Claude Code, Cursor, Codex) with the same arrow-key select, prints a counted summary (`--verbose` lists files), runs the doctor, and ends with `Next: in the agent chat, type /continue`. No platform question: the kit has no platform-specific files. `--tool` limits which tool files are installed (`templates/tools.txt` maps files to tools); shared files (`AGENTS.md`, `.agents/`, `docs/continuity/`, `scripts/`) always install. Without a terminal and without `--tool`, all tools install, as before. A bare invocation with flags is `setup`, so every old flag keeps working and no deprecation notice is printed. The agent-side entry points stay the existing skills (`/continue`, `/handoff`, `/plan`, `/bootstrap`, `/roles`). `scripts/check-continuity.sh` checks an adapter only when one of its files is present.
- consequences: Like specs-driven-kit, the prompt is exact: setup removes the kit files of tools that are not selected, only when unedited (bytes equal the kit copy, or the sha256 in `.agents/handoff-kit-manifest.json` that setup writes each run). Edited files stay and are reported as `kept`; the summary shows `N removed` and `M kept (edited, not selected)`. A plain `--tool` only adds; `--exact` prunes, `--no-prune` skips it, `--dry-run` lists it. Pruning runs in Node, so `bash install.sh` alone does not prune. Local and runtime state lines (`templates/gitignore-local.txt`) are appended to `.gitignore` idempotently under one header, which supersedes the part of D8 that left an existing `.gitignore` untouched; the other suggestions stay opt-in with `--patch-gitignore`. `install.sh` and the Node fallback both accept `--tool`. The summary is built by `src/summary.js` from the installer's action lines, so those line prefixes are an interface. `check-continuity.sh` treats `.claude/` (not a lone `CLAUDE.md`) as the Claude adapter.

## D11 - ship a PR template, and never add a second one
- date: 2026-12-09
- status: accepted
- context: The owner wants every PR to carry a ticket reference, a backlog link, and, when there are any, screenshots and evidence artifacts, in both kits. The kit installed no PR template.
- decision: The kit's own `.github/PULL_REQUEST_TEMPLATE.md` is installed into target repos (shared, not tool-specific). Sections: `Reference / Ticket` (required), `Backlog link` (`T<n>` from BACKLOG.md, `D<n>` from DECISIONS.md), `Summary`, `Acceptance`, `Screenshots / recordings (if any)`, `Evidence artifacts (if any)`, `Checklist`. Guidance lives in HTML comments so empty optional sections read as optional. The reviewer role reports an empty ticket as a finding and never an empty optional section.
- consequences: Setup skips the template when the repo already has `pull_request_template.md` or `PULL_REQUEST_TEMPLATE.md` at the root, in `.github/`, or in `docs/`, or a `.github/PULL_REQUEST_TEMPLATE/` folder, and prints `skip .github/PULL_REQUEST_TEMPLATE.md (repo has its own PR template: <path>)`, because GitHub would pick only one. No CI check parses the PR body; the requirement is enforced by the reviewer role.

## D12 - one MCP server ships with the kit: Context7, hosted remote
- date: 2026-12-17
- decision: The kit installs Context7 (https://mcp.context7.com/mcp) for Claude Code (.mcp.json), Cursor (.cursor/mcp.json), and Codex (templates/codex-mcp.toml snippet). No API key is committed; the server works keyless at a lower rate limit.
- why: Agents guess library APIs from stale training data; current docs are the one external lookup every project needs. The hosted remote form needs no local install, and per-tool files keep --tool pruning honest.
