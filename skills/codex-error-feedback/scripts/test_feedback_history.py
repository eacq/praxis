"""Exercise the real reader on isolated, disposable local reports."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import feedback_history as fh
import session_evidence as se


class History(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(dir=fh.ARCH / "artifacts" if (fh.ARCH / "artifacts").is_dir() else fh.ARCH)
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name).resolve()
        self.entry = dict(id="ERR-20260905-10101010", module="codex-error-feedback", component="test",
                          severity="medium", incident_type_id="EFC-INC-001", status="observed",
                          repair_attempt_history=[], symptom="UTF-8 BOM PRIVATE_MARKER",
                          verification="not run", user_report="PRIVATE_MARKER", created_at="2026-09-05T22:00:00Z")
        self.report = self.put("one")
        self.latest = self.root / fh.HISTORY / "current.json"

    def put(self, name, **updates):
        f = self.root / ".codex/errors" / name / "report.json"
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_bytes(fh.encode(dict(self.entry, **updates)))
        return f

    def run_view(self, **opts):
        result = fh.run(self.root, **opts)
        self.assertNotIn(b"PRIVATE_MARKER", fh.encode(result))
        return result

    def choose(self, decision, group=None):
        return self.run_view(apply=True, requested=(decision, None if group else [self.entry["id"]], group))

    def test_read_only_and_repeatable(self):
        self.assertEqual("no-reports", fh.run(self.root / ".codex")["status"])
        view = self.run_view()
        self.assertFalse(self.latest.parent.exists())
        self.assertEqual(view, self.run_view(apply=True))
        stamp = self.latest.stat().st_mtime_ns
        self.assertEqual(view, self.run_view(apply=True))
        self.assertEqual(stamp, self.latest.stat().st_mtime_ns)
        self.assertEqual([], fh.recommend(view, "tomato recipes")["historical"])
        self.assertEqual(0, fh.recommend(view, "resume writing for a job")["matches"])
        self.assertEqual(1, fh.recommend(view, "乱码")["matches"])

    def test_history_is_not_current_verification(self):
        self.put("one", status="verified")
        self.assertEqual("history-only", self.run_view()["rows"][0]["decision"])
        ref = dict(outcome="verified", result="passed", verification="proof", reusable=True)
        self.put("one", status="verified", repair_attempt_history=[ref])
        self.assertEqual(1, len(fh.recommend(self.run_view(), "utf-8")["historical"]))
        self.put("one", status="verified", repair_attempt_history=[ref, {"outcome": "failed"}])
        view = self.run_view()
        self.assertEqual("reconcile", view["rows"][0]["decision"])
        self.assertFalse(fh.recommend(view, "utf-8")["historical"])
        self.put("one", repair_attempt_history=[ref])
        self.assertEqual("reconcile", self.run_view()["rows"][0]["decision"])
        self.put("one", status="fixed")
        self.assertEqual("verify-fix", self.run_view()["rows"][0]["decision"])

    def test_overrides_are_scoped_and_reversible(self):
        original = self.report.read_bytes()
        self.assertEqual("deferred", self.choose("defer")["rows"][0]["decision"])
        self.assertEqual(0, fh.recommend(self.run_view(), "乱码")["matches"])
        self.assertEqual("reproduce", self.choose("auto")["rows"][0]["decision"])
        self.assertTrue(self.choose("priority")["rows"][0]["priority"])
        self.assertEqual(0, fh.recommend(self.choose("exclude"), "乱码")["matches"])
        self.choose("defer")
        self.assertEqual(original, self.report.read_bytes())
        self.put("one", repeat_count=2)
        row = self.run_view()["rows"][0]
        self.assertTrue(row["changed_after_decision"])
        self.assertEqual("investigate", row["decision"])
        totals = self.choose("auto")["totals"]
        self.assertEqual(6, totals["decision_events"])
        self.assertEqual(0, totals["overrides"])
        with self.assertRaises(ValueError):
            self.run_view(apply=True, requested=("defer", ["ERR-20260905-00000000"], None))

    def test_group_cannot_capture_new_members(self):
        self.put("two", id="ERR-20260905-20202020")
        self.put("third", id="ERR-20260905-30303030", origin_project={"name": "other"})
        g = self.run_view()["rows"][0]["group"]
        self.assertEqual(2, self.choose("defer", g)["totals"]["decisions"]["deferred"])
        self.put("four", id="ERR-20260905-40404040")
        self.assertEqual(2, self.run_view()["totals"]["decisions"]["reproduce"])
        self.put("one", architecture_review={"stop_signal": True})
        self.assertEqual("architecture-review", self.choose("defer")["rows"][0]["decision"])

    def test_conflicting_sources_and_incomplete_snapshot(self):
        self.put("copy")
        baseline = self.run_view(apply=True)
        self.assertEqual(2, baseline["rows"][0]["copies"])
        original = self.latest.read_bytes()
        self.put("copy", status="verified")
        self.assertEqual("incomplete", self.run_view(apply=True)["status"])
        self.assertEqual(original, self.latest.read_bytes())
        self.report.write_text('{"a":1,"a":1}', encoding="utf8")
        self.assertIn("invalid-report", self.run_view()["issues"])
        self.assertEqual(original, self.latest.read_bytes())
        self.assertFalse(fh.recommend(self.run_view(), "UTF-8")["historical"])

    def test_inbox_revisions_never_add_reports(self):
        event = dict(status="observed", severity="high", report_metadata=str(self.report),
                     recorded_at="2026-09-05T22:00:00+08:00", experience_system_causality="partial")
        e = self.root / fh.INBOX
        e.parent.mkdir(parents=True, exist_ok=True)
        foreign = dict(event, report_metadata="untrusted://PRIVATE_MARKER")
        resolved = dict(event, recorded_at="2026-09-05T15:00:00Z", status="verified")
        e.write_bytes(b"\n".join(map(fh.encode, [resolved, event, foreign])))
        view = self.run_view()
        self.assertEqual(1, view["totals"]["reports"])
        self.assertEqual(1, view["totals"]["inbox_blockers"])
        self.assertEqual({"linked": 1, "check-at-source": 1, "superseded": 1}, view["totals"]["inbox"])
        self.assertEqual("observed", view["rows"][0]["status"])
        e.write_bytes(fh.encode(event) + b"\n" + fh.encode(dict(event, status="fixed")) + b"\n\n{")
        self.assertEqual({"invalid-event": 1, "ambiguous-event": 1}, self.run_view()["issues"])

    def test_no_untrusted_command_or_path(self):
        self.put("one", module="PRIVATE_MARKER", execution_evidence={"original_command": "PRIVATE_MARKER"})
        result = subprocess.run([sys.executable, "-I", "-B", fh.__file__, "--root", str(self.root), "--query-stdin"],
                                input="PRIVATE_MARKER 乱码".encode(), check=True, capture_output=True)
        self.assertNotIn(b"PRIVATE_MARKER", result.stdout + result.stderr)
        self.assertEqual("project", json.loads(result.stdout)["follow_up"][0]["owner"])
        with self.assertRaises(ValueError):
            fh.local(self.root, Path("../test"))
        self.assertFalse(self.latest.exists())

    def test_guide_and_selectors(self):
        text = (fh.ARCH / fh.GUIDE).read_text("utf-8-sig")
        for i in range(1, len(fh.FAMILIES) + 1):
            self.assertIn(f"| {i:03} |", text)
        for _, _, source, _ in fh.TOPICS:
            self.assertTrue((fh.ARCH / source).is_file(), source)
        self.assertIn("resume", fh.topics("GEA -Mode Resume"))
        self.assertFalse(fh.topics("resume writing 123"))
        self.assertNotIn("resume", fh.topics("polish my resume"))

    def test_script_lookup_uses_maintained_checks(self):
        self.put("one", component="PRIVATE_MARKER/Check-Report.ps1")
        view = self.run_view()
        for query in ("执行check-report.ps1", "核实err-20260905-10101010的结果"):
            result = fh.recommend(view, query)
            self.assertEqual(1, result["matches"])
            self.assertEqual("001", result["checks"][0]["row"])
            self.assertTrue(result["checks"][0]["verify"])
            self.assertNotIn(b"PRIVATE_MARKER", fh.encode(result))
        self.assertFalse(fh.recommend(view, "check-other.ps1")["matches"])

    def test_unnumbered_legacy_is_a_lead_never_accepted(self):
        legacy = dict(self.entry, schema_version=2, status="verified")
        for key in ("id", "incident_type_id"):
            del legacy[key]
        original = fh.encode(legacy)
        self.report.write_bytes(original)
        view = self.run_view()
        item = view["rows"][0]
        self.assertFalse(item["reusable"])
        self.assertEqual("classify-legacy", item["decision"])
        self.assertTrue(item["id"].startswith("ERR-20260905-"))
        self.assertEqual("unclassified", fh.recommend(view, "乱码")["follow_up"][0]["category"])
        self.assertEqual(item["id"], self.run_view()["rows"][0]["id"])
        self.assertEqual(original, self.report.read_bytes())
        self.report.write_bytes(fh.encode(dict(legacy, schema_version=3)))
        self.assertEqual("incomplete", self.run_view()["status"])

    def settled(self):
        name = "PRIVATE_MARKER-session-1"
        self.put("one", symptom="Resume " + name)
        path = self.root / fh.PROJECT / "agent-sessions" / name
        path.mkdir(parents=True)
        self.state = path / "state.json"
        self.events = path / "events.jsonl"
        self.state.write_bytes(fh.encode(dict(session_id=name, model="global-experience-agent",
            status="settled", phase="idle", active_operation=None, pending_writes=[],
            last_save_point=dict(id="save", accepted=True), leaf_id="4")))
        def event(number, parent, kind, data):
            return dict(id=str(number), parentId=parent, type=kind, data=data,
                        timestamp=f"2026-09-05T22:00:0{number}Z")
        self.path = [event(1, None, "session", dict(session_id=name)),
                     event(2, "1", "save_point_committed", dict(id="save", accepted=True)),
                     event(3, "2", "caller_context_changed", {}),
                     event(4, "3", "recovery_completed", dict(interrupted_operation_marked=False,
                                                              resume_boundary="settled"))]
        self.put("one", symptom="Resume " + name, created_at="2026-09-05T22:00:02Z")
        return name

    def audit(self):
        self.events.write_bytes(b"\n".join(map(fh.encode, self.path)))
        snapshot = self.events.read_bytes(), self.state.read_bytes(), self.report.read_bytes()
        result = se.match(self.root)
        self.assertNotIn(b"PRIVATE_MARKER", fh.encode(result))
        self.assertFalse(result["automatic_verification"])
        self.assertEqual(snapshot, (self.events.read_bytes(), self.state.read_bytes(), self.report.read_bytes()))
        self.assertEqual(result["eligible"], len(result["candidates"]) + sum(result["skipped"].values()))
        return result["candidates"]

    def test_one_session_current_leaf_and_time_window(self):
        name = self.settled()
        self.assertEqual("Resume", self.audit()[0]["matches"][0]["operation"])
        self.assertFalse(se.match(self.root, 1)["candidates"])
        self.put("two", id="ERR-20260905-20202020", symptom="Resume " + name, created_at="2026-09-05T22:00:02Z")
        self.assertTrue(all(x["shared_evidence"] for x in self.audit()))
        self.path[-1]["data"]["interrupted_operation_marked"] = True
        self.assertFalse(self.audit())
        self.path[-1]["data"]["interrupted_operation_marked"] = False
        self.path.append(dict(self.path[-1], id="5", parentId="2", type="caller_context_changed", data={}))
        current = fh.parse(self.state.read_bytes())
        self.state.write_bytes(fh.encode(dict(current, leaf_id="5")))
        self.assertFalse(self.audit())  # success on an abandoned branch
        self.path[-1]["parentId"] = "5"
        self.assertFalse(self.audit())

    def test_store_requires_correct_operation_and_actual_write(self):
        name = self.settled()
        self.put("one", symptom="StoreMemory " + name, created_at="2026-09-05T22:00:02Z")
        self.path = self.path[:2]
        for number, (kind, data) in enumerate([
                ("operation_started", dict(mode="Continue")),
                ("agent_memory_stored", {}),
                ("tool_call_finished", dict(operation="StoreMemory", is_error=False)),
                ("turn_finished", dict(operation="StoreMemory", status="passed")),
                ("save_point_committed", dict(id="real", operation="StoreMemory", accepted=True)),
                ("operation_finished", dict(status="settled"))], 3):
            self.path.append(dict(id=str(number), parentId=str(number-1), type=kind,
                                  timestamp=f"2026-09-05T22:00:0{number}Z", data=data))
        state = fh.parse(self.state.read_bytes())
        state.update(leaf_id="8", last_save_point=dict(id="real", accepted=True))
        self.state.write_bytes(fh.encode(state))
        self.assertEqual("StoreMemory", self.audit()[0]["matches"][0]["operation"])
        self.path[3]["type"] = "routing_only"
        self.assertFalse(self.audit())
        self.path[3]["type"] = "agent_memory_stored"
        self.path[4]["data"]["is_error"] = True
        self.assertFalse(self.audit())

    def test_no_resume_by_suffix_unstable_state_or_user_exclusion(self):
        name = self.settled()
        self.choose("exclude")
        self.assertFalse(self.audit())
        self.choose("auto")
        state = fh.parse(self.state.read_bytes())
        self.state.write_bytes(fh.encode(dict(state, pending_writes=["one"])))
        self.assertFalse(self.audit())
        self.state.write_bytes(fh.encode(state))
        self.put("one", symptom="Resume " + name + "-copy", created_at="2026-09-05T22:00:02Z")
        self.assertFalse(self.audit())
        self.put("one", symptom="StoreMemory " + name, created_at="2026-09-05T22:00:02Z")
        self.assertFalse(self.audit())
        self.path.append(self.path[-1])
        self.assertFalse(self.audit())


if __name__ == "__main__":
    unittest.main()
