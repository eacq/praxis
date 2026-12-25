"""Offline regressions for the review_alignment.py owner handoffs and scoped query."""
from pathlib import Path
import ast
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parents[2] / "scripts")]
import review_alignment as review
import inspect_python_sources


class Alignment(unittest.TestCase):
    def test_two_roles_are_not_two_different_sources(self):
        rows = [dict(path=r"config\one.json", unit_type="functional", content_hash="a"),
                dict(path="config/one.json", unit_type="registered-information", content_hash="a")]
        self.assertEqual({"functional", "registered-information"}, set(review.group(rows)["config/one.json"]["roles"]))
        for changed in (dict(content_hash="b"), dict(unit_type="functional"), dict(path="CONFIG/one.json")):
            with self.assertRaises(ValueError):
                review.group([rows[0], dict(rows[1], **changed)])

    def test_links_and_owner_scopes(self):
        rows = [dict(path="a.py", unit_type="functional", content_hash="1",
                     related_information_units={"path": "a.md"}),
                dict(path="a.md", unit_type="knowledge-information", content_hash="2",
                     related_functional_units=[{"path": "a.py"}])]
        direct, reverse = review.information_links(review.group(rows))
        self.assertEqual({"a.md"}, direct["a.py"])
        self.assertEqual({"a.md"}, reverse["a.py"])
        with self.assertRaises(ValueError):
            review.information_links(review.group(rows[:1]))
        with self.assertRaises(ValueError):
            review.check_routes(dict(registered_review_routes={"absent": ["a.md"]}, reference_only={}),
                                {"owner"}, review.group(rows))

    def test_duplicate_rule_detection_and_import_evidence(self):
        para = "Apply a documented prerequisite and retain the authorization reference. " * 4
        self.assertEqual(1, len(review.repeated_rules({"x": para, "y": para.upper().replace(" ", "  ")})))
        self.assertFalse(review.repeated_rules({"x": "Short label", "y": "Short label"}))
        tree = ast.parse("import math as m\nimport unused\nfrom sibling import probe as p\n"
                         "from other.pkg import unrelated\n# import fake\nm.sqrt(2)\np()\nunrelated()")
        self.assertEqual(["math", "sibling"], inspect_python_sources.used_modules(tree))

    def test_batch_inspects_real_consumers_without_executing_them(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "consumer.py").write_text("import shared\nshared.read()\nraise RuntimeError()", "utf-8")
            row, = inspect_python_sources.inspect_batch(root, ["consumer.py"])
            self.assertEqual(["shared"], row["used_modules"])
            self.assertEqual("passed", row["syntax"]["status"])

    def test_handoff_is_linked_to_consumer_and_validator(self):
        trigger = dict(producer="skills/codex-owner/output.py", consumer="read.py", validator="test_read.py",
                       trigger="local task", acceptance="check")
        cfg = dict(handoffs=dict(work=trigger))
        sources = {trigger["producer"]: "def entry(): pass", "read.py": "import output\noutput.entry()",
                   "test_read.py": "import read\nread.entry()", review.ROOT_GATE: "& python test_read.py"}
        self.assertEqual("linked", review.check_handoffs(cfg, sources.__getitem__)["work"]["state"])
        for key in ("read.py", "test_read.py", review.ROOT_GATE):
            with self.assertRaises(ValueError):
                review.check_handoffs(cfg, {**sources, key: "other" }.__getitem__)

    def test_prose_does_not_establish_a_call(self):
        for text in ("# import worker", "import worker", 'print("worker")'):
            self.assertFalse(review.uses("use.py", text, "worker.py"))
        for text in ("# & (Join-Path $PWD 'Task.ps1')", "$cmd = Join-Path $PWD 'Task.ps1'\n# & $cmd",
                     "Write-Host 'Task.ps1'", "<# & (Join-Path $PWD 'Task.ps1') #>"):
            self.assertFalse(review.uses("use.ps1", text, "Task.ps1"))
        self.assertTrue(review.uses("use.ps1", "$cmd = Join-Path $PWD 'Task.ps1'\n& $cmd", "Task.ps1"))

        ps = "$action = Join-Path $root 'scripts/Action.ps1'\n$output = & powershell -NoProfile -File $action @args"
        self.assertTrue(review.uses("test.ps1", ps, "Action.ps1"))
        self.assertFalse(review.uses("test.ps1", ps.replace("-File", "-Command"), "Action.ps1"))

    def test_broken_links_and_sections(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            (root / "ref.md").write_text("## Only This\n", "utf-8")
            def check(link):
                return review.relative_references(root, "SKILL.md", lambda p:
                    "[see](" + link + ")" if p == "SKILL.md" else (root / p).read_text("utf-8"))
            self.assertEqual({"ref.md"}, check("ref.md#only-this"))
            for link in ("missing.md", "ref.md#gone", "../ref.md", "missing/"):
                with self.assertRaises(ValueError):
                    check(link)

    def test_control_scripts_and_exclusions(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            (root / "scripts/upstream").mkdir(parents=True)
            for name in ("scripts/one.py", "scripts/two.md", "scripts/upstream/three.py"):
                (root / name).write_text("sample", "utf-8")
            policy = dict(exact_paths=[], recursive_roots=[dict(path="scripts", extensions=[".py"])],
                          excluded_path_patterns=["/upstream/"])
            self.assertEqual({"scripts/one.py"}, review.governed_files(root, policy))
        sources = {"test_x.py": "import one\none.action()", "test_y.py": "# import one",
                   "Test-X.ps1": "$src = Get-Content 'scripts/Test-Do.ps1'\nif ($src -notmatch 'yes') { throw }"}
        self.assertEqual({"test_x.py": "call"}, review.control_links("scripts/one.py", sources.get, sources))
        self.assertEqual({"Test-X.ps1": "source-check"},
                         review.control_links("scripts/Test-Do.ps1", sources.get, sources))
        self.assertFalse(review.control_links("scripts/unknown.py", sources.get, sources))

    def test_changed_implementation_needs_a_targeted_check(self):
        row = dict(direct_validator_paths=[], owner_regression_paths=["test_other.py"])
        self.assertTrue(review.validation_gap("action.py", row, {}, lambda p: ""))
        row["direct_validator_paths"] = ["test_action.py"]
        self.assertFalse(review.validation_gap("action.py", row, {}, lambda p: ""))

    def test_shared_evidence_is_not_a_change_to_every_consumer(self):
        def row(links=(), calls=()):
            return dict(dependencies=links, runtime_dependencies=calls)
        units = {"a.py": row(["shared.md"]), "report.py": row(calls=["a.py"]),
                 "shared.md": row(["a.py", "other.py"]), "other.py": row(["shared.md"]),
                 "third.py": row(["test_x.py"])}
        cases = {"a": dict(producer="report.py", consumer="read.py", validator="test_x.py")}
        active, related = review.impact(units, {"a.py"}, cases)
        self.assertEqual(["a.py", "read.py", "report.py"], active)
        self.assertEqual(["shared.md"], related)
        self.assertIn("other.py", review.impact(units, {"shared.md"}, cases)[0])
        self.assertNotIn("other.py", review.impact(units, {"test_x.py"}, cases)[0])

    def test_local_impact_and_persistence(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            for file in ("a", "b", "unrelated"):
                (root / file).write_bytes(b"one")
            versions = {k: review.history.digest(b"one") for k in ("a", "b", "unrelated")}
            units = {k: dict(dependencies=["a"] if k == "b" else [], roles={}) for k in versions}
            data = dict(summary={"snapshot": "snapshot"}, versions=versions, units=units, handoffs={}, findings=[])
            digest = review.record(root, data)
            path = root / review.STORE / "latest.json"
            ts = path.stat().st_mtime_ns
            self.assertEqual(digest, review.record(root, data))
            self.assertEqual(ts, path.stat().st_mtime_ns)
            self.assertEqual(["a", "b"], review.affected(root, ["a"])["affected"])
            self.assertTrue(review.affected(root, ["new"])["complete_review_required"])
            (root / "b").unlink()
            self.assertTrue(review.affected(root, ["b"])["complete_review_required"])
            (root / "b").write_bytes(b"one")
            with self.assertRaises(ValueError):
                review.affected(root, ["../a"])
            (root / "a").write_bytes(b"two")
            with self.assertRaisesRegex(ValueError, "source changed"):
                review.record(root, data)
            path.write_bytes(path.read_bytes().replace(b"unrelated", b"altered"))
            with self.assertRaisesRegex(ValueError, "invalid alignment"):
                review.affected(root, ["b"])


if __name__ == "__main__":
    unittest.main()
