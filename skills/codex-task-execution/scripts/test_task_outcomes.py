import copy
import hashlib
import json
import tempfile
import unittest
from pathlib import Path

from task_outcomes import project, unique_object


class TaskOutcomeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.source = self.root / "private-receipt.txt"
        self.source.write_bytes(b"local test data")
        self.proof = dict(path=self.source.name, sha256=hashlib.sha256(self.source.read_bytes()).hexdigest(), id="e1")
        self.check = dict(criterion_id="c1", environment="offline", evidence=self.proof, status="passed")
        self.attempt = dict(attempt_id="a1", sequence=1, deliverable_version="v1", checks=[self.check])
        self.item = dict(project_id="alpha", work_item_id="regression", requirement_version=1,
                         criteria=[dict(id="c1", environment="offline")], attempts=[self.attempt])
        self.data = dict(schema_version=1, work_items=[self.item])

    def result(self):
        return project(self.data, self.root)

    def status(self):
        return self.result()["work_items"][-1]["acceptance"]["status"]

    def test_offline_only_excludes_unrequested_machine_check(self):
        self.item["criteria"].append(dict(id="machine", environment="machine", required=False))
        self.assertEqual(self.status(), "passed")
        self.assertNotIn("private", json.dumps(self.result()))

    def test_launcher_zero_does_not_override_missing_native_output(self):
        self.item["criteria"].append(dict(id="stock", environment="native"))
        self.attempt["checks"].append(dict(self.check, criterion_id="stock", environment="native", status="failed"))
        self.assertEqual(self.status(), "failed")

    def test_partial_inventory_and_pilot_without_activation(self):
        self.check["status"] = "partial"
        self.assertEqual(self.status(), "partial")
        self.check["status"] = "passed"
        self.item["criteria"].append(dict(id="activate", environment="production"))
        self.assertEqual(self.status(), "partial")

    def test_wrong_scope_and_absent_or_changed_proof(self):
        self.check["environment"] = "other"
        self.assertEqual(self.status(), "unverified")
        self.check["environment"] = "offline"
        self.source.write_bytes(b"replacement")
        self.assertEqual(self.status(), "unverified")
        self.source.unlink()
        self.assertEqual(self.status(), "unverified")
        self.check.pop("evidence")
        self.assertEqual(self.status(), "unverified")

    def test_failed_attempt_preserved_on_retry_across_sessions(self):
        first = copy.deepcopy(self.item)
        first["attempts"][0]["checks"][0]["status"] = "failed"
        self.attempt.update(attempt_id="a2", sequence=2)
        self.data["work_items"].extend([first, copy.deepcopy(self.item)])
        result = self.result()
        self.assertEqual((result["work_item_count"], result["attempt_count"]), (1, 2))
        self.assertEqual(result["work_items"][0]["retries"], 1)
        self.assertEqual(result["work_items"][0]["attempts"][0]["checks"][0]["status"], "failed")
        self.assertEqual(self.status(), "passed")

    def test_uncovered_replacement_and_new_requirement(self):
        self.item["attempts"].append(dict(attempt_id="a2", sequence=2, deliverable_version="v2", checks=[]))
        self.assertEqual(self.status(), "unverified")
        self.data["work_items"].append(dict(self.item, requirement_version=2, attempts=[]))
        self.assertEqual([r["current"] for r in self.result()["work_items"]], [False, True])
        self.assertEqual(self.status(), "unverified")

    def test_retry_cannot_silently_reuse_older_success(self):
        self.item["attempts"].append(dict(self.attempt, attempt_id="a2", sequence=2, checks=[]))
        self.assertEqual(self.status(), "unverified")

    def test_same_item_in_two_projects(self):
        self.data["work_items"].append(dict(self.item, project_id="beta"))
        self.assertEqual(self.result()["work_item_count"], 2)

    def test_conflicting_duplicates_and_ambiguous_order_are_rejected(self):
        changed = copy.deepcopy(self.item)
        self.data["work_items"].append(changed)
        changed["attempts"][0]["checks"][0]["status"] = "failed"
        with self.assertRaises(ValueError):
            self.result()
        changed["attempts"][0]["attempt_id"] = "conflict"
        with self.assertRaises(ValueError):
            self.result()
        changed["criteria"][0]["environment"] = "new-scope"
        with self.assertRaises(ValueError):
            self.result()

    def test_invalid_requirements_and_unsafe_proof_paths(self):
        for path in ("../private", "/outside-root", "C:\\private", "file:stream"):
            self.proof["path"] = path
            with self.assertRaises(ValueError):
                self.result()
        self.item["criteria"] = []
        with self.assertRaises(ValueError):
            self.result()
        with self.assertRaises(ValueError):
            json.loads('{"a":0,"a":1}', object_pairs_hook=unique_object)


if __name__ == "__main__":
    unittest.main()
