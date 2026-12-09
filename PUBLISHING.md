# Publishing

The package stays `"private": true`. CI does not publish it to the npm registry. The owner publishes by hand when they choose to.

## GitHub release tarball

This is the install path that does not ask `npx` to clone the private repository.

1. Bump `version` in `package.json` when the release should be a new tarball name.
2. Tag that commit and push the tag: `git tag v0.1.0 && git push origin v0.1.0`. The tag should match the package version (`v` plus the `version` field).
3. `.github/workflows/release.yml` runs `npm pack` and attaches `agent-handoff-kit-<version>.tgz` to that GitHub release. It does not run `npm publish`.

On a machine that already has a checkout, `npm pack` writes the same tarball. Copy it to the machine that will install, then:

```bash
npx --yes ./agent-handoff-kit-0.1.0.tgz --target <dir>
```

Use a relative path. `npx` treats an absolute `.tgz` path as a program to execute.

`gh release download v0.1.0 --repo thiendev2109/agent-handoff-kit --pattern '*.tgz'` downloads the asset when `gh` is logged in. That still needs access to this private repository. Someone who already downloaded the file can pass the tarball across.

`gh repo clone thiendev2109/agent-handoff-kit` then `bash install.sh --target <dir>` is the other fallback. `gh` uses GitHub credentials, which can exist when the git credential helper `npx` uses does not.

## npm registry, later

When the owner wants the package on npm:

1. Remove `"private": true` from `package.json`.
2. Set `"license"` to the license the owner chooses. It is `UNLICENSED` today.
3. From a clean checkout of the release commit, run `npm publish`. That needs an npm account that can publish the package name.
4. Update `README.md` and `AGENTS.md` so the primary install line matches what was published.
5. Do not add a workflow that publishes on tag. Publishing stays a manual step.

Until that publish, `npx github:thiendev2109/agent-handoff-kit` remains the primary command, and it needs git credentials that can read this private repository.
