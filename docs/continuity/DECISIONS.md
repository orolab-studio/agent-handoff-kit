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
- status: accepted
- context: The kit should install with `npx github:thiendev2109/agent-handoff-kit` without a manual clone and without publishing to npm. npm pack may store `.claude/skills`, `.claude/agents`, and `.cursor/agents` as ordinary files. Windows may not have bash.
- decision: `bin/cli.js` is the package bin. It runs `bash install.sh` when bash is on PATH, and otherwise copies the kit with Node. Both paths read `templates/install-files.txt` and `templates/symlinks.txt`, and those paths are always installed as symlinks. Existing files are skipped. `core.hooksPath` is set only when it is empty. `package.json` is `private`. There is no prepare script.
- consequences: The private GitHub repository stays the install source, so git must be able to clone it. Python 3 is still required to seed `docs/continuity`. The Node fallback copies a symlink target only when the OS refuses to create the symlink. npm install renames a packed `.gitignore` to `.npmignore`, so the patterns that get merged live in `templates/gitignore.txt`.
