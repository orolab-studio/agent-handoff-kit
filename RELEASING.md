# Releasing @orolab/agent-handoff-kit

How this package gets from a commit to npm. This is the operator guide: branch model, versioning, the automated pipeline, the manual fallback, rollback, and token rotation. [`PUBLISHING.md`](PUBLISHING.md) covers only installing a release without git (the tarball on each GitHub Release). When a doc and the workflow files on `main` disagree, the workflow files win.

- npm: [`@orolab/agent-handoff-kit`](https://www.npmjs.com/package/@orolab/agent-handoff-kit) (public, MIT). `0.1.0` was a manual publish by npm user `orolabx` (org `@orolab`) from commit `afe0f04`. Later versions come from the pipeline below.
- Repo: `orolab-studio/agent-handoff-kit` (public). Tag `v0.1.0` points at `afe0f04` and is the baseline for version computation.

## Branch model

| Branch | Role |
| --- | --- |
| `develop` | Default branch. Feature branches start here and PRs target it. |
| `main` | Released state. Every push to `main` runs the release pipeline. |

```text
feature branch --PR (squash)--> develop --PR (merge commit)--> main --release.yml--> npm + tag vX.Y.Z + GitHub Release
```

1. Branch from `develop`, commit with Conventional Commits, open the PR with `gh pr create --base develop`.
2. CI on the PR: `kit-selftest` (shellcheck, markdownlint, install tests, `npm pack`, actionlint, and a Conventional Commits check on the PR title) and `continuity`. Squash-merge into `develop`; the PR title becomes the commit subject.
3. To release, open a PR `develop` -> `main` and merge it with a **merge commit**, so every conventional commit is counted. A `release-preview` check on that PR prints the version that merging would publish.

## Conventional Commits and the version bump

The `.githooks/commit-msg` hook already rejects subjects that are not Conventional Commits (merge, revert, fixup, and squash subjects are allowed). Allowed types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`.

The pipeline uses semantic-release with the `conventionalcommits` preset (`.releaserc.json`). Bumps are computed from commits since the newest `v*` tag:

| Commit | Bump |
| --- | --- |
| `type!:` or a `BREAKING CHANGE:` footer | major |
| `feat:` | minor |
| `fix:`, `perf:`, `revert:` | patch |
| `docs:`, `chore:`, `ci:`, `test:`, `refactor:`, `style:`, `build:` | none |

A breaking change bumps the major version even below 1.0.0 (semantic-release default). If nothing releasable landed, the run ends without tagging or publishing.

## Automated release

`.github/workflows/release.yml` runs on every push to `main` (`concurrency: release`, never cancelled). It replaces the old tag-triggered workflow.

1. The `kit-selftest` and `continuity` workflows run as reusable workflows. Publishing is blocked unless both pass.
2. semantic-release (Node 24, pinned in `package-lock.json`, config in `.releaserc.json`), if a release is due:
   - writes `CHANGELOG.md`, bumps `package.json` and `package-lock.json`;
   - runs `npm pack`, commits `chore(release): X.Y.Z [skip ci]` to `main`, and tags `vX.Y.Z`;
   - runs `npm publish --access public --provenance`, `NODE_AUTH_TOKEN` from the repo secret `NPM_TOKEN` (permissions `id-token: write`, `contents: write`);
   - creates a GitHub Release with the notes and `orolab-agent-handoff-kit-X.Y.Z.tgz` attached.
3. The workflow merges `main` back into `develop` so the version bump and changelog are on both branches (retries if `develop` moved; on a merge conflict it opens a PR `main` -> `develop` and fails the run).

`release-preview.yml` runs on PRs into `main`: a semantic-release dry run limited to the analysis plugins that prints the next version in the job summary. It never tags, commits, or publishes.

`[skip ci]` and the fact that pushes made with `GITHUB_TOKEN` do not start new runs prevent a release loop.

`conventional-changelog-conventionalcommits` is pinned to 8.x because `@semantic-release/release-notes-generator` 14.x ships `conventional-changelog-writer` 8; the 10.x preset needs writer 9 and breaks note generation. Bump them together.

Never edit the version or `CHANGELOG.md` by hand and never push to `main` yourself.

### If a run fails

- Failed before publishing (gates, analysis, npm auth): fix the cause and re-run the failed job. Nothing was tagged.
- Published to npm but the GitHub Release or the sync step failed: re-running cannot republish that version. Create the release by hand (`gh release create vX.Y.Z --generate-notes` and upload `npm pack` output) and merge `main` into `develop` through a PR (merge commit).

## Manual release (fallback)

Use this only when the pipeline is unavailable, and always tag afterwards, or the next automated run computes the same version and npm rejects it.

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
| Pipeline workflows (`release.yml`, `release-preview.yml`, `kit-selftest.yml`) | Live |
| `package.json` `repository.url` matches `orolab-studio/agent-handoff-kit` (required for provenance) | Done |
| Branch protection on `main` and `develop` | Blocks force-push and deletion only, so `GITHUB_TOKEN` can push the release commit, the tag, and the back-merge. If it later requires PRs or checks, allow `github-actions[bot]` to bypass for `main` and `develop`. |

## Verify a release

```bash
npm view @orolab/agent-handoff-kit version dist-tags
npm view @orolab/agent-handoff-kit@X.Y.Z dist.tarball
npx --yes @orolab/agent-handoff-kit@X.Y.Z --version
gh release view vX.Y.Z --repo orolab-studio/agent-handoff-kit
git ls-remote --tags origin vX.Y.Z
```

Also check that the tarball is attached to the release and that `develop` contains the `chore(release)` commit.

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
2. The workflow already requests `id-token: write` and uses Node 24 (npm 11). Remove `NPM_TOKEN` / `NODE_AUTH_TOKEN` from the release step, and confirm the installed `@semantic-release/npm` version supports OIDC publishing.
3. After one successful OIDC release: delete the `NPM_TOKEN` secret, revoke the token, and set the package to disallow token publishing.

## Known gaps

- **(planned)** Trusted Publishing; the current token is short-lived and must be rotated or replaced.
- Branch protection does not yet require PRs or the CI checks.
- `RELEASING.md` ships in the npm package so that the link from `PUBLISHING.md` resolves.
