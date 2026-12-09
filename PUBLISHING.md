# Publishing

The kit is published to npm as `@orolab/agent-handoff-kit` (public, MIT) by CI. Nobody publishes by hand in the normal flow.

The branch model (`develop` -> PR -> `main`), Conventional Commit rules, the release pipeline, the manual fallback, rollback, and token rotation are in [`RELEASING.md`](RELEASING.md). In short:

- Work on branches from `develop`; PRs use `gh pr create --base develop` and are squash-merged.
- `feat:` is a minor release, `fix:`/`perf:` are patch releases, `!` or `BREAKING CHANGE:` is major; `docs:`, `chore:`, `ci:`, `test:`, `refactor:`, `style:`, `build:` do not release.
- A merge commit from `develop` into `main` triggers `.github/workflows/release.yml`: selftest and continuity gates, then semantic-release (npm with provenance, tag, `CHANGELOG.md`, GitHub Release with the tarball), then `main` is merged back into `develop`.
- Do not push to `main`, tag, bump the version, or run `npm publish` locally.

## Install a release without git

Every GitHub Release has `orolab-agent-handoff-kit-<version>.tgz` attached. On a machine that cannot clone the repository:

```bash
gh release download vX.Y.Z --repo orolab-studio/agent-handoff-kit --pattern '*.tgz'
npx --yes ./orolab-agent-handoff-kit-X.Y.Z.tgz --target <dir>
```

Use a relative path. `npx` treats an absolute `.tgz` path as a program to execute. On a checkout, `npm pack` writes the same tarball.

Other install paths:

- `npx --yes @orolab/agent-handoff-kit@latest --target <dir>` from npm.
- `npx --yes github:orolab-studio/agent-handoff-kit --target <dir>` needs git access to this repository.
- `gh repo clone orolab-studio/agent-handoff-kit` then `bash install.sh --target <dir>`.
