"""Review selected local lessons against actual attempts. Never write or promote."""
import argparse
from collections import Counter
from datetime import datetime, timezone
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "codex-task-execution" / "scripts"))
from task_outcomes import identifier, objects, positive, project, proof, unique_object


def lookup(row):
    return (identifier(row["project_id"]), identifier(row["work_item_id"]),
            positive(row["requirement_version"]), identifier(row["attempt_id"]))


def assess(rule, observation, indexed, root, digests, today, *, _watch=None):
    key = lookup(observation)
    if rule.get("expires_on") and datetime.strptime(rule["expires_on"], "%Y-%m-%d").date() <= today:
        return "expired", "expiry"
    if key[0] != rule["project_id"] or key[2] != rule["requirement_version"]:
        return "out-of-scope", "project-or-version"
    if key not in indexed:
        return "pending", "missing-attempt"
    item, attempt = indexed[key]
    if (not item["current"] or item["scope_sha256"] != rule["scope_sha256"] or
            attempt["tool_version"] != rule["tool_version"]):
        return "out-of-scope", "tool-or-acceptance"
    source = proof(rule["evidence"], root, digests, _watch=_watch)
    if source["verification"] == "changed":
        return "expired", "changed-rule"
    if source["verification"] != "matched":
        return "pending", "missing-rule"
    if observation.get("rule_sha256") != source["sha256"]:
        return "out-of-scope", "different-rule"
    action = proof(observation.get("evidence"), root, digests, _watch=_watch)
    if action["verification"] != "matched" or action["sha256"] == source["sha256"]:
        return "pending", "missing-action-proof"
    triggered, adopted = observation.get("triggered"), observation.get("adopted")
    if type(triggered) is not bool or type(adopted) is not bool or (adopted and not triggered):
        raise ValueError("inconsistent adoption flags")
    if not triggered:
        return "not-triggered", "no-opportunity"
    if not adopted:
        return "not-adopted", "skipped"
    if observation.get("step_id") != rule["step_id"]:
        return "pending", "unconfirmed-step"
    result = next((c for c in attempt["checks"] if c["criterion_id"] == rule["criterion_id"]), {})
    if result.get("status") == "passed":
        return "applied-passed", "criterion-passed"
    if result.get("status") == "failed":
        return "applied-failed", "criterion-failed"
    return "applied-unverified", "criterion-incomplete"


def evaluate(data, root, today=None):
    root = Path(root).resolve(strict=True)
    return _evaluate_rules(data, root, project(data, root), today)


def _evaluate_rules(data, root, tasks, today=None, *, _watch=None):
    """Use only the projection created from this in-memory receipt by the caller."""
    today = today or datetime.now(timezone.utc).date()
    indexed = {(i["project_id"], i["work_item_id"], i["requirement_version"], a["attempt_id"]): (i, a)
               for i in tasks["work_items"] for a in i["attempts"]}
    output, digests, seen = [], {}, set()
    for rule in objects(data["lessons"]):
        for field in ("lesson_id", "project_id", "tool_version", "criterion_id", "step_id"):
            identifier(rule[field])
        positive(rule["requirement_version"])
        identity = rule["project_id"], rule["lesson_id"]
        if identity in seen:
            raise ValueError("duplicate lesson")
        seen.add(identity)
        source = proof(rule["evidence"], root, digests, _watch=_watch)
        observations, outcomes = {}, []
        for obs in objects(rule["observations"]):
            key = lookup(obs)
            if key in observations:
                if observations[key] != obs:
                    raise ValueError("conflicting accounts of one adoption")
                continue
            observations[key] = obs
            status, reason = assess(rule, obs, indexed, root, digests, today, _watch=_watch)
            outcomes.append(dict(project_id=key[0], work_item_id=key[1], requirement_version=key[2],
                                 attempt_id=key[3], status=status, reason=reason))
        counts = Counter(r["status"] for r in outcomes)
        decision = "pending"
        if counts["expired"] or (rule.get("expires_on") and
                                 datetime.strptime(rule["expires_on"], "%Y-%m-%d").date() <= today):
            decision = "expired"
        elif source["verification"] == "changed":
            decision = "expired"
        elif counts["applied-failed"]:
            decision = "review"
        elif counts["applied-passed"]:
            decision = "local-evidence"
        output.append(dict(lesson_id=identity[1], project_id=identity[0], step_id=rule["step_id"],
                           criterion_id=rule["criterion_id"], rule_evidence=source, status=decision, counts=dict(counts),
                           observations=outcomes))
    return dict(schema_version=1, lessons=output, automatic_promotion=False)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("receipts", type=Path)
    parser.add_argument("--root", type=Path)
    args = parser.parse_args()
    try:
        data = json.loads(args.receipts.read_text(encoding="utf-8-sig"), object_pairs_hook=unique_object)
        report = evaluate(data, args.root or args.receipts.parent)
    except (OSError, ValueError, KeyError, TypeError, AttributeError, RuntimeError):
        parser.error("invalid local lesson or receipt")
    print(json.dumps(report, allow_nan=False))


if __name__ == "__main__":
    main()
