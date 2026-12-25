"""Project redacted task receipts into acceptance fields. No writes or execution."""
import argparse
import hashlib
import json
import re
from pathlib import Path


def unique_object(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError("duplicate JSON field")
    return result


def identifier(value):
    if not isinstance(value, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]{0,127}", value):
        raise ValueError("expected an opaque identifier")
    return value


def positive(value):
    if type(value) is not int or not 1 <= value < 2**31:
        raise ValueError("expected a positive version or sequence")
    return value


def objects(value):
    if not isinstance(value, list) or any(not isinstance(v, dict) for v in value):
        raise ValueError("expected a list of objects")
    return value


def proof(evidence, root, digests, *, _watch=None):
    result = _read_proof(evidence, root, digests)
    if _watch is not None and evidence:
        _watch.append((evidence, result))
    return result


def check_versions(root, watch):
    """Check the bytes consumed in this run before handing aggregates to another writer."""
    fresh = {}
    if any(_read_proof(ref, root, fresh) != seen for ref, seen in watch):
        raise ValueError("proof changed during review")


def _read_proof(evidence, root, digests):
    """Keep private paths local. A locator or success flag alone proves nothing."""
    if not evidence:
        return {"verification": "missing"}
    eid = identifier(evidence["id"])
    digest = evidence.get("sha256")
    path = evidence.get("path")
    if not (isinstance(digest, str) and re.fullmatch("[a-f0-9]{64}", digest)
            and isinstance(path, str) and path.strip()):
        return {"verification": "incomplete", "evidence_id": eid}
    info = {"evidence_id": eid, "sha256": digest}
    relative = Path(path)
    if relative.anchor or ".." in relative.parts or ":" in path or path.startswith(("\\", "/")):
        raise ValueError("evidence must stay inside the specified directory")
    try:
        source = (root / relative).resolve(strict=True)
        if not source.is_relative_to(root):
            raise ValueError("evidence escapes the specified directory")
        if not source.is_file():
            return dict(info, verification="missing")
        if source not in digests:
            sha = hashlib.sha256()
            with source.open("rb") as stream:
                for block in iter(lambda: stream.read(1024 * 1024), b""):
                    sha.update(block)
            digests[source] = sha.hexdigest()
        return dict(info, verification="matched" if digests[source] == digest else "changed")
    except (OSError, RuntimeError):
        return dict(info, verification="unavailable")


def requirements(rows):
    expected = {}
    for criterion in objects(rows):
        key = identifier(criterion["id"])
        required = criterion.get("required", True)
        if type(required) is not bool or key in expected:
            raise ValueError("duplicate criterion or invalid required flag")
        expected[key] = dict(id=key, environment=identifier(criterion["environment"]), required=required)
    if not any(c["required"] for c in expected.values()):
        raise ValueError("at least one required criterion is needed")
    return expected


def evaluate(attempt, expected, root, digests, *, _watch=None):
    checks = {}
    for row in objects(attempt["checks"]):
        key = identifier(row["criterion_id"])
        if key not in expected or key in checks:
            raise ValueError("unknown or duplicate criterion")
        status = row["status"]
        if status not in ("passed", "failed", "partial", "unverified"):
            raise ValueError("unknown status")
        scope = identifier(row["environment"])
        ref = proof(row.get("evidence"), root, digests, _watch=_watch)
        if scope != expected[key]["environment"] or ref["verification"] != "matched":
            status = "unverified"
        checks[key] = dict(criterion_id=key, status=status, reported_status=row["status"],
                           environment=scope, **ref)
    return dict(attempt_id=identifier(attempt["attempt_id"]), sequence=positive(attempt["sequence"]),
                deliverable_version=identifier(attempt["deliverable_version"]),
                tool_version=identifier(attempt["tool_version"]) if "tool_version" in attempt else None,
                checks=sorted(checks.values(), key=lambda c: c["criterion_id"]))


def project_revision(key, expected, attempts):
    project, work, version = key
    history = sorted(attempts.values(), key=lambda a: a["sequence"])
    if len({a["sequence"] for a in history}) != len(history):
        raise ValueError("ambiguous attempt order")
    delivery = history[-1]["deliverable_version"] if history else None
    # Only the last attempt can establish acceptance. A retry can reference earlier
    # unchanged proofs explicitly, but cannot inherit a different tool or build.
    latest = {}
    if history:
        last = history[-1]
        for check in last["checks"]:
            latest[check["criterion_id"]] = dict(check, attempt_id=last["attempt_id"])
    items = []
    for cid, rule in expected.items():
        result = latest.get(cid, dict(status="unverified", verification="missing"))
        items.append(dict(rule, expected_environment=rule["environment"], **result))
    required = [item["status"] for item in items if item["required"]]
    completed = required.count("passed")
    if "failed" in required:
        status = "failed"
    elif completed == len(required):
        status = "passed"
    elif completed or "partial" in required:
        status = "partial"
    else:
        status = "unverified"
    acceptance = dict(status=status, total=len(required), completed=completed,
                      pending=len(required) - completed, items=items)
    scope = json.dumps(expected, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return dict(project_id=project, work_item_id=work, requirement_version=version,
                scope_sha256=hashlib.sha256(scope).hexdigest(),
                deliverable_version=delivery, acceptance=acceptance, attempts=history,
                retries=max(0, len(history) - 1))


def project(data, root, *, _watch=None):
    """Group across sessions by project, work item and requirement version only."""
    root = Path(root).resolve(strict=True)
    if not root.is_dir() or data["schema_version"] != 1 or type(data["schema_version"]) is not int:
        raise ValueError("invalid evidence directory or receipt version")
    revisions, current, digests = {}, {}, {}
    for record in objects(data["work_items"]):
        task = identifier(record["project_id"]), identifier(record["work_item_id"])
        version = positive(record["requirement_version"])
        current[task] = max(current.get(task, 0), version)
        expected = requirements(record["criteria"])
        rules, attempts = revisions.setdefault((*task, version), (expected, {}))
        if rules != expected:
            raise ValueError("change requirement_version when criteria or environment change")
        for attempt in objects(record["attempts"]):
            result = evaluate(attempt, rules, root, digests, _watch=_watch)
            if attempts.setdefault(result["attempt_id"], result) != result:
                raise ValueError("conflicting copies of one attempt")
    items = [dict(project_revision(k, *v), current=current[k[:2]] == k[2])
             for k, v in sorted(revisions.items())]
    return dict(schema_version=1, work_item_count=len(current), revision_count=len(items),
                attempt_count=sum(len(i["attempts"]) for i in items), work_items=items)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("receipts", type=Path)
    parser.add_argument("--root", type=Path, help="Evidence directory, defaults to the receipt directory")
    args = parser.parse_args()
    try:
        data = json.loads(args.receipts.read_text(encoding="utf-8-sig"), object_pairs_hook=unique_object)
        report = project(data, args.root or args.receipts.parent)
    except (ValueError, KeyError, TypeError, AttributeError, OSError, RuntimeError):
        parser.error("invalid task receipts or inaccessible evidence directory")
    print(json.dumps(report, allow_nan=False))


if __name__ == "__main__":
    main()
