"""Reconcile reviewed sources, uses and skill routes without running their code.

The existing topology/terminal reviews remain authoritative. This is a derived
decision index for full iterations, and a read-only impact query for one edit.
"""
from __future__ import annotations

import argparse
import ast
from collections import Counter, defaultdict
import json
import os
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path[:0] = [str(ROOT / "skills" / name / "scripts")
                for name in ("codex-error-feedback", "codex-skill-packaging", "codex-knowledge-system")]
sys.path.insert(0, str(ROOT / "scripts"))
import inspect_python_sources
import feedback_history as history
import skill_discovery as discovery
import build_knowledge

PROJECT = Path(".codex/project")
STORE = PROJECT / "iteration-alignment"
POLICY = "config/owner-self-iteration-policy.json"
ROOT_GATE = "scripts/validate.ps1"


def require(ok, detail):
    if not ok:
        raise ValueError(detail)


def path_key(name):
    name = name.replace("\\", "/")
    require(name and not name.startswith("/") and ":" not in name
            and all(p not in {"", ".", ".."} for p in name.split("/")), f"invalid relative path: {name}")
    return name


def read(root, name):
    return history.local(root, Path(path_key(name))).read_bytes()


def group(rows):
    """Preserve multiple distinct roles for one path. Do not coalesce separate files by hash."""
    grouped, spelling = {}, {}
    for row in rows:
        role, path = row["unit_type"], path_key(row["path"])
        require(role in {"functional", "knowledge-information", "registered-information"}, "unknown role")
        require(spelling.setdefault(path.casefold(), path) == path, "ambiguous path casing")
        record = grouped.setdefault(path, dict(sha256=row["content_hash"], roles={}))
        require(record["sha256"] == row["content_hash"] and role not in record["roles"],
                f"duplicate or conflicting role: {role} {path}")
        record["roles"][role] = row
    return grouped


def links(value):
    return sorted({path_key(item["path"]) for item in
                   (value if isinstance(value, list) else [value] if value else [])})


def information_links(grouped):
    direct, reverse = defaultdict(set), defaultdict(set)
    for path, item in grouped.items():
        for role, row in item["roles"].items():
            if role == "functional":
                for key in links(row.get("related_information_units")):
                    require(key in grouped and set(grouped[key]["roles"]) - {"functional"},
                            f"missing information link: {path} -> {key}")
                    direct[path].add(key)
            else:
                for key in links(row.get("related_functional_units")):
                    require(key in grouped and "functional" in grouped[key]["roles"],
                            f"missing implementation: {path} -> {key}")
                    reverse[key].add(path)
    return direct, reverse


def repeated_rules(sources):
    """A shared paragraph is a review finding. Never rewrite a note on similarity alone."""
    groups = defaultdict(set)
    for path, text in sources.items():
        if text.startswith("---\n"):
            text = text.split("\n---\n", 1)[-1]
        if re.search(r"^#{2,4} Three-party contract\s*$", text, flags=re.M | re.I):
            groups["roles-and-authority"].update((path, "skills/codex-self-evolution/subskills/collaborative-operating-model/SKILL.md"))
        text = re.sub(r"(?ms)^~~~.*?^~~~[ \t]*$|^\x60\x60\x60.*?^\x60\x60\x60[ \t]*$", "", text)
        for para in re.split(r"\n\s*\n", text):
            normalized = " ".join(para.casefold().split())
            if len(normalized) >= 190 and not normalized.startswith("#"):
                groups[history.digest(normalized.encode())].add(path)
    return [dict(paths=sorted(files), rule=key) for key, files in sorted(groups.items()) if len(files) > 1]


def relative_references(root, name, source):
    """Check local owner links, including headings. Never follow an external URL or a junction."""
    refs = set()
    for target in re.findall(r"(?<!!)\[[^\]\n]*\]\(([^)\n]+)\)", source(name)):
        if re.match(r"^[a-z]+:", target, re.I):
            continue
        ref, _, anchor = target.partition("#")
        # Normalize relative '..' components lexically before reading inside the root.
        dest = Path(os.path.normpath((root / name).parent / ref)) if ref else root / name
        require(dest.is_relative_to(root), "out-of-root reference in " + name)
        path = dest.relative_to(root).as_posix()
        entry = history.local(root, Path(path))
        if ref.endswith("/") and not anchor:
            require(entry.is_dir(), f"missing directory: {name} -> {ref}")
            continue
        require(entry.is_file(), f"missing reference: {name} -> {ref}")
        if anchor:
            headings = re.findall(r"^#{1,6} +(.+)$", source(path), flags=re.M)
            require(anchor in {re.sub(r"[^\w\s-]", "", h.lower()).replace(" ", "-") for h in headings},
                    f"missing heading: {name} -> {target}")
        refs.add(path)
    return refs


def uses(caller, text, target):
    """Check supported static import/call forms. Do not treat a filename in prose as a call."""
    if caller.endswith(".py"):
        return target.endswith(".py") and Path(target).stem in inspect_python_sources.used_modules(ast.parse(text))
    if not caller.endswith(".ps1"):
        return False
    code = re.sub(r"(?s)<#.*?#>", "", text).replace("\\", "/")
    lines = [line.strip() for line in code.splitlines() if line.strip() and not line.lstrip().startswith("#")]
    file = re.escape(Path(target).name)
    # The reviewed paths use direct Join-Path calls, variables or argument splatting.
    cmd = r"(?:^|[=(;{]\s*)[.&]\s+"
    for line in lines:
        if not re.search(r"(?:/|['\x22 ])" + file + r"['\x22]", line, re.I):
            continue
        if re.search(cmd + r"(?:\(\s*Join-Path\b|\$python\b)", line, re.I):
            return True
        variable = re.match(r"\$(\w+)\s*=\s*(?:Join-Path\b|@\()", line, re.I)
        if variable:
            arg = r"[$@]" + variable[1] + r"(?:\s|$)"
            runner = r"(?:\$python\s+(?:[-\w]+\s+)*|(?:powershell|pwsh)(?:\.exe)?\s+(?:[-\w]+\s+)*-File\s+)?"
            if any(re.search(cmd + runner + arg, s, re.I) for s in lines):
                return True
    return False


def check_handoffs(rules, source):
    cases = {}
    validation = source(ROOT_GATE).replace("\\", "/")
    for name, case in rules["handoffs"].items():
        src, use, test = (path_key(case[k]) for k in ("producer", "consumer", "validator"))
        require(len({src, use, test}) == 3 and case["trigger"] and case["acceptance"], "invalid handoff: " + name)
        owner = src.split("/")[1]
        require(src.startswith("skills/") and source(src).strip() and source(test).strip(),
                "missing producer or validator: " + name)
        require(uses(use, source(use), src), "consumer no longer uses " + src)
        require(any(uses(test, source(test), p) for p in (src, use)), "unbound test: " + name)
        require(any(line.strip().startswith("& ") and test in line.split("#", 1)[0] for line in validation.splitlines()),
                "missing validation call: " + test)
        cases[name] = dict(**case, owner=owner, state="linked", executes=False)
    require(cases, "empty handoff review")
    return cases


def check_routes(rules, owners, paths):
    routing = {}
    for reviewer, sources in rules["registered_review_routes"].items():
        require(reviewer in owners, f"unknown reviewer: {reviewer}")
        for path in sources:
            require(path not in routing and path in paths and "registered-information" in paths[path]["roles"],
                    "invalid review assignment: " + path)
            routing[path] = reviewer
    reference_only = {}
    for scope, ids in rules["reference_only"].items():
        require(scope in ("project-scope", "historical-learning"), "unknown reference scope")
        for key in ids:
            require(key not in reference_only, f"duplicate scope: {key}")
            reference_only[key] = scope
    return routing, reference_only


def impact(records, changed, cases):
    """Follow callers downstream. Shared documentation and tests are terminal references."""
    callers, links = defaultdict(set), defaultdict(set)
    for path, item in records.items():
        for dependency in item["dependencies"]:
            links[dependency].add(path)
        for dependency in item.get("runtime_dependencies", ()):
            callers[dependency].add(path)
    for case in cases.values():
        callers[case["producer"]].add(case["consumer"])
        links[case["validator"]].update((case["producer"], case["consumer"]))
    # Editing a shared rule or test directly can affect its consumers. Merely
    # encountering one while checking a script does not change that shared rule.
    active = set(changed)
    for key in changed:
        if Path(key).suffix not in {".py", ".ps1", ".js", ".ts", ".mjs"} or Path(key).name.startswith(("Test-", "test_")):
            active.update(links[key])
    pending = list(active)
    while pending:
        name = pending.pop()
        for caller in callers[name] - active:
            active.add(caller)
            pending.append(caller)
    references = set()
    for name in active:
        references.update(links[name])
    for case in cases.values():
        if case["consumer"] in active:
            references.add(case["producer"])
    return sorted(active), sorted(references - active)


def validation_gap(path, proof, cases, source):
    """Classify missing targeted evidence for a new or changed local script."""
    name = Path(path).name
    if name.startswith(("test_", "Test-")) or ".test." in name:
        validation = source(ROOT_GATE).replace("\\", "/")
        return not (path in validation or ("'" + Path(name).stem + "'") in validation or
                    proof["direct_validator_paths"] or proof.get("local_verification"))
    if proof["direct_validator_paths"] or proof.get("local_verification"):
        return False
    if any(path in (case["producer"], case["consumer"]) for case in cases.values()):
        return False
    if name.startswith("Invoke-") and name.endswith("Review.ps1"):
        validator = Path(path).with_name("Test-" + name[7:])
        if "'" + validator.stem + "'" in source(ROOT_GATE):
            # A projection validator reads the exact output of its paired producer.
            output = re.sub(r"(?<=[a-z0-9])([A-Z])", r"-\1", name[7:-4]).lower() + ".json"
            if output in source(path) and output in source(validator.as_posix()):
                return False
    return True


def governed_files(root, policy):
    """Use the admission gate's inventory policy for supporting files outside the topology."""
    inputs = {path_key(p) for p in policy["exact_paths"] if (root / path_key(p)).is_file()}
    excluded = [re.compile(pattern, re.I) for pattern in policy["excluded_path_patterns"]]
    for rule in policy["recursive_roots"]:
        directory = history.local(root, Path(path_key(rule["path"])))
        extensions = tuple(ext.casefold() for ext in rule["extensions"])
        for file in directory.rglob("*"):
            path = file.relative_to(root).as_posix()
            if file.name.casefold().endswith(extensions) and not any(x.search(path) for x in excluded):
                if file.is_file():
                    inputs.add(path)
    return inputs


def control_links(path, source, tests):
    """Keep executable references and source checks separate. Neither is a passing result."""
    bindings = {}
    name = Path(path).stem
    for test in tests:
        if path == test or name not in source(test):
            continue
        if uses(test, source(test), path):
            bindings[test] = "call"
        elif test.endswith(".ps1") and Path(path).name.startswith("Test-"):
            # Some release-only gates must be inspected without exercising a real publication.
            expr = r"(?im)^\s*\$(\w+)\s*=\s*Get-Content\b[^\n#]*['\x22]" + re.escape(path) + r"['\x22]"
            text = source(test).replace("\\", "/")
            match = re.search(expr, text)
            if match and re.search(r"(?im)^\s*if\s*\(\$" + match[1] + r"\s+-\w*match\b", text):
                bindings[test] = "source-check"
    return bindings


def supporting_files(root, groups, source, normalized, previous, findings):
    config = history.parse(source("config/agent-terminology-normalization-policy.json").encode())
    paths = governed_files(root, config["admission_gate"]["governed_surfaces"]) - set(groups)
    controls = {}
    tests = sorted(p for p in paths | set(groups) if "/upstream/" not in p and
                   (p == ROOT_GATE or (Path(p).name.startswith(("Test-", "test_"))
                                        and Path(p).suffix in (".ps1", ".py"))))
    for path in sorted(paths):
        source(path)
        area = path.split("/", 1)[0]
        result = dict(area=area, action="retain-under-admission")
        if area == "skills":
            result["owner"] = path.split("/")[1]
        if Path(path).suffix in (".ps1", ".py", ".js", ".mjs", ".ts"):
            bindings = control_links(path, source, tests)
            result.update(validators=bindings, action="recheck" if bindings else "review-before-reuse")
            if not bindings and normalized[path] != previous.get(path):
                findings.append(dict(path=path, issue="changed-control-without-validator",
                                     action="add a targeted test or a source check for a gated validator"))
        controls[path] = result
    return controls


def inspect(root):
    topology, deep, terminal = [history.parse(read(root, (PROJECT / filename).as_posix())) for filename in (
        "unit-topology-review.json", "functional-unit-deep-evidence-review.json",
        "information-functional-unit-terminal-disposition-review.json")]
    snapshot = topology["snapshot"]
    require(deep["snapshot"] == snapshot == terminal["snapshot"] and deep["include_aligned"],
            "refresh the complete topology, deep and terminal reviews together")
    rows = topology["architecture_fit_review"]["rows"]
    groups = group(rows)
    require(len(rows) == snapshot["unit_count"] == len(terminal["rows"]), "incomplete role inventory")
    evidence = {path_key(row["path"]): row for row in deep["rows"]}
    final = {(path_key(row["path"]), row["unit_type"]): row for row in terminal["rows"]}
    require(len(final) == len(rows) and len(evidence) == len(deep["rows"]) ==
            sum("functional" in x["roles"] for x in groups.values()), "duplicate or missing reviewed units")
    direct, reverse = information_links(groups)
    texts, versions, normalized_hashes = {}, {}, {}

    def source(name):
        if name not in texts:
            data = read(root, name)
            versions[name] = history.digest(data)
            normalized_hashes[name] = history.digest(data.replace(b"\r\n", b"\n").replace(b"\r", b"\n"))
            texts[name] = data.decode("utf-8-sig").replace("\r\n", "\n")
        return texts[name]

    baseline_path = PROJECT / "terminology-normalization/admission-baseline.json"
    baseline = history.parse(read(root, baseline_path.as_posix()))
    previous = {path_key(row["path"]): row["content_sha256"] for row in baseline["entries"]}
    rules = history.parse(read(root, POLICY))
    source(POLICY)
    skill_rows = discovery.catalog(root)
    require(not discovery.differences(root, skill_rows), "native invocation drift: run skill_discovery.py")
    skills = {row["path"]: row for row in skill_rows.values()}
    owners = {row["name"] for row in skills.values() if row["role"] == "owner"}
    require(set(skills) == {p for p in groups if p.endswith("/SKILL.md")}, "skill and topology inventories disagree")
    routes, references = check_routes(rules, owners, groups)
    cases = check_handoffs(rules, source)
    for case in cases.values():
        require(case["owner"] in owners, "missing handoff owner")
    for p in ("scripts/inspect_python_sources.py", "config/agent-skill-invocation-policy.json", "config/candidate-processing-policy.json",
              "knowledge-vault/90-Sources/historical-notes.json", "module-registry.json"):
        source(p)
    policy = history.parse(read(root, "config/candidate-processing-policy.json"))["inheritance_rule"]
    require(policy["ordinary_candidate_permission_mode"] == "guarded" and
            policy["default_processing_mode"] == "structural-optimization" and
            policy["formal_promotion_requires_explicit_request"] is True and
            policy["no_periodic_or_unprompted_processing"] is True, "review candidate and promotion boundaries")
    note_meta = {path.relative_to(root).as_posix(): data for path, data, *_ in
                 build_knowledge.sources(root / "knowledge-vault")}
    findings, records, rule_texts, used, coverage = [], {}, {}, set(), Counter()
    bound_checks = Counter()
    modules = defaultdict(set)
    for key in groups:
        if key.endswith(".py") and "/upstream/" not in key:
            modules[Path(key).stem].add(key)
    for path, group_row in sorted(groups.items()):
        text = source(path)
        require(versions[path] == group_row["sha256"], "stale review: " + path)
        actor = skills.get(path)
        deps, decisions, runtime = set(), {}, set()
        if actor:
            deps.add(actor["entry"])
            if actor["role"] != "upstream":
                deps.update(relative_references(root, path, source))
            if actor["role"] in {"owner", "local"}:
                rule_texts[path] = text
            if actor.get("source"):
                deps.add(actor["source"])
            metadata = (Path(path).parent / "agents/openai.yaml").as_posix()
            deps.add(metadata)
            if (root / metadata).is_file():
                source(metadata)
            deps.add("config/agent-skill-invocation-policy.json")
        for role, item in sorted(group_row["roles"].items()):
            stamp = final.get((path, role))
            require(stamp and stamp["content_hash"] == versions[path] and stamp["review_complete"],
                    f"terminal review mismatch: {role} {path}")
            owner = item.get("inferred_owner") if role == "functional" else item.get("review_owner")
            decision = dict(fit=item["fit_status"], disposition=stamp["terminal_disposition"],
                            reason=stamp["reason"], authority=stamp["next_authority_boundary"])
            if item["fit_status"] != "aligned":
                findings.append(dict(path=path, issue=item["fit_status"], action=item["repair_direction"]))
            if role == "functional":
                proof = evidence[path]
                require(owner in owners and proof["owner"] == owner and proof["content_hash"] == versions[path],
                        "function or owner drift: " + path)
                require(proof["syntax"]["status"] != "failed", "syntax failure: " + path)
                parent = "skills/" + owner + "/SKILL.md"
                require(parent in skills, "missing parent: " + path)
                deps.add(parent)
                deps.update(direct[path] | reverse[path])
                test_set = {path_key(p) for p in proof["direct_validator_paths"]}
                if proof.get("local_verification"):
                    validator = path_key(proof["local_verification"]["validator"])
                    bound_checks[validator] += 1
                    test_set.add(validator)
                tests = sorted(test_set)
                deps.update(tests)
                for test in tests:
                    source(test)
                if direct[path]:
                    scope = "direct"
                elif reverse[path]:
                    scope = "reverse"
                elif proof["upstream"]:
                    scope = "upstream-reference"
                else:
                    scope = "owner-contract"
                coverage[scope] += 1
                decision.update(relationship=scope, direct=sorted(direct[path]), reverse=sorted(reverse[path]),
                                validators=tests, owner_contract=parent, risks=proof["risk_flags"],
                                reviewed_proof=bool(proof.get("local_verification")),
                                action="retain-with-gate" if proof["risk_flags"] else "retain",
                                recheck="Before execution or reuse, verify the current owner, inputs, effects and result.")
                if path.endswith(".py") and not proof["upstream"] and not Path(path).name.startswith("test_"):
                    require("used_modules" in proof, "refresh the deep evidence for imports: " + path)
                    for name in proof["used_modules"]:
                        candidates = modules.get(name, set())
                        sibling = Path(path).with_name(name + ".py").as_posix()
                        if sibling in candidates:
                            runtime.add(sibling)
                        elif len(candidates) == 1:
                            runtime.update(candidates)
                normalized = normalized_hashes[path]
                if (previous.get(path) != normalized and not proof["upstream"] and
                        Path(path).suffix in {".py", ".ps1", ".js", ".mjs", ".ts"} and
                        validation_gap(path, proof, cases, source)):
                    findings.append(dict(path=path, issue="changed-script-without-validator", reviewer=owner,
                                         action="bind and run a targeted validation before admission"))
                if actor:
                    require(item.get("skill_route") and actor["owner"] == owner, "unrouted skill: " + path)
                    decision.update(action=actor["mode"], entry=actor["entry"], route=item["skill_route"])
                elif not tests and not proof.get("local_verification") and proof["kind"] == "script-or-implementation":
                    decision["action"] = "review-before-reuse"
            else:
                related = links(item.get("related_functional_units"))
                deps.update(related)
                note_id = note_meta.get(path, {}).get("id")
                if item.get("historical_edition"):
                    decision.update(action="historical-source-only", edition=item["historical_edition"])
                    deps.add("knowledge-vault/90-Sources/historical-notes.json")
                    owner = "codex-knowledge-system"
                elif note_id in references:
                    used.add(note_id)
                    decision["action"] = references[note_id]
                    owner = "codex-learning" if decision["action"] == "historical-learning" else "codex-knowledge-system"
                else:
                    if path in routes:
                        require(not owner or routes[path] == owner, "competing reviewers: " + path)
                        owner = routes[path]
                    require(owner in owners, "unassigned active information: " + path)
                    if role == "knowledge-information":
                        rule_texts[path] = text
                    decision["action"] = "shared-contract" if len(group_row["roles"]) > 1 else "retain"
                decision.update(consumers=related, recheck="Recheck source, scope and current evidence before reuse.")
                deps.add("skills/" + owner + "/SKILL.md")
            require(owner in owners, "inactive reviewer for " + path)
            decision["reviewer"] = owner
            decisions[role] = decision
        records[path] = dict(sha256=versions[path], roles=decisions, dependencies=sorted(deps - {path}),
                             runtime_dependencies=sorted(runtime - {path}))
    require(used == set(references), "reference scope changed: review named historical and project IDs")
    for case in cases.values():
        producer, consumer = case["producer"], case["consumer"]
        if consumer.endswith(".py") and producer.endswith(".py"):
            require(producer in records[consumer]["runtime_dependencies"],
                    f"missing runtime link: {consumer} -> {producer}")
    support = supporting_files(root, groups, source, normalized_hashes, previous, findings)
    for check, count in bound_checks.items():
        if check in support:
            support[check].update(action="bound-validator", reviewed_targets=count)
    duplicates = repeated_rules(rule_texts)
    findings.extend(dict(issue="duplicate-rule", action="inspect-common-rule", **dup) for dup in duplicates)
    summary = dict(snapshot=snapshot["id"], paths=len(records), roles=len(rows),
                   multi_role=sum(len(record["roles"]) > 1 for record in records.values()),
                   functional_coverage=coverage, owners=len(owners), skills=len(skills),
                   runtime_links=sum(len(unit["runtime_dependencies"]) for unit in records.values()),
                   supporting_paths=len(support), governed_paths=len(records) + len(support),
                   support_actions=Counter(item["action"] for item in support.values()),
                   modes=Counter(row["mode"] for row in skill_rows.values()), handoffs=len(cases),
                   findings=len(findings), automatic_promotion=False, executes_skills=False)
    return dict(schema_version=1, summary=summary, findings=findings, handoffs=cases, units=records,
                versions=versions, skills=skills, support=support)


def record(root, report):
    require(not report["findings"], "repair alignment findings before recording")
    store = history.local(root, STORE)
    with history.writer(store):
        for path, digest in report["versions"].items():
            require(history.digest(read(root, path)) == digest, "source changed during review: " + path)
        data = dict(snapshot=history.digest(history.encode(report)), result=report)
        history.write(history.local(store, Path("latest.json")), data)
    return data["snapshot"]


def affected(root, changes):
    saved = history.parse(read(root, (STORE / "latest.json").as_posix()))
    report = saved["result"]
    require(history.digest(history.encode(report)) == saved["snapshot"], "invalid alignment index")
    paths = {path_key(c) for c in changes}
    support = report.get("support", {})
    missing = paths - set(report["versions"])
    # The query is deliberately cheap. Recheck the supplied scope, including deletions,
    # and leave the full digest check to the complete review.
    missing.update(p for p in paths if not history.local(root, Path(p)).is_file())
    controls = {p: support[p].get("validators", {}) for p in paths & set(support)}
    full = bool(missing or any(not tests for tests in controls.values()) or
                paths.intersection({POLICY, ROOT_GATE, "module-registry.json",
                "config/agent-skill-invocation-policy.json", "config/candidate-processing-policy.json"}))
    targets, related = impact(report["units"], paths, report["handoffs"])
    tests = {case["validator"] for case in report["handoffs"].values()
             if any(case[k] in targets for k in ("producer", "consumer", "validator"))}
    for references in controls.values():
        tests.update(references)
    for path in targets:
        tests.update(report["units"].get(path, {}).get("roles", {}).get("functional", {}).get("validators", []))
    return dict(baseline=report["summary"]["snapshot"], requested=sorted(paths), affected=targets,
                references=sorted(set(related) - tests),
                validators=sorted(tests), control_checks=controls, complete_review_required=full, advisory_only=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--record", action="store_true")
    mode.add_argument("--changed", action="append", metavar="RELATIVE_PATH")
    args = parser.parse_args()
    if args.changed:
        print(json.dumps(affected(ROOT, args.changed), ensure_ascii=True))
        return 0
    report = inspect(ROOT)
    out = dict(report["summary"], issues=report["findings"][:10])
    if not report["findings"] and args.record:
        out.update(index=record(ROOT, report), report=(STORE / "latest.json").as_posix())
    print(json.dumps(out, ensure_ascii=True))
    return int(bool(report["findings"]))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, TypeError, AttributeError, RuntimeError) as error:
        sys.exit("Alignment check failed. " + str(error))
