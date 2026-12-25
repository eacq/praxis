"""List local API reference locations without returning matching source lines."""
import argparse
import json
import os
from pathlib import Path
import re
import sys


PATTERN = re.compile(
    r"(API_KEY|OPENAI_API_KEY|ZCHAT|GEMINI|GOOGLE|ANTHROPIC|OPENROUTER|"
    r"KLING|ZOTERO|ELSEVIER|SPRINGER|NCBI|SEMANTIC|AMINER|base_url|api_key)",
    re.IGNORECASE,
)
EXTENSIONS = {".md", ".py", ".toml", ".yaml", ".yml", ".example"}
EXCLUDED = {".git", "venv", ".venv", "__pycache__", "site-packages", "node_modules",
            ".runtime", ".codex", "config.toml", "credentials.toml", "secrets.toml"}


def linked(path):
    return path.is_symlink() or getattr(path, "is_junction", lambda: False)()


def audit(root, offset, limit):
    def fail(error):
        raise error

    if not root.is_dir():
        raise ValueError("skills root must be an existing directory")
    locations = []
    scanned = matched = 0
    for directory, subdirs, files in os.walk(root, onerror=fail):
        base = Path(directory)
        subdirs[:] = sorted(d for d in subdirs if d.lower() not in EXCLUDED and not linked(base / d))
        for name in sorted(files):
            path = base / name
            if name.lower() in EXCLUDED or name.lower().startswith(".env") and name != ".env.example":
                continue
            if path.suffix.lower() not in EXTENSIONS or linked(path) or not path.is_file():
                continue
            scanned += 1
            hits = 0
            lines = []
            with path.open(encoding="utf-8-sig") as source:
                for n, line in enumerate(source, 1):
                    if PATTERN.search(line):
                        hits += 1
                        if len(lines) < 20:
                            lines.append(n)
            if hits:
                if offset <= matched < offset + limit:
                    locations.append({"path": path.relative_to(root).as_posix(), "count": hits, "lines": lines})
                matched += 1
    if not scanned:
        raise ValueError("no supported skill sources found")
    return {"scanned": scanned, "matched_files": matched, "locations": locations,
            "next_offset": offset + limit if offset + limit < matched else None}


def main():
    default = next((p for p in Path(__file__).resolve().parents if p.name == "skills"), None)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=default, help="authorized skills directory")
    parser.add_argument("--offset", type=int, default=0)
    parser.add_argument("--limit", type=int, default=12)
    args = parser.parse_args()
    if not args.root or args.limit < 1 or args.offset < 0:
        parser.error("supply --root, a positive limit and a nonnegative offset")
    try:
        report = audit(args.root.resolve(strict=True), args.offset, args.limit)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(json.dumps(report))
    return 0


if __name__ == "__main__":
    sys.exit(main())
