"""Review repeated work and resolve maintained local scripts. No command execution."""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass
from pathlib import Path
import re
import sys

SKILLS = Path(__file__).resolve().parents[2]
ARCH = SKILLS.parent
sys.path[:0] = [str(SKILLS / "codex-error-feedback/scripts"), str(SKILLS / "codex-task-execution/scripts")]
import feedback_history as history
import task_outcomes

PROJECT = history.PROJECT
HOME = PROJECT / "workflow-reuse"
CANDIDATES = PROJECT / "automation-candidates"
SESSIONS = PROJECT / "agent-sessions"
READ_ERRORS = (OSError, KeyError, TypeError, AttributeError, ValueError, RuntimeError, OverflowError, IndexError)
# Only identifiers emitted by the registered controller may reach the output.
OPERATIONS = frozenset("""
    StartWork RouteOwner RetrieveContext ClassifyIntent DescribeInterfaces EvaluateAccess
    VerifyAgent ReviewAgent CandidateReport DescribeFilesystem ResolveAgentPath SearchMemory
    StoreMemory ConsolidateMemory RenderMemorySnapshot RequestStructureChange CompleteIteration
    DelegateSubagent JoinSubagent CompleteSubagent CancelSubagent
""".split())


@dataclass(frozen=True)
class Asset:
    owner: str
    script: str
    check: str
    usage: str
    trigger: str
    risk: str = "ReadOnly"
    steps: tuple[str, ...] = ()
    supporting: tuple[str, ...] = ()

    def locate(self, architecture):
        base = Path("skills") / self.owner / "scripts"
        paths = (base / self.script, base / self.check, *(Path(x) for x in self.supporting))
        signature = history.fingerprint(*[(name.as_posix(), history.digest(
            history.local(architecture, name).read_bytes())) for name in paths])
        return dict(path=paths[0].as_posix(), check=paths[1].as_posix(), version=signature,
                    owner=self.owner, usage=self.usage, risk=self.risk)


# This bounded map is code, not a command list read out of a project or session.
_ACCESS = ("codex-experience-capture", "Invoke-ExperienceAgentAccess.ps1", "Test-ExperienceAgentAccess.ps1")
ASSETS = {
    "start-brief": Asset(*_ACCESS, "-Access StartBrief -Goal <goal> -Apply",
                         r"精简启动|启动回执|brief start|compact startup", "LocalReversible"),
    "start-route": Asset(*_ACCESS, "-Access StartAndRoute -Goal <goal> -Owner <owner> -Apply",
                         r"启动.{0,12}(?:路由|指定技能|分派)|start.{0,18}route|startwork.{0,24}routeowner",
                         "LocalReversible", ("StartWork", "RouteOwner")),
    "start-context": Asset(*_ACCESS, "-Access StartAndRetrieve -Goal <goal> -Query <query> -Apply",
                           r"启动.{0,12}(?:检索|查上下文)|start.{0,20}(?:retrieve|context)",
                           "LocalReversible", ("StartWork", "RetrieveContext")),
    "batch-practice": Asset("codex-learning", "solution_search.py", "test_solution_search.py",
                            "--project <root> --entry --batch",
                            r"批量.{0,10}(?:检索|经验|查询|查找|复用)|多(?:个|条).{0,8}(?:检索|查询|查经验)|"
                            r"batch.{0,16}(?:query|queries|practice|search)|multiple queries",
                            supporting=("skills/codex-learning/scripts/measure_batch.py",
                                        "skills/codex-error-feedback/scripts/feedback_history.py",
                                        "skills/codex-experience-capture/scripts/review_progress.py",
                                        "skills/codex-workflow-design/scripts/workflow_reuse.py")),
    "workflow-review": Asset("codex-workflow-design", "workflow_reuse.py", "test_workflow_reuse.py",
                             "--root <root> --summary",
                             r"脚本化|流程复用|重复(?:操作|流程|工作)|减少.{0,6}token|script automation|"
                             r"workflow (?:automation|reuse)|repeated (?:steps|work)"),
    "history-review": Asset("codex-error-feedback", "feedback_history.py", "test_feedback_history.py",
                            "--root <root>", r"历史(?:记录|错误|问题).{0,8}(?:消化|积压|分类|复查)|错误积压|history backlog"),
    "verified-error-feedback-closeout": Asset(
        "codex-error-feedback", "Complete-ErrorFeedbackRepair.ps1", "Test-ErrorFeedbackCloseout.ps1",
        "check report, repair evidence and write scope before -Apply",
        r"(?:故障|错误|报错).{0,10}(?:修复收尾|闭环|关闭|结案)|error feedback closeout", "LocalReversible"),
    "private-release-evidence-verification": Asset(
        "codex-git-operations", "Test-PrivateExperienceReleaseEvidence.ps1",
        "Test-PrivateExperienceReleaseEvidence.Fixture.ps1", "check scope and authority before any remote read",
        r"私有.{0,8}发布.{0,8}(?:证据|核对)|private release evidence", "ExternalOrIrreversible"),
}
BY_PAIR = {item.steps: key for key, item in ASSETS.items() if item.steps}


def choices(root):
    path = history.local(root, HOME / "preferences.json")
    if not path.exists():
        return {}
    data = history.parse(path.read_bytes())
    if data.get("schema_version") != 1 or not isinstance(data.get("choices"), dict):
        raise ValueError("invalid choices")
    for key, state in data["choices"].items():
        if key not in ASSETS or state not in ("prefer", "exclude"):
            raise ValueError("invalid preference")
    return data["choices"]


def preference(root, key, decision):
    if key not in ASSETS or decision not in ("prefer", "exclude", "auto"):
        raise ValueError("unknown asset or decision")
    with history.writer(history.local(root, HOME)):
        updated = choices(root)
        if decision == "auto":
            updated.pop(key, None)
        else:
            updated[key] = decision
        history.write(history.local(root, HOME / "preferences.json"),
                      dict(schema_version=1, choices=updated))
        return dict(asset=key, decision=decision, execution=False)


def suggest(query, project, architecture=ARCH):
    """Local recommendations only. Opting out of history also skips stored preferences."""
    if re.search(r"(?:不要|禁止|别|不用|不使用|不复用).{0,6}脚本|\bno scripts?\b", query, re.I):
        return None
    matching = [k for k, v in ASSETS.items() if re.search(v.trigger, query, re.I) or
                re.search(r"(?<![\w-])" + re.escape(k) + r"(?![\w-])", query, re.I)]
    if not matching:
        return None
    try:
        options = choices(project)
        leads = []
        for key in sorted(matching, key=lambda k: options.get(k) != "prefer"):
            if options.get(key) == "exclude":
                continue
            try:
                item = ASSETS[key].locate(architecture)
            except READ_ERRORS:
                item = dict(status="check-source-and-validator")
            leads.append(dict(id=key, **item))
            if len(leads) == 2:
                break
        return dict(action="check-inputs-and-authority", scripts=leads) if leads else None
    except READ_ERRORS:
        return dict(action="repair-local-preferences", scripts=[])


def session_steps(root, folder):
    """Strictly adjacent, accepted turns on a settled chain. No goal, result or arguments exported."""
    base = folder.relative_to(root)
    state = history.parse(history.local(root, base / "state.json").read_bytes())
    if (state["session_id"] != folder.name or state["model"] != "global-experience-agent"
            or state["phase"] != "idle" or state["status"] != "settled"):
        raise ValueError("not a settled session")
    previous = prior = passed = active = None
    seen, pairs = set(), {}
    path = history.local(root, base / "events.jsonl")
    with path.open("rb") as stream:
        for raw in stream:
            event = history.parse(raw)
            identity, kind, data = event["id"], event["type"], event["data"]
            if (not identity or identity in seen or previous != event["parentId"] or
                    (previous is None) != (kind == "session")):
                raise ValueError("unlinked event")
            seen.add(identity)
            previous = identity
            if kind == "session" and data["session_id"] != folder.name:
                raise ValueError("wrong session")
            if kind == "turn_started":
                if active is not None:
                    prior = None
                active, passed = data["turn"], None
            elif kind == "turn_finished":
                if active is not None and active == data["turn"] and data["status"] == "passed":
                    passed = data["operation"]
                else:
                    prior = passed = None
            elif kind == "save_point_committed":
                step = data["operation"]
                if data["accepted"] is True and step == passed and step in OPERATIONS:
                    if prior and prior[0] != step and prior[1] + 1 == active:
                        pairs.setdefault((prior[0], step), history.fingerprint(prior[2], data["id"]))
                    prior = (step, active, data["id"])
                else:
                    prior = None
                passed = active = None
            elif kind in ("operation_failed", "turn_failed", "turn_aborted", "session_aborted"):
                active = prior = passed = None
    if not previous or previous != state["leaf_id"] or active is not None:
        raise ValueError("incomplete session")
    return pairs


def patterns(root):
    folder = history.local(root, SESSIONS)
    counts, reasons, proofs = Counter(), Counter(), defaultdict(set)
    if folder.exists():
        for path in folder.iterdir():
            try:
                if history.linked(path.lstat()):
                    raise ValueError("linked session")
                if not path.is_dir():
                    continue
                rows = session_steps(root, path)
                counts["checked"] += 1
                for pair, evidence in rows.items():
                    proofs[pair].add(evidence)
            except READ_ERRORS as error:
                counts["skipped"] += 1
                reason = "missing-file" if isinstance(error, FileNotFoundError) else "invalid-evidence"
                if str(error) in ("not a settled session", "unlinked event", "incomplete session", "linked session"):
                    reason = str(error).replace(" ", "-")
                reasons[reason] += 1
    rows = []
    for pair, ids in sorted(proofs.items(), key=lambda item: (-len(item[1]), item[0])):
        if len(ids) < 2:
            continue
        key = BY_PAIR.get(pair)
        rows.append(dict(steps=list(pair), sessions=len(ids), proof=history.fingerprint(sorted(ids)),
                         asset=key, action="check-existing" if key else "retain-owner-gates"))
    return dict(checked=counts["checked"], skipped=counts["skipped"], skipped_by_reason=reasons, repeats=rows)


def repeated_checks(root, receipt=PROJECT / "task-evidence.json"):
    """One count per distinct current work item with different, rechecked evidence."""
    path = history.local(root, receipt)
    if not path.exists():
        return []
    data = task_outcomes.project(history.parse(path.read_bytes()), root)
    return check_groups(data["work_items"])


def check_groups(work_items):
    """The task outcome reader has already checked revision, retries and proof digests."""
    groups = defaultdict(set)
    for item in work_items:
        if (not item["current"] or item["acceptance"]["status"] != "passed"
                or not item["attempts"][-1]["tool_version"]):
            continue
        passed = [c for c in item["acceptance"]["items"] if c["required"]]
        # Never infer an ordered sequence from a sorted set of criteria.
        proof = history.fingerprint(sorted(c["sha256"] for c in passed))
        key = history.fingerprint(item["project_id"], item["scope_sha256"],
                                  item["attempts"][-1]["tool_version"])
        groups[key].add(proof)
    return [dict(scope=key, independent_proofs=len(items), action="check-for-reusable-script")
            for key, items in sorted(groups.items(), key=lambda row: (-len(row[1]), row[0]))
            if len(items) >= 2]


def candidates(root, assets):
    """Preserve old candidate records, distinguish declarations from observed runs."""
    folder = history.local(root, CANDIDATES)
    results = []
    if folder.exists():
        for source in sorted(folder.glob("*.json")):
            key = source.stem
            row = dict(id=history.fingerprint(key), action="check-record")
            try:
                content = history.parse(history.local(root, source.relative_to(root)).read_bytes())
                count = content["observed_occurrences"]
                if (type(count) is not int or not 1 <= count <= 1000 or
                        content["risk"] not in ("ReadOnly", "LocalReversible", "ExternalOrIrreversible")
                        or not isinstance(content["inputs"], list) or not content["inputs"]
                        or not all(isinstance(x, str) and x.strip() for x in [
                            *content["inputs"], content["owner"], content["trigger"], content["validation"]])):
                    raise ValueError("invalid candidate")
                row.update(declared_occurrences=count, risk=content["risk"])
                spec = ASSETS.get(key)
                if spec and spec.owner == content["owner"] and content["validation"] in (
                        spec.check, spec.script) and key.replace("-", " ") == content["name"].lower():
                    row.update(asset=key, action="check-existing" if key in assets else "repair-asset")
                    if spec.risk == "ExternalOrIrreversible":
                        row["risk"] = spec.risk
                elif count < 2:
                    row.update(action="wait-for-repeat")
                else:
                    row.update(action="check-for-reusable-script")
                if row["risk"] == "ExternalOrIrreversible":
                    row["action"] = "requires-explicit-authorization"
            except READ_ERRORS:
                row["action"] = "check-record"
            results.append(row)
    return results


def audit(root, architecture=ARCH, *, _checks=None):
    options = choices(root)
    assets, unavailable = {}, []
    for key, spec in ASSETS.items():
        try:
            assets[key] = dict(preference=options.get(key, "auto"), **spec.locate(architecture))
        except READ_ERRORS:
            unavailable.append(key)
    events = patterns(root)
    records = candidates(root, assets)
    for row in events["repeats"] + records:
        key = row.get("asset")
        if key and row["action"] != "requires-explicit-authorization":
            if options.get(key) == "exclude":
                row["action"] = "excluded"
            elif key not in assets:
                row["action"] = "repair-asset"
    return dict(schema_version=1, sessions=events,
                repeated_checks=repeated_checks(root) if _checks is None else _checks(root),
                candidates=records, assets=assets, unavailable=unavailable,
                execution=False, model_calls=0, token_savings=None)


def brief(data):
    sessions = data["sessions"]
    return dict(checked_sessions=sessions["checked"], skipped_sessions=sessions["skipped"],
                skipped_by_reason=sessions["skipped_by_reason"],
                repeated_pairs=len(sessions["repeats"]), recurring_checks=len(data["repeated_checks"]),
                existing=[dict(id=r["asset"], sessions=r["sessions"], action=r["action"])
                          for r in sessions["repeats"] if r["asset"]],
                registered=len(data["assets"]), unavailable=data["unavailable"],
                candidates=Counter(row["action"] for row in data["candidates"]),
                execution=False, token_savings=None)


def review(root, *, record=False, summary=False, _checks=None):
    if not record:
        result = audit(root, _checks=_checks)
        return brief(result) if summary else result
    with history.writer(history.local(root, HOME)):
        result = audit(root, _checks=_checks)
        latest = history.local(root, HOME / "latest.json")
        changed = []
        if latest.exists():
            old = history.parse(latest.read_bytes())
            if history.digest(history.encode(old["result"])) != old["snapshot"]:
                raise ValueError("unverified workflow snapshot")
            changed = [key for key, asset in result["assets"].items()
                       if key in old["result"]["assets"] and
                       asset["version"] != old["result"]["assets"][key]["version"]]
        key = history.digest(history.encode(result))
        snapshot = dict(snapshot=key, result=result)
        # Changes are auditable. A rerun with the same observations is a no-op.
        history.write(history.local(root, HOME / (key + ".json")), snapshot)
        history.write(latest, snapshot)
        return dict(brief(result) if summary else result, snapshot=key,
                    report=(HOME / "latest.json").as_posix(), changed_scripts=changed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--summary", action="store_true")
    parser.add_argument("--record", action="store_true")
    parser.add_argument("--asset", choices=ASSETS)
    parser.add_argument("--decision", choices=["prefer", "exclude", "auto"])
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    if not root.is_dir():
        raise ValueError("project directory required")
    if args.decision or args.asset:
        if not (args.record and args.asset and args.decision):
            parser.error("changing preferences requires --asset, --decision and --record")
        result = preference(root, args.asset, args.decision)
    else:
        result = review(root, record=args.record, summary=args.summary)
    print(history.encode(result).decode())


if __name__ == "__main__":
    try:
        main()
    except READ_ERRORS:
        sys.exit("Cannot verify local workflow evidence or preferences")
