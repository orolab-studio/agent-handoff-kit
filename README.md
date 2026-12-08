# Continuity kit

A stack-agnostic starter for vibe-coding projects. The next coding agent — whichever one you open — reads the same protocol and the same project state, then does the next piece of work.

Owner: Shinz Nguyen (GitHub [thiendev2109](https://github.com/thiendev2109), brand Orolab).

The protocol is only in [`AGENTS.md`](AGENTS.md). That file is also what Codex reads, so there is no `.codex` folder. Claude Code gets [`CLAUDE.md`](CLAUDE.md) plus skill symlinks under `.claude/skills/`. Cursor (Grok Build) gets [`.cursor/rules/continuity.mdc`](.cursor/rules/continuity.mdc). Shared skills live in [`.agents/skills/`](.agents/skills/continue/SKILL.md). Living state is plain Markdown in [`docs/continuity/`](docs/continuity/README.md). Citations for what each supported tool auto-loads are in [`docs/SOURCES.md`](docs/SOURCES.md).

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

Skills live in `.agents/skills/` for Codex and Cursor / Grok Build. `.claude/skills/` symlinks there for Claude Code.

## Tools this kit installs for

| Tool | Entry in this repo | What that tool auto-loads |
| --- | --- | --- |
| Claude Code | `CLAUDE.md` imports `@AGENTS.md`. `.claude/skills/` symlinks to `.agents/skills/` | With a `CLAUDE.md` present, Claude reads that file and not `AGENTS.md`, unless the file imports it |
| OpenAI Codex | `AGENTS.md` and `.agents/skills/` | `AGENTS.md` from the repo root down to the working directory. Codex does not need a separate project folder |
| Cursor / Grok Build | `AGENTS.md` and `.cursor/rules/continuity.mdc` | Root `AGENTS.md`. Agents Window also reads `.cursor/rules/*.mdc`. Skills come from `.agents/skills/` |

Other tools that auto-read `AGENTS.md` (for example OpenCode, Amp, Cline, and Kilo) still follow the protocol without extra files.

On Windows, check the kit out with symlinks enabled (`git config core.symlinks true`) so `.claude/skills/` resolves.

## Any chat that loads nothing

Paste this:

```text
Read AGENTS.md and follow it. Then read docs/continuity/STATUS.md and docs/continuity/NOW.md and do that task.
```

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

The check fails if the protocol shows up outside `AGENTS.md`, if a pointer drops the shared paragraph, if a skill symlink breaks, if a removed tool adapter is present, or if `NOW.md` disagrees with the backlog. It warns when a diff changes other files and does not touch `docs/continuity/`. `--strict` turns that warning into a failure. `.github/workflows/continuity.yml` runs the install tests.

## File tree

```text
AGENTS.md                 canonical protocol, also what Codex reads
CLAUDE.md                 @AGENTS.md import + pointer
.claude/skills/*          symlinks -> ../../.agents/skills/*
.cursor/rules/continuity.mdc
.agents/skills/{continue,handoff,plan,bootstrap}/SKILL.md
install.sh
.github/workflows/continuity.yml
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

Quy tắc nằm ở `AGENTS.md`. Claude Code dùng `CLAUDE.md` và symlink trong `.claude/skills/`. Cursor (Grok Build) dùng `.cursor/rules/`. Codex đọc `AGENTS.md`, không có thư mục riêng. Skill dùng chung nằm ở `.agents/skills/`. Trạng thái dự án nằm ở `docs/continuity/`.

Tool khác tự đọc `AGENTS.md` (ví dụ OpenCode, Amp, Cline, Kilo) vẫn chạy được, không cần file thêm. Tool không tự đọc file thì dán câu ở trên.
