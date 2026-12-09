# Publishing

The package is set up to publish to the npm registry as `@orolab/agent-handoff-kit` with public access. CI does not publish it. The owner publishes by hand.

## GitHub release tarball

This is the install path that does not ask `npx` to clone the repository.

1. Bump `version` in `package.json` when the release should be a new tarball name.
2. Tag that commit and push the tag: `git tag v0.1.0 && git push origin v0.1.0`. The tag should match the package version (`v` plus the `version` field).
3. `.github/workflows/release.yml` runs `npm pack` and attaches `agent-handoff-kit-<version>.tgz` to that GitHub release. It does not run `npm publish`.

On a machine that already has a checkout, `npm pack` writes the same tarball. Copy it to the machine that will install, then:

```bash
npx --yes ./agent-handoff-kit-0.1.0.tgz --target <dir>
```

Use a relative path. `npx` treats an absolute `.tgz` path as a program to execute.

`gh release download v0.1.0 --repo orolab-studio/agent-handoff-kit --pattern '*.tgz'` downloads the asset when `gh` is logged in. That needs `gh` to be logged in to GitHub. Someone who already downloaded the file can pass the tarball across.

`gh repo clone orolab-studio/agent-handoff-kit` then `bash install.sh --target <dir>` is the other fallback. `gh` uses GitHub credentials, which can exist when the git credential helper `npx` uses does not.

## npm registry

The npm package name is `@orolab/agent-handoff-kit`, and the license is MIT (see `LICENSE`). Once it is published, the primary install is:

```bash
npx --yes @orolab/agent-handoff-kit --target <dir>
```

To publish a new version by hand:

1. Bump `version` in `package.json`.
2. From a clean checkout of that commit, run `npm publish --access public`. The name is scoped, so public access is required; `publishConfig.access` in `package.json` sets it.
3. Update `README.md` and `AGENTS.md` if the install line changes.
4. Do not add a workflow that publishes on tag. Publishing stays a manual step.

The GitHub form, `npx --yes github:orolab-studio/agent-handoff-kit`, still works as a secondary option. It needs git to be able to clone this repository.
