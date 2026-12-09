<!-- agent-handoff-kit:pr-template -->

## Reference / Ticket

<!-- Required. Link or ID of the ticket this PR resolves, for example #123, ABC-456, or a full URL. Write `none` and why only for a trivial change with no ticket. -->

- Ticket: <!-- #123, ABC-456, or https://... -->

## Backlog link

<!-- Required when the work comes from the backlog. The task ID from docs/continuity/BACKLOG.md (the task in docs/continuity/NOW.md), for example T7, and any decision it follows from docs/continuity/DECISIONS.md. -->

- Task: `T<n>` in `docs/continuity/BACKLOG.md`
- Decision: <!-- D<n> in docs/continuity/DECISIONS.md, or none -->

## Summary

<!-- What changed and why, in a few lines. -->

## Acceptance

<!-- Copy the task's acceptance line from BACKLOG.md and say how this PR meets it. -->

## Screenshots / recordings (if any)

<!-- Optional. For UI changes, add before and after screenshots or a short recording. Leave empty or delete this section if there is no UI change. -->

| Before | After |
| ------ | ----- |
|        |       |

## Evidence artifacts (if any)

<!-- Optional. Link what proves the change works: test reports, logs, CI run links, coverage, Playwright traces. Leave empty or delete this section if there is nothing beyond CI. -->

## Checklist

- [ ] Reference / Ticket is filled in
- [ ] `docs/continuity/` state is updated (BACKLOG status, NOW, STATUS, a HANDOFF entry)
- [ ] `bash scripts/check-continuity.sh` passes
- [ ] The test command in `docs/continuity/STATUS.md` passes
