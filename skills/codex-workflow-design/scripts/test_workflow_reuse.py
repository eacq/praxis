"""Workflow script contract tests. Exercise real readers with isolated synthetic inputs."""
import copy
import json
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import workflow_reuse as reuse


class WorkflowTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(dir=reuse.ARCH)
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.project = self.root / reuse.PROJECT
        self.project.mkdir(parents=True)

    def session(self, name, operations, *, origin=None, settled=True):
        folder = self.root / reuse.SESSIONS / name
        folder.mkdir(parents=True)
        events = []

        def event(kind, **data):
            identity = f"{origin or name}-{len(events)}"
            events.append(dict(id=identity, type=kind, data=data, parentId=events[-1]["id"] if events else None))

        event("session", session_id=name)
        for turn, operation in enumerate(operations, 1):
            enum = operation.lstrip("!")
            event("turn_started", turn=turn, goal="PRIVATE_DATA")
            event("turn_finished", turn=turn, status="failed" if operation.startswith("!") else "passed",
                  operation=enum)
            event("save_point_committed", id=f"point-{origin or name}-{turn}", accepted=True, operation=enum)
        state = dict(model="global-experience-agent", session_id=name, phase="idle", leaf_id=events[-1]["id"],
                     status="settled" if settled else "running")
        (folder / "events.jsonl").write_text("".join(json.dumps(event) + "\n" for event in events), "utf-8")
        (folder / "state.json").write_text(json.dumps(state), "utf-8")
        return folder

    def test_observations_not_attempts_or_copies(self):
        pair = ["StartWork", "RouteOwner"]
        self.session("a", pair * 4)
        self.session("copy", pair, origin="a")
        self.session("retry", ["StartWork", "!VerifyAgent", "RouteOwner"])
        self.session("busy", pair, settled=False)
        self.assertEqual([], reuse.patterns(self.root)["repeats"])
        self.session("b", pair)
        result = reuse.review(self.root)
        self.assertFalse((self.root / reuse.HOME).exists())
        self.assertNotIn("PRIVATE_DATA", json.dumps(result))
        self.assertEqual(1, result["sessions"]["skipped"])
        self.assertEqual(1, len(result["sessions"]["repeats"]))
        repeat = result["sessions"]["repeats"][0]
        self.assertEqual(("start-route", "check-existing", 2),
                         (repeat["asset"], repeat["action"], repeat["sessions"]))

    def test_discontinuous_or_unknown_chain_never_replayed(self):
        for name in ["a", "b"]:
            path = self.session(name, ["StartWork", "RouteOwner"])
            log = path / "events.jsonl"
            log.write_bytes(log.read_bytes().replace(b'"parentId": null', b'"parentId": "missing"'))
            self.session("safe-" + name, ["StartWork", "StoreMemory", "PRIVATE_DATA", "RouteOwner"])
        result = reuse.review(self.root)
        self.assertNotIn("PRIVATE_DATA", json.dumps(result))
        self.assertFalse(result["execution"])
        self.assertEqual(2, result["sessions"]["skipped"])
        self.assertEqual("retain-owner-gates", result["sessions"]["repeats"][0]["action"])

    def test_preferences_version_and_no_command_injection(self):
        key = "batch-practice"
        lead = reuse.suggest("批量检索经验", self.root)["scripts"][0]
        self.assertEqual(key, lead["id"])
        self.assertEqual(64, len(lead["version"]))
        self.assertIsNone(reuse.suggest("禁止脚本，批量检索经验", self.root))
        self.assertIsNone(reuse.suggest("unrelated", self.root))
        reuse.preference(self.root, key, "exclude")
        self.assertIsNone(reuse.suggest("batch search", self.root))
        one = reuse.review(self.root, record=True)
        self.assertEqual(one, reuse.review(self.root, record=True))
        reuse.preference(self.root, key, "prefer")
        self.assertEqual(key, reuse.suggest("脚本化 批量检索经验", self.root)["scripts"][0]["id"])
        two = reuse.review(self.root, record=True)
        self.assertNotEqual(one["snapshot"], two["snapshot"])
        self.assertTrue((self.root / reuse.HOME / (one["snapshot"] + ".json")).is_file())
        reuse.preference(self.root, key, "auto")
        self.assertEqual({}, reuse.choices(self.root))
        with self.assertRaises(ValueError):
            reuse.preference(self.root, "../../run", "prefer")
        self.assertEqual("check-source-and-validator",
                         reuse.suggest("batch search", self.root, self.root)["scripts"][0]["status"])
        (self.root / reuse.HOME / "preferences.json").write_text('{"choices":{},"choices":{}}', "utf-8")
        self.assertEqual([], reuse.suggest("batch search", self.root)["scripts"])

    def test_candidate_versions_consider_risk_and_preserve_original(self):
        path = self.root / reuse.CANDIDATES
        path.mkdir()
        key = "private-release-evidence-verification"
        row = dict(name=key.replace("-", " "), owner="codex-git-operations", inputs=["PRIVATE_DATA"],
                   trigger="PRIVATE_DATA", observed_occurrences=4, risk="ReadOnly",
                   validation="Test-PrivateExperienceReleaseEvidence.ps1")
        source = path / (key + ".json")
        raw = json.dumps(row).encode()
        source.write_bytes(raw)
        (path / "invalid.json").write_text("{}", "utf-8")
        data = reuse.review(self.root, record=True)
        self.assertEqual(raw, source.read_bytes())
        self.assertNotIn("PRIVATE_DATA", json.dumps(data))
        self.assertEqual(["check-record", "requires-explicit-authorization"],
                         [c["action"] for c in data["candidates"]])
        self.assertEqual(key, data["candidates"][1]["asset"])
        self.assertIsNone(data["token_savings"])
        self.assertFalse(data["execution"])

    def test_verified_distinct_tasks_not_retries(self):
        def work(name, proof, state="passed"):
            digest = reuse.history.digest(proof.encode())
            (self.root / name).write_text(proof, "utf-8")
            check = dict(criterion_id="page", status=state, environment="render",
                         evidence=dict(id=name, path=name, sha256=digest))
            return dict(work_item_id=name, project_id="p", requirement_version=1,
                        criteria=[dict(id="page", environment="render")],
                        attempts=[dict(attempt_id=f"a{i}", sequence=i, tool_version="t1",
                                       deliverable_version="v1", checks=[check]) for i in [1, 2]])

        def read_checks(records):
            (self.project / "task-evidence.json").write_text(
                json.dumps(dict(schema_version=1, work_items=records)), "utf-8")
            return reuse.repeated_checks(self.root)

        records = [work("task1", "one"), work("task2", "one"), work("task3", "three", "failed")]
        self.assertFalse(read_checks(records))
        records.append(work("task4", "four"))
        self.assertEqual(2, read_checks(records)[0]["independent_proofs"])
        (self.root / "task4").write_text("changed", "utf-8")
        self.assertFalse(read_checks(records))
        old = work("task4", "four")
        newer = copy.deepcopy(old)
        newer.update(requirement_version=2, attempts=[])
        self.assertFalse(read_checks(records + [newer]))


if __name__ == "__main__":
    unittest.main()
