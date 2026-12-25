#!/usr/bin/env python3
"""Reject placeholders and common secret-shaped content in tracked source files."""

from __future__ import annotations

import re
import subprocess
from pathlib import Path


ROOT = Path(__file__).parents[1]
# Historical and generated backup snapshots are evidence archives, not active
# source. They may intentionally contain old fixture placeholders or redacted
# configuration examples that must not block the active-surface gate.
EXCLUDED = {".git", ".history-cache", ".runtime", ".codex", "backups", "node_modules"}
PATTERNS = {
    "unfinished placeholder": re.compile(r"\[?TODO(?::|\])"),
    "OpenAI-style secret": re.compile(r"\bsk-[A-Za-z0-9_-]{16,}"),
    "private key": re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----"),
    "assigned secret": re.compile(r"(?i)(?:api[_-]?key|token|password|secret)\s*[:=]\s*['\"][^<\s'\"]{12,}"),
}


def is_imported_upstream(relative: Path) -> bool:
    """Imported source is reference material, not active canonical guidance."""
    parts = relative.parts
    return "imported-codex-home" in parts and "upstream" in parts


def is_placeholder_credential(match_text: str) -> bool:
    normalized = match_text.casefold()
    markers = ("redacted", "example", "your-", "your_", "new-key", "xxxxx", "<")
    return any(marker in normalized for marker in markers)


def iter_git_candidate_files() -> list[Path] | None:
    try:
        result = subprocess.run(
            [
                "git",
                "-C",
                str(ROOT),
                "-c",
                "core.quotePath=false",
                "ls-files",
                "--cached",
                "--others",
                "--exclude-standard",
            ],
            check=True,
            capture_output=True,
            text=True,
            encoding="utf-8",
        )
    except (OSError, subprocess.CalledProcessError):
        return None

    files: list[Path] = []
    for line in result.stdout.splitlines():
        relative = Path(line.strip('"'))
        if not relative.parts or any(part in EXCLUDED for part in relative.parts):
            continue
        path = ROOT / relative
        if path.is_file():
            files.append(path)
    return files


def iter_filesystem_candidate_files() -> list[Path]:
    files: list[Path] = []
    stack = [ROOT]
    while stack:
        current = stack.pop()
        try:
            for child in current.iterdir():
                if child.name in EXCLUDED:
                    continue
                if child.is_dir():
                    stack.append(child)
                elif child.is_file():
                    files.append(child)
        except OSError:
            continue
    return files


def assembly_identity_offsets(relative: Path, text: str) -> set[int]:
    """Recognize just the publicKeyToken in an unambiguous .NET binding entry."""
    if (relative.suffix.lower() != ".config" or "publicKeyToken" not in text
            or "<!DOCTYPE" in text or "\x00" in text):
        return set()
    from xml.parsers import expat

    namespace = "urn:schemas-microsoft-com:asm.v1}"
    identity = ["configuration", "runtime", namespace + "assemblyBinding",
                namespace + "dependentAssembly", namespace + "assemblyIdentity"]
    stack, offsets = [], set()
    starts = [0] + [m.end() for m in re.finditer("\n", text)]
    parser = expat.ParserCreate(namespace_separator="}")

    def start_element(tag, attributes):
        stack.append(tag)
        if stack != identity or not attributes.get("name", "").strip():
            return
        value = attributes.get("publicKeyToken", "")
        if not re.fullmatch(r"[0-9a-fA-F]{16}", value):
            return
        # Require a single self-closing identity on its own line. Other
        # assignments on that line remain subject to the ordinary scan.
        n = parser.CurrentLineNumber - 1
        row = text[starts[n]:starts[n + 1] if n + 1 < len(starts) else len(text)]
        if row.count("publicKeyToken") != 1 or not re.fullmatch(r"\s*<assemblyIdentity\s[^<>]+/>\s*", row):
            return
        field = re.search(r"""\spublicKey(Token)\s*=\s*(["'])([0-9a-fA-F]{16})\2""", row)
        if field and field[3] == value:
            offsets.add(starts[n] + field.start(1))

    parser.StartElementHandler = start_element
    parser.EndElementHandler = lambda tag: stack.pop()
    try:
        parser.Parse(text, True)
    except (expat.ExpatError, ValueError, LookupError, IndexError):
        return set()
    return offsets


def main() -> int:
    findings = []
    paths = iter_git_candidate_files()
    if paths is None:
        paths = iter_filesystem_candidate_files()
    for path in paths:
        relative = path.relative_to(ROOT)
        if any(relative.parts[index : index + 3] == (".codex", "runtime", "env") for index in range(len(relative.parts) - 2)):
            continue
        if relative.parts[:3] == ("knowledge-vault", ".obsidian", "plugins"):
            continue
        if path.name == "history-catalog.json":
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        public_fields = assembly_identity_offsets(relative, text)
        for label, pattern in PATTERNS.items():
            for match in pattern.finditer(text):
                if label == "assigned secret" and match.start() in public_fields:
                    continue
                if label == "unfinished placeholder" and is_imported_upstream(relative):
                    continue
                if label in {"OpenAI-style secret", "assigned secret"} and is_placeholder_credential(match.group(0)):
                    continue
                line = text.count("\n", 0, match.start()) + 1
                findings.append(f"{path.relative_to(ROOT)}:{line}: {label}")
    if findings:
        print("\n".join(findings))
        return 1
    print("Repository placeholder and secret scan passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
