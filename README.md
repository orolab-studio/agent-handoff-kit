# Continuity kit

A stack-agnostic starter for vibe-coding projects. The next coding agent — whichever one you open — reads the same protocol and the same project state, then does the next piece of work.

Maintained by Orolab ([orolab-studio](https://github.com/orolab-studio) on GitHub).

The protocol is only in [`AGENTS.md`](AGENTS.md). That file is also what Codex reads, so there is no `.codex` folder. Claude Code gets [`CLAUDE.md`](CLAUDE.md) plus skill symlinks under `.claude/skills/`. Cursor (Grok Build) gets [`.cursor/rules/continuity.mdc`](.cursor/rules/continuity.mdc). Shared skills live in [`.agents/skills/`](.agents/skills/continue/SKILL.md). Living state is plain Markdown in [`docs/continuity/`](docs/continuity/README.md). Citations for what each supported tool auto-loads are in [`docs/SOURCES.md`](docs/SOURCES.md).

## New idea

The primary install comes from the npm registry and does not need git or a clone.

```bash
npx --yes @orolab/agent-handoff-kit@latest --target ../my-app --idea "a shared grocery list for one household"
```

`@latest` matters: `pnpx` (`pnpm dlx`) caches packages for about a day, so a bare package name can run an old version. `@latest` forces a fresh one.

From GitHub instead: `npx --yes github:orolab-studio/agent-handoff-kit --target ../my-app --idea "a shared grocery list for one household"`. That form needs git to be able to clone `github.com/orolab-studio/agent-handoff-kit`. There is no build step. Release steps are in [`RELEASING.md`](RELEASING.md) (branch model, versioning, manual fallback, rollback) and [`PUBLISHING.md`](PUBLISHING.md).

Add `--yes` in a script so npx does not ask before installing. `--force` replaces kit files that are already in the target. It still does not replace `AGENTS.md`: the original text stays, and the protocol is appended once.

From a checkout you already have, the same installer is:

```bash
bash install.sh --target ../my-app --idea "a shared grocery list for one household"
```

A packed tarball installs the same way. Use a relative path; npx treats an absolute `.tgz` path as a program to execute:

```bash
npx --yes ./orolab-agent-handoff-kit-<version>.tgz --target ../my-app --idea "a shared grocery list for one household"
```

## If `npx github:...` exits 128

`npx` clones the repository before this kit's code runs. When git cannot read the repository it exits 128, and the only text on screen may be npm's upgrade notice. There is nothing for the installer to catch.

Check access:

```bash
git ls-remote https://github.com/orolab-studio/agent-handoff-kit
```

A successful listing means the GitHub form, `npx github:...`, can work. If that command fails, use one of these instead.

Clone with the GitHub CLI (its credentials are separate from the git credential helper `npx` uses), then install:

```bash
gh repo clone orolab-studio/agent-handoff-kit
bash install.sh --target ../my-app --idea "a shared grocery list for one household"
```

Or take the tarball from a GitHub release (every release has `orolab-agent-handoff-kit-<version>.tgz` attached, built by [`.github/workflows/release.yml`](.github/workflows/release.yml)), copy it across, and run `npx --yes ./orolab-agent-handoff-kit-<version>.tgz --target ../my-app`. Download steps are in [`PUBLISHING.md`](PUBLISHING.md).

Then open `../my-app` in any agent and say `continue` or `làm tiếp`. The first task is to turn that sentence into a spec and a backlog. Product code waits until that task is done, unless you asked the agent to build in the same turn.

To turn **this** checkout into the product instead of a new directory:

```bash
bash install.sh --reseed --idea "a shared grocery list for one household"
```

`--reseed` replaces the six state files. It does not replace `AGENTS.md`.

## Existing project

```bash
npx --yes @orolab/agent-handoff-kit@latest --target /path/to/your/repo
```

From a checkout: `bash install.sh --target /path/to/your/repo`.

The script copies kit files that are missing. It does not overwrite a file that is already there. If `AGENTS.md` exists, your text stays and the protocol is appended once. That append is the only change the installer makes to a file that already exists. If `CLAUDE.md` exists, it is left untouched and the script warns you: Claude Code will ignore `AGENTS.md` until the first line of that file is `@AGENTS.md`.

If `.gitignore` is missing, the installer creates it from `templates/gitignore.txt`. If `.gitignore` already exists, it is not modified. The installer prints the suggested lines and writes them to `.gitignore.continuity` (a new file; an existing one is left alone). Pass `--patch-gitignore` when you want those lines appended to `.gitignore`.

The installer scans the repo (README, manifests, recent commits) and writes `docs/continuity/`. Treat that scan as unverified. The first task says so.

Run it again any time. A second run skips everything it already installed.

```bash
npx --yes @orolab/agent-handoff-kit@latest --dry-run --target .
```

`bin/cli.js` runs `bash install.sh` when bash is on `PATH`. Without bash, the same program copies the files with Node. Both paths skip existing files, append the protocol to an existing `AGENTS.md` only once, leave an existing `.gitignore` alone unless `--patch-gitignore` is set, and set `git config core.hooksPath .githooks` only when that setting is empty. Python 3 is still required to seed `docs/continuity/`.

npm may unpack `.claude/skills`, `.claude/agents`, and `.cursor/agents` as ordinary files. The installer still writes those paths as symlinks into `.agents/`. npm also renames a packed `.gitignore` to `.npmignore`, so the patterns that would be suggested come from `templates/gitignore.txt`.

A lone `curl` of `install.sh` is not enough: the script copies sibling files from the kit. Use the `npx` commands above, or clone https://github.com/orolab-studio/agent-handoff-kit and point `--target` at the project. You can also use GitHub **Use this template** on that repository to create a new repo that already contains the kit.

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
bash scripts/check-continuity.sh
bash scripts/test-install.sh
```

The check fails if the protocol shows up outside `AGENTS.md`, if a pointer drops the shared paragraph, if a skill symlink breaks, if a removed tool adapter is present, or if `NOW.md` disagrees with the backlog. It warns when a diff changes other files and does not touch `docs/continuity/`. `--strict` turns that warning into a failure.

`.github/workflows/continuity.yml` is what the installer copies into a product repo. It runs `scripts/check-continuity.sh` and, when a diff is available, `scripts/lint.sh` on the changed files only. It does not run `scripts/test-install.sh` and it does not lint the whole tree. The kit's own install tests and full lint live in `.github/workflows/kit-selftest.yml`, which the installer does not copy. `scripts/test-install.sh` stays in this repository for that workflow and is not copied either.

`scripts/secret-scan.sh` ignores a line that contains `secret-scan:allow` and skips paths listed in `.secretscanignore` in the current directory (one fnmatch pattern per line, `#` comments allowed). The pre-commit hook runs that scan on staged files.

## Contributing and releases

This repository uses two long-lived branches. `develop` is the default branch and where day-to-day work lands. `main` is the released state.

```text
feature branch --PR--> develop --PR (merge commit)--> main --auto--> npm + GitHub Release
```

- Branch from `develop` and open pull requests with `--base develop` (`gh pr create --base develop`). CI on the PR runs the self-test, the continuity check, lint, actionlint, and a Conventional Commits check on the PR title. Merge with **squash**, so the PR title becomes the commit that picks the version.
- Commits and PR titles must follow [Conventional Commits](https://www.conventionalcommits.org/): `feat:` bumps the minor version, `fix:` and `perf:` bump the patch version, a `!` or a `BREAKING CHANGE:` footer bumps the major version. `docs:`, `chore:`, `ci:`, `test:`, `refactor:`, and `style:` do not release. The `.githooks/commit-msg` hook enforces the format locally.
- To release, open a PR from `develop` into `main` and merge it with a **merge commit** (not squash, so each conventional commit counts). A `release-preview` check on that PR prints the version that would be published.
- A push to `main` runs [`release.yml`](.github/workflows/release.yml): the self-test and continuity gates, then semantic-release, which updates `package.json` and `CHANGELOG.md`, tags `vX.Y.Z`, publishes `@orolab/agent-handoff-kit` to npm with provenance, and creates a GitHub Release with the tarball attached. The workflow then merges `main` back into `develop`, so the version bump and changelog are on both branches.
- Do not push to `main` by hand and do not run `npm publish` locally. Details, secrets, and recovery steps are in [`RELEASING.md`](RELEASING.md); installing a release tarball without git is in [`PUBLISHING.md`](PUBLISHING.md).

## File tree

```text
package.json              npm package metadata (@orolab/agent-handoff-kit)
RELEASING.md              branch model, versioning, release pipeline, fallback, rollback
PUBLISHING.md             install a release tarball without git
.releaserc.json           semantic-release configuration
CHANGELOG.md              written by the release pipeline (do not edit)
bin/cli.js                npx entry; runs install.sh when bash exists
AGENTS.md                 canonical protocol, also what Codex reads
CLAUDE.md                 @AGENTS.md import + pointer
.claude/settings.json     Claude Code hooks
.claude/skills/*          symlinks -> ../../.agents/skills/*
.claude/agents/*          symlinks -> ../../.agents/agents/*
.cursor/rules/continuity.mdc
.cursor/hooks.json        Cursor hooks
.cursor/agents/*          symlinks -> ../../.agents/agents/*
.agents/skills/{continue,handoff,plan,bootstrap,roles}/SKILL.md
.agents/agents/{planner,implementer,tester,reviewer,debugger,handoff}.md
.agents/hooks/hooklib.py
.agents/hooks/{session-start,pre-tool,post-edit,stop-handoff}.sh
.githooks/{pre-commit,commit-msg,pre-push}
install.sh
.github/workflows/continuity.yml      copied into target repos
.github/workflows/kit-selftest.yml    kit CI only; not installed
.github/workflows/release.yml         tag tarball; not installed
docs/continuity/{VISION,STATUS,BACKLOG,NOW,DECISIONS,HANDOFF,README}.md
docs/SOURCES.md
templates/adapter-pointer.md
templates/codex-hooks.json
templates/install-files.txt
templates/symlinks.txt
templates/gitignore.txt
scripts/{install,check-continuity,test-install,scan_repo,seed_state,select_next,quality,lint,format,test,secret-scan}.sh|.py
```

## Tiếng Việt

Bộ kit này để agent nào mở repo cũng tiếp tục được việc, không cần giải thích lại.

- Lấy kit: `npx --yes @orolab/agent-handoff-kit@latest --target <thư-mục>` (từ npm). Cách khác từ GitHub: `npx --yes github:orolab-studio/agent-handoff-kit --target <thư-mục>`. Nếu lệnh thoát 128, git chưa đọc được repo (npx dừng trước khi kit chạy). Kiểm tra bằng `git ls-remote https://github.com/orolab-studio/agent-handoff-kit`. Cách khác: `gh repo clone orolab-studio/agent-handoff-kit` rồi `bash install.sh`, hoặc `npx --yes ./orolab-agent-handoff-kit-<version>.tgz`. Xem `PUBLISHING.md`.
- Ý tưởng mới: `npx --yes @orolab/agent-handoff-kit@latest --target ../du-an --idea "ý tưởng bằng lời thường"`
- Cách khác, sau khi clone: `bash install.sh --target ../du-an`
- Repo có sẵn: `npx --yes @orolab/agent-handoff-kit@latest --target .` — không ghi đè file đã tồn tại. `.gitignore` có sẵn không bị sửa trừ khi có `--patch-gitignore` (gợi ý nằm ở `.gitignore.continuity`). `core.hooksPath` đã có thì được giữ nguyên và in lệnh bật hoặc `--chain-hooks`.
- Trong agent, gõ `làm tiếp` hoặc `continue`
- Tool không tự đọc file thì dán: `Read AGENTS.md and follow it. Then read docs/continuity/STATUS.md and docs/continuity/NOW.md and do that task.`

Quy tắc nằm ở `AGENTS.md`. Claude Code dùng `CLAUDE.md`, `.claude/settings.json`, và symlink trong `.claude/skills/` với `.claude/agents/`. Cursor (Grok Build) dùng `.cursor/rules/`, `.cursor/hooks.json`, và `.cursor/agents/`. Codex đọc `AGENTS.md`; hook của Codex là file mẫu `templates/codex-hooks.json`, không có thư mục `.codex` trong kit. Skill và hook dùng chung nằm ở `.agents/`.

`bash scripts/lint.sh` và `bash scripts/format.sh` chạy tool nào dự án đã cài (eslint, biome, ruff, gofmt, cargo, dart, flutter, shellcheck, markdownlint) và bỏ qua tool chưa cài. `pubspec.yaml` có `sdk: flutter` thì lệnh là `flutter build apk` (hoặc `ios`/`web` tuỳ thư mục nền tảng có sẵn; không có thì ghi `none`), `flutter test`, `flutter analyze`; Dart thuần thì `dart test` và `dart analyze`. `install.sh` bật `.githooks/` bằng `git config core.hooksPath .githooks` nếu repo git chưa đặt hook path. Bỏ qua hook bằng `CONTINUITY_SKIP_HOOKS=1`. Workflow cài vào repo sản phẩm chỉ chạy `scripts/check-continuity.sh` và lint file đổi. `scripts/test-install.sh` chỉ dùng cho kit.

Trước khi handoff, agent chạy role tester và reviewer trong `.agents/agents/`. Trạng thái dự án nằm ở `docs/continuity/`.

Tool khác tự đọc `AGENTS.md` (ví dụ OpenCode, Amp, Cline, Kilo) vẫn chạy được, không cần file thêm. Tool không tự đọc file thì dán câu ở trên.
