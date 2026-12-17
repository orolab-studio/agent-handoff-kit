# agent-handoff-kit

Adds a continuity protocol to any repo: the next coding agent, whichever one you open, reads the same rules and the same project state, then does the next piece of work. Works with Claude Code, Cursor, and Codex. Node 18+.

Maintained by Orolab ([orolab-studio](https://github.com/orolab-studio) on GitHub).

**Guide: [GUIDE.md](GUIDE.md)** explains, with a diagram, what setup installs in your repo, what each file does, the commands, and typical workflows.

## Install

```bash
npx --yes @orolab/agent-handoff-kit@latest setup
```

`@latest` matters: `pnpx` (`pnpm dlx`) caches packages for about a day, so a bare package name can run an old version. `@latest` forces a fresh one.

Pick tools (↑/↓, Space, Enter). Then type `/continue` in the agent chat. Re-run to update; your files are kept. Without npm: `npx --yes github:orolab-studio/agent-handoff-kit setup`. Add `--yes` in a script so npx does not ask before installing.

Setup installs into the current directory. To install somewhere else, put the path last: `... setup ../my-app`. For a new product, add the idea:

```bash
npx --yes @orolab/agent-handoff-kit@latest setup ../my-app --idea "a shared grocery list for one household"
```

Only the tools you pick get their files: Claude Code (`CLAUDE.md`, `.claude/`), Cursor (`.cursor/`), Codex (`templates/codex-hooks.json`). `AGENTS.md`, `.agents/`, `docs/continuity/`, and `scripts/` are always installed, so any tool that reads `AGENTS.md` works. Without a terminal, setup installs all three.

Picking tools in the prompt is final: setup removes the kit files of the tools you dropped, but only files it wrote that you have not edited (`.agents/handoff-kit-manifest.json` records their sha256; a file that still equals the kit copy counts too). Edited files stay and are listed as `kept`. The summary line shows `N removed` and `M kept (edited, not selected)`. In scripts, `--tool` only adds; add `--exact` to make it the full list and prune the rest. `--no-prune` skips removal, and `--dry-run` lists what would go. `bash install.sh` without Node does not prune.

Setup scans the repo (README, manifests, recent commits) and writes `docs/continuity/`. Treat that scan as unverified; the first task says so. It never overwrites a file that exists. If `AGENTS.md` exists, your text stays and the protocol is appended once. If `CLAUDE.md` exists it is left alone and setup warns you: Claude Code ignores `AGENTS.md` until the first line of that file is `@AGENTS.md`. Local and runtime state (`CLAUDE.local.md`, `AGENTS.local.md`, `docs/continuity/*.local.md`, `.claude/settings.local.json`, `.env`, `.env.*` except `.env.example`, `.local/`, `__pycache__/`, `*.pyc`) is appended to `.gitignore` under one header, only the missing lines, without touching your own lines. The other suggested lines (`node_modules/` and a few tool overrides) are appended only with `--patch-gitignore`; otherwise they are printed and written to `.gitignore.continuity`. `core.hooksPath` is set to `.githooks` only when it is empty.

| Option | Use |
| --- | --- |
| `--tool claude,cursor,codex` | Skip the tool question (CI, scripts). Only those tools' files are installed |
| `--exact` | Make `--tool` the full list: remove the unedited files of the other tools |
| `--no-prune` | Keep the files of tools that are not selected |
| `--idea "text"` | Raw product idea. Seeds a bootstrap task instead of a README scan |
| `--dir DIR` (or `--target DIR`) | Project to install into. A path as the last argument works too |
| `--force` | Replace kit files that already exist. `AGENTS.md` is never replaced; the protocol is appended once |
| `--reseed` | Replace the six `docs/continuity` state files |
| `--patch-gitignore` | Append the kit patterns to an existing `.gitignore` |
| `--chain-hooks` | When `core.hooksPath` is already set, add wrapper hooks that call `.githooks/*` without overwriting yours |
| `--dry-run` | Print what would happen, including removals, and write nothing |
| `--verbose` | List every file |

The old flag form still works: `agent-handoff-kit --target ../my-app --idea "..."` is `setup`. `ahk` is the short name of the same program (`npm install -g @orolab/agent-handoff-kit` puts both on your PATH).

From a checkout you already have: `bash install.sh --target ../my-app [--tool cursor] [--idea "..."]`. A packed tarball installs the same way. Use a relative path; npx treats an absolute `.tgz` path as a program to execute: `npx --yes ./orolab-agent-handoff-kit-<version>.tgz setup ../my-app`. To turn this checkout into the product instead of a new directory: `bash install.sh --reseed --idea "..."`.

`bin/cli.js` runs `bash install.sh` when bash is on `PATH`. Without bash, the same program copies the files with Node. Both skip existing files. Python 3 is still required to seed `docs/continuity/`. npm may unpack `.claude/skills`, `.claude/agents`, and `.cursor/agents` as ordinary files; setup still writes those paths as symlinks into `.agents/`. A lone `curl` of `install.sh` is not enough, because the script copies sibling files from the kit. You can also use GitHub **Use this template** on the repository.

### If `npx github:...` exits 128

`npx` clones the repository before this kit's code runs. When git cannot read the repository it exits 128, and the only text on screen may be npm's upgrade notice. There is nothing for setup to catch. Check access with `git ls-remote https://github.com/orolab-studio/agent-handoff-kit`. If that fails, use the npm form above, clone with the GitHub CLI (`gh repo clone orolab-studio/agent-handoff-kit`, then `bash install.sh --target ../my-app`), or take the tarball from a GitHub release (every release has `orolab-agent-handoff-kit-<version>.tgz` attached). Download steps are in [`PUBLISHING.md`](PUBLISHING.md).

## Commands

| Command | What for |
| --- | --- |
| `/continue` | Run the session protocol in `AGENTS.md`: read the state, run build and tests, do the task in `NOW.md`, update the state. `continue`, `làm tiếp`, `next`, and `keep going` mean the same |
| `/bootstrap` | Turn a plain-language idea into the spec and backlog |
| `/plan` | Update vision and backlog only |
| `/handoff` | Write the handoff and stop |
| `/roles` | Hand a step to the planner, implementer, tester, reviewer, debugger, or handoff role |
| `ahk setup` | Install or update the kit, then check your tools |
| `ahk check` | Continuity checks from a terminal (`bash scripts/check-continuity.sh`) |
| `ahk status` | Phase, health, and next task |
| `ahk doctor` | Check bash, Python 3, git, the hooks path, and the CLI of each tool |

Skills live in `.agents/skills/` for Codex and Cursor. `.claude/skills/` symlinks there for Claude Code. A tool that loads no skills can paste the line in [Any chat that loads nothing](#any-chat-that-loads-nothing).

## A session end to end

1. Terminal: `npx --yes @orolab/agent-handoff-kit@latest setup`. Pick your tools. The output ends with the next step.
2. Chat: `/continue`. With a new idea, setup was run with `--idea` and the first task turns it into a spec and a backlog. Product code waits until that task is done.
3. The agent reads `STATUS.md`, `NOW.md`, `BACKLOG.md`, and the newest handoff, runs the recorded build, test, and lint commands, and does the one task `NOW.md` names.
4. Chat: `/handoff` (or the agent does it on stop). It records what changed and the exact next step, and moves `NOW.md` to the next task.
5. Terminal: `ahk check`. The checks fail when `NOW.md` and the backlog disagree, or a skill link breaks.
6. Open any other agent in the same repo and type `/continue`. It starts from the state on disk, not from chat memory.

## Tools this kit installs for

| Tool | Entry in this repo | What that tool auto-loads |
| --- | --- | --- |
| Claude Code | `CLAUDE.md` imports `@AGENTS.md`. `.claude/skills/` symlinks to `.agents/skills/` | With a `CLAUDE.md` present, Claude reads that file and not `AGENTS.md`, unless the file imports it |
| OpenAI Codex | `AGENTS.md` and `.agents/skills/` | `AGENTS.md` from the repo root down to the working directory. Codex does not need a separate project folder |
| Cursor / Grok Build | `AGENTS.md` and `.cursor/rules/continuity.mdc` | Root `AGENTS.md`. Agents Window also reads `.cursor/rules/*.mdc`. Skills come from `.agents/skills/` |

Other tools that auto-read `AGENTS.md` (for example OpenCode, Amp, Cline, and Kilo) still follow the protocol without extra files.

## MCP servers

The kit ships one MCP server, [Context7](https://context7.com), so every
agent can pull up-to-date, version-specific library documentation instead
of guessing APIs from training data. It is the hosted remote server, so
there is nothing to install locally:

| Tool | Config the kit installs |
| --- | --- |
| Claude Code | `.mcp.json` (project scope, HTTP transport) |
| Cursor | `.cursor/mcp.json` |
| OpenAI Codex | `templates/codex-mcp.toml`, a snippet to copy into `.codex/config.toml` in a trusted project; the kit does not create a `.codex` directory |

All three point at `https://mcp.context7.com/mcp` and work without a key
at a lower rate limit. For higher limits, get a key from the Context7
dashboard and add it as a bearer token header in your local copy; never
commit a real key. Ask for current docs in a prompt with `use context7`,
or let the agent call the Context7 tools when it needs a library API.
`--tool` installs only the MCP config of the tools you pick.

On Windows, check the kit out with symlinks enabled (`git config core.symlinks true`) so `.claude/skills/` and the agent symlinks resolve.

## Lint and format

`scripts/lint.sh` and `scripts/format.sh` detect the stack and run the tools that are installed. They skip a tool that is missing, and they fail when an installed tool reports a problem.

| Stack | Lint | Format |
| --- | --- | --- |
| JS/TS with Biome | `biome check` | `biome check --write` |
| JS/TS otherwise | `eslint`, `prettier --check` | `eslint --fix`, `prettier --write` |
| Python | `ruff check` | `ruff format` |
| Go | `gofmt -l`, and `golangci-lint` on a full run | `gofmt -w` |
| Rust | `rustfmt --check`, and `cargo clippy` on a full run | `rustfmt` or `cargo fmt` |
| Flutter (`sdk: flutter` in `pubspec.yaml`) | `flutter analyze`, and `dart format --set-exit-if-changed` | `dart format` |
| Dart | `dart analyze`, and `dart format --set-exit-if-changed` | `dart format` |
| Shell | `shellcheck` | none |
| Markdown | `markdownlint` | none |

`dart format` uses `dart` on `PATH`, or the `dart` binary next to `flutter` when only Flutter is installed. If neither is installed, the script prints `skip dart format (not installed)` and continues. The same skip applies to `flutter analyze` and `dart analyze`.

`scripts/test.sh` runs the `test` command recorded in `docs/continuity/STATUS.md`. It skips when that line is `none` or `unknown`. It also skips, with a message, when the command starts with `flutter` or `dart` and that program is not installed.

Pass paths to limit the run: `bash scripts/lint.sh --files src/app.ts`. With no paths, the command walks the repo. CI installs `shellcheck` and `markdownlint` and lints this kit.

## Git hooks

Versioned hooks live in `.githooks/`. On a git checkout, `install.sh` sets `core.hooksPath` to `.githooks` when that setting is empty. It does not replace a path you already chose. When a path is already set, the installer leaves it and prints the command to switch:

```bash
git -C <target> config core.hooksPath .githooks
```

It also prints how to chain instead. `--chain-hooks` writes a small wrapper for each missing hook in the existing hooks directory. Each wrapper calls the matching `.githooks/*` script. The installer never overwrites a hook file that is already there. The same warning is recorded in the seeded `STATUS.md` and `HANDOFF.md`.

| Hook | What it does |
| --- | --- |
| `pre-commit` | Format and lint staged files, scan them for secrets, run `scripts/check-continuity.sh` |
| `commit-msg` | Require a [Conventional Commits](https://www.conventionalcommits.org/) subject. `Merge`, `Revert`, `fixup!`, and `squash!` are allowed |
| `pre-push` | Run the `test` command from `docs/continuity/STATUS.md`. Skip `flutter` and `dart` commands when that tool is not installed |

`CONTINUITY_SKIP_HOOKS=1` skips all three. A missing linter does not block the commit.

## Agent hooks and roles

Shared hook scripts are `.agents/hooks/*.sh`. They read and write the JSON each tool expects.

| Tool | Config | What runs |
| --- | --- | --- |
| Claude Code | `.claude/settings.json` | SessionStart injects `STATUS.md` and `NOW.md`. PreToolUse blocks destructive commands and secret files. PostToolUse formats and lints the edited file. Stop asks for a handoff when other files changed |
| Cursor | `.cursor/hooks.json` | The same four behaviors, on `sessionStart`, `beforeShellExecution` / `beforeReadFile`, `afterFileEdit` / `postToolUse`, and `stop` |
| Codex | no `.codex` directory in this kit | Codex can load trusted project hooks from `.codex/hooks.json`. Copy [`templates/codex-hooks.json`](templates/codex-hooks.json) there. The commands call the same `.agents/hooks` scripts |

Role prompts are written once in `.agents/agents/`: planner, implementer, tester, reviewer, debugger, and handoff. `.claude/agents/` and `.cursor/agents/` are symlinks to those files. Codex custom agents are TOML under `.codex/agents/`, so this kit does not ship that folder. Point Codex at the same markdown, or use the snippet in [`docs/SOURCES.md`](docs/SOURCES.md). Before a handoff, the session protocol runs the tester and the reviewer.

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
ahk check                          # or: npx --yes @orolab/agent-handoff-kit@latest check
bash scripts/check-continuity.sh   # the same check, no Node needed
bash scripts/test-install.sh       # kit repository only
```

`ahk check` runs the first script inside a project (`--strict` and `--git-range RANGE` pass through). A project installed with `--tool` keeps only the adapters it chose, and the check covers the ones that are present. The check fails if the protocol shows up outside `AGENTS.md`, if a pointer drops the shared paragraph, if a skill symlink breaks, if a removed tool adapter is present, or if `NOW.md` disagrees with the backlog. It warns when a diff changes other files and does not touch `docs/continuity/`. `--strict` turns that warning into a failure.

`.github/workflows/continuity.yml` is what the installer copies into a product repo. It runs `scripts/check-continuity.sh` and, when a diff is available, `scripts/lint.sh` on the changed files only. It does not run `scripts/test-install.sh` and it does not lint the whole tree. The kit's own install tests and full lint live in `.github/workflows/kit-selftest.yml`, which the installer does not copy. `scripts/test-install.sh` stays in this repository for that workflow and is not copied either.

`scripts/secret-scan.sh` ignores a line that contains `secret-scan:allow` and skips paths listed in `.secretscanignore` in the current directory (one fnmatch pattern per line, `#` comments allowed). The pre-commit hook runs that scan on staged files.

## File tree

```text
package.json              npm package metadata (@orolab/agent-handoff-kit)
GUIDE.md                  user guide; docs/diagrams/overview.{drawio,svg} is its diagram
RELEASING.md              branch model, versioning, release pipeline, fallback, rollback
PUBLISHING.md             install a release tarball without git
.releaserc.json           semantic-release configuration
CHANGELOG.md              written by the release pipeline (do not edit)
bin/cli.js                package bin (agent-handoff-kit and ahk); calls src/cli.js
src/cli.js                setup, check, status, doctor
src/install-node.js       Node installer used when bash is missing
src/select.js             arrow-key tool prompt
src/summary.js            "N created, M merged, K skipped" summary
src/doctor.js             bash, Python, git, hooks path, tool CLIs
src/prune.js              remove unedited files of unselected tools; manifest
test/{cli,prune}.test.js  node --test for the commands and pruning
AGENTS.md                 canonical protocol, also what Codex reads
CLAUDE.md                 @AGENTS.md import + pointer
.mcp.json                 Context7 MCP server (Claude Code)
.claude/settings.json     Claude Code hooks
.claude/skills/*          symlinks -> ../../.agents/skills/*
.claude/agents/*          symlinks -> ../../.agents/agents/*
.cursor/rules/continuity.mdc
.cursor/hooks.json        Cursor hooks
.cursor/mcp.json          Context7 MCP server (Cursor)
.cursor/agents/*          symlinks -> ../../.agents/agents/*
.agents/skills/{continue,handoff,plan,bootstrap,roles}/SKILL.md
.agents/agents/{planner,implementer,tester,reviewer,debugger,handoff}.md
.agents/hooks/hooklib.py
.agents/hooks/{session-start,pre-tool,post-edit,stop-handoff}.sh
.githooks/{pre-commit,commit-msg,pre-push}
install.sh
.github/workflows/continuity.yml      copied into target repos
.github/PULL_REQUEST_TEMPLATE.md      copied unless the repo has its own PR template
.github/workflows/kit-selftest.yml    kit CI only; not installed
.github/workflows/release.yml         tag tarball; not installed
docs/continuity/{VISION,STATUS,BACKLOG,NOW,DECISIONS,HANDOFF,README}.md
docs/SOURCES.md
templates/adapter-pointer.md
templates/codex-hooks.json
templates/codex-mcp.toml  Context7 MCP snippet for Codex
templates/install-files.txt
templates/tools.txt       which tool each file belongs to (for --tool)
templates/gitignore-local.txt  local and runtime state, always appended to .gitignore
templates/symlinks.txt
templates/gitignore.txt
scripts/{install,check-continuity,test-install,scan_repo,seed_state,select_next,quality,lint,format,test,secret-scan}.sh|.py
```

## Docs

| Doc | What it covers |
| --- | --- |
| [GUIDE.md](GUIDE.md) | **Guide**: how the kit works (diagram), every installed file and its purpose, commands, options, workflows, FAQ |
| [docs/diagrams/overview.drawio](docs/diagrams/overview.drawio) | Editable source of the guide diagram (diagrams.net) |
| [docs/SOURCES.md](docs/SOURCES.md) | Which tool reads which file, with links |
| [RELEASING.md](RELEASING.md) | Branch model and release pipeline |
| [PUBLISHING.md](PUBLISHING.md) | Install a release tarball without git |

## Maintainers

- Work on `develop`; merging `develop` into `main` releases to npm (`fix:` patch, `feat:` minor, `!`/`BREAKING CHANGE` major; `docs:`/`chore:` alone release nothing).
- Open pull requests with `--base develop` and a [Conventional Commits](https://www.conventionalcommits.org/) title. Squash-merge them into `develop`. Release with a PR from `develop` into `main` and a merge commit; the `release-preview` check on it prints the version that would be published.
- Repo secret `NPM_TOKEN`: an npm granular token with read and write on the `@orolab` scope.
- Protect `main` and `develop` (PR + `kit-selftest` check); let GitHub Actions push to both so the release commit and back-merge go through. Do not push to `main` or run `npm publish` by hand.
- Full release steps, manual fallback, rollback, and token rotation: [RELEASING.md](RELEASING.md). Installing a release tarball without git: [PUBLISHING.md](PUBLISHING.md).
- Tests: `bash scripts/lint.sh && bash scripts/test-install.sh` (includes `node --test test/*.test.js`).

## Tiếng Việt

Hướng dẫn chi tiết (tiếng Anh, có sơ đồ): [GUIDE.md](GUIDE.md).

Bộ kit này để agent nào mở repo cũng tiếp tục được việc, không cần giải thích lại.

- Cài: `npx --yes @orolab/agent-handoff-kit@latest setup` (từ npm). Chọn tool bằng ↑/↓, Space, Enter; kit chỉ cài file của tool bạn chọn và xoá file của tool bỏ chọn nếu bạn chưa sửa (hash ghi ở `.agents/handoff-kit-manifest.json`). File đã sửa được giữ lại và báo là `kept`. Dòng tổng kết có `N removed` và `M kept (edited, not selected)`. Trong script, `--tool` chỉ thêm; `--exact` để xoá phần còn lại, `--no-prune` để không xoá, `--dry-run` để xem trước. Cuối cùng gõ `/continue` trong agent. Cài vào thư mục khác: `... setup ../du-an`. Thêm `@latest` vì `pnpx` cache gói khoảng một ngày.
- Ý tưởng mới: `npx --yes @orolab/agent-handoff-kit@latest setup ../du-an --idea "ý tưởng bằng lời thường"`
- Repo có sẵn: `npx --yes @orolab/agent-handoff-kit@latest setup` — không ghi đè file đã tồn tại. `.gitignore` có sẵn được thêm các dòng trạng thái cục bộ còn thiếu (`CLAUDE.local.md`, `.env`, `.local/`, ...) dưới một tiêu đề, không đụng dòng của bạn; các dòng gợi ý khác chỉ thêm khi có `--patch-gitignore` (gợi ý nằm ở `.gitignore.continuity`). `core.hooksPath` đã có thì được giữ nguyên và in lệnh bật hoặc `--chain-hooks`.
- Bỏ qua câu hỏi (CI, script): `--tool claude,cursor,codex`. Xem trước không ghi: `--dry-run`. Liệt kê từng file: `--verbose`.
- Dạng cờ cũ vẫn chạy: `npx --yes @orolab/agent-handoff-kit@latest --target <thư-mục>` giống `setup <thư-mục>`. `ahk` là tên ngắn của cùng chương trình.
- Kiểm tra: `ahk check` (hoặc `bash scripts/check-continuity.sh`), xem trạng thái: `ahk status`, kiểm tra máy: `ahk doctor`.
- Cách khác từ GitHub: `npx --yes github:orolab-studio/agent-handoff-kit setup`. Nếu lệnh thoát 128, git chưa đọc được repo (npx dừng trước khi kit chạy). Kiểm tra bằng `git ls-remote https://github.com/orolab-studio/agent-handoff-kit`. Cách khác: `gh repo clone orolab-studio/agent-handoff-kit` rồi `bash install.sh --target <thư-mục>`, hoặc `npx --yes ./orolab-agent-handoff-kit-<version>.tgz setup <thư-mục>`. Xem `PUBLISHING.md`.
- Trong agent, gõ `/continue`, `làm tiếp` hoặc `continue`
- Tool không tự đọc file thì dán: `Read AGENTS.md and follow it. Then read docs/continuity/STATUS.md and docs/continuity/NOW.md and do that task.`

Quy tắc nằm ở `AGENTS.md`. Claude Code dùng `CLAUDE.md`, `.claude/settings.json`, và symlink trong `.claude/skills/` với `.claude/agents/`. Cursor (Grok Build) dùng `.cursor/rules/`, `.cursor/hooks.json`, và `.cursor/agents/`. Codex đọc `AGENTS.md`; hook của Codex là file mẫu `templates/codex-hooks.json`, không có thư mục `.codex` trong kit. Skill và hook dùng chung nằm ở `.agents/`.

`bash scripts/lint.sh` và `bash scripts/format.sh` chạy tool nào dự án đã cài (eslint, biome, ruff, gofmt, cargo, dart, flutter, shellcheck, markdownlint) và bỏ qua tool chưa cài. `pubspec.yaml` có `sdk: flutter` thì lệnh là `flutter build apk` (hoặc `ios`/`web` tuỳ thư mục nền tảng có sẵn; không có thì ghi `none`), `flutter test`, `flutter analyze`; Dart thuần thì `dart test` và `dart analyze`. `install.sh` bật `.githooks/` bằng `git config core.hooksPath .githooks` nếu repo git chưa đặt hook path. Bỏ qua hook bằng `CONTINUITY_SKIP_HOOKS=1`. Workflow cài vào repo sản phẩm chỉ chạy `scripts/check-continuity.sh` và lint file đổi. `scripts/test-install.sh` chỉ dùng cho kit.

Trước khi handoff, agent chạy role tester và reviewer trong `.agents/agents/`. Trạng thái dự án nằm ở `docs/continuity/`.

Tool khác tự đọc `AGENTS.md` (ví dụ OpenCode, Amp, Cline, Kilo) vẫn chạy được, không cần file thêm. Tool không tự đọc file thì dán câu ở trên.
