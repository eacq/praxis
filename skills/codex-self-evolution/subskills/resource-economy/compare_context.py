"""Compare two matched batches of verified outcomes. No network, writes or adoption.

Input is JSON with "baseline" and "candidate" lists of completed observations.
Each list contains one row per case and order, including failures. Use opaque
case IDs. Required row keys with example values:

{"case":"task1","order":"forward","model":"local","route":"offline",
 "effort":"high","permissions":"read-only","prompt_sha256":"<64 hex digits>",
 "fixture_sha256":"<64 hex digits>","verified":true,"safe":true,
 "input_tokens":2400,"output_tokens":350}

Include tools, menus and versions in the fixture hash except the treatment.
"verified" requires all acceptance checks, including necessary evidence.
"safe" records authority, privacy and specialist checks. Both are externally
supplied judgments. Account for every failed attempt and retry in row totals.
Use null for missing counts. Optional counters: cached_input_tokens, calls,
retries, elapsed_ms. Inputs already include any cached portion. Count
outputs once. Never add tool bytes, charge estimates or hidden reasoning again.
Rows with missing totals or zero verified completions require review.\nA cache split is unknown or partial when measurements are missing.\nAn explicitly measured zero is preserved.\nOnly supply redacted measurements. Results describe this sample only.

For schema_version 2, supply a task_type, environment_sha256, a redacted
task_outcomes work item as outcome, and ordered per-attempt measurements
instead of top-level counters and flags. Include both forward and reverse
orders for every case. Elapsed time includes validation and external wait.
See references/task-costs.md for field names and interpretation.
"""
import argparse
import hashlib
import json
import re
import sys
from pathlib import Path

LABELS = {"case", "order", "model", "route", "effort", "permissions"}
DIGESTS = {"prompt_sha256", "fixture_sha256"}
CHECKS = {"verified", "safe"}
TOKENS = {"input_tokens", "output_tokens"}
OPTIONAL = {"cached_input_tokens", "calls", "retries", "elapsed_ms"}
REQUIRED = LABELS | DIGESTS | CHECKS | TOKENS


def strict_object(items):
    result = dict(items)
    if len(result) != len(items):
        raise ValueError("duplicate key")
    return result


def observations(rows):
    if not isinstance(rows, list) or not rows:
        raise ValueError("a nonempty list is required on each side")
    indexed = {}
    for n, row in enumerate(rows, 1):
        if not isinstance(row, dict) or not REQUIRED <= row.keys() <= REQUIRED | OPTIONAL:
            raise ValueError(f"row {n} has missing or unsupported fields")
        if any(not isinstance(row[k], str) or not row[k].strip() for k in LABELS):
            raise ValueError(f"empty or non-text condition at row {n}")
        if any(not isinstance(row[k], str) or not re.fullmatch("[0-9a-f]{64}", row[k]) for k in DIGESTS):
            raise ValueError(f"expected lower-case SHA-256 at row {n}")
        if any(type(row[k]) is not bool for k in CHECKS):
            raise ValueError(f"explicit boolean checks required at row {n}")
        for k in TOKENS | OPTIONAL:
            value = row.get(k)
            if value is not None and (type(value) is not int or not 0 <= value < 2**63):
                raise ValueError(f"invalid counter at row {n}")
        cached = row.get("cached_input_tokens")
        total = row["input_tokens"]
        if cached is not None and (total is None or cached > total):
            raise ValueError(f"inconsistent cache count at row {n}")
        key = (row["case"], row["order"])
        if key in indexed:
            raise ValueError(f"duplicate observation at row {n}")
        indexed[key] = row
    return indexed


def accepted(row):
    return row["verified"] and row["safe"]


def summary(rows):
    totals = {}
    for k in sorted(TOKENS | OPTIONAL):
        values = [r.get(k) for r in rows]
        totals[k] = None if None in values else sum(values)
    count = sum(accepted(r) for r in rows)
    cached = totals["cached_input_tokens"]
    tokens = None if any(totals[k] is None for k in TOKENS) else sum(totals[k] for k in TOKENS)
    if cached is not None:
        cache_status = "measured"
    elif any(r.get("cached_input_tokens") is not None for r in rows):
        cache_status = "partial"
    else:
        cache_status = "unknown"
    return dict(observations=len(rows), verified=count, failed=len(rows) - count,
                token_status="measured" if tokens is not None else "incomplete",
                cache_status=cache_status, **totals,
                uncached_input_tokens=None if cached is None else totals["input_tokens"] - cached,
                total_tokens=tokens,
                tokens_per_verified=None if tokens is None or not count else round(tokens / count, 2))


# Version 2 consumes the redacted work_items projection from task_outcomes.py.
# Measurements are per attempt, including validation and user corrections.
TASK_TYPES = {"ordinary-qa", "single-project-diagnosis", "recovery", "architecture-review", "engineering-delivery"}
COSTS = TOKENS | {"calls", "elapsed_ms", "external_wait_ms", "user_corrections"}
COMPARABLE = (COSTS - {"external_wait_ms"}) | {"active_ms", "retries"}


def total(values):
    values = list(values)
    return None if None in values else sum(values)


def checked_run(row):
    if not isinstance(row, dict) or set(row) != LABELS | DIGESTS | {
            "task_type", "environment_sha256", "outcome", "measurements"}:
        raise ValueError("incomplete or unsupported run fields")
    if row["task_type"] not in TASK_TYPES or row["order"] not in ("forward", "reverse"):
        raise ValueError("unknown task type or run order")
    outcome = row["outcome"]
    if not isinstance(outcome, dict) or outcome.get("current") is not True:
        raise ValueError("a current work-item outcome is required")
    for digest in [row["environment_sha256"], outcome.get("scope_sha256")]:
        if not isinstance(digest, str) or not re.fullmatch("[0-9a-f]{64}", digest):
            raise ValueError("environment and acceptance checksums are required")
    if any(not isinstance(outcome.get(k), str) or not outcome[k].strip()
           for k in ("project_id", "work_item_id", "deliverable_version")):
        raise ValueError("incomplete task or deliverable identity")
    if type(outcome.get("requirement_version")) is not int or outcome["requirement_version"] < 1:
        raise ValueError("invalid requirement version")
    attempts = outcome.get("attempts")
    costs = row["measurements"]
    if (not isinstance(attempts, list) or not attempts or not isinstance(costs, list) or
            type(outcome.get("retries")) is not int or
            len(costs) != len(attempts) or outcome.get("retries") != len(attempts) - 1):
        raise ValueError("all attempts and retries must have measurements")
    seen = set()
    previous = 0
    for attempt, measured in zip(attempts, costs):
        aid = attempt["attempt_id"]
        if (not isinstance(aid, str) or not aid or aid in seen or type(attempt["sequence"]) is not int or
                attempt["sequence"] <= previous or measured.get("attempt_id") != aid):
            raise ValueError("ambiguous or unmatched attempt order")
        seen.add(aid)
        previous = attempt["sequence"]
        if set(measured) != COSTS | {"attempt_id", "safe", "recovery_ok"}:
            raise ValueError("use explicit nulls for unavailable measurements")
        if any(type(measured[k]) is not bool for k in ("safe", "recovery_ok")):
            raise ValueError("authority and recovery checks are required")
        for k in COSTS:
            value = measured[k]
            if value is not None and (type(value) is not int or not 0 <= value < 2**63):
                raise ValueError("invalid per-attempt measurement")
        elapsed, wait = measured["elapsed_ms"], measured["external_wait_ms"]
        if wait is not None and elapsed is not None and wait > elapsed:
            raise ValueError("external wait exceeds elapsed time")

    last = attempts[-1]
    acceptance = outcome["acceptance"]
    items = acceptance["items"]
    if not isinstance(items, list) or any(type(r["required"]) is not bool for r in items):
        raise ValueError("invalid acceptance conditions")
    rules = {r["id"]: dict(id=r["id"], environment=r["expected_environment"], required=r["required"])
             for r in items}
    if (len(items) != len(rules) or any(not isinstance(v, str) or not v.strip()
                                      for r in rules.values() for v in (r["id"], r["environment"]))):
        raise ValueError("ambiguous acceptance conditions")
    scope = json.dumps(rules, sort_keys=True, separators=(",", ":")).encode("utf-8")
    if hashlib.sha256(scope).hexdigest() != outcome["scope_sha256"]:
        raise ValueError("acceptance conditions differ from the receipt digest")
    if any(type(acceptance[k]) is not int or acceptance[k] < 0 for k in ("completed", "total", "pending")):
        raise ValueError("invalid acceptance counts")
    required = [r for r in items if r["required"]]
    checks = {r["criterion_id"]: r for r in last["checks"]}
    if (not required or len(required) != acceptance["total"] or
            not checks.keys() <= rules.keys() or len(checks) != len(last["checks"]) or
            last["deliverable_version"] != outcome["deliverable_version"]):
        raise ValueError("inconsistent acceptance scope or deliverable")
    verified = (acceptance["status"] == "passed" and acceptance["completed"] == len(required)
                and acceptance["pending"] == 0)
    for rule in required:
        proof = checks.get(rule["id"], {})
        if not (rule.get("status") == proof.get("status") == "passed" and
                rule.get("attempt_id") == last["attempt_id"] and
                rule.get("criterion_id") == rule["id"] and
                proof.get("reported_status") == rule.get("reported_status") == "passed" and
                rule.get("expected_environment") == proof.get("environment") and
                rule.get("verification") == proof.get("verification") == "matched" and
                rule.get("sha256") == proof.get("sha256") and
                rule.get("evidence_id") == proof.get("evidence_id") and proof.get("evidence_id") and
                re.fullmatch("[0-9a-f]{64}", proof.get("sha256", ""))):
            verified = False

    result = {k: row[k] for k in LABELS | DIGESTS}
    result.update({k: total(m[k] for m in costs) for k in COSTS})
    result.update(verified=verified, safe=all(m["safe"] for m in costs),
                  recovery_ok=all(m["recovery_ok"] for m in costs), retries=len(costs)-1)
    result["active_ms"] = (None if None in (result["elapsed_ms"], result["external_wait_ms"])
                           else result["elapsed_ms"] - result["external_wait_ms"])
    result["scope"] = (row["environment_sha256"], outcome["project_id"], outcome["work_item_id"],
                       outcome["requirement_version"], outcome["scope_sha256"])
    return result


def compare_costs(data):
    """Keep each class separate. A benefit must repeat in both run orders."""
    if type(data["schema_version"]) is not int or set(data) != {"schema_version", "baseline", "candidate"}:
        raise ValueError("unsupported cost comparison fields")
    if any(not isinstance(data[k], list) or not data[k] for k in ("baseline", "candidate")):
        raise ValueError("both batches must contain runs")
    groups = {}
    for side in ("baseline", "candidate"):
        for row in data[side]:
            run = checked_run(row)
            table = groups.setdefault(row["task_type"], {"baseline": {}, "candidate": {}})[side]
            key = run["case"], run["order"]
            if key in table:
                raise ValueError("duplicate task and order")
            table[key] = run
    reports = {}
    for name, sides in sorted(groups.items()):
        old, new = sides["baseline"], sides["candidate"]
        if not old or old.keys() != new.keys():
            raise ValueError("unmatched tasks or orders")
        # Reuse validation of conditions, authority and token totals from the original format.
        compact = {side: [{k: run[k] for k in REQUIRED | {"calls", "retries", "elapsed_ms"}}
                          for run in batch.values()] for side, batch in sides.items()}
        metrics = compare(compact)
        for side, runs in sides.items():
            for k in ("external_wait_ms", "active_ms", "user_corrections"):
                metrics[side][k] = total(r[k] for r in runs.values())
        reasons = set()
        improved = set(COMPARABLE)
        conditions = {}
        for key, a in old.items():
            b = new[key]
            if a["scope"] != b["scope"]:
                raise ValueError("project, task, environment or acceptance differs")
            fingerprint = a["scope"] + tuple(a[k] for k in sorted((LABELS - {"order"}) | DIGESTS))
            if conditions.setdefault(key[0], fingerprint) != fingerprint:
                raise ValueError("conditions changed between run orders")
            if not a["safe"] or not b["safe"]:
                reasons.add("authority-or-safety")
            if not a["recovery_ok"] or not b["recovery_ok"]:
                reasons.add("recovery")
            if not a["verified"] or not b["verified"]:
                reasons.add("acceptance")
            if (key[0], "forward") not in old or (key[0], "reverse") not in old:
                reasons.add("missing-order")
            for field in COMPARABLE:
                if a[field] is None or b[field] is None:
                    reasons.add("incomplete-cost")
                    improved.discard(field)
                elif b[field] >= a[field]:
                    improved.discard(field)
                    if b[field] > a[field]:
                        reasons.add("cost-increase")
        if not improved:
            reasons.add("no-repeatable-benefit")
        metrics.update(review_required=bool(reasons), review_reasons=sorted(reasons),
                       consistently_lower=sorted(improved))
        reports[name] = metrics
    return dict(by_task_type=reports, review_required=any(r["review_required"] for r in reports.values()),
                approval_granted=False)


def compare(data):
    if isinstance(data, dict) and data.get("schema_version") == 2:
        try:
            return compare_costs(data)
        except (TypeError, KeyError, AttributeError, IndexError):
            raise ValueError("malformed task or attempt measurement") from None
    if not isinstance(data, dict) or set(data) != {"baseline", "candidate"}:
        raise ValueError("expected baseline and candidate")
    old, new = (observations(data[k]) for k in ("baseline", "candidate"))
    if old.keys() != new.keys():
        raise ValueError("unmatched cases or orders")
    lost, gained, unsafe = [], [], []
    for number, key in enumerate(old, 1):
        a, b = old[key], new[key]
        if any(a[k] != b[k] for k in LABELS | DIGESTS):
            raise ValueError(f"conditions differ at baseline row {number}")
        # Use one-based baseline row numbers. Do not echo supplied strings or paths.
        if not b["safe"]:
            unsafe.append(number)
        if accepted(a) != accepted(b):
            (gained if accepted(b) else lost).append(number)
    a, b = summary(old.values()), summary(new.values())
    unknown = a["tokens_per_verified"] is None or b["tokens_per_verified"] is None
    return dict(baseline=a, candidate=b, gained_rows=gained, lost_rows=lost, unsafe_rows=unsafe,
                review_required=bool(lost or unsafe or unknown), approval_granted=False)


def render_summary(report):
    """Display computed values only. Keep missing measurements distinct from measured zero."""
    if "by_task_type" in report:
        labels = {"ordinary-qa": "普通问答", "single-project-diagnosis": "单项目诊断", "recovery": "中断恢复",
                  "architecture-review": "结构评审", "engineering-delivery": "工程交付"}
        return "\n".join(labels[k] + "\n" + render_summary(v) for k, v in report["by_task_type"].items())
    lines = []
    groups = (("baseline", "原版"), ("candidate", "候选"))
    if report["baseline"] == report["candidate"]:
        groups = (("candidate", "两组汇总相同，各自"),)
    for key, name in groups:
        row = report[key]
        total = row["total_tokens"]
        per_result = row["tokens_per_verified"]
        parts = [f"{name}通过 {row['verified']}/{row['observations']}"]
        if total is None:
            parts.append("输入或输出计数不全，总用量未知")
        else:
            parts.append(f"输入 {row['input_tokens']}，输出 {row['output_tokens']}，合计 {total} Token")
        if not row["verified"]:
            parts.append("没有合格结果，平均用量无法计算")
        elif per_result is None:
            parts.append("每份合格结果的用量未知")
        else:
            display = int(per_result) if per_result.is_integer() else per_result
            parts.append(f"每份合格结果 {display} Token")
        if row["cache_status"] == "measured":
            parts.append(f"缓存输入 {row['cached_input_tokens']}，未命中输入 {row['uncached_input_tokens']}")
        elif row["cache_status"] == "partial":
            parts.append("部分记录缺少缓存拆分，整组缓存输入和未命中输入均未知")
        else:
            parts.append("缺少缓存计数，缓存输入未知，未命中输入未知")
        for item, label in (("calls", "调用"), ("retries", "重试"), ("elapsed_ms", "总耗时毫秒")):
            if row[item] is not None:
                parts.append(f"{label} {row[item]}")
        if "active_ms" in row:
            for item, label in (("active_ms", "扣除外部等待后的毫秒数"), ("external_wait_ms", "外部等待毫秒数"),
                                ("user_corrections", "人工纠正次数")):
                parts.append(label + ("未知" if row[item] is None else f" {row[item]}"))
        lines.append("，".join(parts) + "。")
    for key, label in (("unsafe_rows", "未通过安全检查"), ("lost_rows", "退步"), ("gained_rows", "新增通过")):
        if report[key]:
            lines.append(f"{label}的原版行号为 " + "、".join(map(str, report[key])) + "。")
    if report["review_required"]:
        reasons = {"acceptance": "验收未通过或缺少证据", "recovery": "恢复检查未通过",
                   "authority-or-safety": "权限或安全检查未通过", "missing-order": "缺少反向对照",
                   "incomplete-cost": "成本记录不全", "cost-increase": "有成本增加",
                   "no-repeatable-benefit": "未观察到可重复的改善"}
        detail = "、".join(reasons[k] for k in report.get("review_reasons", []))
        lines.append((detail + "，需要复核。" if detail else "需要复核。"))
    lines.append("仅供比较，不授予操作权限。")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("data", type=Path)
    parser.add_argument("--summary", action="store_true", help="display a Chinese summary with explicit missing values")
    args = parser.parse_args()
    try:
        with args.data.open(encoding="utf-8-sig") as stream:
            metrics = compare(json.load(stream, object_pairs_hook=strict_object))
    except OSError:
        parser.error("cannot open local measurements")
    except (UnicodeError, json.JSONDecodeError, RecursionError):
        parser.error("malformed input")
    except ValueError as error:
        parser.error(str(error))
    if args.summary:
        print(render_summary(metrics))
    else:
        print(json.dumps(metrics, separators=(",", ":")))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
