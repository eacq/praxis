"""Validate offline review records against current local inputs, without executing subjects."""
from __future__ import annotations

import argparse
import ast
import hashlib
import json
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
REVIEW = HERE / "reviewed.json"
SCOPES = {"local", "adapter", "isolated", "sink", "configuration", "package", "fixture", "historical"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def strict_object(items):
    obj = {}
    for key, value in items:
        require(key not in obj, "Duplicate JSON property: " + key)
        obj[key] = value
    return obj


def load(path):
    return json.loads(path.read_text("utf-8-sig"), object_pairs_hook=strict_object)


def sha(path):
    actual = path.resolve(strict=True)
    require(actual.is_relative_to(ROOT) and actual == path and not path.is_symlink(), "Nonlocal input")
    return hashlib.sha256(actual.read_bytes()).hexdigest()


def digest(data):
    payload = json.dumps(data, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()
    return hashlib.sha256(payload).hexdigest()


def registrations(driver):
    """Read literal registrations only. This is deliberately not a dynamic test loader."""
    source = driver.read_text("utf-8-sig")
    if driver.suffix == ".py":
        for fn in ast.parse(source).body:
            if not isinstance(fn, ast.FunctionDef):
                continue
            for deco in fn.decorator_list:
                if isinstance(deco, ast.Call) and isinstance(deco.func, ast.Name) and deco.func.id == "case":
                    require(len(deco.args) in (2, 3) and not deco.keywords, "Expected a literal case")
                    target, summary, *scope = [ast.literal_eval(a) for a in deco.args]
                    yield target, fn.name, summary, scope[0] if scope else "local"
    elif driver.suffix == ".mjs":
        for path, name, summary in re.findall(r'^await check\("([^"]+)", "([^"]+)", "([^"]+)", async ', source, re.M):
            yield path, name, summary, "adapter"
    else:
        yield from re.findall(r"^Test-Unit '([^']+)' '([^']+)' '([^']+)' '([^']+)' \{", source, re.M)


def inventory():
    index = {}
    targets = set()
    drivers = sorted([*HERE.glob("test_*.py"), *HERE.glob("Test-*.ps1"), *HERE.glob("test_*.mjs")])
    for driver in drivers:
        suite = driver.stem[5:]
        require(suite and suite not in index, "Duplicate suite")
        group = {}
        for target, label, summary, scope in registrations(driver):
            require(isinstance(target, str) and Path(target).as_posix() == target and ".." not in Path(target).parts,
                    "Only canonical relative paths are supported")
            require(target.casefold() not in targets and target.startswith(("skills/", "agent/", "knowledge-vault/")),
                    "Unsupported or repeated subject: " + target)
            require(scope in SCOPES and (scope == "historical") == target.startswith("knowledge-vault/"),
                    "Review scope does not match the subject")
            require(label and summary and label not in group, "Empty or duplicated case")
            targets.add(target.casefold())
            group[label] = dict(target=target, summary=summary, scope=scope, case=label)
        require(group, "No recognized cases in " + driver.name)
        index[suite] = driver, group
    require(index, "No validators found")
    return index


def supporting_files(driver):
    """Include execution helpers, sibling callers and the specific archived evidence used."""
    files = {driver, HERE / "probe.py", Path(__file__).resolve(), ROOT / "scripts/Resolve-CodexRunRoot.ps1"}
    files.add(HERE / ("run_checks.py" if driver.suffix == ".py" else "native_checks.py"))
    if driver.suffix == ".ps1":
        files.update([HERE / "UnitProbe.ps1", ROOT / "scripts/Initialize-CodexUtf8Boundary.ps1",
                      ROOT / "scripts/Test-RepositoryTextEncoding.ps1"])
    suite = driver.stem[5:]
    by_suite = {
        "browser": ["skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/lib/pdf-utils.mjs"],
        "literature": ["skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/src/config.py"],
        "local": ["skills/codex-self-evolution/subskills/imported-codex-home/codex-autoresearch/upstream/scripts/autoresearch_core.py",
                  "skills/codex-credential-management/subskills/provider-transport-proxy/scripts/deepseek_schema_proxy.py",
                  "skills/codex-experience-capture/scripts/test_evaluate_lesson.py"],
        "Records": ["skills/codex-error-feedback/scripts/" + name + ".ps1"
                    for name in ("New-ErrorFeedbackReport", "Invoke-WorkflowErrorReview", "ErrorFeedbackClassification")],
        "GitPaths": ["scripts/Get-CodexGitChangedPaths.ps1", "scripts/Resolve-CodexRunRoot.ps1"],
        "Layout": ["skills/codex-file-organization/scripts/Invoke-FileOrganizationIteration.ps1"],
        "Runtime": ["config/agent-transport-recovery-policy.json"],
        "Tasks": ["skills/codex-self-evolution/subskills/resource-economy/" + name + ".ps1"
                  for name in ("Invoke-ComprehensiveResourceLedger", "Get-TaskResourceUsageHint")],
        "slides": ["docs/assets/codebase-memory-mcp-labeled.png"],
        "Media": ["docs/assets/codebase-memory-mcp-labeled.png"],
    }
    files.update(ROOT / rel for rel in by_suite.get(suite, []))
    for target, _, _, _ in registrations(driver):
        # Tests in a suite may import one another's subjects. Pin the whole group before
        # and after execution, including helpers that have their own behavioral case.
        file = ROOT / target
        files.add(file)
        if file.name == "math_utils.py":
            files.add(file.parents[1] / "scripts/score.py")
        if file.name == "drawio2pptx.py":
            files.add(file.with_name("repair_png.py"))
        if file.name == "__init__.py" and file.parent.name == "tests":
            files.add(file.with_name("test_mcp_tools.py"))
    if suite == "history":
        files.add(ROOT / "skills/codex-knowledge-system/scripts/build_knowledge.py")
        files.add(ROOT / "config/owner-self-iteration-policy.json")
    return {path.relative_to(ROOT).as_posix(): sha(path) for path in sorted(files)}


def owner(target):
    if target.startswith("skills/"):
        return target.split("/")[1]
    if target.startswith("knowledge-vault/"):
        return None  # An archived work does not acquire an implementation owner.
    if target == "agent/80-maintenance/Resolve-AgentFilesystemPath.ps1":
        return "codex-file-organization"
    require(target.startswith("agent/40-runtime/"), "Undeclared runtime owner")
    return "codex-self-evolution"


def row_data(raw, spec):
    require(raw.get("status") == "passed", "No passing result")
    require(all(raw.get(k) == value for k, value in spec.items()), "Record differs from the literal registration")
    checks = raw.get("checks")
    require(isinstance(checks, list) and all(isinstance(x, str) and x.strip() for x in checks)
            and len(set(x.strip() for x in checks)) >= 2, "Need two distinct observations")
    require(raw.get("sha256") == sha(ROOT / spec["target"]), "Source bytes changed")
    return dict(**spec, owner=owner(spec["target"]), status="passed", sha256=raw["sha256"], checks=checks)


def prepare(folder):
    """Create a candidate only. A review is required before replacing the maintained file."""
    result = {"schema_version": 1, "suites": {}}
    for name, (driver, expected) in inventory().items():
        receipt = load(folder / (name + ".json"))
        files = supporting_files(driver)
        require(receipt.get("suite") == name and receipt.get("validator") == sha(driver)
                and receipt.get("inputs") == files, "Stale test suite: " + name)
        cases = {}
        for entry in receipt["rows"]:
            label = entry["case"]
            require(label in expected and label not in cases, "Unexpected or repeated case")
            data = row_data(entry, expected[label])
            cases[label] = dict(data, binding=digest(data))
        require(cases.keys() == expected.keys(), "Partial suite: " + name)
        result["suites"][name] = dict(inputs=files, cases=cases)
    return result


def audit(records):
    declared = inventory()
    accepted = []
    rejected = []
    require(records.keys() == {"schema_version", "suites"} and type(records["schema_version"]) is int
            and records["schema_version"] == 1, "Invalid review schema")
    require(records["suites"].keys() == declared.keys(), "Incomplete or unknown suites")
    for name, (driver, expected) in declared.items():
        stored = records["suites"][name]
        try:
            require(stored.keys() == {"cases","inputs"} and stored["cases"].keys() == expected.keys(),
                    "Missing or unknown cases")
            require(stored["inputs"] == supporting_files(driver), "Changed supporting file or validator")
        except (KeyError, ValueError, OSError, TypeError, AttributeError) as exc:
            rejected.append({"suite": name, "reason": str(exc)})
            continue
        for label, spec in expected.items():
            try:
                row = stored["cases"][label]
                data = row_data(row, spec)
                require(row == dict(data, binding=digest(data)), "Owner, observations or proof changed")
                accepted.append(dict(target=spec["target"], owner=data["owner"], scope=spec["scope"],
                                     case=label, binding=row["binding"], validator=driver.relative_to(ROOT).as_posix()))
            except (KeyError, ValueError, OSError, TypeError, AttributeError) as exc:
                rejected.append({"suite": name, "case": label, "reason": str(exc)})
    return dict(status="stale" if rejected else "passed", count=len(accepted), invalid=rejected, valid=accepted)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    choice = parser.add_mutually_exclusive_group()
    choice.add_argument("--current", action="store_true", help="Emit only valid proofs plus invalidation reasons")
    choice.add_argument("--prepare", type=Path, help="Read a complete test run under artifacts and write a candidate there")
    options = parser.parse_args()
    try:
        if options.prepare:
            folder = options.prepare.resolve(strict=True)
            require(folder.is_relative_to(ROOT / "artifacts"), "Use an isolated project artifacts directory")
            records = prepare(folder)
            result = audit(records)
            require(not result["invalid"], "Candidate changed before verification")
            # One case per line makes a changed input or observation easy to inspect.
            lines = ['{"schema_version":1,"suites":{']
            for suite, stored in sorted(records["suites"].items()):
                inputs = json.dumps(stored["inputs"], ensure_ascii=False, sort_keys=True, indent=2)
                lines.append(json.dumps(suite) + ':{"inputs":' + inputs + ',"cases":{')
                cases = [json.dumps(label) + ":" + json.dumps(row, ensure_ascii=False, separators=(",", ":"))
                         for label, row in sorted(stored["cases"].items())]
                lines.append(",\n".join(cases))
                lines.append("}},")
            lines[-1] = "}}"
            lines.append("}}")
            draft = folder / "review-candidate.json"
            with draft.open("x", encoding="utf-8", newline="\n") as stream:
                stream.write("\n".join(lines) + "\n")
            require(load(draft) == records, "Candidate readback failed")
            print(json.dumps({"status":"candidate","cases":result["count"],"sha256":sha(draft)}))
            return 0
        result = audit(load(REVIEW))
    except (OSError, SyntaxError, KeyError, ValueError, TypeError, AttributeError) as exc:
        result = dict(status="invalid", count=0, invalid=[{"reason": str(exc)}], valid=[])
    if not options.current:
        result.pop("valid")
    print(json.dumps(result, ensure_ascii=True, separators=(",", ":")))
    return 0 if options.current or result["status"] == "passed" else 1


if __name__ == "__main__":
    sys.exit(main())
