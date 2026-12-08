# Continuity kit

A stack-agnostic starter for vibe-coding projects. The next coding agent — whichever one you open — reads the same protocol and the same project state, then does the next piece of work.

Owner: Shinz Nguyen (GitHub [thiendev2109](https://github.com/thiendev2109), brand Orolab).

The protocol is only in [`AGENTS.md`](AGENTS.md). Per-tool files are symlinks to that file, or a one-paragraph pointer. Living state is plain Markdown in [`docs/continuity/`](docs/continuity/README.md). Citations for what each tool auto-loads are in [`docs/SOURCES.md`](docs/SOURCES.md).

## New idea

Clone the kit from GitHub, or open https://github.com/thiendev2109/agent-handoff-kit and choose **Use this template** to start a new repository from it.

```bash
git clone https://github.com/thiendev2109/agent-handoff-kit.git && bash agent-handoff-kit/install.sh --target ../my-app --idea "a shared grocery list for one household"
```

From a checkout you already have:

```bash
bash install.sh --target ../my-app --idea "a shared grocery list for one household"
```

Then open `../my-app` in any agent and say `continue` or `làm tiếp`. The first task is to turn that sentence into a spec and a backlog. Product code waits until that task is done, unless you asked the agent to build in the same turn.

To turn **this** checkout into the product instead of a new directory:

```bash
bash install.sh --reseed --idea "a shared grocery list for one household"
```

`--reseed` replaces the six state files. It does not replace `AGENTS.md`.

## Existing project

```bash
git clone https://github.com/thiendev2109/agent-handoff-kit.git && bash agent-handoff-kit/install.sh --target /path/to/your/repo
```

The script copies kit files that are missing. It does not overwrite a file that is already there. If `AGENTS.md` exists, your text stays and the protocol is appended once. If `CLAUDE.md` exists, it is left untouched and the script warns you: Claude Code will ignore `AGENTS.md` until the first line of that file is `@AGENTS.md`.

The installer scans the repo (README, manifests, recent commits) and writes `docs/continuity/`. Treat that scan as unverified. The first task says so.

Run it again any time. A second run skips everything it already installed.

```bash
bash install.sh --dry-run --target .
```

A lone `curl` of `install.sh` is not enough: the script copies sibling files from the kit checkout. Clone https://github.com/thiendev2109/agent-handoff-kit, then point `--target` at the project. You can also use GitHub **Use this template** on that repository to create a new repo that already contains the kit. There is no published `npx` package.

## What you say to an agent

`continue`, `làm tiếp`, `next`, and `keep going` mean: read the state, run the recorded build and tests, do the task in `docs/continuity/NOW.md`, and update the state before stopping.

These do the same job when the tool has slash commands or skills:

| Command | What it does |
| --- | --- |
| `/continue` | Run the session protocol in `AGENTS.md` |
| `/handoff` | Write the handoff and stop |
| `/plan` | Update vision and backlog only |
| `/bootstrap` | Turn a plain-language idea into the spec and backlog |

Skills live in `.agents/skills/` (Codex, Cursor / Grok Build, Copilot). `.claude/skills/` symlinks there for Claude Code. Copilot prompt files are `.github/prompts/*.prompt.md`.

## Any chat that loads nothing

Paste this:

```text
Read AGENTS.md and follow it. Then read docs/continuity/STATUS.md and docs/continuity/NOW.md and do that task.
```

## DeepSeek, and other models

DeepSeek does not have its own project-instruction file. The **tool** loads the files; the model only sees that context. Run DeepSeek inside one of these and you get the protocol:

| You run DeepSeek in | What loads |
| --- | --- |
| Cline | Root `AGENTS.md`, plus the short `.clinerules/` pointer |
| Roo Code | Root `AGENTS.md` |
| Aider | The `read:` list in `.aider.conf.yml` (`AGENTS.md`, `STATUS.md`, `NOW.md`) |
| OpenCode | Root `AGENTS.md` |
| Continue | Root `AGENTS.md` (current loader) and `.continue/rules/continuity.md` |
| Trae | `.trae/rules/continuity.md` always. Full `AGENTS.md` after you enable Include AGENTS.md |
| Kilo Code | Root `AGENTS.md` |

The same mapping applies to any other model those tools host.

## How each tool picks this up

Symlinks are there when a short pointer would **hide** `AGENTS.md` (Zed stops at the first match) or when the tool never reads `AGENTS.md` (Copilot Chat on several IDEs, Amazon Q). Everywhere else the tool already reads `AGENTS.md`, so the extra file is the shared pointer and cannot drift into a second protocol.

| Tool | Entry in this repo | What that tool auto-loads |
| --- | --- | --- |
| Claude Code | `CLAUDE.md` imports `@AGENTS.md` | With a `CLAUDE.md` present, Claude reads that file and not `AGENTS.md`, unless the file imports it |
| OpenAI Codex | `AGENTS.md` | `AGENTS.md` from the repo root down to the working directory |
| Cursor / Grok Build | `AGENTS.md` and `.cursor/rules/continuity.mdc` | Root `AGENTS.md`. Agents Window also reads `.cursor/rules/*.mdc` |
| Grok terminal | `AGENTS.md` and `.grok/rules/continuity.md` | `AGENTS.md`, and every plain `*.md` in `.grok/rules/`. It does not read `.mdc` |
| Gemini CLI | `GEMINI.md` imports `@./AGENTS.md` | `GEMINI.md` by default, not `AGENTS.md`. Do not also add `AGENTS.md` to `context.fileName` |
| Google Antigravity | `AGENTS.md` and `GEMINI.md` | Both `AGENTS.md` and `GEMINI.md` |
| GitHub Copilot | symlink `.github/copilot-instructions.md` | Chat in several IDEs reads only `copilot-instructions.md`. The coding agent also reads `AGENTS.md`, so it sees the same bytes twice |
| Windsurf / Devin | symlink `.windsurfrules` | Devin reads `AGENTS.md` and legacy `.windsurfrules`. Zed also stops on `.windsurfrules` before it ever reaches `AGENTS.md`, so this symlink is the full protocol |
| Cline | `AGENTS.md` and `.clinerules/continuity.md` | `AGENTS.md`, `.clinerules/`, and `.windsurfrules` |
| Roo Code | `AGENTS.md` and `.roo/rules/continuity.md` | `AGENTS.md`. A filled `.roo/rules/` stops the legacy `.clinerules` fallback |
| Aider | `.aider.conf.yml` | Only files listed under `read:` |
| OpenCode | `AGENTS.md` | `AGENTS.md`. In a directory that has one, `CLAUDE.md` is not used |
| Kilo Code | `AGENTS.md` | `AGENTS.md` (and it also recognizes `CLAUDE.md` and `CONTEXT.md`) |
| Qwen Code | `AGENTS.md` | `AGENTS.md` and `QWEN.md`. This repo does not add `QWEN.md`, or the protocol would load twice |
| Trae | `.trae/rules/continuity.md` | Project rules always. `AGENTS.md` only if Include AGENTS.md is on |
| Kiro | `AGENTS.md` and `.kiro/steering/continuity.md` | Workspace `AGENTS.md` is always included |
| Amp | `AGENTS.md` | `AGENTS.md`. `CLAUDE.md` is only a fallback when `AGENTS.md` is absent |
| Zed | symlink `.windsurfrules` | The **first** existing file in a fixed list. `.windsurfrules` comes before `AGENTS.md` |
| Continue | `AGENTS.md` and `.continue/rules/continuity.md` | Current source always-applies root `AGENTS.md`. The rules guide does not mention it |
| Junie | symlink `.junie/AGENTS.md` | Junie looks at `.junie/AGENTS.md` first, then root `AGENTS.md` |
| Goose | `AGENTS.md` and `.goosehints` | Both, by default |
| Crush | `AGENTS.md` | `AGENTS.md`, and also `CLAUDE.md`, `GEMINI.md`, and `copilot-instructions.md` if those files exist |
| Factory Droid | `AGENTS.md` | `AGENTS.md`. Compatible names are not a checklist; duplicating them wastes context |
| Augment / Auggie | `AGENTS.md` and `.augment/rules/continuity.md` | `AGENTS.md`, else `CLAUDE.md`, plus `.augment/rules/` |
| Amazon Q Developer | symlink `.amazonq/rules/continuity.md` | Markdown in `.amazonq/rules/`. The docs do not say it reads root `AGENTS.md` |

Files this repo deliberately does **not** add, because they would shadow or duplicate `AGENTS.md`: `QWEN.md`, `CRUSH.md`, `CONTEXT.md`, `AGENT.md`, `.cursorrules`, `.kilocoderules`, and a file (not a directory) named `.clinerules`.

On Windows, check the kit out with symlinks enabled (`git config core.symlinks true`) or Zed, Copilot Chat, Junie, and Amazon Q will not see the protocol through those paths.

## State the agent keeps

| File | Role |
| --- | --- |
| `docs/continuity/VISION.md` | Product spec |
| `docs/continuity/STATUS.md` | Phase, health, commands, active task |
| `docs/continuity/BACKLOG.md` | Prioritized tasks |
| `docs/continuity/NOW.md` | The one next task |
| `docs/continuity/DECISIONS.md` | Decisions log |
| `docs/continuity/HANDOFF.md` | What the last session did and the exact next step |

Selection is in `AGENTS.md`: a `doing` task wins; otherwise the lowest `priority` among `ready` tasks; ties go to the smaller task number.

```bash
bash scripts/check-continuity.sh
bash scripts/test-install.sh
```

The check fails if the protocol shows up outside `AGENTS.md`, if a pointer drops the shared paragraph, if a symlink breaks, or if `NOW.md` disagrees with the backlog. It warns when a diff changes other files and does not touch `docs/continuity/`. `--strict` turns that warning into a failure. `.github/workflows/continuity.yml` runs the install tests.

## File tree

```text
AGENTS.md                 canonical protocol
CLAUDE.md                 @AGENTS.md import + pointer
GEMINI.md                 @./AGENTS.md import + pointer
.windsurfrules            symlink -> AGENTS.md
.goosehints               pointer (Goose also reads AGENTS.md)
.aider.conf.yml           read: AGENTS.md, STATUS.md, NOW.md
install.sh
.github/copilot-instructions.md    symlink -> ../AGENTS.md
.github/prompts/{continue,handoff,plan,bootstrap}.prompt.md
.github/workflows/continuity.yml
.cursor/rules/continuity.mdc
.clinerules/continuity.md
.roo/rules/continuity.md
.continue/rules/continuity.md
.kiro/steering/continuity.md
.grok/rules/continuity.md
.augment/rules/continuity.md
.trae/rules/continuity.md
.junie/AGENTS.md                   symlink -> ../AGENTS.md
.amazonq/rules/continuity.md       symlink -> ../../AGENTS.md
.agents/skills/{continue,handoff,plan,bootstrap}/SKILL.md
.claude/skills/*                   symlinks -> ../../.agents/skills/*
docs/continuity/{VISION,STATUS,BACKLOG,NOW,DECISIONS,HANDOFF,README}.md
docs/SOURCES.md
templates/adapter-pointer.md
scripts/{install,check-continuity,test-install,scan_repo,seed_state,select_next}.sh|.py
```

## Tiếng Việt

Bộ kit này để agent nào mở repo cũng tiếp tục được việc, không cần giải thích lại.

- Lấy kit: `git clone https://github.com/thiendev2109/agent-handoff-kit.git`, hoặc trên GitHub chọn **Use this template**
- Ý tưởng mới: `git clone https://github.com/thiendev2109/agent-handoff-kit.git && bash agent-handoff-kit/install.sh --target ../du-an --idea "ý tưởng bằng lời thường"`
- Repo có sẵn: `bash install.sh --target .` — không ghi đè file đã tồn tại
- Trong agent, gõ `làm tiếp` hoặc `continue`
- Tool không tự đọc file thì dán: `Read AGENTS.md and follow it. Then read docs/continuity/STATUS.md and docs/continuity/NOW.md and do that task.`

Quy tắc nằm ở `AGENTS.md`. Trạng thái dự án nằm ở `docs/continuity/`. DeepSeek không có file riêng: chạy DeepSeek trong Cline, Aider, OpenCode, Continue, Trae, hoặc Kilo thì tool đó sẽ nạp protocol giúp bạn.
