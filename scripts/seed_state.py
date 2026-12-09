#!/usr/bin/env python3
"""Write a consistent docs/continuity state set from a scan JSON blob."""

from __future__ import annotations

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path


def now_stamp() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%MZ")


def today() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")


def fence(value: str) -> str:
    return value.replace("\r\n", "\n").replace("\r", "\n").strip()


def write(path: Path, text: str, reseed: bool) -> str:
    if path.exists() and not reseed:
        return f"skip {path.name} (exists)"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text.rstrip() + "\n", encoding="utf-8")
    action = "overwrite" if reseed else "create"
    return f"{action} {path.name}"


def build(scan: dict, idea: str, hooks_note: str = "") -> dict[str, str]:
    date = today()
    stamp = now_stamp()
    readme = scan.get("readme") or {}
    commands = scan.get("commands") or {}
    title = fence(str(readme.get("title") or ""))
    paragraph = fence(str(readme.get("paragraph") or ""))
    idea = fence(idea)
    hooks_note = fence(hooks_note)

    if idea:
        phase = "bootstrap"
        task_id = "T1"
        title_task = "Turn the raw idea into a spec and a backlog"
        acceptance = (
            "VISION.md sections below Raw idea are filled from that idea, "
            "the backlog lists implementation tasks, and phase is building."
        )
        exact = "Read the Raw idea in VISION.md and run the Bootstrap section of AGENTS.md."
        one_liner = "Not written yet. Bootstrap fills this from the raw idea."
        audience = one_liner
        problem = one_liner
        outcome = one_liner
        non_goals = "- Not written yet."
        questions = "- What is explicitly out of scope?"
        raw = idea
        vision_status = "draft"
    elif title or paragraph:
        phase = "seeded"
        task_id = "T1"
        title_task = "Verify the seeded vision and commands against the repo"
        acceptance = (
            "VISION.md no longer says the seed is unverified, and the Commands "
            "section matches how this repo is actually built and tested."
        )
        exact = (
            "Compare VISION.md and the Commands section of STATUS.md with the "
            "repository and correct anything the scanner got wrong."
        )
        one_liner = f"Seeded from README, unverified: {title or 'untitled'}"
        audience = "Not written yet. Confirm who this is for."
        problem = (
            f"Seeded from README, unverified: {paragraph}"
            if paragraph
            else "Not written yet. The README had no opening paragraph."
        )
        outcome = "Not written yet."
        non_goals = "- Not written yet."
        questions = "- Which parts of the README are still true?"
        raw = paragraph or title or "No raw idea was provided."
        vision_status = "seeded"
    else:
        phase = "bootstrap"
        task_id = "T1"
        title_task = "Capture the product idea and bootstrap the spec"
        acceptance = (
            "A raw idea is written in VISION.md and the Bootstrap section of "
            "AGENTS.md has been run."
        )
        exact = "Ask for the product idea in plain words, write it under Raw idea, then bootstrap."
        one_liner = "Not written yet."
        audience = one_liner
        problem = one_liner
        outcome = one_liner
        non_goals = "- Not written yet."
        questions = "- What should this project become?"
        raw = "Not provided yet. Paste the idea in chat or re-run install.sh --idea \"...\"."
        vision_status = "draft"

    # Double braces so a path in the note cannot break the f-strings below.
    safe_hooks = hooks_note.replace("{", "{{").replace("}", "}}")
    hooks_section = f"\n## Hooks\n\n{safe_hooks}\n" if hooks_note else ""
    half_done = "Vision and commands are unverified."
    if hooks_note:
        half_done = f"{half_done} {safe_hooks}"

    langs = scan.get("languages") or []
    git_log = scan.get("git_log") or []
    instructions = scan.get("instruction_files") or []
    also = scan.get("also_detected") or []
    scan_lines = [
        f"- readme: {readme.get('path') or 'none'}",
        f"- command source: {scan.get('command_note') or 'none'}",
        "- languages: " + (", ".join(langs) if langs else "none counted"),
        "- instruction files already present: " + (", ".join(instructions) if instructions else "none"),
        "- other manifests: " + (", ".join(also) if also else "none"),
        "- recent commits:",
    ]
    if git_log:
        scan_lines.extend(f"  - {line}" for line in git_log)
    else:
        scan_lines.append("  - none")

    files = {
        "VISION.md": f"""# Vision

- status: {vision_status}

## Raw idea

{raw}

## One-liner

{one_liner}

## Who it is for

{audience}

## Problem

{problem}

## Outcome

{outcome}

## Non-goals

{non_goals}

## Constraints

- Match the stack the repository already uses.
- Agents follow AGENTS.md and keep this directory current.

## Open questions

{questions}
""",
        "STATUS.md": f"""# Status

- updated: {date}
- phase: {phase}
- health: unknown
- active_task: {task_id}
- next_action: {exact}

## Commands

- build: {commands.get("build", "none")}
- test: {commands.get("test", "none")}
- lint: {commands.get("lint", "none")}
{hooks_section}
## Scan

Installer output. Unverified until the first task says otherwise.

{chr(10).join(scan_lines)}
""",
        "BACKLOG.md": f"""# Backlog

Selection rule lives in AGENTS.md. Lower priority runs first. A `doing` task beats every `ready` task. Equal priority breaks to the smaller task number.

## Tasks

### {task_id} - {title_task}
- status: ready
- priority: 10
- acceptance: {acceptance}
""",
        "NOW.md": f"""# Now

- task: {task_id}
- title: {title_task}
- exact_next: {exact}
""",
        "DECISIONS.md": f"""# Decisions

Newest decisions stay with the older ones. Do not delete an entry. Mark it `superseded by D<n>`.

## D1 - Continuity kit installed
- date: {date}
- status: accepted
- context: The installer added cross-agent continuity files and seeded this directory from a repo scan.
- decision: AGENTS.md is the only copy of the session protocol. Other tool files point at it or symlink to it.
- consequences: Each session reads STATUS.md and NOW.md first and updates this directory before stopping.
""",
        "HANDOFF.md": f"""# Handoff

Newest entries go at the top. Do not rewrite older entries.

## {stamp} - installer

- did: Installed the continuity kit and seeded docs/continuity from a repo scan.
- half_done: {half_done}
- blockers: none
- exact_next: {exact}
- commits: none
""",
    }
    return files


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--target", required=True)
    parser.add_argument("--scan", required=True, help="Path to scan JSON")
    parser.add_argument("--idea", default="")
    parser.add_argument("--hooks-note", default="")
    parser.add_argument("--reseed", action="store_true")
    args = parser.parse_args()
    target = Path(args.target).resolve()
    scan = json.loads(Path(args.scan).read_text(encoding="utf-8"))
    files = build(scan, args.idea, args.hooks_note)
    state = target / "docs" / "continuity"
    logs = []
    for name, text in files.items():
        logs.append(write(state / name, text, args.reseed))
    readme = state / "README.md"
    kit_readme = Path(__file__).resolve().parents[1] / "docs" / "continuity" / "README.md"
    if kit_readme.is_file() and (args.reseed or not readme.exists()):
        if args.reseed or not readme.exists():
            readme.parent.mkdir(parents=True, exist_ok=True)
            if not readme.exists() or args.reseed:
                # Keep the human explanation of the directory. Reseed does not
                # rewrite README.md; it only fills the six state files.
                if not readme.exists():
                    readme.write_text(kit_readme.read_text(encoding="utf-8"), encoding="utf-8")
                    logs.append("create README.md")
    print("\n".join(logs))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
