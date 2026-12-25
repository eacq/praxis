"""Exercise both record invalidation and case isolation without running the subjects."""
from copy import deepcopy
from functools import lru_cache
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import verify_records as review


class Bindings(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.records = review.load(review.REVIEW)
        current = review.audit(cls.records)
        if current["invalid"]:
            raise ValueError("Check the records before running the negative tests.")
        cls.total = current["count"]
        cls.declarations = review.inventory()
        cls.cached_sha = staticmethod(lru_cache(None)(review.sha))

    def setUp(self):
        self.draft = deepcopy(self.records)
        self.groups = self.draft["suites"]
        self.example = next(iter(self.groups["references"]["cases"].values()))
        # Cache only file reads during deliberate in-memory changes to the candidate.
        self.enterContext(patch.object(review, "sha", self.cached_sha))
        self.enterContext(patch.object(review, "inventory", return_value=self.declarations))

    def test_current(self):
        self.assertGreater(self.total, 0)
        self.assertEqual(review.audit(self.draft)["status"], "passed")

    def test_metadata(self):
        original = self.example.copy()
        for key, value in dict(status="skipped", checks=["ok", "ok "], summary="", case="other",
                               target="skills/../other", owner="other", binding="0" * 64, scope="adapter",
                               sha256="0" * 64, extra=True).items():
            with self.subTest(field=key):
                self.example.clear()
                self.example.update(original)
                self.example[key] = "historical" if original.get(key) == value else value
                self.assert_stale({original["target"]})

    def assert_stale(self, expected):
        result = review.audit(self.draft)
        self.assertEqual(result["status"], "stale")
        self.assertEqual(result["count"], self.total - len(expected))
        self.assertTrue(expected.isdisjoint(item["target"] for item in result["valid"]))

    def test_input_isolation(self):
        for path in (self.example["target"], "scripts/unit_checks/test_references.py",
                     "scripts/unit_checks/probe.py", "scripts/unit_checks/UnitProbe.ps1",
                     "skills/codex-file-organization/scripts/OrganizationPaths.ps1",
                     "knowledge-vault/90-Sources/historical-notes.json"):
            with self.subTest(path=path):
                affected = {row["target"] for group in self.groups.values() for row in group["cases"].values()
                            if path in group["inputs"] or row["target"] == path}
                self.assertTrue(affected)
                def changed(p):
                    return "f" * 64 if p == review.ROOT / path else self.cached_sha(p)
                with patch.object(review, "sha", changed):
                    self.assert_stale(affected)

    def test_disappearing_source(self):
        def missing(path):
            if path == review.ROOT / self.example["target"]:
                raise FileNotFoundError("fixture")
            return self.cached_sha(path)
        with patch.object(review, "sha", missing):
            self.assert_stale({item["target"] for item in self.groups["references"]["cases"].values()})

    def test_no_unknown_or_missing_cases(self):
        cases = self.groups["references"]["cases"]
        all_targets = {item["target"] for item in cases.values()}
        cases["unregistered"] = dict(self.example, case="unregistered")
        self.assert_stale(all_targets)
        cases.pop("unregistered")
        cases.pop(self.example["case"])
        self.assert_stale(all_targets)

    def test_invalid_inventory(self):
        for suites in ({}, dict(self.groups, unregistered={}), {"references": self.groups["references"]}):
            with self.assertRaises(ValueError):
                review.audit(dict(schema_version=1, suites=suites))
        with self.assertRaises(ValueError):
            json.loads('{"suites": {}, "suites": {}}', object_pairs_hook=review.strict_object)

    def test_unregistered_historical_owner(self):
        item = next(iter(self.groups["history"]["cases"].values()))
        self.assertIsNone(item["owner"])
        item["owner"] = "new-owner"
        item["binding"] = review.digest({k: v for k, v in item.items() if k != "binding"})
        self.assert_stale({item["target"]})


if __name__ == "__main__":
    unittest.main()
