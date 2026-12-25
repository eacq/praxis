#!/usr/bin/env python3
"""Batch validate repository skills against the shared skill contract.

The structural rules mirror the agentskills.io specification (name grammar,
description limits, allowed frontmatter keys, relative layout). Repository
owners additionally carry a machine-readable metadata block and tighter body
budgets so that context load stays predictable.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

import yaml


MAX_SKILL_NAME_LENGTH = 64
ALLOWED_PROPERTIES = {"name", "description", "license", "allowed-tools", "metadata"}
MAX_DESCRIPTION_CHARS = 1024
MAX_OWNER_DESCRIPTION_CHARS = 240
MAX_OWNER_BODY_LINES = 180
REQUIRED_METADATA_KEYS = {
    "owner",
    "capability_kind",
    "invocation_class",
    "version",
    "entry",
    "verification",
}
ALLOWED_CAPABILITY_KINDS = {"owner-skill", "skill-invocation-governance"}
EXPECTED_INVOCATION_CLASS = "model-invoked"
EXPECTED_VERIFICATION = "scripts/validate.ps1"


def _frontmatter_details(content: str) -> tuple[dict, str, list[str]] | tuple[None, str, list[str]]:
    if not content.startswith("---"):
        return None, "No YAML frontmatter found", []
    match = re.match(r"^---\n(.*?)\n---", content, re.DOTALL)
    if not match:
        return None, "Invalid frontmatter format", []
    try:
        frontmatter = yaml.safe_load(match.group(1))
    except yaml.YAMLError as exc:
        return None, f"Invalid YAML in frontmatter: {exc}", []
    if not isinstance(frontmatter, dict):
        return None, "Frontmatter must be a YAML dictionary", []
    body = content[match.end():]
    body_lines = [line for line in body.splitlines() if line.strip()]
    return frontmatter, match.group(1), body_lines


def validate_skill(skill_path: Path) -> tuple[bool, str]:
    skill_md = skill_path / "SKILL.md"
    if not skill_md.exists():
        return False, "SKILL.md not found"

    content = skill_md.read_text(encoding="utf-8")
    parsed = _frontmatter_details(content)
    if parsed[0] is None:
        return False, parsed[1]
    frontmatter, raw_frontmatter, body_lines = parsed

    unexpected_keys = set(frontmatter.keys()) - ALLOWED_PROPERTIES
    if unexpected_keys:
        allowed = ", ".join(sorted(ALLOWED_PROPERTIES))
        unexpected = ", ".join(sorted(map(str, unexpected_keys)))
        return (
            False,
            f"Unexpected key(s) in SKILL.md frontmatter: {unexpected}. Allowed properties are: {allowed}",
        )

    if "name" not in frontmatter:
        return False, "Missing 'name' in frontmatter"
    if "description" not in frontmatter:
        return False, "Missing 'description' in frontmatter"

    name = frontmatter.get("name", "")
    if not isinstance(name, str):
        return False, f"Name must be a string, got {type(name).__name__}"
    name = name.strip()
    if not name:
        return False, "Name must not be empty"
    if not re.match(r"^[a-z0-9-]+$", name):
        return False, f"Name '{name}' should be hyphen-case (lowercase letters, digits, and hyphens only)"
    if name.startswith("-") or name.endswith("-") or "--" in name:
        return False, f"Name '{name}' cannot start/end with hyphen or contain consecutive hyphens"
    if len(name) > MAX_SKILL_NAME_LENGTH:
        return False, f"Name is too long ({len(name)} characters). Maximum is {MAX_SKILL_NAME_LENGTH} characters."
    if name != skill_path.name:
        return False, f"Name '{name}' must match the parent directory name '{skill_path.name}'"

    description = frontmatter.get("description", "")
    if not isinstance(description, str):
        return False, f"Description must be a string, got {type(description).__name__}"
    description = description.strip()
    if not description:
        return False, "Description must not be empty"
    if "<" in description or ">" in description:
        return False, "Description cannot contain angle brackets (< or >)"
    if re.search(r"^description:.*\n[ \t]+\S", raw_frontmatter, re.MULTILINE):
        return False, "Description must stay on a single line"
    if len(description) > MAX_DESCRIPTION_CHARS:
        return False, f"Description is too long ({len(description)} characters). Maximum is {MAX_DESCRIPTION_CHARS} characters."
    if len(description) > MAX_OWNER_DESCRIPTION_CHARS:
        return False, (
            f"Description is too long for an owner skill ({len(description)} characters). "
            f"Maximum is {MAX_OWNER_DESCRIPTION_CHARS} characters."
        )
    if "Use when" not in description:
        return False, "Owner description must state the trigger branches after 'Use when'"

    license_value = frontmatter.get("license")
    if license_value is not None and not isinstance(license_value, str):
        return False, f"License must be a string, got {type(license_value).__name__}"

    metadata = frontmatter.get("metadata")
    if not isinstance(metadata, dict):
        return False, "Owner skill must declare a metadata dictionary"
    missing_keys = REQUIRED_METADATA_KEYS - set(metadata.keys())
    if missing_keys:
        return False, f"Missing metadata key(s): {', '.join(sorted(missing_keys))}"
    unexpected_metadata = set(metadata.keys()) - REQUIRED_METADATA_KEYS
    if unexpected_metadata:
        return False, f"Unexpected metadata key(s): {', '.join(sorted(unexpected_metadata))}"
    for key, value in metadata.items():
        if not isinstance(value, str):
            return False, f"Metadata '{key}' must be a quoted string, got {type(value).__name__}"
    if metadata["owner"] != name:
        return False, f"Metadata owner '{metadata['owner']}' must equal the skill name '{name}'"
    if metadata["entry"] != f"skills/{name}/SKILL.md":
        return False, f"Metadata entry must be 'skills/{name}/SKILL.md'"
    if metadata["verification"] != EXPECTED_VERIFICATION:
        return False, f"Metadata verification must be '{EXPECTED_VERIFICATION}'"
    if metadata["invocation_class"] != EXPECTED_INVOCATION_CLASS:
        return False, f"Metadata invocation_class must be '{EXPECTED_INVOCATION_CLASS}'"
    if metadata["capability_kind"] not in ALLOWED_CAPABILITY_KINDS:
        return False, (
            "Metadata capability_kind must be one of "
            + ", ".join(sorted(ALLOWED_CAPABILITY_KINDS))
        )
    if len(body_lines) > MAX_OWNER_BODY_LINES:
        return False, (
            f"Owner body has {len(body_lines)} non-blank lines; maximum is {MAX_OWNER_BODY_LINES}. "
            "Move detail into references/."
        )

    return True, "Skill is valid!"


def imported_owner_errors(skill_path: Path):
    """Check declared wrapper owners without entering upstream packages."""
    packages = skill_path / "subskills" / "imported-codex-home"
    for wrapper in sorted(packages.glob("*/SKILL.md")):
        text = wrapper.read_text(encoding="utf-8-sig")
        owners = re.findall(r"^\*\*Owner:\*\*[ \t]*([^\r\n]*)", text, re.MULTILINE)
        if len(owners) != 1 or owners[0].strip() not in (skill_path.name, f"`{skill_path.name}`"):
            yield f"{wrapper}: expected a single literal Owner matching {skill_path.name}"


def nested_skill_errors(owner: Path, names: dict[str, Path]):
    """Check discoverable children without applying owner-only layout and body limits."""
    for path in sorted((owner / "subskills").rglob("SKILL.md")):
        data, error, _ = _frontmatter_details(path.read_text(encoding="utf-8-sig"))
        if data is None:
            yield f"{path}: {error}"
            continue
        unexpected = set(data) - ALLOWED_PROPERTIES
        if unexpected:
            yield f"{path}: unsupported fields {sorted(map(str, unexpected))}"
        name = data.get("name")
        if (not isinstance(name, str) or len(name) > MAX_SKILL_NAME_LENGTH
                or not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name)):
            yield f"{path}: invalid child name"
        elif name in names:
            yield f"{path}: duplicate skill name also declared in {names[name]}"
        else:
            names[name] = path
        description = data.get("description")
        if (not isinstance(description, str) or not description.strip()
                or len(description) > MAX_DESCRIPTION_CHARS or re.search("[<>]", description)):
            yield f"{path}: invalid child description"


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("Usage: python validate_skills.py <skills_directory>", file=sys.stderr)
        return 2

    skills_root = Path(argv[1])
    failed: list[str] = []
    skill_paths = (
        path
        for path in skills_root.iterdir()
        if path.is_dir() and (path / "SKILL.md").exists()
    )
    owners = sorted(skill_paths, key=lambda path: path.name)
    if not owners:
        print("No owner SKILL.md found", file=sys.stderr)
        return 1
    names = {path.name: path / "SKILL.md" for path in owners}
    for skill_path in owners:
        valid, message = validate_skill(skill_path)
        print(f"{skill_path.name}: {message}")
        errors = list(imported_owner_errors(skill_path))
        errors.extend(nested_skill_errors(skill_path, names))
        for error in errors:
            print(error, file=sys.stderr)
        if not valid or errors:
            failed.append(skill_path.name)

    if failed:
        print(f"Skill validation failed: {', '.join(failed)}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
