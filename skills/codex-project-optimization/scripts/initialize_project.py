#!/usr/bin/env python3
"""Initialize non-destructive project-local Codex lifecycle files."""

from __future__ import annotations

import argparse
import json
import subprocess
from datetime import datetime, timezone
from pathlib import Path


BEGIN = "<!-- BEGIN MANAGED BLOCK: codex-project-lifecycle -->"
END = "<!-- END MANAGED BLOCK: codex-project-lifecycle -->"
MANAGED = f"""{BEGIN}
## Codex Project Lifecycle

- At every project entry, invoke `$codex-self-evolution` to route the task and check lifecycle state.
- On first use, when `.codex/project/state.json` is absent, invoke `$codex-project-optimization` and initialize the project lifecycle before substantial work.
- Before planning or implementation, read `.codex/project/REQUIREMENTS.md`, `WORKFLOWS.md`, and relevant `EXPERIENCE.md` entries.
- Run the metadata-only file-organization lifecycle check at initialization and material follow-up work. Any actual file move or rename requires a user-approved plan and a backup outside the project root.
- After Git initialization, commit, merge, rebase, tag, release, or a complete verified iteration, invoke `$codex-git-operations` and `$codex-experience-capture`.
- Every Global Experience Agent addition or material capability change is provisional until the mandatory terminology admission gate records a canonical term/expression or compatibility disposition from actual-function evidence. Canonical terminology is current-stable but evolves through evidence-driven automatic refinement with versions and prior-term aliases; missing admission blocks complete iteration without bypassing identifier, authority, owner, structure, or side-effect gates.
- Process `.codex/project/pending-events.jsonl`, then synchronize requirements, workflows, project experience, retrospectives, and lifecycle state.
- Keep project-specific knowledge in this repository. Promote only verified cross-project rules to the global Codex skills.
- Preserve user content outside this managed block and never store credentials or raw private session content.
{END}
"""

TEMPLATES = {
    "REQUIREMENTS.md": """# Project Requirements

> Status: initialized; replace unknowns only with repository or user evidence.

## Purpose and Users

- Purpose: Unknown
- Primary users: Unknown

## Current Scope

- In scope: Unknown
- Out of scope: Unknown

## Functional Requirements

- Unknown

## Quality and Operational Requirements

- Build: Unknown
- Test: Unknown
- Security and privacy: Do not commit secrets.

## Acceptance Criteria

- Unknown

## Constraints and Open Decisions

- Unknown
""",
    "WORKFLOWS.md": """# Project Workflows

## Development

- Prerequisites: Unknown
- Build: Unknown
- Test: Unknown
- Run: Unknown

## Git and Release

- Branch convention: Use repository evidence.
- Commit verification: Review scoped diff and run relevant tests.
- Release: Unknown

## Recovery

- Known rollback path: Unknown
""",
    "EXPERIENCE.md": """# Project Experience

Read this file before related work. Keep evergreen verified lessons near the top and candidates below.

## Verified Lessons

- None yet.

## Candidates

- None yet.
""",
    "RETROSPECTIVES.md": """# Iteration Retrospectives

Append after a complete verified iteration.

## Template

- Date:
- Commit range:
- Scope and requirements changed:
- Workflow changed:
- Validation evidence:
- Wins:
- Misses and root causes:
- Plan deviations and surprises:
- Project lessons promoted:
- Cross-project candidates:
""",
    "pending-events.jsonl": "",
}

FILE_ORGANIZATION_POLICY = {
    "schema_version": 1,
    "policy": "metadata-first-lifecycle-organization",
    "buckets": ["00-inbox", "10-active", "20-reference", "30-output", "40-archive", "90-private-local"],
    "apply_requires": ["explicit-user-approval", "approved-plan", "backup-outside-project-root"],
    "managed_roots": ["."],
    "credential_reference": {"store": "Windows Credential Manager or DPAPI", "name": "", "purpose": "optional remote backup access; never store the secret here"},
    "backup_root": "",
    "validation_commands": [],
    "evolution": ["retain", "refine", "add", "merge", "split", "deprecate", "remove"],
    "privacy": "Do not store name-bearing plans, private paths, or credentials in Git.",
}


def git_head(root: Path) -> str | None:
    # A plain folder nested under a checkout must not inherit its parent's HEAD.
    if not (root / ".git").exists():
        return None
    result = subprocess.run(
        ["git", "--no-optional-locks", "-C", str(root), "rev-parse", "--show-toplevel", "--verify", "HEAD"],
        capture_output=True, encoding="utf-8", errors="replace",
    )
    lines = result.stdout.splitlines()
    if result.returncode or len(lines) != 2 or Path(lines[0]).resolve() != root.resolve():
        return None
    return lines[1] or None


def write_if_missing(path: Path, content: str) -> None:
    if not path.exists():
        path.write_text(content, encoding="utf-8")


def render_agents(current: bytes) -> bytes:
    """Only replace our block, preserving mixed endings, trailing spaces and any existing BOM."""
    current.decode("utf-8")
    start, end = BEGIN.encode(), END.encode()
    newline = b"\r\n" if b"\r\n" in current else b"\n"
    block = MANAGED.rstrip().encode("utf-8").replace(b"\n", newline)
    if start in current or end in current:
        if current.count(start) != 1 or current.count(end) != 1 or current.index(start) >= current.index(end):
            raise ValueError("Ambiguous lifecycle markers in AGENTS.md")
        return current[:current.index(start)] + block + current[current.index(end) + len(end):]
    separator = b""
    if current and not current.endswith(newline * 2):
        separator = newline if current.endswith(newline) else newline * 2
    return current + separator + block + newline


def install_hook(root: Path) -> str:
    hooks = root / ".git" / "hooks"
    if not hooks.is_dir():
        return "not-a-git-repository"
    hook = hooks / "post-commit"
    if hook.exists():
        return "preserved-existing-hook"
    hook.write_text("""#!/bin/sh
event_file=\"$(git rev-parse --show-toplevel)/.codex/project/pending-events.jsonl\"
mkdir -p \"$(dirname \"$event_file\")\"
printf '{\"event\":\"git-post-commit\",\"head\":\"%s\"}\n' \"$(git rev-parse HEAD)\" >> \"$event_file\"
""", encoding="utf-8")
    return "installed"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project-root", required=True, type=Path)
    parser.add_argument("--install-git-hook", action="store_true")
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Report lifecycle files, buckets, and optional hook that would be changed without writing them.",
    )
    args = parser.parse_args()
    root = args.project_root.resolve()
    if not root.is_dir():
        parser.error(f"project root does not exist: {root}")

    project_dir = root / ".codex" / "project"
    if args.dry_run:
        existing = [str(path.relative_to(root)) for path in project_dir.glob("*")] if project_dir.is_dir() else []
        print(json.dumps({
            "mode": "dry-run",
            "project_root": str(root),
            "project_dir": str(project_dir),
            "lifecycle_files": [str(project_dir / name) for name in (*TEMPLATES.keys(), "file-organization.json", "state.json")],
            "buckets": [str(root / bucket) for bucket in FILE_ORGANIZATION_POLICY["buckets"]],
            "install_git_hook_requested": args.install_git_hook,
            "existing_project_entries": existing,
            "files_written": False,
        }, indent=2))
        return 0

    # Validate all inputs that can make initialization ambiguous before creating files.
    agents_path = root / "AGENTS.md"
    agents_input = agents_path.read_bytes() if agents_path.exists() else b""
    agents_output = render_agents(agents_input)
    state_path = project_dir / "state.json"
    previous = json.loads(state_path.read_text(encoding="utf-8-sig")) if state_path.exists() else {}
    if not isinstance(previous, dict):
        raise ValueError("Expected a JSON object for project lifecycle state")
    head = git_head(root)
    project_dir.mkdir(parents=True, exist_ok=True)
    for name, content in TEMPLATES.items():
        write_if_missing(project_dir / name, content)
    policy_path = project_dir / "file-organization.json"
    if not policy_path.exists():
        policy_path.write_text(json.dumps(FILE_ORGANIZATION_POLICY, indent=2) + "\n", encoding="utf-8")
    for bucket in FILE_ORGANIZATION_POLICY["buckets"]:
        (root / bucket).mkdir(exist_ok=True)
    if agents_output != agents_input:
        agents_path.write_bytes(agents_output)

    now = datetime.now(timezone.utc).isoformat()
    state = {
        **previous,
        "schema_version": previous.get("schema_version", 1),
        "initialized_at": previous.get("initialized_at", now),
        "updated_at": now,
        "last_observed_head": head,
        "last_completed_iteration": previous.get("last_completed_iteration"),
        "pending_sync": True,
    }
    state_path.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
    hook_status = install_hook(root) if args.install_git_hook else "not-requested"
    print(json.dumps({"project_root": str(root), "project_dir": str(project_dir), "git_hook": hook_status}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
