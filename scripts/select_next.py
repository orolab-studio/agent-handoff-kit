#!/usr/bin/env python3
"""Print the next backlog task id, or `none`.

Reads BACKLOG.md. See the selection rule in AGENTS.md.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path


TASK_RE = re.compile(r"^### (T\d+) - (.+)$")
STATUS_RE = re.compile(r"^- status:\s*([A-Za-z_]+)\s*$")
PRIORITY_RE = re.compile(r"^- priority:\s*(\d+)\s*$")


def parse_tasks(text: str) -> list[dict]:
    tasks: list[dict] = []
    current: dict | None = None
    for line in text.splitlines():
        stripped = line.strip()
        match = TASK_RE.match(stripped)
        if match:
            current = {
                "id": match.group(1),
                "title": match.group(2).strip(),
                "status": None,
                "priority": None,
            }
            tasks.append(current)
            continue
        if current is None:
            continue
        status = STATUS_RE.match(stripped)
        if status:
            current["status"] = status.group(1)
            continue
        priority = PRIORITY_RE.match(stripped)
        if priority:
            current["priority"] = int(priority.group(1))
    return tasks


def select(tasks: list[dict]) -> str:
    broken = [t["id"] for t in tasks if t["status"] is None or t["priority"] is None]
    if broken:
        raise SystemExit(
            "backlog tasks missing status or priority: " + ", ".join(broken)
        )
    unknown = [
        t["id"]
        for t in tasks
        if t["status"] not in {"ready", "doing", "blocked", "done"}
    ]
    if unknown:
        raise SystemExit("backlog tasks have unknown status: " + ", ".join(unknown))

    def rank(task: dict) -> tuple[int, int]:
        return (task["priority"], int(task["id"][1:]))

    doing = [t for t in tasks if t["status"] == "doing"]
    ready = [t for t in tasks if t["status"] == "ready"]
    pool = doing or ready
    if not pool:
        return "none"
    pool.sort(key=rank)
    return pool[0]["id"]


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("usage: select_next.py BACKLOG.md", file=sys.stderr)
        return 2
    tasks = parse_tasks(Path(argv[1]).read_text(encoding="utf-8"))
    print(select(tasks))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
