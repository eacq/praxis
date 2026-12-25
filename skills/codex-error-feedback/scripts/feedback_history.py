"""Read-only decisions over canonical error reports. Never execute a recorded command.

The optional local snapshot is a projection. A user decision changes routing or
reuse only. Neither the projection nor its journal can verify a repair.
"""
from __future__ import annotations

import argparse
import contextlib
import hashlib
import json
import os
import re
import stat
import sys
import tempfile
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path

ID = re.compile(r"ERR-[0-9]{8}-[0-9A-F]{8}")
STATUS = ("observed", "fixed", "triaged", "candidate", "verified")
SEVERITY = ("critical", "high", "medium", "low", "info")
CHOICES = ("priority", "recheck", "defer", "exclude", "auto")
PROJECT = Path(".codex/project")
HISTORY = PROJECT / "error-history"
INBOX = PROJECT / "incoming-error-feedback.jsonl"
ARCH = Path(__file__).resolve().parents[3]
GUIDE = "docs/troubleshooting/README.md"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def encode(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=True, separators=(",", ":")).encode()


def fingerprint(*values):
    return digest(encode(values))


def unique(pairs):
    result = dict(pairs)
    if len(result) != len(pairs):
        raise ValueError("duplicate field")
    return result


def parse(raw):
    value = json.loads(raw.decode("utf-8-sig"), object_pairs_hook=unique,
                       parse_constant=lambda _: (_ for _ in ()).throw(ValueError("number")))
    if not isinstance(value, dict):
        raise ValueError("object required")
    return value


def linked(info):
    return stat.S_ISLNK(info.st_mode) or getattr(info, "st_file_attributes", 0) & 0x400


def local(root, relative):
    if relative.is_absolute() or relative.drive or ".." in relative.parts:
        raise ValueError("nonlocal input")
    path = root
    for part in relative.parts:
        path /= part
        try:
            if linked(path.lstat()):
                raise ValueError("linked input")
        except FileNotFoundError:
            break
    return root / relative


def optional(path):
    try:
        return path.read_bytes()
    except FileNotFoundError:
        return b""


def timestamp(text):
    if not isinstance(text, str):
        return None
    try:
        value = datetime.fromisoformat(text.replace("Z", "+00:00"))
        return value.astimezone(timezone.utc) if value.tzinfo else None
    except (ValueError, OverflowError):
        return None


def reports(folder, issues):
    # os.walk may silently drop unreadable or linked directories. Never follow
    # links, including Windows junctions, or report incomplete coverage as clean.
    with os.scandir(folder) as entries:
        for entry in entries:
            try:
                if linked(entry.stat(follow_symlinks=False)):
                    issues["linked-input"] += 1
                elif entry.is_dir(follow_symlinks=False):
                    yield from reports(Path(entry.path), issues)
                elif entry.name.casefold() == "report.json":
                    if not entry.is_file(follow_symlinks=False):
                        raise ValueError("not regular")
                    yield Path(entry.path)
            except (ValueError, OSError):
                issues["unreadable-entry"] += 1


def normalize(value):
    return " ".join(value.casefold().split()) if isinstance(value, str) else ""


def reference(value):
    # Only compare with paths enumerated under this root. Never open a path
    # supplied by a report, an inbox message or a stored decision.
    value = value.replace("\\", "/")
    return digest((value.casefold() if os.name == "nt" else value).encode())


def read_inbox(root, paths, issues):
    raw = optional(local(root, INBOX))
    events, groups = [], defaultdict(list)
    for n, line in enumerate(raw.splitlines(), 1):
        if not line.strip():
            continue
        event = dict(line=n, sha256=digest(line), disposition="invalid")
        events.append(event)
        try:
            data = parse(line)
            path = data["report_metadata"]
            stamp = timestamp(data["recorded_at"])
            severity = normalize(data.get("severity"))
            if not isinstance(path, str) or not path.strip() or not stamp:
                raise ValueError("missing key")
            if data["status"] not in STATUS or severity not in SEVERITY:
                raise ValueError("invalid event")
            ref = reference(path)
            blocking = severity in SEVERITY[:2] and data["status"] not in ("fixed", "verified") and (
                data.get("experience_system_causality") in ("suspected", "partial", "primary", "verified"))
            fixture = (re.search(r"/\.runtime/tmp/error-feedback-recurrence-[a-f0-9]{32}/", path.replace("\\", "/"), re.I)
                       and (data.get("module"), data.get("component")) in
                       (("test", "regression"), ("codex-self-evolution", "utf8-runtime-boundary")))
            source = "local" if ref in paths else "fixture" if fixture else "external"
            event.update(source=source, report_id=paths.get(ref), ref=ref, status=data["status"],
                         severity=severity, recorded=stamp.isoformat(), blocking=blocking)
            groups[ref].append(event)
        except (ValueError, KeyError, TypeError, OverflowError, RecursionError):
            issues["invalid-event"] += 1
    for group in groups.values():
        group.sort(key=lambda e: (e["recorded"], e["line"]))
        last = group[-1]
        for event in group[:-1]:
            event["disposition"] = "superseded"
        if any(e["recorded"] == last["recorded"] and (e["status"], e["blocking"]) !=
               (last["status"], last["blocking"]) for e in group):
            issues["ambiguous-event"] += 1
            last["disposition"] = "conflict"
            last["blocking"] = any(e["blocking"] for e in group if e["recorded"] == last["recorded"])
        else:
            last["disposition"] = {"local": "linked", "fixture": "test-only",
                                   "external": "check-at-source"}[last["source"]]
    return events, digest(raw)


# A topic selects a preventive check, never a root cause. Only search observed
# fields. In particular the default verification, causes and lesson text are
# boilerplate, unsuitable for issue identity or recommendation.
TOPICS = (
    ("resume", r"-mode\s+resume\b|\bresume (?:operation|session|invocation|requires|agent)|(?:gea|agent|session)\b.{0,60}\bresume\b|恢复会话|恢复保存点|接续会话", "skills/codex-self-evolution/references/executable-agent-harness.md",
     "Resume is a mode. Verify the registered root, the original SessionId and StateRoot, and the Apply switch before resuming."),
    ("powershell-arguments", r"parameter cannot be found|cannot (?:bind|validate) argument|ambiguous parameter|positional parameter|named parameter|unsupported (?:help )?parameter|parameter binding|参数绑定|找不到.{0,30}参数|参数名|参数集|validateset",
     "docs/troubleshooting/README.md", "Check the actual parameter block and parameter sets. Pass arrays in one PowerShell process."),
    ("utf8", r"\butf-?8\b|\bbom\b|乱码|编码边界", "scripts/Test-CodexUtf8Boundary.ps1",
     "Check raw bytes at both process boundaries. Test data and PowerShell source separately with the target interpreter."),
    ("powershell-json", r"convert(?:to|from)-json|jsonl|json\.parse|jsondecodeerror|json (?:pars|decod)|json解析|json 解析",
     "docs/troubleshooting/README.md", "Keep JSON separate from diagnostics. Test empty, singleton and malformed input and preserve line numbers."),
    ("graph", r"index_repository|codebase.memory|代码图谱", "skills/codex-self-evolution/subskills/mcp-startup-preflight/SKILL.md",
     "Resolve the registered root and name. Check the included paths and confirm callers in current source."),
    ("git-scope", r"git (?:status|diff|add|commit|push)|暂存区|暂存范围", "skills/codex-git-operations/SKILL.md",
     "Compare the intended paths, working tree and index independently. A local verification never authorizes publication."),
    ("ppt", r"\bpptx?\b|powerpoint|幻灯片|演示文稿", "docs/LOCAL-UNIT-CHECKS.md",
     "Check ordered slide and image relationships, the rendered pages and the last intact deliverable separately."),
    ("timing", r"(?:task|wall)[-_ ](?:timing|clock)|耗时|计时|token usage|token_count", "skills/codex-self-evolution/subskills/resource-economy/SKILL.md",
     "Match the task and measured interval. Keep retries, missing counters, wait and quality checks visible."),
    ("admission", r"terminology|术语准入|术语归一", "skills/codex-architecture-iteration/references/architecture-gates.md",
     "Inspect review status and drift independently. Check every identity against the same snapshot before admission."),
    ("feedback", r"error.feedback|错误反馈|错误积压|历史反馈|历史记录|反馈积压", "skills/codex-error-feedback/SKILL.md",
     "Check the current report and last attempt. Distinguish inbox updates, copies, actual repeats and scoped proof."),
)
PATTERNS = [(key, re.compile(pattern, re.I)) for key, pattern, _, _ in TOPICS]

# Keyed to the maintained triage table. These are retrieval triggers for all
# eighteen families, not a replacement for the owner's incident classifier.
FAMILIES = (
    r"utf-?8|乱码|编码异常|字节序|\bbom\b",
    r"transport closed|connection reset|连接中断|连接重置",
    r"time.?out|timed out|超时|卡住",
    r"permission denied|access denied|权限不足|无权访问",
    r"序列化|解析失败|jsonl|json 解析|convertfrom-json|parsererror|syntaxerror",
    r"验收失败|验证失败|校验失败|validation (?:error|failed)|failed validation",
    r"git (?:status|diff|add|push|commit)|暂存区|版本回退",
    r"not found|no such file|找不到路径|路径不存在|路径错误|文件缺失",
    r"状态冲突|状态不一致|state conflict|stale state",
    r"并发|文件锁|锁冲突|deadlock|file lock",
    r"依赖缺失|缺少依赖|虚拟环境|找不到模块|modulenotfounderror|importerror",
    r"凭据泄露|隐私泄露|credential leak",
    r"用量统计|计时|token usage",
    r"文档同步|契约校验|说明文档|readme sync",
    r"界面布局|渲染|截图|缺图|screenshot|rendering",
    r"恢复会话|路由错误|生命周期|任务接续|startwork|routeowner|retrievecontext",
    r"重复行|空值|缺测|数据质量|data quality",
    r"结果错误|逻辑错误|计算错误|wrong result|incorrect result",
)


def categories(query):
    return [f"EFC-INC-{i:03}" for i, p in enumerate(FAMILIES, 1) if re.search(p, query, re.I)]


def topics(text):
    return [name for name, pattern in PATTERNS if pattern.search(text)]


def script_refs(text):
    # File names are compared locally. Keep private component labels out of results.
    names = re.findall(r"[a-z0-9_-][a-z0-9._-]{1,128}\.(?:ps1|py|[cm]?js|ts|cmd|cs)(?![a-z0-9])",
                       text.casefold())
    return sorted({fingerprint("file", name) for name in names[:12]})


def preventive_steps(category):
    """Only the current, known troubleshooting table may supply prose."""
    number = category[-3:]
    result = dict(topic=category, source=GUIDE, row=number)
    try:
        text = local(ARCH, Path(GUIDE)).read_text(encoding="utf-8-sig")
        for line in text.splitlines():
            if line.startswith(f"| {number} |"):
                fields = [s.strip() for s in line.strip("|").split("|")]
                if len(fields) == 4:
                    result.update(check=fields[2][:240], verify=fields[3][:240])
                    break
    except (ValueError, OSError):
        pass
    return result


def disposition(x, last, urgent, repeats):
    status = x["status"]
    outcome = last.get("outcome")
    if (x.get("architecture_review") or {}).get("stop_signal"):
        return "architecture-review"
    if status == "verified":
        if outcome and outcome != "verified":
            return "reconcile"
        if outcome == "verified" and last.get("reusable") is True and (
                normalize(last.get("verification")) and normalize(last.get("result"))):
            return "historical-proof"
        return "history-only"
    if outcome == "verified":
        return "reconcile"
    if status == "candidate":
        return "candidate-review"
    if status == "fixed" or outcome == "succeeded-unverified":
        return "verify-fix"
    if repeats or urgent:
        return "investigate"
    if status == "observed" and outcome == "failed" and (
            normalize(x.get("features")).startswith("failure kind:") and
            "captured automatically" in normalize(x.get("features")) and
            normalize(x.get("repair_result")) == "the attempt did not complete the expected result."):
        # A failed tool invocation is real evidence, but does not establish an
        # outstanding product defect. Trigger a guard when the task recurs.
        kind = normalize(x["features"]).split(".", 1)[0]
        return "guard-on-use" if kind in ("failure kind: command", "failure kind: tool") else "replay-on-use"
    return "reproduce"


def legacy_identity(x, path):
    """Project a schema 2 record using the owner's stable ID convention.

    Only the original writer may backfill classifications or certify repairs.
    """
    stamp = timestamp(x.get("created_at"))
    fields = [normalize(x.get(k)) for k in ("module", "component", "symptom")]
    if not stamp or not all(fields) or path is None:
        raise ValueError("incomplete legacy input")
    date = stamp.strftime("%Y%m%d")
    tokens = [re.sub(r"[\W_]+", " ", t).strip() for t in fields]
    key = "|".join((date, *tokens, path.parent.name))
    return "ERR-" + date + "-" + digest(key.encode())[:8].upper()


def summarize(x, raw, path=None, owners=None):
    legacy = (type(x.get("schema_version")) is int and x["schema_version"] == 2
              and "id" not in x and "incident_type_id" not in x)
    if legacy:
        x = dict(x, id=legacy_identity(x, path), incident_type_id="unclassified")
    uid, status, category = x["id"], x["status"], x["incident_type_id"]
    severity = normalize(x.get("severity"))
    if (not ID.fullmatch(uid) or status not in STATUS or severity not in SEVERITY or
            (not legacy and not re.fullmatch("EFC-INC-(?:00[1-9]|01[0-8])", category))):
        raise ValueError("invalid report")
    module, component = normalize(x["module"]), normalize(x["component"])
    if not module or not component:
        raise ValueError("missing scope")
    attempts = x.get("repair_attempt_history") or []
    if not isinstance(attempts, list) or any(not isinstance(item, dict) for item in attempts):
        raise ValueError("invalid attempts")
    last = attempts[-1] if attempts else {}
    repeats = x.get("repeat_count", 0)
    if type(repeats) != int or repeats < 0:
        raise ValueError("invalid repeats")
    repeated = repeats > 1 or bool(x.get("repeat_history"))
    urgent = severity in SEVERITY[:2]
    route = disposition(x, last, urgent, repeated)
    date = timestamp(x.get("updated_at") or x.get("created_at"))
    if legacy and route != "architecture-review":
        route = "classify-legacy"
    if owners is None:
        owners = {}
    if module not in owners:
        owners[module] = module if re.fullmatch("codex-[a-z0-9-]{2,55}", module) and (
            ARCH / "skills" / module / "SKILL.md").is_file() else "project"
    owner = owners[module]
    origin = x.get("origin_project") or {}
    scope = fingerprint(origin.get("path_hash") or normalize(origin.get("name")), module, component)
    text = " ".join(normalize(x.get(k))[:650] for k in ("component", "symptom", "actual_result"))
    incident_topics = topics(text)
    group = fingerprint(scope, category, incident_topics[:1])
    confirmed = (x.get("root_cause_status") == "confirmed" and normalize(x.get("root_cause_signature"))
                 and x.get("root_cause_family") != "undetermined-cause")
    return dict(id=uid, sha256=digest(raw), status=status, severity=severity,
                guide=GUIDE, guide_row=None if legacy else category[-3:],
                owner=owner, scope=scope, category=category, group=group, topics=incident_topics,
                files=script_refs(component), proof_type="execution" if route == "historical-proof" and
                isinstance(last.get("execution_evidence"), dict) and last["execution_evidence"].get("direct_regression")
                else "record" if route == "historical-proof" else None,
                cause_ref=fingerprint(scope, x["root_cause_signature"]) if confirmed else None,
                updated=date.date().isoformat() if date else None, repeated=repeated,
                attempts=len(attempts), decision=route, automatic=route, priority=urgent or repeated,
                reusable=route == "historical-proof", override=None)

def inventory(root):
    issues, rows, paths = Counter(), {}, {}
    owners = {}
    ledger = local(root, Path(".codex/errors"))
    if ledger.exists():
        for path in reports(ledger, issues):
            try:
                raw = path.read_bytes()
                item = summarize(parse(raw), raw, path, owners)
                uid = item["id"]
                paths[reference(str(path))] = uid
                if uid not in rows:
                    rows[uid] = item
                elif rows[uid]["sha256"] != item["sha256"]:
                    issues["conflicting-copy"] += 1
                    rows[uid].update(decision="reconcile", automatic="reconcile", reusable=False, priority=True)
                else:
                    rows[uid]["copies"] = rows[uid].get("copies", 1) + 1
            except (OSError, ValueError, KeyError, TypeError, AttributeError, RecursionError, OverflowError):
                issues["invalid-report"] += 1
    events, inbox_sha = read_inbox(root, paths, issues)
    for event in events:
        if event["disposition"] != "linked":
            continue
        row = rows[event["report_id"]]
        if event["status"] != row["status"]:
            event["source_status"] = row["status"]
            if event["blocking"]:
                row.update(decision="reconcile", automatic="reconcile", reusable=False, priority=True)
    return rows, events, issues, inbox_sha


def journal(path):
    if not path.exists():
        return []
    history = parse(path.read_bytes())["changes"]
    if not isinstance(history, list):
        raise ValueError("invalid journal")
    for index, entry in enumerate(history, 1):
        if (entry["sequence"] != index or entry["decision"] not in CHOICES or
                not timestamp(entry["at"]) or not isinstance(entry["targets"], dict) or not entry["targets"] or
                any(not ID.fullmatch(uid) or not re.fullmatch("[a-f0-9]{64}", sha)
                    for uid, sha in entry["targets"].items())):
            raise ValueError("invalid decision")
    return history


def apply_decisions(rows, changes):
    latest = {}
    for change in changes:
        for uid, expected in change["targets"].items():
            latest[uid] = change["decision"], expected
    unmatched = 0
    for uid, (action, expected) in latest.items():
        if action == "auto":
            continue
        if uid not in rows:
            unmatched += 1
            continue
        item = rows[uid]
        item["override"] = action
        if expected != item["sha256"]:
            # A changed source invalidates stale deferrals. The original
            # choice remains visible, and exclusions still prevent reuse.
            item["changed_after_decision"] = True
            if action == "defer":
                item["priority"] = True
                continue
        if action == "exclude":
            item["reusable"] = False
        if action in ("priority", "recheck"):
            item["priority"] = True
        if action == "recheck":
            item["reusable"] = False
        if item["automatic"] not in ("architecture-review", "reconcile"):
            if action == "recheck":
                item["decision"] = "reproduce"
            elif action == "defer":
                item.update(decision="deferred", reusable=False)
    return unmatched


def order(item):
    return (item["override"] not in ("priority", "recheck"), not item["priority"],
            SEVERITY.index(item["severity"]), not item["repeated"],
            item["updated"] or "", item["id"])


def project(root, choices=(), requested=None):
    rows, events, issues, inbox_sha = inventory(root)
    if requested:
        action, ids, group = requested
        if issues or action not in CHOICES or not (bool(ids) ^ bool(group)):
            raise ValueError("require a complete inventory and precisely one selector")
        if group:
            ids = [item["id"] for item in rows.values() if item["group"] == group]
        if not ids or len(ids) != len(set(ids)) or not set(ids) <= set(rows):
            raise ValueError("selector missing or ambiguous")
        choices.append(dict(sequence=len(choices) + 1, decision=action,
                            at=datetime.now(timezone.utc).isoformat(),
                            targets={uid: rows[uid]["sha256"] for uid in ids}))
    unmatched = apply_decisions(rows, choices)
    counts = Counter(r["decision"] for r in rows.values())
    actions = sorted(rows.values(), key=order)
    groups = defaultdict(list)
    for item in actions:
        groups[item["group"]].append(item["id"])
    tallies = dict(reports=len(rows), source_status=Counter(r["status"] for r in actions),
                   decisions=counts, groups=len(groups), repeated=sum(r["repeated"] for r in actions),
                   inbox_events=len(events), inbox=Counter(e["disposition"] for e in events),
                   inbox_blockers=sum(e.get("blocking", False) and e["disposition"] != "superseded" for e in events),
                   decision_events=len(choices), overrides=sum(bool(r["override"]) for r in actions),
                   absent_overrides=unmatched)
    return dict(schema_version=1, status="incomplete" if issues else "ok" if rows else "no-reports",
                source_digest=fingerprint(sorted((r["id"], r["sha256"]) for r in actions), inbox_sha),
                issues=issues, totals=tallies, rows=actions, events=events, groups=groups)


def recommend(data, query):
    """Expose bounded guidance and safe locators, not free text from old reports."""
    query = query[:4096]
    names = topics(query)
    categories_found = categories(query)
    if re.search("绑定参数|传参错误|参数不匹配", query) and "powershell-arguments" not in names:
        names.append("powershell-arguments")
    for phrase, category in (("提交代码|版本提交", "007"), ("经验复用|接续对话", "016"),
                             ("文档排版|演示文稿", "015"), ("外部依赖", "011")):
        if re.search(phrase, query) and "EFC-INC-" + category not in categories_found:
            categories_found.append("EFC-INC-" + category)
    files = set(script_refs(query))
    owners = set(re.findall(r"\bcodex-[a-z0-9-]+\b", query.lower()))
    explicit = set(ID.findall(query.upper()))
    relevant = [r for r in data["rows"] if r["id"] in explicit or
                (r["override"] != "exclude" and r["decision"] != "deferred" and (
                    files.intersection(r["files"]) or
                    set(names).intersection(r["topics"]) or r["category"] in categories_found
                    or r["owner"] in owners))]
    result = dict(status=data["status"], matches=len(relevant), checks=[], historical=[], follow_up=[])
    if data["issues"]:
        result.update(status="incomplete", issues=data["issues"])
        return result
    for name, _, source, check in TOPICS:
        if name in names and (ARCH / source).is_file() and len(result["checks"]) < 3:
            result["checks"].append(dict(topic=name, source=source, check=check))
    seen = set()
    for r in sorted(relevant, key=lambda item: (item["id"] not in explicit,
                     item["override"] not in ("priority", "recheck"),
                     -len(files.intersection(item["files"])),
                     -(item["owner"] in owners), -len(set(item["topics"]).intersection(names)),
                     -(item["category"] in categories_found), item["proof_type"] != "execution", order(item))):
        key = "historical" if r["reusable"] else "follow_up"
        if (r["decision"] == "history-only" and r["id"] not in explicit) or len(result[key]) >= 2 or (key, r["group"]) in seen:
            continue
        seen.add((key, r["group"]))
        result[key].append({k: r[k] for k in ("id", "owner", "category", "decision", "override", "proof_type")})
        if (r["id"] in explicit or files.intersection(r["files"])) and r["category"] != "unclassified":
            if r["category"] not in categories_found and r["override"] != "exclude":
                categories_found.append(r["category"])
    for category in categories_found[:2]:
        if len(result["checks"]) < 3:
            result["checks"].append(preventive_steps(category))
    return result


def write(path, value):
    raw = encode(value) + b"\n"
    if optional(path) == raw:
        return
    fd, name = tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(raw)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(name, path)
    finally:
        Path(name).unlink(missing_ok=True)


@contextlib.contextmanager
def writer(directory):
    directory.mkdir(parents=True, exist_ok=True)
    path = local(directory, Path("writer.lock"))
    with path.open("a+b") as stream:
        stream.seek(0)
        if os.name == "nt":
            import msvcrt
            msvcrt.locking(stream.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(stream, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield


def run(root, *, apply=False, requested=None):
    if requested and not apply:
        raise ValueError("override requires apply")
    directory = local(root, HISTORY)
    with writer(directory) if apply else contextlib.nullcontext():
        log = local(directory, Path("decisions.json"))
        changes = journal(log)
        data = project(root, changes, requested)
        if apply and data["status"] == "ok":
            target = local(directory, Path("current.json"))
            if requested:
                write(log, {"changes": changes})
            write(target, data)
        return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--apply", action="store_true", help="persist the local view")
    parser.add_argument("--decision", choices=CHOICES)
    parser.add_argument("--id", action="append")
    parser.add_argument("--group")
    parser.add_argument("--query-stdin", action="store_true", help="UTF-8 query, no original text in response")
    parser.add_argument("--detail", action="store_true")
    args = parser.parse_args()
    if (args.id or args.group) and not args.decision:
        parser.error("selectors require a decision")
    if args.query_stdin and (args.apply or args.detail):
        parser.error("lookup is always read-only")
    request = (args.decision, args.id, args.group) if args.decision else None
    root = args.root.resolve(strict=True)
    if not root.is_dir():
        raise ValueError("not a directory")
    data = run(root, apply=args.apply, requested=request)
    if args.query_stdin:
        result = recommend(data, sys.stdin.buffer.read(32768).decode("utf-8-sig"))
    elif args.detail:
        result = data
    else:
        result = {k: data[k] for k in ("status", "source_digest", "issues", "totals")}
    if request and not args.detail:
        targets = set(args.id or data["groups"][args.group])
        result["selected"] = [{k: row[k] for k in ("id", "automatic", "decision", "override", "reusable")}
                              for row in data["rows"] if row["id"] in targets]
    print(encode(result).decode())
    return 1 if data["issues"] else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, AttributeError, TypeError, RecursionError) as exc:
        print(json.dumps({"status": "unavailable", "error": type(exc).__name__}))
        sys.exit(2)
