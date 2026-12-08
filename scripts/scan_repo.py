#!/usr/bin/env python3
"""Scan a repository and print a JSON object the installer uses to seed state."""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from pathlib import Path

SKIP_DIRS = {
    ".git",
    "node_modules",
    "dist",
    "build",
    "vendor",
    "__pycache__",
    ".venv",
    "venv",
    "target",
    ".next",
    "coverage",
}


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def readme_bits(root: Path) -> dict:
    for name in ("README.md", "README.rst", "README.txt", "README"):
        path = root / name
        if not path.is_file():
            continue
        title = ""
        paragraph = ""
        for line in read_text(path).splitlines():
            stripped = line.strip()
            if not title and stripped.startswith("#"):
                title = stripped.lstrip("#").strip()
                continue
            if title and stripped and not stripped.startswith("#") and not stripped.startswith("```"):
                paragraph = stripped
                break
        return {"path": name, "title": title, "paragraph": paragraph[:500]}
    return {"path": "", "title": "", "paragraph": ""}


def package_manager(root: Path) -> str:
    if (root / "pnpm-lock.yaml").is_file():
        return "pnpm"
    if (root / "yarn.lock").is_file():
        return "yarn"
    if (root / "bun.lock").is_file() or (root / "bun.lockb").is_file():
        return "bun"
    return "npm"


def package_commands(root: Path) -> dict | None:
    path = root / "package.json"
    if not path.is_file():
        return None
    try:
        data = json.loads(read_text(path) or "{}")
    except json.JSONDecodeError:
        return {"build": "unknown", "test": "unknown", "lint": "unknown", "note": "package.json did not parse"}
    scripts = data.get("scripts") or {}
    if not isinstance(scripts, dict):
        scripts = {}
    pm = package_manager(root)
    commands = {}
    for name in ("build", "test", "lint"):
        if name in scripts:
            commands[name] = f"{pm} run {name}"
        else:
            commands[name] = "none"
    commands["note"] = f"package.json scripts via {pm}"
    return commands


def makefile_commands(root: Path) -> dict | None:
    path = root / "Makefile"
    if not path.is_file():
        return None
    targets = set(re.findall(r"^([A-Za-z0-9_.-]+)\s*:", read_text(path), flags=re.M))
    commands = {}
    for name in ("build", "test", "lint"):
        commands[name] = f"make {name}" if name in targets else "none"
    commands["note"] = "Makefile targets"
    return commands


def python_commands(root: Path) -> dict | None:
    markers = ["pyproject.toml", "requirements.txt", "setup.py", "setup.cfg"]
    if not any((root / name).is_file() for name in markers):
        return None
    text = ""
    for name in markers:
        text += "\n" + read_text(root / name)
    has_tests = "pytest" in text or (root / "tests").is_dir() or (root / "test").is_dir()
    return {
        "build": "none",
        "test": "python -m pytest" if has_tests else "none",
        "lint": "none",
        "note": "Python project markers",
    }


def cargo_commands(root: Path) -> dict | None:
    if not (root / "Cargo.toml").is_file():
        return None
    return {"build": "cargo build", "test": "cargo test", "lint": "none", "note": "Cargo.toml"}


def go_commands(root: Path) -> dict | None:
    if not (root / "go.mod").is_file():
        return None
    return {"build": "go build ./...", "test": "go test ./...", "lint": "none", "note": "go.mod"}


def composer_commands(root: Path) -> dict | None:
    path = root / "composer.json"
    if not path.is_file():
        return None
    try:
        data = json.loads(read_text(path) or "{}")
    except json.JSONDecodeError:
        return {"build": "unknown", "test": "unknown", "lint": "unknown", "note": "composer.json did not parse"}
    scripts = data.get("scripts") or {}
    commands = {}
    for name in ("build", "test", "lint"):
        commands[name] = f"composer {name}" if name in scripts else "none"
    commands["note"] = "composer.json scripts"
    return commands


def languages(root: Path) -> list[str]:
    counts: dict[str, int] = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [name for name in dirnames if name not in SKIP_DIRS and not name.startswith(".git")]
        for filename in filenames:
            suffix = Path(filename).suffix.lower()
            if not suffix or suffix in {".md", ".lock"}:
                continue
            counts[suffix] = counts.get(suffix, 0) + 1
    ranked = sorted(counts.items(), key=lambda item: (-item[1], item[0]))[:6]
    return [f"{suffix} {count}" for suffix, count in ranked]


def git_log(root: Path) -> list[str]:
    if not (root / ".git").exists():
        return []
    try:
        result = subprocess.run(
            ["git", "-C", str(root), "log", "-5", "--oneline"],
            check=False,
            capture_output=True,
            text=True,
            timeout=10,
        )
    except (OSError, subprocess.TimeoutExpired):
        return []
    if result.returncode != 0:
        return []
    return [line for line in result.stdout.splitlines() if line.strip()]


def instruction_files(root: Path) -> list[str]:
    names = [
        "AGENTS.md",
        "CLAUDE.md",
        "GEMINI.md",
        "QWEN.md",
        "CRUSH.md",
        ".cursorrules",
        ".windsurfrules",
        ".goosehints",
        ".github/copilot-instructions.md",
        ".aider.conf.yml",
    ]
    return [name for name in names if (root / name).exists()]


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("usage: scan_repo.py ROOT", file=sys.stderr)
        return 2
    root = Path(argv[1]).resolve()
    found = None
    notes = []
    for detector in (
        package_commands,
        python_commands,
        cargo_commands,
        go_commands,
        composer_commands,
        makefile_commands,
    ):
        result = detector(root)
        if result is None:
            continue
        if found is None:
            found = result
        else:
            notes.append(result.get("note", detector.__name__))
    if found is None:
        found = {"build": "none", "test": "none", "lint": "none", "note": "no build manifest found"}
    payload = {
        "readme": readme_bits(root),
        "commands": {
            "build": found["build"],
            "test": found["test"],
            "lint": found["lint"],
        },
        "command_note": found.get("note", ""),
        "also_detected": notes,
        "languages": languages(root),
        "git_log": git_log(root),
        "instruction_files": instruction_files(root),
    }
    json.dump(payload, sys.stdout, indent=2)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
