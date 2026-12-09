# Releasing @orolab/agent-handoff-kit

How this package gets from a commit to npm. This file describes what is live today and labels the rest **(planned)** or **(pending)**. [`PUBLISHING.md`](PUBLISHING.md) holds the tarball install steps and is being rewritten together with the planned pipeline; when the two disagree, the workflow files on `main` win.

- npm: [`@orolab/agent-handoff-kit`](https://www.npmjs.com/package/@orolab/agent-handoff-kit) (public, MIT). Published versions: `0.1.0` (manual publish by npm user `orolabx`, org `@orolab`, from commit `afe0f04`).
- Repo: `orolab-studio/agent-handoff-kit` (public). Tag `v0.1.0` points at `afe0f04` and is the baseline for version computation.

## Branch model

| Branch | Role |
| --- | --- |
| `develop` | Default branch. Feature branches start here and PRs target it. |
| `main` | Released state. **(planned)** Every push to `main` runs the release pipeline. |

```text
feature branch --PR (squash)--> develop --PR (merge commit)--> main --release.yml--> npm + tag vX.Y.Z + GitHub Release
```

1. Branch from `develop`, commit with Conventional Commits, open the PR with `gh pr create --base develop`.
2. CI on the PR: `kit-selftest` (shellcheck, markdownlint, install tests, `npm pack`) and `continuity`. Squash-merge into `develop`; the PR title becomes the commit subject.
3. To release, open a PR `develop` -> `main` and merge it with a **merge commit**, so every conventional commit is counted. **(planned)** A `release-preview` check on that PR prints the version that merging would publish.

## Conventional Commits and the version bump

The `.githooks/commit-msg` hook already rejects subjects that are not Conventional Commits (merge, revert, fixup, and squash subjects are allowed). Allowed types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`.

**(planned)** The pipeline uses semantic-release with the `conventionalcommits` preset (`.releaserc.json`). Bumps are computed from commits since the newest `v*` tag:

| Commit | Bump |
| --- | --- |
| `type!:` or a `BREAKING CHANGE:` footer | major |
| `feat:` | minor |
| `fix:`, `perf:`, `revert:` | patch |
| `docs:`, `chore:`, `ci:`, `test:`, `refactor:`, `style:`, `build:` | none |

A breaking change bumps the major version even below 1.0.0 (semantic-release default). If nothing releasable landed, the run ends without tagging or publishing.

## Automated release

### Today

`.github/workflows/release.yml` on `develop` and `main` runs only on a pushed `v*` tag. It runs `npm pack` and attaches the tarball to the GitHub Release. It does **not** publish to npm. It is currently broken for the scoped name: it looks for `agent-handoff-kit-*.tgz`, but `npm pack` now writes `orolab-agent-handoff-kit-<version>.tgz`, so the job fails with "expected one tarball, found 0". The fix is the pattern `orolab-agent-handoff-kit-*.tgz` **(pending: needs the `workflow` scope to push)**.

### Planned pipeline

Being built by the Vibe Code Auto bot on branch `ci/semantic-release-pipeline` (not pushed yet). It replaces the tag-triggered workflow:

1. On every push to `main` (`concurrency: release`, never cancelled), the `kit-selftest` and `continuity` workflows run as reusable workflows. Publishing is blocked unless both pass.
2. semantic-release (Node 24), if a release is due:
   - writes `CHANGELOG.md`, bumps `package.json` and `package-lock.json`;
   - commits `chore(release): X.Y.Z [skip ci]` to `main` and tags `vX.Y.Z`;
   - runs `npm publish` with provenance, `NODE_AUTH_TOKEN` from the repo secret `NPM_TOKEN`;
   - creates a GitHub Release with the notes and `orolab-agent-handoff-kit-X.Y.Z.tgz` attached.
3. The workflow merges `main` back into `develop` (retries if `develop` moved; on conflict it opens a PR `main` -> `develop` and fails the run).

`[skip ci]` and the fact that pushes made with `GITHUB_TOKEN` do not start new runs prevent a release loop.

## Manual release (fallback)

Today this is the only way to publish. After the pipeline is live, use it only when the pipeline is unavailable, and always tag afterwards, or the next automated run computes the same version and npm rejects it.

```bash
git switch main && git pull --ff-only && git fetch --tags origin
bash scripts/lint.sh && bash scripts/test-install.sh
npm version X.Y.Z --no-git-tag-version
git commit -am "chore(release): X.Y.Z [skip ci]"

# Temporary npmrc: the token stays in the environment, never in a file or the shell history.
# export NPM_TOKEN=...   (granular token, read/write on @orolab, bypass 2FA; do not echo it)
printf '//registry.npmjs.org/:_authToken=${NPM_TOKEN}\n' > /tmp/npmrc-orolab
npm publish --access public --userconfig /tmp/npmrc-orolab
rm -f /tmp/npmrc-orolab

git tag vX.Y.Z
git push origin main vX.Y.Z
```

Pick `X.Y.Z` by the table above. Then merge `main` into `develop` (directly or through a PR, merge commit). Pushing straight to `main` will need a branch-protection bypass once protection is on.

## Prerequisites

| Item | State |
| --- | --- |
| Repo secret `NPM_TOKEN` (npm granular token, read and write on `@orolab`, bypass 2FA) | Set |
| `develop` as the default branch | Done |
| Baseline tag `v0.1.0` at `afe0f04` | Done |
| Pipeline workflows (`release.yml`, `release-preview.yml`, CI changes) on `develop` and `main` | **Pending**: pushing `.github/workflows/*` needs a GitHub token with the `workflow` scope (the box's `gh` login has `repo`, `read:org`, `gist`; a `gh auth refresh -s workflow` device approval is pending) |
| `package.json` `repository.url` matches `orolab-studio/agent-handoff-kit` (required for provenance) | Done |
| Branch protection on `main` and `develop`: require a PR and the CI checks | **Pending** |
| GitHub Actions allowed to push to `main` and `develop` (release commit, tag, back-merge) | **Pending**, set together with protection |

## Verify a release

```bash
npm view @orolab/agent-handoff-kit version dist-tags
npm view @orolab/agent-handoff-kit@X.Y.Z dist.tarball
npx --yes @orolab/agent-handoff-kit@X.Y.Z --help
gh release view vX.Y.Z --repo orolab-studio/agent-handoff-kit
git ls-remote --tags origin vX.Y.Z
```

Once the pipeline is live, also check that the tarball is attached to the release and that `develop` contains the `chore(release)` commit.

## Rollback

npm versions are immutable; a version number can never be reused, even after unpublish. Recreate the temporary npmrc from the manual release section first.

- Preferred: deprecate the bad version, point `latest` back at the last good one, then ship a `fix:` release.

  ```bash
  npm deprecate @orolab/agent-handoff-kit@X.Y.Z "Broken release, use the next patch" --userconfig /tmp/npmrc-orolab
  npm dist-tag add @orolab/agent-handoff-kit@<last-good> latest --userconfig /tmp/npmrc-orolab
  ```

- Last resort: `npm unpublish @orolab/agent-handoff-kit@X.Y.Z` works within 72 hours of publishing (after that only if npm's policy allows: no dependents, low downloads). Keep the git tag so the version is not computed again.

## Token rotation and Trusted Publishing

Current: a granular npm token with **Bypass 2FA**, write access to `@orolab`, created on 2026-12-09 with a short expiry (about 7 days; check the exact date on npmjs.com -> Access Tokens). npm itself warns that bypass-2FA tokens are a risk for CI.

Rotate before it expires:

1. npmjs.com -> Access Tokens -> Generate New Token -> Granular: packages `@orolab` read and write, Bypass 2FA, short expiry.
2. `printf %s "$NPM_TOKEN" | gh secret set NPM_TOKEN --repo orolab-studio/agent-handoff-kit` (never echo the token).
3. Revoke the old token on npmjs.com.

**Planned: move to npm Trusted Publishing (OIDC)** and drop the long-lived token:

1. On npmjs.com, package settings -> Trusted Publisher -> GitHub Actions: org `orolab-studio`, repo `agent-handoff-kit`, workflow `release.yml`.
2. The planned workflow already requests `id-token: write` and uses Node 24 (npm 11). Remove `NPM_TOKEN` / `NODE_AUTH_TOKEN` from the release step, and confirm the installed `@semantic-release/npm` version supports OIDC publishing.
3. After one successful OIDC release: delete the `NPM_TOKEN` secret, revoke the token, and set the package to disallow token publishing.

## Known gaps

- **(pending)** The semantic-release pipeline is not on GitHub yet (blocked on the `workflow` scope). Until then, npm releases are manual.
- **(pending)** The current tag-triggered `release.yml` uses the old tarball name and fails; fix to `orolab-agent-handoff-kit-*.tgz` (superseded by the pipeline).
- **(pending)** Branch protection for `main` and `develop`, with an Actions bypass.
- **(planned)** Trusted Publishing; the current token is short-lived and must be rotated or replaced.
- `RELEASING.md` is not in the npm `files` list; it ships only in the repo.
