import hashlib
import json
import sys
import tempfile
import unittest
from datetime import date
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from evaluate_lesson import evaluate, project


class LessonTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.root = Path(temp.name)
        self.addCleanup(temp.cleanup)

        def proof(name):
            path = self.root / (name + ".txt")
            path.write_bytes(name.encode())
            return dict(id=name, path=path.name, sha256=hashlib.sha256(path.read_bytes()).hexdigest())

        self.check = dict(criterion_id="output", environment="local", status="passed", evidence=proof("result"))
        self.attempt = dict(attempt_id="a1", sequence=1, tool_version="t1", deliverable_version="d1", checks=[self.check])
        task = dict(project_id="p", work_item_id="w", requirement_version=1, attempts=[self.attempt],
                    criteria=[dict(id="output", environment="local")])
        self.data = dict(schema_version=1, work_items=[task])
        rule = proof("rule")
        self.obs = dict(project_id="p", work_item_id="w", requirement_version=1, attempt_id="a1",
                        triggered=True, adopted=True, step_id="read-back", rule_sha256=rule["sha256"],
                        evidence=proof("action"))
        self.lesson = dict(lesson_id="l1", project_id="p", step_id="read-back", criterion_id="output",
                           requirement_version=1, tool_version="t1", evidence=rule,
                           scope_sha256=project(self.data, self.root)["work_items"][0]["scope_sha256"],
                           observations=[self.obs])
        self.data["lessons"] = [self.lesson]

    def result(self):
        result = evaluate(self.data, self.root, date(2026, 1, 2))
        self.assertFalse(result["automatic_promotion"])
        self.assertNotIn(".txt", json.dumps(result))
        return result["lessons"][0]

    def status(self):
        return self.result()["observations"][0]["status"]

    def test_adopted_and_recurred(self):
        self.assertEqual(self.status(), "applied-passed")
        self.assertEqual(self.result()["status"], "local-evidence")
        self.check["status"] = "failed"
        self.assertEqual(self.status(), "applied-failed")
        self.assertEqual(self.result()["status"], "review")

    def test_no_opportunity_or_no_adoption(self):
        self.obs.update(triggered=False, adopted=False)
        self.assertEqual(self.status(), "not-triggered")
        self.obs["triggered"] = True
        self.assertEqual(self.status(), "not-adopted")
        self.lesson["observations"] = []
        self.assertEqual(self.result()["status"], "pending")

    def test_missing_action_or_unsafe_inference(self):
        self.obs["step_id"] = "not-the-protection"
        self.assertEqual(self.status(), "pending")
        self.obs.update(step_id="read-back", evidence=self.lesson["evidence"])
        self.assertEqual(self.status(), "pending")
        del self.obs["evidence"]
        self.assertEqual(self.status(), "pending")

    def test_incomplete_check_and_changed_proof(self):
        self.check["status"] = "partial"
        self.assertEqual(self.status(), "applied-unverified")
        self.check["status"] = "passed"
        (self.root / "result.txt").write_text("changed")
        self.assertEqual(self.status(), "applied-unverified")

    def test_wrong_project_tool_scope_or_revision(self):
        for key, value in (("project_id","other"),("requirement_version",2),("rule_sha256","0"*64)):
            saved = self.obs[key]
            self.obs[key] = value
            self.assertEqual(self.status(), "out-of-scope")
            self.obs[key] = saved
        self.attempt["tool_version"] = "t2"
        self.assertEqual(self.status(), "out-of-scope")
        self.attempt["tool_version"] = "t1"
        self.data["work_items"][0]["criteria"][0]["environment"] = "other"
        self.assertEqual(self.status(), "out-of-scope")

    def test_expired_or_changed_instruction(self):
        self.lesson["expires_on"] = "2026-01-02"
        self.assertEqual(self.status(), "expired")
        del self.lesson["expires_on"]
        (self.root / "rule.txt").write_text("replacement")
        self.assertEqual(self.status(), "expired")

    def test_duplicate_and_conflicting_uses(self):
        self.lesson["observations"].append(dict(self.obs))
        self.assertEqual(self.result()["counts"], {"applied-passed": 1})
        self.lesson["observations"][-1]["adopted"] = False
        with self.assertRaises(ValueError):
            self.result()


if __name__ == "__main__":
    unittest.main()
