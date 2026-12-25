"""Find independently checkable later events for a recorded failed operation.

This reader follows only the accepted leaf of an explicitly named local
session. It never resumes sessions, returns raw text, writes evidence or
changes status. A matching operation alone cannot close a business task.
"""
import argparse
from collections import Counter, defaultdict
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import feedback_history as history

SESSIONS = history.PROJECT / "agent-sessions"
OPERATIONS = ("Resume", "StoreMemory", "SearchMemory", "RetrieveContext", "StartWork",
              "CompleteSubagent", "JoinSubagent", "DelegateSubagent", "RouteOwner")
FIELDS = ("component", "symptom", "actual_result", "expected_result", "repair_attempt",
          "verification", "code_location")


def references(item, names):
    """Use literal, complete session identifiers, never a prefix or time alone."""
    parts = " ".join(str(item.get(k) or "") for k in FIELDS)
    words = set(re.findall(r"[a-zA-Z0-9_-]+", parts))
    description = " ".join(str(item.get(k) or "") for k in ("symptom", "expected_result", "component"))
    operations = {op for op in OPERATIONS if re.search(r"(?<![a-z])"+op+r"(?![a-z])", description, re.I)}
    if not operations and re.search(r"恢复.{0,20}(?:保存点|会话)", description):
        operations.add("Resume")
    return words.intersection(names), operations


def accepted_events(root, name):
    state_file = history.local(root, SESSIONS / name / "state.json")
    log_file = history.local(root, SESSIONS / name / "events.jsonl")
    raw = state_file.read_bytes()
    state = history.parse(raw)
    if (state["session_id"] != name or state["model"] != "global-experience-agent" or
            state["status"] != "settled" or state["phase"] != "idle" or state["pending_writes"] != [] or
            state["active_operation"] is not None or state["last_save_point"]["accepted"] is not True):
        raise ValueError("unsettled session")
    events = {}
    last = None
    with log_file.open("rb") as stream:
        for line in stream:
            if not line.strip():
                continue
            event = history.parse(line)
            key = event["id"]
            when = history.timestamp(event["timestamp"])
            if not isinstance(key, str) or not key or key in events or not when or not isinstance(event["data"], dict):
                raise ValueError("ambiguous event")
            last = key
            event["at"] = when
            event["digest"] = history.digest(line.rstrip(b"\r\n"))
            events[key] = event
    if last != state["leaf_id"] or not last or state_file.read_bytes() != raw:
        raise ValueError("unstable leaf")
    path = []
    while last is not None and last != "":
        current = events.pop(last)
        path.append(current)
        last = current["parentId"]
    path.reverse()
    if (path[0]["type"] != "session" or path[0]["data"]["session_id"] != name or
            any(e["type"] == "session" for e in path[1:])):
        raise ValueError("wrong session")
    saved = [v for v in path if v["type"] == "save_point_committed"]
    if (not saved or saved[-1]["data"].get("accepted") is not True or
            saved[-1]["data"]["id"] != state["last_save_point"]["id"]):
        raise ValueError("wrong save point")
    return path, history.digest(raw), len(events)


def eligible(events, after, names, window):
    """Corroborate one requested operation. Never infer a result from timestamps."""
    prior = None
    start = None
    for i, row in enumerate(events):
        kind, data = row["type"], row["data"]
        if kind == "operation_started":
            start = i
        if kind == "save_point_committed":
            prior = row if data.get("accepted") is True else None
        if kind in ("operation_interrupted", "operation_aborted"):
            start = None
            prior = None
        seconds = (row["at"] - after).total_seconds()
        if not 0 < seconds <= window:
            continue
        if (kind == "recovery_completed" and "Resume" in names and prior
                and prior["at"] <= after and data.get("interrupted_operation_marked") is False
                and data.get("resume_boundary") and i and events[i-1]["type"] == "caller_context_changed"):
            yield dict(operation="Resume", seconds=round(seconds, 3), event=row["digest"], save=prior["digest"])
        if kind != "save_point_committed" or not prior or data.get("operation") not in names:
            continue
        if (start is None or events[start]["at"] <= after or i+1 >= len(events)
                or events[i+1]["type"] != "operation_finished" or
                events[i+1]["data"].get("status") != "settled"):
            continue
        op = data["operation"]
        if events[start]["data"].get("mode") != ("Run" if op == "StartWork" else "Continue"):
            continue
        turn = events[start:i]
        matches = [v for v in turn if v["data"].get("operation") == op]
        checks = [v for v in matches if v["type"] == "tool_call_finished"]
        if (len(checks) != 1 or checks[0]["data"].get("is_error") is not False or
                turn[-1]["type"] != "turn_finished" or turn[-1]["data"].get("status") != "passed" or
                turn[-1]["data"].get("operation") != op or
                (op == "StoreMemory" and not any(v["type"] == "agent_memory_stored" for v in turn))):
            continue
        yield dict(operation=op, seconds=round(seconds, 3), event=checks[0]["digest"], save=row["digest"])


def match(root, window=120):
    if not 1 <= window <= 3600:
        raise ValueError("window out of range")
    view = history.run(root)
    if view["issues"]:
        raise ValueError("unresolved ledger input")
    rows = {v["id"]: v for v in view["rows"] if v["status"] != "verified" and
            v["decision"] not in ("reconcile", "architecture-review", "deferred", "classify-legacy")
            and v["override"] != "exclude"}
    folder = history.local(root, SESSIONS)
    names = {p.name for p in folder.iterdir() if re.fullmatch(r"[a-zA-Z0-9_-]{13,160}", p.name)
             and not history.linked(p.lstat()) and p.is_dir()} if folder.is_dir() else set()
    issues, requests, reasons = Counter(), defaultdict(list), Counter()
    visited = set()
    ledger = history.local(root, Path(".codex/errors"))
    for p in history.reports(ledger, issues) if ledger.is_dir() else ():
        raw = p.read_bytes()
        item = history.parse(raw)
        uid = item.get("id")
        if uid not in rows or uid in visited:
            continue
        if history.digest(raw) != rows[uid]["sha256"]:
            raise ValueError("source changed")
        visited.add(uid)
        sessions, ops = references(item, names)
        at = history.timestamp(item.get("updated_at") or item.get("created_at"))
        if len(sessions) != 1:
            reasons["ambiguous" if sessions else "no-explicit-session"] += 1
        elif not ops or not at:
            reasons["operation-or-time-unclear"] += 1
        else:
            requests[sessions.pop()].append((uid, at, ops))
    if issues or set(rows) != visited:
        raise ValueError("unstable ledger")
    results = []
    for name, group in requests.items():
        try:
            events, state_digest, branches = accepted_events(root, name)
        except (OSError, TypeError, ValueError, KeyError, AttributeError, RecursionError):
            reasons["unavailable-or-unsettled"] += len(group)
            continue
        for uid, at, ops in group:
            found = list(eligible(events, at, ops, window))
            if not found:
                reasons["no-corresponding-event"] += 1
                continue
            results.append(dict(id=uid, report=rows[uid]["sha256"], state=state_digest, excluded_events=branches,
                                matches=found, next_step="verify-original-conditions"))
    results.sort(key=lambda row: row["id"])
    used = Counter(hit["event"] for r in results for hit in r["matches"])
    for row in results:
        if any(used[hit["event"]] > 1 for hit in row["matches"]):
            row["shared_evidence"] = True
    return dict(eligible=len(rows), window_seconds=window, candidates=results, skipped=reasons,
                automatic_verification=False, writes=0)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--seconds", type=int, default=120)
    args = parser.parse_args()
    try:
        project = args.root.resolve(strict=True)
        if not project.is_dir():
            raise ValueError("invalid project")
        print(history.encode(match(project, args.seconds)).decode())
    except (OSError, ValueError, TypeError, KeyError, AttributeError, RecursionError):
        sys.exit("Session evidence unavailable")
