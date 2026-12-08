#!/usr/bin/env python3
"""Shared agent-hook behavior for Claude Code, Cursor, and Codex.

Each tool's config calls a shell wrapper, which calls this file with the
event name and the tool name. Stdin is the tool's JSON payload. Stdout is
the JSON that tool expects. Missing state and missing linters do not fail
the hook.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

DANGEROUS = (
    re.compile(r"\brm\s+-[^\s]*r[^\s]*f|\brm\s+-[^\s]*f[^\s]*r|\brm\s+-rf\b|\brm\s+-fr\b"),
    re.compile(r"\bgit\s+push\b[^\n]*--force\b"),
    re.compile(r"\bgit\s+reset\s+--hard\b"),
    re.compile(r"\bcurl\b[^\n]*\|\s*(?:ba)?sh\b"),
    re.compile(r"\bwget\b[^\n]*\|\s*(?:ba)?sh\b"),
    re.compile(r"\bmkfs(?:\.\w+)?\b"),
    re.compile(r"\bdd\s+if="),
    re.compile(r":\(\)\s*\{"),
)


def load_event() -> dict:
    raw = sys.stdin.read()
    if not raw.strip():
        return {}
    try:
        data = json.loads(raw)
    except json.JSONDecodeError:
        return {}
    return data if isinstance(data, dict) else {}


def tool_input(data: dict) -> dict:
    value = data.get("tool_input")
    if isinstance(value, dict):
        return value
    if isinstance(value, str):
        try:
            parsed = json.loads(value)
        except json.JSONDecodeError:
            return {}
        return parsed if isinstance(parsed, dict) else {}
    return {}


def file_path(data: dict) -> str:
    direct = data.get("file_path")
    if isinstance(direct, str):
        return direct
    payload = tool_input(data)
    for key in ("file_path", "path", "filePath"):
        value = payload.get(key)
        if isinstance(value, str):
            return value
    return ""


def command_text(data: dict) -> str:
    direct = data.get("command")
    if isinstance(direct, str):
        return direct
    payload = tool_input(data)
    command = payload.get("command")
    return command if isinstance(command, str) else ""


def is_secret(path: str) -> bool:
    lowered = path.replace("\\", "/").lower()
    name = Path(lowered).name
    if name.endswith(".example") or name.endswith(".sample"):
        return False
    if name == ".env" or name.startswith(".env."):
        return True
    if name in {"id_rsa", "id_ed25519", "credentials.json"}:
        return True
    if name.endswith(".pem") or name.endswith(".key"):
        return True
    if lowered.endswith("/.aws/credentials") or name == "credentials" and "/.aws/" in lowered:
        return True
    return False


def dangerous(command: str) -> bool:
    return any(pattern.search(command) for pattern in DANGEROUS)


def emit(payload: dict) -> None:
    json.dump(payload, sys.stdout)
    sys.stdout.write("\n")


def claude_output(event: str, **fields: object) -> dict:
    body = {"hookEventName": event}
    body.update(fields)
    return {"hookSpecificOutput": body}


def session_context() -> str:
    parts = []
    for rel in ("docs/continuity/STATUS.md", "docs/continuity/NOW.md"):
        path = ROOT / rel
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8")[:4000]
        parts.append(f"# {rel}\n{text.rstrip()}")
    if not parts:
        return "No docs/continuity state yet. Read AGENTS.md before editing."
    return "Continuity state for this session:\n\n" + "\n\n".join(parts)


def session_start(tool: str) -> None:
    context = session_context()
    if tool == "cursor":
        emit({"additional_context": context})
        return
    emit(claude_output("SessionStart", additionalContext=context))


def deny(tool: str, reason: str) -> None:
    if tool == "cursor":
        emit({"permission": "deny", "user_message": reason})
        return
    emit(
        claude_output(
            "PreToolUse",
            permissionDecision="deny",
            permissionDecisionReason=reason,
        )
    )


def pre_tool(tool: str) -> None:
    data = load_event()
    path = file_path(data)
    if path and is_secret(path):
        deny(tool, f"Refusing secret file {path}")
        return
    command = command_text(data)
    if command and dangerous(command):
        deny(tool, "Refusing a destructive command")
        return
    if command:
        for token in command.replace("\\", "/").split():
            if is_secret(token.strip("\"'")):
                deny(tool, f"Refusing a command that touches {token}")
                return


def run_quality(script: str, path: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["bash", str(ROOT / "scripts" / script), "--files", path],
        cwd=ROOT,
        check=False,
        capture_output=True,
        text=True,
    )


def post_edit(tool: str) -> None:
    data = load_event()
    path = file_path(data)
    if not path:
        return
    if is_secret(path):
        return
    formatted = run_quality("format.sh", path)
    linted = run_quality("lint.sh", path)
    if formatted.returncode == 0 and linted.returncode == 0:
        return
    detail = "\n".join(
        part.strip()
        for part in (formatted.stdout, formatted.stderr, linted.stdout, linted.stderr)
        if part and part.strip()
    )[:4000]
    context = f"Lint or format reported a problem for {path}:\n{detail}"
    if tool == "cursor":
        emit({"additional_context": context})
        return
    emit(claude_output("PostToolUse", additionalContext=context))


def handoff_dirty() -> bool:
    try:
        result = subprocess.run(
            ["git", "diff", "--name-only", "HEAD"],
            cwd=ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
    except OSError:
        return False
    if result.returncode != 0:
        return False
    names = [line.strip() for line in result.stdout.splitlines() if line.strip()]
    if not names:
        return False
    work = [name for name in names if not name.startswith("docs/continuity/")]
    state = [name for name in names if name.startswith("docs/continuity/")]
    if not work:
        return False
    return "docs/continuity/HANDOFF.md" not in state


def stop(tool: str) -> None:
    if not handoff_dirty():
        return
    reason = (
        "Update docs/continuity/HANDOFF.md before stopping. "
        "Run the tester and reviewer roles from .agents/agents/ first, "
        "then prepend a handoff entry."
    )
    if tool == "cursor":
        emit({"followup_message": reason})
        return
    emit({"decision": "block", "reason": reason})


def main(argv: list[str]) -> int:
    if len(argv) != 3:
        print("usage: hooklib.py <session-start|pre-tool|post-edit|stop> <claude|cursor|codex>", file=sys.stderr)
        return 2
    event, tool = argv[1], argv[2]
    if tool not in {"claude", "cursor", "codex"}:
        print(f"unknown tool {tool}", file=sys.stderr)
        return 2
    if event == "session-start":
        session_start(tool)
    elif event == "pre-tool":
        pre_tool(tool)
    elif event == "post-edit":
        post_edit(tool)
    elif event == "stop":
        stop(tool)
    else:
        print(f"unknown event {event}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
