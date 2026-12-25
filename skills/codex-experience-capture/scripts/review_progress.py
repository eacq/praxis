"""Review task evidence and history without waiting for an exception.

Use raw task receipts so the existing readers can recheck proofs. Emit
aggregate counts only. No promotion, changes to policies or background jobs.
"""
from __future__ import annotations

import argparse
from collections import Counter
from datetime import date, datetime, timezone
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
SKILLS = HERE.parents[1]
sys.path[:0] = [str(HERE), str(SKILLS / "codex-error-feedback/scripts"),
                str(SKILLS / "codex-workflow-design/scripts"),
                str(SKILLS / "codex-self-evolution/subskills/resource-economy")]
import workflow_reuse
import evaluate_lesson
import feedback_history as history
from task_outcomes import check_versions, project
from compare_context import compare_costs

GUIDANCE = {
    "incomplete-history": "Resolve invalid input or conflicting IDs before reusing a report.",
    "unclassified": "Recheck the original schema 2 record with the owner before accepting a classification.",
    "inbox-blocker": "Check the newest high-risk source and its verification condition before affected work.",
    "stale": "Recheck the highest-risk matching cases against current code and evidence.",
    "repeated": "Reproduce the shared condition and previous failed mitigation; add a regression.",
    "related-reports": "Compare incidents from separate IDs in the same scope. Check the shared step before retry.",
    "status-conflict": "Reconcile the report with its last attempt before reuse.",
    "unsupported-proof": "Exclude legacy status labels from verified recommendations.",
    "waiting-for-proof": "Run the missing acceptance checks in their required environment.",
    "partial-delivery": "Finish or isolate outstanding required criteria.",
    "failed-delivery": "Reproduce the first failed criterion and verify its repair.",
    "rework": "Compare earlier failed or redundant attempts with the accepted path.",
    "repeated-checks": "Check for a script first. If absent, script the stable steps and replay the same acceptance checks.",
    "lesson-regression": "Suspend reuse of the implicated step and check its actual preconditions.",
    "expired-lesson": "Recheck the source and scope before adopting the lesson again.",
    "unconfirmed-lesson": "Do not count obsolete or unverified attempts as successful reuse.",
    "cost-regression": "Inspect the slower or more expensive pair including retries and waits.",
    "comparison-gap": "Fill missing measures or repeat both orders under matched conditions.",
    "unsafe-comparison": "Reject the candidate until safety and recovery are verified.",
    "duplicate-proof": "Use independent execution receipts for each side and order.",
    "missing-measurement": "Do not estimate an improvement without a comparable baseline.",
}


def signals(rows):
    return [dict(signal=key, count=count, action=GUIDANCE[key]) for key, count in rows.items() if count]


def health(view, *, today=None, age=30):
    """Report age and recurrence independently of any user priority override."""
    today = today or datetime.now(timezone.utc).date()
    gaps = Counter()
    if view["issues"]:
        gaps["incomplete-history"] = sum(view["issues"].values())
    gaps["inbox-blocker"] = view["totals"]["inbox_blockers"]
    pending, dated, next_checks = [], [], []
    topics, related = Counter(), Counter()
    on_use = 0
    for row in view["rows"]:
        if row["category"] == "unclassified":
            gaps["unclassified"] += 1
        if row["automatic"] == "history-only":
            gaps["unsupported-proof"] += 1
        if row["automatic"] == "reconcile":
            gaps["status-conflict"] += 1
        if (row["status"] == "verified" and row["automatic"] in ("historical-proof", "history-only")
                and row["override"] != "recheck"):
            continue
        if row["repeated"]:
            gaps["repeated"] += 1
        pending.append(row)
        if row["decision"] != "deferred" and row["override"] != "exclude":
            topics.update(row["topics"])
            related[row["group"]] += 1
        if row["decision"] in ("guard-on-use", "replay-on-use") and not row["priority"]:
            on_use += 1
        elif (row["decision"] != "deferred" and row["override"] != "exclude" and len(next_checks) < 3
              and not view["issues"]):
            next_checks.append({k: row[k] for k in ("id", "decision", "severity", "category", "owner")})
        if row["updated"]:
            days = (today - date.fromisoformat(row["updated"])).days
            if days >= 0:
                dated.append(days)
                if days >= age:
                    gaps["stale"] += 1
    gaps["related-reports"] = sum(1 for count in related.values() if count > 1)
    steps = {name: (path, guard) for name, _, path, guard in history.TOPICS}
    common = [dict(topic=t, records=n, source=steps[t][0], check=steps[t][1])
              for t, n in topics.most_common(3) if n >= 2]
    return dict(source=view["status"], reports=len(view["rows"]), pending=len(pending),
                on_use=on_use, next_checks=next_checks,
                common_checks=common if not view["issues"] else [],
                oldest_days=max(dated, default=None), age_threshold_days=age,
                age_unknown=len(pending) - len(dated), inbox_blockers=view["totals"]["inbox_blockers"],
                signals=signals(gaps))


def match_costs(raw, root, selected, *, _watch=None):
    """Project each measured run anew. Refuse reused final evidence across runs."""
    if set(raw) != {"baseline", "candidate"}:
        raise ValueError("expected both sides")
    batches = dict(schema_version=2)
    seen = set()
    shared = False
    compared = set()
    for side, rows in raw.items():
        projected = []
        for item in rows:
            row = dict(item)
            if "outcome" in row:
                raise ValueError("precomputed outcome")
            results = project(row.pop("receipt"), root, _watch=_watch)
            if results["revision_count"] != 1:
                raise ValueError("one revision per measured run")
            current = results["work_items"][0]
            compared.add((current["project_id"], current["work_item_id"],
                          current["requirement_version"], current["scope_sha256"]))
            row["outcome"] = current
            final = current["acceptance"]["items"]
            hashes = {c["sha256"] for c in final if c["required"] and c.get("verification") == "matched"}
            if hashes & seen:
                shared = True
            seen.update(hashes)
            projected.append(row)
        batches[side] = projected
    if compared != {(r["project_id"], r["work_item_id"], r["requirement_version"], r["scope_sha256"])
                    for r in selected}:
        raise ValueError("comparison does not cover the selected tasks")
    report = compare_costs(batches)
    metrics = {}
    gaps = Counter()
    if shared:
        gaps["duplicate-proof"] += 1
    for group, values in report["by_task_type"].items():
        reasons = values["review_reasons"]
        if "cost-increase" in reasons:
            gaps["cost-regression"] += 1
        if set(reasons) - {"cost-increase"}:
            gaps["comparison-gap"] += 1
        for side in ("baseline", "candidate"):
            for row in batches[side]:
                if row["task_type"] == group and not all(m["safe"] and m["recovery_ok"] for m in row["measurements"]):
                    gaps["unsafe-comparison"] += 1
        keys = ("verified", "calls", "retries", "elapsed_ms", "active_ms", "external_wait_ms",
                "user_corrections", "input_tokens", "output_tokens")
        metrics[group] = dict(reasons=reasons, consistently_lower=values["consistently_lower"] if not shared else [],
                              **{side: {k: values[side].get(k) for k in keys} for side in ("baseline", "candidate")})
    return metrics, gaps


def outcomes(data, root, *, _watch=None):
    tasks = project(data, root, _watch=_watch)
    items = [v for v in tasks["work_items"] if v["current"]]
    gaps, acceptance = Counter(), Counter()
    retries = first_pass = 0
    latest = set()
    for row in items:
        status = row["acceptance"]["status"]
        acceptance[status] += 1
        retries += row["retries"]
        first_pass += int(status == "passed" and row["retries"] == 0)
        if status != "passed":
            gaps[{"failed": "failed-delivery", "partial": "partial-delivery",
                  "unverified": "waiting-for-proof"}[status]] += 1
        if row["retries"]:
            gaps["rework"] += 1
        if row["attempts"]:
            latest.add((row["project_id"], row["work_item_id"], row["requirement_version"],
                        row["attempts"][-1]["attempt_id"]))
    reuse = Counter()
    if data.get("lessons") is not None:
        for rule in evaluate_lesson._evaluate_rules(data, root, tasks, _watch=_watch)["lessons"]:
            if rule["status"] == "expired":
                gaps["expired-lesson"] += 1
            for event in rule["observations"]:
                status = event["status"]
                if status == "applied-passed" and evaluate_lesson.lookup(event) not in latest:
                    status = "superseded"
                reuse[status] += 1
                if status == "applied-failed":
                    gaps["lesson-regression"] += 1
                elif status in ("superseded", "pending", "applied-unverified", "out-of-scope"):
                    gaps["unconfirmed-lesson"] += 1
    comparison = None
    if "comparison" in data:
        comparison, flags = match_costs(data["comparison"], root, items, _watch=_watch)
        gaps.update(flags)
    else:
        gaps["missing-measurement"] += 1
    scope = history.fingerprint(sorted((i["project_id"], i["work_item_id"], i["requirement_version"],
                                        i["scope_sha256"]) for i in items))
    repeats = workflow_reuse.check_groups(items)
    if repeats:
        gaps["repeated-checks"] = len(repeats)
    return dict(scope=scope, current_tasks=len(items), acceptance=acceptance, first_pass=first_pass, retries=retries,
                repeated_checks=repeats,
                reuse=review_counts(reuse), comparison=comparison, signals=signals(gaps),
                decision="review" if gaps or not items else "measured", automatic_promotion=False)


def review_counts(counts):
    # Do not divide by attempts that were not opportunities or have no proof.
    known = sum(counts[k] for k in ("applied-passed", "applied-failed", "not-adopted", "applied-unverified"))
    return dict(events=counts, known_opportunities=known, adopted=known-counts["not-adopted"],
                successful=counts["applied-passed"])


def inspect_receipt(root, relative, *, _watch=None):
    path = history.local(root, relative)
    try:
        raw = path.read_bytes()
    except FileNotFoundError:
        return dict(status="not-measured")
    report = outcomes(history.parse(raw), root, _watch=_watch)
    return dict(status="checked", receipt_sha256=history.digest(raw), **report)


def snapshot(root, receipt, age, *, _watch=None):
    view = history.run(root)
    tasks = inspect_receipt(root, receipt, _watch=_watch)
    return dict(schema_version=1, history=health(view, age=age), tasks=tasks,
                sources=history.fingerprint(view["source_digest"], tasks.get("receipt_sha256"), age),
                automatic_promotion=False)


def change(root, current):
    """Recompare the previous local observation only, before replacing latest."""
    try:
        path = history.local(root, history.PROJECT / "outcome-reviews/latest.json")
        stored = history.parse(path.read_bytes())
        before = stored["result"]
        if history.digest(history.encode(before)) != stored["snapshot"]:
            raise ValueError("previous snapshot changed")
        if current["history"]["source"] == "incomplete" or before["history"]["source"] == "incomplete":
            return dict(status="incomplete")
        delta = {k: current["history"][k] - before["history"][k]
                 for k in ("reports", "pending", "inbox_blockers", "on_use")}
        now, prev = current["tasks"], before["tasks"]
        report = dict(status="checked", previous=stored["snapshot"], history_delta=delta,
                      growing=[k for k in ("pending", "inbox_blockers") if delta[k] > 0],
                      tasks="different-or-unmeasured")
        if now.get("scope") and now["scope"] == prev.get("scope"):
            report["tasks"] = dict(first_pass=now["first_pass"]-prev["first_pass"],
                                   retries=now["retries"]-prev["retries"],
                                   accepted=now["acceptance"].get("passed", 0)-prev["acceptance"].get("passed", 0),
                                   reuse_passed=now["reuse"]["successful"]-prev["reuse"]["successful"])
        return report
    except FileNotFoundError:
        return dict(status="no-baseline")
    except (OSError, ValueError, TypeError, KeyError, AttributeError, RuntimeError):
        return dict(status="unavailable")


def record(root, report):
    # Only write aggregate projections. Rechecking identical inputs is
    # idempotent; previous observations are retained when evidence changes.
    if report["history"]["source"] == "incomplete":
        raise ValueError("incomplete ledger")
    store = history.local(root, history.PROJECT / "outcome-reviews")
    key = history.digest(history.encode(report))
    with history.writer(store):
        item = history.local(store, Path(key + ".json"))
        latest = history.local(store, Path("latest.json"))
        if not item.exists():
            history.write(item, dict(observed_at=datetime.now(timezone.utc).isoformat(), result=report))
        stored = history.parse(item.read_bytes())
        if history.digest(history.encode(stored["result"])) != key:
            raise ValueError("snapshot mismatch")
        history.write(latest, dict(snapshot=key, observed_at=stored["observed_at"], result=report))
    return key


def _repeat_check_reader(root, receipt, tasks, watch):
    """Only forward aggregates from this run. A new invocation always reads evidence."""
    def read_groups(candidate_root):
        if root != candidate_root:
            raise ValueError("project changed during review")
        path = history.local(root, receipt)
        if (history.digest(path.read_bytes()) if path.exists() else None) != tasks.get("receipt_sha256"):
            raise ValueError("receipt changed during review")
        check_versions(root, watch)
        return tasks.get("repeated_checks", [])
    return read_groups


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True, type=Path)
    parser.add_argument("--receipt", type=Path, default=history.PROJECT / "task-evidence.json")
    parser.add_argument("--age-days", type=int, default=30)
    parser.add_argument("--record", action="store_true")
    args = parser.parse_args()
    root = args.root.resolve(strict=True)
    if not root.is_dir() or args.age_days < 1:
        raise ValueError("invalid inputs")
    watch = [] if args.record else None
    report = snapshot(root, args.receipt, args.age_days, _watch=watch)
    if report["tasks"]["status"] == "not-measured" and args.receipt != history.PROJECT / "task-evidence.json":
        raise ValueError("specified receipt unavailable")
    trend = change(root, report)
    if args.record:
        if report["history"]["source"] == "incomplete":
            raise ValueError("incomplete ledger")
        checks = _repeat_check_reader(root, args.receipt, report["tasks"], watch)
        reuse = None
        if root == SKILLS.parent and args.receipt == history.PROJECT / "task-evidence.json":
            reuse = workflow_reuse.review(root, record=True, summary=True, _checks=checks)
        else:
            checks(root)
        report["snapshot"] = record(root, report)
        if reuse is not None:
            report["workflow_reuse"] = reuse
    report["change"] = trend
    print(history.encode(report).decode())
    return int(report["history"]["source"] == "incomplete")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, KeyError, TypeError, ValueError, AttributeError, RuntimeError, OverflowError, IndexError):
        sys.exit("Invalid review inputs or unavailable evidence")
