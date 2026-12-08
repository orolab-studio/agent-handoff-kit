# Sources

Checked 2026-12-08. "Fetched" means this session retrieved the page text. "Quoted elsewhere" means a secondary write-up quoted the vendor, and this session did not re-open the vendor page. None of these tools were executed here, so auto-load behavior is from their docs, not from a live session.

The shared format overview is [AGENTS.md](https://agents.md/).

## Reads root AGENTS.md, so this repo does not add a second native file

| Tool | What the docs say | Source |
| --- | --- | --- |
| OpenAI Codex | Reads `AGENTS.md` from `~/.codex` and from the repo root down to the working directory. Later directories override earlier ones. `AGENTS.override.md` can stand in for `AGENTS.md`. | Fetched: [Codex prompting guide](https://developers.openai.com/cookbook/examples/gpt-5/codex_prompting_guide), [iterating workflows](https://developers.openai.com/cookbook/examples/codex/iterating-development-workflows-with-codex) |
| Cursor / Grok Build, Agents Window | `AGENTS.md` in the project root and subdirectories is a plain-markdown alternative to `.cursor/rules`. Project rules are `.cursor/rules/*.mdc`. A plain `.md` in that folder is ignored. | Fetched: [cursor.com/docs/rules](https://cursor.com/docs/rules) |
| Grok terminal / Grok Build TUI | Loads `AGENTS.md` (also `Agents.md`, `AGENT.md`, `CLAUDE.md`). Loads every plain `*.md` in `.grok/rules/`. Reads plain `*.md` in `.cursor/rules/` and `.claude/rules/` for compatibility. Does not load `.mdc`. | Docs excerpt retrieved 2026-12-08, page dated 2026-11-23: [docs.grok.com project rules](https://docs.grok.com/build/features/project-rules). The same split is on the fetched Cursor rules page. |
| OpenCode | Loads `AGENTS.md` from the workspace toward the project root. If a directory has no `AGENTS.md`, it reads `CLAUDE.md` instead. An `AGENTS.md` wins, so a symlink between the two would load once. | Fetched via search snippet of [opencode.ai/docs/instructions](https://opencode.ai/docs/instructions) |
| Kilo Code | Discovers `AGENTS.md`, and also recognizes `CLAUDE.md` and `CONTEXT.md`. Legacy `.kilocoderules` still migrates in. Nested `AGENTS.md` loads when a file in that directory is read. | Fetched: [custom instructions](https://kilo.ai/docs/customize/custom-instructions), [Agents.md](https://kilo.ai/docs/customize/agents-md) |
| Qwen Code | Loads `~/.qwen/QWEN.md`, project `QWEN.md`, project `AGENTS.md`, and `.qwen/QWEN.local.md`. Docs say an existing `AGENTS.md` is enough; do not duplicate it. | Fetched: [Qwen Code memory](https://qwenlm.github.io/qwen-code-docs/en/users/features/memory/) |
| Amp | Always includes `AGENTS.md` from the working directory and parents. If a directory has no `AGENTS.md`, `AGENT.md` or `CLAUDE.md` is included instead. Subtree files load when a file there is read. | Search excerpt of [ampcode.com/docs/customize/agents-md](https://ampcode.com/docs/customize/agents-md) |
| Kiro | Workspace `AGENTS.md` is always included and does not support inclusion modes. `.kiro/steering/*.md` is the native steering directory, with `inclusion: always` as the default mode. `#[[file:...]]` pulls another file into steering. | Fetched: [kiro.dev/docs/steering](https://kiro.dev/docs/steering/) |
| Google Antigravity | Loads `AGENTS.md` and `GEMINI.md` from the workspace and parents, plus `.agents/rules/*.md`. | Search excerpts of [antigravity.google/docs/rules](https://antigravity.google/docs/rules/) and [customization discovery](https://antigravity.google/docs/customization-discovery/) |
| Factory Droid | Loads `AGENTS.md` (also lowercase and `CLAUDE.md` as compatibility names). The docs say not to create every compatible filename. | Search excerpt of [docs.factory.com/harness/agents-md](https://docs.factory.com/harness/agents-md.md) |
| Goose | Default context filenames are `AGENTS.md` and `.goosehints`, walked from the working directory up to the repo root. | Search excerpt of the Goose hints guide (retrieved as [using-goosehints.md](https://github.com/aaif-goose/goose/blob/main/documentation/docs/guides/context-engineering/using-goosehints.md)) |
| Crush | Project context includes `AGENTS.md`, `CRUSH.md`, `CLAUDE.md`, `GEMINI.md`, `.cursorrules`, and `.github/copilot-instructions.md`. | Search excerpt of [Crush global context](https://github.com/charmbracelet/crush/blob/main/docs/advanced/03-global-context.md) |
| Augment / Auggie | Loads `.augment/rules/` plus `AGENTS.md`, or `CLAUDE.md` when `AGENTS.md` is absent. Workspace rule frontmatter `type: always_apply` is the default. | Fetched via search: [CLI rules](https://docs.augmentcode.com/cli/rules) |

## Needs an adapter

| Tool | Adapter in this repo | Why | Source |
| --- | --- | --- | --- |
| Claude Code | `CLAUDE.md` starts with `@AGENTS.md` | Claude reads `AGENTS.md` only when no `CLAUDE.md`, `.claude/CLAUDE.md`, or `CLAUDE.local.md` is in the working directory or above. An import is expanded. `@` inside backticks is not imported. Direct `AGENTS.md` reads need v2.1.277 or later. | Fetched: [code.claude.com/docs/en/memory](https://code.claude.com/docs/en/memory) |
| Gemini CLI | `GEMINI.md` starts with `@./AGENTS.md` | Default context file is `GEMINI.md`. `@./file.md` imports are expanded. Adding `AGENTS.md` to `context.fileName` as well would load it twice. | Fetched: [geminicli.com GEMINI.md](https://geminicli.com/docs/cli/gemini-md/) and the memory import processor |
| GitHub Copilot | `.github/copilot-instructions.md` symlinks to `AGENTS.md` | Copilot Chat on GitHub.com, Visual Studio, JetBrains, Eclipse, and Xcode reads repository instructions from `copilot-instructions.md` and does not list `AGENTS.md`. The cloud coding agent, Copilot CLI, and VS Code chat do read `AGENTS.md`, so those surfaces see the symlink and the real file. | Fetched: [custom instruction support](https://docs.github.com/en/copilot/reference/custom-instructions-support), [add repository instructions](https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/add-custom-instructions/add-repository-instructions) |
| Zed | `.windsurfrules` symlinks to `AGENTS.md` | Zed uses the first match only, in this order: `.rules`, `.cursorrules`, `.windsurfrules`, `.clinerules`, `.github/copilot-instructions.md`, `AGENT.md`, `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`. A short file earlier in the list would hide `AGENTS.md`. | Fetched: [zed.dev/docs/ai/instructions](https://zed.dev/docs/ai/instructions) |
| Junie | `.junie/AGENTS.md` symlinks to `../AGENTS.md` | Discovery order is `.junie/AGENTS.md`, then root `AGENTS.md` combined with `.junie/rules/`. Identical global and project content is deduped; dedupe of a symlink plus the root file was not stated. | Search excerpt of [Junie guidelines](https://junie.jetbrains.com/docs/guidelines-and-memory.html) |
| Amazon Q Developer | `.amazonq/rules/continuity.md` symlinks to `AGENTS.md` | Rules are Markdown files in `.amazonq/rules/`, loaded for IDE chat. The page does not mention `AGENTS.md`. Whether the IDE follows the symlink was not tested. | Fetched via search: [AWS project rules](https://docs.aws.amazon.com/amazonq/latest/qdeveloper-ug/context-project-rules.html) |
| Aider | `.aider.conf.yml` `read:` | Aider does not load a conventions file on its own. The documented switch is `/read`, `--read`, or `read:` in `.aider.conf.yml`. | Not re-fetched on 2026-12-08. Quoted by [rulefiles.dev/matrix](https://rulefiles.dev/matrix/) (reviewed 2026-11-04) from Aider's conventions page. |
| Trae | `.trae/rules/continuity.md` with `alwaysApply: true` | Project rules in `.trae/rules/` are the native always-on files. `AGENTS.md` and `CLAUDE.md` load only after the Import Settings toggles are turned on. The docs describe the toggle as a step you must take, so this repo does not assume it is already on. A symlink would not carry `alwaysApply`. | Fetched: [docs.trae.ai/ide/rules](https://docs.trae.ai/ide/rules) |
| Cline | `.clinerules/continuity.md` pointer | Cline reads `.clinerules/` or `.cline/rules/`, plus `.cursorrules`, `.windsurfrules`, and `AGENTS.md`. The directory form is used so there is no file named `.clinerules` sitting on Zed's first-match list. `.windsurfrules` is still the Zed symlink, so Cline also receives that full copy. | Fetched via search: [docs.cline.bot/customization/cline-rules](https://docs.cline.bot/customization/cline-rules) |
| Roo Code | `.roo/rules/continuity.md` pointer | Roo loads root `AGENTS.md` by default (`roo-cline.useAgentRules`, default true) and resolves symlinks. Preferred rules live in `.roo/rules/`. Legacy `.roorules` and `.clinerules` are fallbacks when that directory is missing or empty. | Search excerpt of the Roo custom-instructions page (mirror that returned the text: `roocodeinc.github.io/Roo-Code/features/custom-instructions/`) |
| Continue | `.continue/rules/continuity.md` | The rules guide documents `.continue/rules/*.md` with `alwaysApply`. It does not mention `AGENTS.md`. Current `main` of `loadMarkdownRules.ts` also always-applies the first existing file among `AGENTS.md`, `AGENT.md`, and `CLAUDE.md`. | Fetched guide: [docs.continue.dev rules](https://docs.continue.dev/customize/deep-dives/rules). Source: [loadMarkdownRules.ts](https://github.com/continuedev/continue/blob/main/core/config/markdown/loadMarkdownRules.ts) |
| Windsurf / Devin Desktop | `.windsurfrules` symlink, plus root `AGENTS.md` | Secondary matrix, reviewed 2026-11-04, quotes Devin docs: `AGENTS.md` is always-on, and legacy `.windsurfrules` is still imported. Devin Desktop is described there as the June 2026 name for Windsurf. The vendor page was not re-fetched on 2026-12-08. | [rulefiles.dev/matrix](https://rulefiles.dev/matrix/) |

## Skills and prompts

| Surface | Path this repo uses | Source |
| --- | --- | --- |
| Claude Code | `.claude/skills/<name>/SKILL.md`. `.claude/commands/` still works. `disable-model-invocation: true` keeps a skill from running on its own. | Fetched: [code.claude.com/docs/en/skills](https://code.claude.com/docs/en/skills) |
| Cursor / Grok Build and Codex | `.agents/skills/<name>/SKILL.md`. Cursor also scans `.cursor/skills/` and `.claude/skills/`. This repo does not copy the skill a third time into `.cursor/skills/`. | Not fully re-fetched. The layout is the Agent Skills path documented for Copilot and described for Cursor in the customization notes retrieved 2026-12-08. |
| GitHub Copilot skills | `.agents/skills/`, `.claude/skills/`, or `.github/skills/` | Fetched: [agent skills](https://docs.github.com/en/copilot/concepts/customizations/agent-skills) and the [customization cheat sheet](https://docs.github.com/en/copilot/reference/customization-cheat-sheet) |
| GitHub Copilot prompts | `.github/prompts/*.prompt.md`, invoked on purpose, not always-on. Prompt files are not supported on Copilot CLI or GitHub.com. | Fetched: [prompt files](https://docs.github.com/en/copilot/concepts/prompting-and-context/prompt-files) |

## Not verified by running the tool

- No agent in this list was started against the repo. The check script only proves the files, symlinks, and state invariants.
- Antigravity was not confirmed to expand Gemini-style `@./AGENTS.md` imports. If it does, `GEMINI.md` plus root `AGENTS.md` injects the protocol twice. If it does not, `GEMINI.md` is only the pointer.
- Amazon Q symlink following was not tested.
- Junie dedupe of `.junie/AGENTS.md` when it is a symlink of root `AGENTS.md` was not tested. The documented order checks `.junie/AGENTS.md` first.
- Continue's published rules guide and its `main` source disagree about `AGENTS.md`. Both files are shipped so either behavior still lands on the protocol.
- Kilo lists `AGENTS.md`, `CLAUDE.md`, and `CONTEXT.md` as recognized names and does not say they are mutually exclusive. `CLAUDE.md` is kept to the import plus the pointer.
- Crush reads `CLAUDE.md`, `GEMINI.md`, and `copilot-instructions.md` in addition to `AGENTS.md`. The copilot path is a symlink, so Crush gets two full copies. The other two files are short.
- Copilot coding agent reads both the symlink and `AGENTS.md` (two copies). Copilot Chat on the IDEs that do not read `AGENTS.md` gets one copy, through the symlink.
- Cline and Devin read `.windsurfrules` and `AGENTS.md`. Those are the same bytes.
- Aider's `read:` key was not re-checked against the live vendor page on 2026-12-08.
- Windsurf / Devin primary docs were not re-fetched on 2026-12-08.
- Whether a directory named `.clinerules` would satisfy Zed's `.clinerules` probe was not tested. Zed stops earlier, on the `.windsurfrules` symlink, as long as that symlink is present.
