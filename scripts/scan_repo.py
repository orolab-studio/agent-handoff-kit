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
    ".dart_tool",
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


def _manifest_text(path: Path) -> str:
    return read_text(path).replace("\r\n", "\n").replace("\r", "\n")


def is_flutter_pubspec(text: str) -> bool:
    """True when pubspec.yaml depends on the Flutter SDK.

    A pure Dart package can mention "flutter" in its name. The Flutter SDK
    dependency is a `sdk: flutter` value, which is what `flutter` projects use
    under `dependencies:` / `dev_dependencies:`.
    """
    return re.search(r"(?m)^[ \t]*sdk:[ \t]*flutter[ \t]*(?:#.*)?$", text) is not None


def flutter_build_command(root: Path) -> str:
    """A bare `flutter build` exits with "Missing subcommand", so pick a real target.

    Prefer the platform folders the project actually has. With none of them there
    is nothing to build, and the seed says so instead of recording a broken command.
    """
    if (root / "android").is_dir():
        return "flutter build apk"
    if (root / "ios").is_dir():
        return "flutter build ios --no-codesign"
    if (root / "web").is_dir():
        return "flutter build web"
    return "none"


def dart_commands(root: Path) -> dict | None:
    path = root / "pubspec.yaml"
    if not path.is_file():
        return None
    text = _manifest_text(path)
    if is_flutter_pubspec(text):
        return {
            "build": flutter_build_command(root),
            "test": "flutter test",
            "lint": "flutter analyze",
            "format": "dart format",
            "note": "pubspec.yaml (Flutter); format: dart format",
        }
    return {
        "build": "none",
        "test": "dart test",
        "lint": "dart analyze",
        "format": "dart format",
        "note": "pubspec.yaml (Dart); format: dart format",
    }


def ruby_commands(root: Path) -> dict | None:
    path = root / "Gemfile"
    if not path.is_file():
        return None
    text = _manifest_text(path)
    if "rspec" in text or (root / "spec").is_dir():
        test = "bundle exec rspec"
    elif (root / "Rakefile").is_file() or (root / "rakefile").is_file():
        test = "bundle exec rake test"
    else:
        test = "none"
    lint = "bundle exec rubocop" if "rubocop" in text else "none"
    return {"build": "none", "test": test, "lint": lint, "note": "Gemfile"}


def jvm_commands(root: Path) -> dict | None:
    gradle = None
    for name in ("build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"):
        if (root / name).is_file():
            gradle = name
            break
    pom = (root / "pom.xml").is_file()
    if gradle:
        tool = "./gradlew" if (root / "gradlew").is_file() else "gradle"
        note = gradle
        if pom:
            note = f"{gradle} (pom.xml also present)"
        return {"build": f"{tool} build", "test": f"{tool} test", "lint": "none", "note": note}
    if pom:
        return {
            "build": "mvn -q -DskipTests package",
            "test": "mvn -q test",
            "lint": "none",
            "note": "pom.xml",
        }
    return None


def dotnet_commands(root: Path) -> dict | None:
    if not root.is_dir():
        return None
    found = [
        path.name
        for path in sorted(root.iterdir())
        if path.is_file() and path.suffix.lower() in {".csproj", ".fsproj", ".vbproj", ".sln"}
    ]
    if not found and not (root / "global.json").is_file():
        return None
    note = found[0] if found else "global.json"
    return {"build": "dotnet build", "test": "dotnet test", "lint": "none", "note": note}


def swift_commands(root: Path) -> dict | None:
    if not (root / "Package.swift").is_file():
        return None
    return {"build": "swift build", "test": "swift test", "lint": "none", "note": "Package.swift"}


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
    ]
    return [name for name in names if (root / name).exists()]


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("usage: scan_repo.py ROOT", file=sys.stderr)
        return 2
    root = Path(argv[1]).resolve()
    found = None
    notes = []
    # Root manifests only. The first match supplies build/test/lint.
    # Later matches are recorded in also_detected.
    for detector in (
        package_commands,
        python_commands,
        cargo_commands,
        go_commands,
        composer_commands,
        dart_commands,
        ruby_commands,
        jvm_commands,
        dotnet_commands,
        swift_commands,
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
    commands = {
        "build": found["build"],
        "test": found["test"],
        "lint": found["lint"],
    }
    if found.get("format"):
        commands["format"] = found["format"]
    payload = {
        "readme": readme_bits(root),
        "commands": commands,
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
