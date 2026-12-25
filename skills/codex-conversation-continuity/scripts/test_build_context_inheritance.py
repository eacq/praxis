import argparse
import unittest

from build_context_inheritance import render


class ContextInheritanceBudgetTests(unittest.TestCase):
    def _records(self, count: int):
        records = [{"type": "session_meta", "payload": {"id": "fixture"}}]
        for index in range(count):
            records.append({
                "type": "compacted",
                "payload": {"window_number": index + 1, "previous_window_id": f"p{index}",
                            "window_id": f"w{index}",
                            "message": "# Decision\n- retained constraint " + ("x" * 400)},
            })
        return records

    def test_tight_budget_reports_omissions(self):
        args = argparse.Namespace(current_before=None, current_after=None, max_chars=1000, per_block_chars=200)
        output = render(args, self._records(12))
        self.assertLessEqual(len(output), args.max_chars)
        self.assertNotIn("Omitted blocks due to budget: 0", output)

    def test_large_budget_retains_all_windows(self):
        args = argparse.Namespace(current_before=None, current_after=None, max_chars=12000, per_block_chars=1400)
        output = render(args, self._records(8))
        self.assertIn("Omitted blocks due to budget: 0", output)
        for index in range(1, 9):
            self.assertIn(f"Historical compaction window {index}", output)


class ContextInheritanceRegressionTests(unittest.TestCase):
    def setUp(self):
        import tempfile
        from pathlib import Path

        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.src = self.dir / "input.jsonl"
        self.before = self.dir / "before.md"
        self.after = self.dir / "after.md"
        self.before.write_text("Decision: old\n- Same constraint", encoding="utf-8")
        self.after.write_text("更正：以新版本为准\n- Same constraint", encoding="utf-8")
        self.args = argparse.Namespace(current_before=self.before, current_after=self.after,
                                       max_chars=1000, per_block_chars=200)
        self.rows = [{"type": "session_meta", "payload": {"session_id": "abc"}}] + [
            {"type": "compacted", "payload": {"window_number": i, "previous_window_id": f"prev{i}",
             "window_id": f"id{i}", "message": f"- Verified batch {i}\n- Same constraint"}}
            for i in range(1, 17)]

    def test_priority_and_lineage(self):
        text = render(self.args, self.rows)
        self.assertIn("更正：以新版本为准", text)
        self.assertIn("Verified batch 16", text)
        self.assertNotIn("Verified batch 1\n", text)
        self.assertLess(text.index("Verified batch 16"), text.index("Decision: old"))
        self.assertLess(text.index("Decision: old"), text.index("更正"))
        self.assertEqual(text.count("Same constraint"), 1)
        self.assertIn("current user instruction", text)
        self.assertIn("prev16", text)
        self.assertIn("id16", text)

    def test_budgets_report_whole_windows(self):
        import re

        for n in range(1000, 3800, 37):
            self.args.max_chars = n
            text = render(self.args, self.rows)
            omitted = int(re.search(r"Omitted blocks due to budget: (\d+)", text)[1])
            self.assertEqual(text.count("\n### ") + omitted, 18)
            self.assertEqual(text.count("Historical compaction window"), text.count("Verified batch"))
            self.assertLessEqual(len(text), n)
            self.assertTrue(text.endswith("\n"))

    def test_oversize_fact_is_marked_and_not_cut_mid_constraint(self):
        self.after.write_text("禁止" + "x" * 300 + "关闭\n风险：仍需复验", encoding="utf-8")
        text = render(self.args, [])
        self.assertIn("Partial blocks: 1", text)
        self.assertIn("风险：仍需复验", text)
        self.assertNotIn("xxx", text)

    def test_current_correction_has_priority_over_verbose_progress(self):
        self.after.write_text("".join(f"- progress {i}\n" for i in range(50))
                              + "更正：仅审查\n- Do not deploy", encoding="utf-8")
        text = render(self.args, [])
        self.assertIn("更正：仅审查", text)
        self.assertIn("Do not deploy", text)
        self.assertIn("Partial blocks: 1", text)

    def test_no_change_to_meaningful_spaces(self):
        self.after.write_text("Path: F:\\work  dir\nPath: F:\\work dir", encoding="utf-8")
        self.assertEqual(render(self.args, []).count("Path: F:"), 2)

    def test_exact_facts_only(self):
        self.after.write_text("Path: F:\\Source\\x\nPath: F:\\source\\x\n- value 10\n- value 11", encoding="utf-8")
        text = render(self.args, [])
        for expected in ("F:\\Source\\x", "F:\\source\\x", "value 10", "value 11"):
            self.assertIn(expected, text)

    def test_ignore_unselected_and_malformed_records(self):
        import json
        from build_context_inheritance import read_jsonl

        self.rows[1]["payload"]["replacement_history"] = [{"text": "TEST_RAW"}]
        rows = self.rows + [{"type": "response_item", "payload": {"text": "TEST_RAW"}}]
        content = "\n".join(json.dumps(item) for item in rows)
        self.src.write_bytes(content.encode("utf-8-sig") + b'\nnot-json\n\xff\n{"type":"compacted"}')
        source = self.src.read_bytes()
        projected = read_jsonl(self.src)
        self.assertNotIn("TEST_RAW", str(projected))
        output = render(self.args, projected)
        self.assertIn("Malformed records skipped: 3", output)
        self.assertIn("Source session: `abc`", output)
        self.assertEqual(self.src.read_bytes(), source)

    def test_bearer_cookie_query_and_unsafe_ids(self):
        from build_context_inheritance import redact

        fake_key = "sk-" + "TEST_PRIVATE000000000000"
        for sample in ["- **Authorization:** Bearer " + "TEST_PRIVATE", "- token=`TEST_PRIVATE`",
                       '- "password": "a b TEST_PRIVATE"', "- secret = TEST_PRIVATE",
                       "Bearer " + "TEST_PRIVATE", "cookie: abc=xx; q=TEST_PRIVATE", "密钥：TEST_PRIVATE",
                       "https" + "://user:TEST_PRIVATE@host/path", "?access_token=TEST_PRIVATE",
                       fake_key]:
            self.assertNotIn("TEST_PRIVATE", redact(sample))
        self.rows[0]["payload"]["id"] = "fake`\nTEST_PRIVATE"
        self.rows[-1]["payload"]["window_id"] = fake_key
        self.assertNotIn("TEST_PRIVATE", render(self.args, self.rows))

    def test_no_unstructured_raw_fallback(self):
        from build_context_inheritance import clean_lines

        text = "TEST_RAW\n```python\n- TEST_RAW\n```\n- replacement_history: TEST_RAW\n- raw_prompt: TEST_RAW"
        self.assertNotIn("TEST_RAW", clean_lines(text, 500))
        self.assertIn("已验证", clean_lines("已验证 4 项\n下一步 继续", 100))
        self.assertIn("10. Step", clean_lines("10. Step", 100))

    def test_reject_overwriting_source_or_context(self):
        import contextlib
        import io
        import sys
        from unittest.mock import patch
        from build_context_inheritance import main

        self.src.write_bytes(b"{}\n")
        for target in (self.src, self.after, self.before, self.dir):
            args = ["build", str(self.src), "--current-after", str(self.after),
                    "--current-before", str(self.before), "--out", str(target)]
            with patch.object(sys, "argv", args), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as caught:
                    main()
                self.assertEqual(caught.exception.code, 2)
        self.assertEqual(self.src.read_bytes(), b"{}\n")
        self.assertIn("更正", self.after.read_text(encoding="utf-8"))

    def test_atomic_error_preserves_previous_handoff(self):
        from unittest.mock import patch
        from build_context_inheritance import write_private

        target = self.dir / "existing.md"
        target.write_bytes(b"previous")
        with patch("os.replace", side_effect=PermissionError), self.assertRaises(PermissionError):
            write_private(target, "new")
        self.assertEqual(target.read_bytes(), b"previous")
        self.assertFalse(list(self.dir.glob("*.tmp")))



if __name__ == "__main__":
    unittest.main()
