# Status

- updated: 2026-12-09
- phase: steady
- health: green
- active_task: none
- next_action: Do not invent work. Work on `develop` and open PRs with `--base develop`; a merged develop -> main PR releases to npm automatically (RELEASING.md). The kit installs with npx --yes @orolab/agent-handoff-kit. If the human pastes a product idea, bootstrap it.

## Commands

- build: none
- test: bash scripts/test-install.sh
- lint: bash scripts/lint.sh

## Scan

This checkout is the kit itself, not a seeded product. State was written by hand so an agent that opens the kit does not treat it as an empty idea.

## Branches and releases

- `develop` is the default branch. PRs target `develop` and use Conventional Commits.
- A push to `main` runs `.github/workflows/release.yml`: selftest and continuity gates, then semantic-release (npm with provenance, tag, GitHub Release, CHANGELOG), then main is merged back into develop.
- Do not push to `main`, tag, bump the version, or run `npm publish` by hand.
