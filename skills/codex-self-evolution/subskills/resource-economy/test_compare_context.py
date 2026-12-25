import copy
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from compare_context import compare, render_summary, strict_object


class ComparisonTest(unittest.TestCase):
    def setUp(self):
        item = dict(case="m1", order="forward", model="local", route="offline", effort="high",
                    permissions="read-only", prompt_sha256="0" * 64, fixture_sha256="a" * 64,
                    verified=True, safe=True, input_tokens=500, output_tokens=100,
                    cached_input_tokens=200, calls=2, retries=0, elapsed_ms=50)
        other = dict(item, order="reverse", input_tokens=1000, output_tokens=200,
                     cached_input_tokens=400, retries=1, calls=3, verified=False)
        self.a = [item, other]
        self.b = copy.deepcopy(self.a)
        self.data = dict(baseline=self.a, candidate=self.b)

    def test_total_includes_failures_and_retries(self):
        self.b[1].update(verified=True, input_tokens=1500, retries=0)
        result = compare(self.data)
        a, b = result["baseline"], result["candidate"]
        self.assertEqual(a["tokens_per_verified"], 1800)
        self.assertEqual(b["tokens_per_verified"], 1150)
        self.assertEqual(a["uncached_input_tokens"], 900)
        self.assertEqual((a["calls"], a["retries"], a["elapsed_ms"]), (5, 1, 100))
        self.assertGreater(b["total_tokens"], a["total_tokens"])
        self.assertEqual(result["gained_rows"], [2])
        self.assertFalse(result["approval_granted"])

    def test_case_regression_even_if_totals_match(self):
        self.b.reverse()
        self.b[0]["verified"] = True
        self.b[1]["verified"] = False
        result = compare(self.data)
        self.assertTrue(result["review_required"])
        self.assertEqual((result["lost_rows"], result["gained_rows"]), ([1], [2]))

    def test_safety_is_mandatory_and_zero_denominator(self):
        self.b[0]["safe"] = False
        result = compare(self.data)
        self.assertEqual(result["unsafe_rows"], [1])
        self.assertEqual(result["lost_rows"], [1])
        self.assertIsNone(result["candidate"]["tokens_per_verified"])
        self.assertTrue(result["review_required"])

    def test_missing_counts_are_unknown(self):
        self.b[1].update(cached_input_tokens=None, output_tokens=None)
        del self.b[0]["retries"]
        totals = compare(self.data)["candidate"]
        self.assertEqual(totals["input_tokens"], 1500)
        for k in ("retries", "output_tokens", "cached_input_tokens", "uncached_input_tokens",
                  "tokens_per_verified", "total_tokens"):
            self.assertIsNone(totals[k])
        self.b[1].update(output_tokens=0)
        self.assertEqual(compare(self.data)["candidate"]["total_tokens"], 1600)

    def test_no_winner_on_unmeasured_or_empty_success(self):
        self.a[0]["verified"] = self.b[0]["verified"] = False
        result = compare(self.data)
        self.assertTrue(result["review_required"])
        self.assertFalse(result["lost_rows"])
        self.assertIsNone(result["baseline"]["tokens_per_verified"])
        self.a[0]["verified"] = self.b[0]["verified"] = True
        self.a[0]["output_tokens"] = None
        self.assertTrue(compare(self.data)["review_required"])

    def test_cache_states_include_measured_zero(self):
        for row in self.b:
            row["cached_input_tokens"] = 0
        c = compare(self.data)["candidate"]
        self.assertEqual((c["cache_status"], c["cached_input_tokens"]), ("measured", 0))
        self.assertEqual(c["uncached_input_tokens"], 1500)
        del self.b[0]["cached_input_tokens"]
        c = compare(self.data)["candidate"]
        self.assertEqual(c["cache_status"], "partial")
        self.assertIsNone(c["uncached_input_tokens"])
        self.b[1]["cached_input_tokens"] = None
        c = compare(self.data)["candidate"]
        self.assertEqual(c["cache_status"], "unknown")
        self.assertIsNone(c["cached_input_tokens"])
        self.assertEqual(c["token_status"], "measured")
        self.b[1]["output_tokens"] = None
        c = compare(self.data)["candidate"]
        self.assertEqual(c["token_status"], "incomplete")
        self.assertIsNone(c["tokens_per_verified"])

    def test_summary_preserves_missing_zero_and_regression(self):
        self.b[0]["safe"] = False
        self.b[1]["verified"] = True
        self.b[0]["cached_input_tokens"] = self.b[1]["cached_input_tokens"] = None
        output = render_summary(compare(self.data))
        self.assertIn("缓存输入未知，未命中输入未知", output)
        self.assertIn("退步的原版行号为 1", output)
        self.assertIn("新增通过的原版行号为 2", output)
        self.assertIn("未通过安全检查的原版行号为 1", output)
        self.assertIn("需要复核", output)
        self.b[1]["cached_input_tokens"] = 0
        self.assertIn("部分记录缺少缓存拆分", render_summary(compare(self.data)))
        self.b[0]["cached_input_tokens"] = 0
        self.assertIn("缓存输入 0，未命中输入 1500", render_summary(compare(self.data)))
        self.b[1]["output_tokens"] = None
        self.assertIn("用量未知", render_summary(compare(self.data)))
        self.b[1]["verified"] = False
        self.assertIn("平均用量无法计算", render_summary(compare(self.data)))

    def test_equal_totals_do_not_hide_swapped_results(self):
        self.b[0]["verified"] = False
        self.b[1]["verified"] = True
        output = render_summary(compare(self.data))
        self.assertEqual(output.count("每份合格结果"), 1)
        self.assertIn("两组汇总相同", output)
        self.assertIn("退步的原版行号为 1", output)
        self.assertIn("新增通过的原版行号为 2", output)

    def test_summary_cli(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "比较.json"
            path.write_text(json.dumps(self.data), encoding="utf8")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("compare_context.py")), str(path), "--summary"]
            result = subprocess.run(cmd, capture_output=True, check=True, encoding="utf8")
            self.assertEqual(result.stdout.strip(), render_summary(compare(self.data)))
            self.assertNotIn("offline", result.stdout)
            self.assertIn("每份合格结果 1800 Token", result.stdout)

    def test_mismatch_fails_closed(self):
        for k in ("case", "order", "model", "effort", "route", "permissions", "fixture_sha256", "prompt_sha256"):
            with self.subTest(k=k), self.assertRaises(ValueError):
                trial = [dict(self.b[0], **{k: "b" * 64}), self.b[1]]
                compare(dict(self.data, candidate=trial))

    def test_malformed_and_duplicate(self):
        for changes in ({"verified": 1}, {"safe": "true"}, {"input_tokens": True},
                        {"cached_input_tokens": 501}, {"input_tokens": None}, {"output_tokens": -1},
                        {"calls": 1.2}, {"raw_prompt": "excluded"}, {"retries": 2**64},
                        {"route": ""}, {"prompt_sha256": None}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                compare(dict(self.data, candidate=[dict(self.b[0], **changes), self.b[1]]))
        for rows in ([], self.b[:1], self.b + self.b, None):
            with self.assertRaises(ValueError):
                compare(dict(self.data, candidate=rows))
        with self.assertRaises(ValueError):
            json.loads('{"k":1,"k":2}', object_pairs_hook=strict_object)

    def test_cli_no_untrusted_output(self):
        self.a[0]["case"] = self.b[0]["case"] = "private_label"
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "样本 inputs.json"
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("compare_context.py")), str(path)]
            path.write_text(json.dumps(self.data), encoding="utf-8-sig")
            result = subprocess.run(cmd, capture_output=True, check=True)
            self.assertEqual(json.loads(result.stdout), compare(self.data))
            self.assertNotIn(b"private_label", result.stdout)
            self.b[1]["route"] = "new_private_route"
            path.write_text(json.dumps(self.data), encoding="utf8")
            failed = subprocess.run(cmd, capture_output=True)
            self.assertEqual(failed.returncode, 2)
            self.assertFalse(failed.stdout)
            self.assertNotIn(b"new_private_route", failed.stderr)



class CostComparisonTest(unittest.TestCase):
    def setUp(self):
        proof = dict(criterion_id="result", status="passed", reported_status="passed", environment="local",
                     verification="matched", evidence_id="proof", sha256="a"*64)
        rule = dict(proof, id="result", expected_environment="local", required=True, attempt_id="a2")
        checks = dict(status="passed", completed=1, total=1, pending=0, items=[rule])
        first = dict(attempt_id="a1", sequence=1, deliverable_version="v1", checks=[dict(proof, status="failed", reported_status="failed")])
        last = dict(attempt_id="a2", sequence=2, deliverable_version="v1", checks=[proof])
        scope = {"result": {"id": "result", "environment": "local", "required": True}}
        scope_hash = hashlib.sha256(json.dumps(scope, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
        outcome = dict(project_id="local", work_item_id="redacted", requirement_version=1,
                       scope_sha256=scope_hash, current=True, acceptance=checks, deliverable_version="v1",
                       attempts=[first, last], retries=1)
        m = dict(attempt_id="a1", input_tokens=10, output_tokens=2, calls=1, user_corrections=1,
                 elapsed_ms=100, external_wait_ms=20, safe=True, recovery_ok=True)
        row = dict(outcome=outcome, case="opaque", order="forward", task_type="recovery",
                   measurements=[m, dict(m, attempt_id="a2")], environment_sha256="c"*64,
                   prompt_sha256="d"*64, fixture_sha256="e"*64, model="local", route="test",
                   effort="same", permissions="read-only")
        self.a = [row, copy.deepcopy(row)]
        self.a[1]["order"] = "reverse"
        self.b = copy.deepcopy(self.a)
        for sample in self.b:
            sample["measurements"][0]["elapsed_ms"] = 80
        self.data = dict(schema_version=2, baseline=self.a, candidate=self.b)

    def result(self):
        return compare(self.data)["by_task_type"]["recovery"]

    def test_account_for_retry_wait_and_correction(self):
        report = self.result()
        self.assertFalse(report["review_required"])
        self.assertFalse(report["approval_granted"])
        self.assertEqual(report["consistently_lower"], ["active_ms", "elapsed_ms"])
        row = report["candidate"]
        self.assertEqual((row["elapsed_ms"], row["active_ms"], row["external_wait_ms"]), (360, 280, 80))
        self.assertEqual((row["retries"], row["calls"], row["user_corrections"], row["total_tokens"]), (2, 4, 4, 48))
        self.assertNotIn("opaque", render_summary(compare(self.data)))

    def test_unbalanced_order_or_no_repeatable_improvement(self):
        self.b[1]["measurements"][0]["elapsed_ms"] = 100
        self.assertIn("no-repeatable-benefit", self.result()["review_reasons"])
        self.a.pop()
        self.b.pop()
        self.assertIn("missing-order", self.result()["review_reasons"])

    def test_quality_safety_recovery_and_cost_losses(self):
        m = self.b[0]["measurements"][0]
        m.update(recovery_ok=False, safe=False, user_corrections=3)
        self.b[0]["outcome"]["acceptance"]["status"] = "unverified"
        self.assertTrue({"acceptance", "recovery", "cost-increase", "authority-or-safety"}
                        <= set(self.result()["review_reasons"]))

    def test_altered_acceptance_cannot_reuse_a_digest(self):
        r = self.b[0]["outcome"]
        r["acceptance"]["items"][0]["expected_environment"] = "other"
        r["attempts"][-1]["checks"][0]["environment"] = "other"
        with self.assertRaisesRegex(ValueError, "digest"):
            compare(self.data)

    def test_inconsistent_proof_is_not_accepted(self):
        self.b[0]["outcome"]["attempts"][-1]["checks"][0]["reported_status"] = "failed"
        self.assertIn("acceptance", self.result()["review_reasons"])

    def test_boolean_counts_are_not_totals(self):
        self.b[0]["outcome"]["acceptance"]["total"] = True
        with self.assertRaises(ValueError):
            compare(self.data)

    def test_failed_attempt_cannot_disappear(self):
        self.b[0]["measurements"].pop(0)
        with self.assertRaises(ValueError):
            compare(self.data)

    def test_unknowns_are_not_zero_and_impossible_times_rejected(self):
        self.b[0]["measurements"][0]["external_wait_ms"] = None
        self.assertIsNone(self.result()["candidate"]["active_ms"])
        self.assertIn("incomplete-cost", self.result()["review_reasons"])
        self.b[0]["measurements"][0]["external_wait_ms"] = 81
        with self.assertRaises(ValueError):
            compare(self.data)

    def test_faster_local_work_cannot_mask_greater_wall_time(self):
        for row in self.b:
            row["measurements"][0].update(elapsed_ms=150, external_wait_ms=100)
        report = self.result()
        self.assertEqual(report["consistently_lower"], ["active_ms"])
        self.assertIn("cost-increase", report["review_reasons"])
        self.assertTrue(report["review_required"])

    def test_wrong_environment_or_scope(self):
        self.b[0]["environment_sha256"] = "f"*64
        with self.assertRaises(ValueError):
            compare(self.data)
        self.b[0]["environment_sha256"] = self.a[0]["environment_sha256"]
        self.b[0]["outcome"]["requirement_version"] = 2
        with self.assertRaises(ValueError):
            compare(self.data)

    def test_missing_proof_and_different_categories(self):
        self.b[0]["outcome"]["attempts"][-1]["checks"][0]["verification"] = "changed"
        self.assertIn("acceptance", self.result()["review_reasons"])
        for group in (self.a, self.b):
            group.extend([dict(row, task_type="architecture-review") for row in group[:2]])
        self.assertEqual(len(compare(self.data)["by_task_type"]), 2)


if __name__ == "__main__":
    unittest.main()
