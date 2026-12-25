"""Offline discovery, evidence and review regressions."""
import copy
from datetime import date
import hashlib
import json
import re
import subprocess
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import solution_search as search
import measure_batch
import review_progress as progress
import feedback_history as history


class Checks(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory(dir=search.ARCH / "artifacts" if (search.ARCH / "artifacts").is_dir() else search.ARCH)
        self.addCleanup(self.folder.cleanup)
        self.root = Path(self.folder.name).resolve()
        self.now = date(2026, 1, 1)
        self.case = dict(project_id="p", work_item_id="case", requirement_version=1,
                         criteria=[dict(id="page", environment="render")], attempts=[])
        self.data = dict(schema_version=1, work_items=[self.case])

    def proof(self, name):
        content = (name + " PRIVATE_DATA").encode()
        (self.root / name).write_bytes(content)
        return dict(id=name, path=name, sha256=hashlib.sha256(content).hexdigest())

    def attempt(self, number, status="passed", name="test"):
        return dict(attempt_id=f"a{number}", sequence=number, tool_version="t1", deliverable_version="v1",
                    checks=[dict(criterion_id="page", status=status, environment="render",
                                 evidence=self.proof(name))])

    def discovery(self):
        (self.root / "README.md").write_text("zabracadabra PRIVATE_DATA", encoding="utf-8")
        return search.search("zabracadabra", self.root)

    def test_owner_ranking_ignores_prose_but_preserves_source_revision(self):
        names = ["codex-error-feedback", "codex-experience-capture"]
        (self.root / "module-registry.json").write_text(json.dumps(
            {"modules": [dict(name=n, status="active") for n in names]}), encoding="utf-8")
        def write(owner, description, body):
            path = self.root / "skills" / owner / "SKILL.md"
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("---\nname: " + owner + "\ndescription: >\n  " + description +
                            "\nlicense: local\n---\n" + body + "\n", encoding="utf-8")

        query = "Capture the diagnosis of a broken export with its verified recovery steps"
        write(names[0], "Diagnosis of a broken export.", "Record the failure.")
        write(names[1], "Capture reusable knowledge.", "Document the evidence.")
        def ranks():
            result = search.search(query, self.root, self.root, use_history=False)
            return [item for item in result["candidates"] if item["origin"] == "skill"]

        before = ranks()
        self.assertEqual([Path(r["path"]).parent.name for r in before], names)
        self.assertEqual(before[0]["line"], 4)
        write(names[1], "Capture reusable knowledge.", "## Escalate elsewhere\n" + query)
        after = ranks()
        self.assertEqual([(r["path"], r["score"]) for r in before],
                         [(r["path"], r["score"]) for r in after])
        self.assertNotEqual(after[1]["sha256"], before[1]["sha256"])
        self.assertFalse(list(search.owner_description("# Markdown\ndescription: body only")))

    def test_registered_owners_and_bilingual_trigger_corpus(self):
        registry = json.loads((search.ARCH / "module-registry.json").read_bytes())
        owners = {unit["name"] for unit in registry["modules"] if unit["status"] == "active"}
        self.assertEqual(owners, set(search.ALIASES))
        for key, aliases in search.ALIASES.items():
            self.assertEqual(len(aliases), len(set(aliases)), key)
        cases = (search.ARCH / "docs/skill-trigger-cases.md").read_text(encoding="utf-8-sig")
        seen = set()
        for section in re.split(r"^## ", cases, flags=re.M)[1:]:
            owner, _, rows = section.partition("\n")
            if owner not in owners:  # Optional local-only examples.
                continue
            seen.add(owner)
            examples = re.findall(r"^- (POS|NEG): (.+)$", rows, re.M)
            self.assertTrue(any(k == "POS" and re.search(r"[\u3400-\u9fff]", q) for k, q in examples), owner)
            for kind, query in examples:
                with self.subTest(owner=owner, kind=kind, query=query):
                    result = search.search(query, self.root, use_history=False)
                    top = next((Path(x["path"]).parent.name for x in result["candidates"]
                                if x["origin"] == "skill"), None)
                    self.assertIsNotNone(top)
                    self.assertEqual(kind == "POS", top == owner, top)
        self.assertEqual(owners, seen)
        metrics = search.search("优化以后返工的情况如何，有什么经验能复用", self.root, use_history=False)
        self.assertEqual("skills/codex-experience-capture/SKILL.md",
                         next(x["path"] for x in metrics["candidates"] if x["origin"] == "skill"))
        unrelated = search.search("今天天气如何", self.root, use_history=False)
        self.assertFalse(any(x["origin"] == "skill" for x in unrelated["candidates"]))
        self.assertEqual(0, search.owner_score("codex-git-operations", "digital", {"digital"}))

    def test_one_pass_per_root_and_exact_results(self):
        self.discovery()
        queries = ["批量查询历史经验", "脚本化流程", "不要读取历史，离线处理", "脚本化流程"]
        with mock.patch.object(search, "run", wraps=search.run) as reader:
            group = search.batch(queries, self.root)
            self.assertEqual(2, reader.call_count)
        self.assertEqual([0, 1, 2, 1], group["order"])
        self.assertEqual({}, group["shared"])
        results = [dict(group["shared"], **group["results"][i]) for i in group["order"]]
        self.assertEqual("skipped", results[2]["history"])
        self.assertNotIn("health", results[2])
        self.assertNotIn("reuse", results[2])
        self.assertEqual("batch-practice", results[0]["reuse"]["scripts"][0]["id"])
        self.assertEqual("workflow-review", results[1]["reuse"]["scripts"][0]["id"])
        self.assertEqual([search.practice(q, self.root) for q in queries], results)
        self.assertNotIn("PRIVATE_DATA", str(group))

    def test_common_fields_and_invalid_batch(self):
        for invalid in [[], {}, ["a"] * 33, ["a", None], ["x" * 4097], [" "]]:
            with self.assertRaises(ValueError):
                search.batch(invalid, self.root)
        with mock.patch.object(search, "run", side_effect=AssertionError):
            result = search.batch(["不要读取历史", "no history"], self.root)
            self.assertNotIn("health", result["shared"])
        group = search.batch(["脚本化", "批量检索"], self.root)
        self.assertIn("health", group["shared"])
        self.assertNotIn("health", group["results"][0])
        (self.root / ".codex").mkdir()
        (self.root / ".codex/errors").mkdir()
        (self.root / ".codex/errors/report.json").write_text("{}", "utf-8")
        changed = search.batch(["脚本化", "批量检索"], self.root)
        self.assertEqual("incomplete", changed["results"][0]["project"]["health"]["source"])

    def test_caller_scripts_are_found_but_never_run(self):
        folder = self.root / "scripts"
        folder.mkdir()
        local = folder / "批量提取清单.py"
        local.write_text("raise RuntimeError('PRIVATE_DATA')", "utf-8")
        result = search.search("先找批量提取清单的脚本", self.root)
        lead = next(x for x in result["candidates"] if x["origin"] == "project-script")
        self.assertEqual("scripts/批量提取清单.py", lead["path"])
        self.assertNotIn("PRIVATE_DATA", str(result))
        local.write_text("raise RuntimeError('CHANGED')", "utf-8")
        changed = search.search("先找批量提取清单的脚本", self.root)
        self.assertNotEqual(result["search_id"], changed["search_id"])

    def test_measurement_requires_both_orders_and_matching_outputs(self):
        calls = []
        def sample(project, queries, grouped):
            calls.append(grouped)
            return dict(result="same", elapsed_ns=300 if grouped else 200, calls=1, stdout_bytes=100)
        report = measure_batch.compare(self.root, ["one", "two"], 1, sample)
        self.assertEqual([False, True, True, False], calls)
        self.assertFalse(report["faster_in_all_runs"])
        self.assertIsNone(report["token_savings"])
        def wrong(project, queries, grouped):
            return dict(sample(project, queries, grouped), result=str(grouped))
        with self.assertRaisesRegex(ValueError, "unequal"):
            measure_batch.compare(self.root, ["one", "two"], 1, wrong)

    def test_real_batch_measurement_cli_and_invalid_input(self):
        command = [sys.executable, "-I", "-B", "-X", "utf8",
                   str(Path(__file__).with_name("measure_batch.py")), "--project", str(self.root)]
        def run(queries):
            return subprocess.run(command, input=json.dumps(dict(queries=queries)).encode(),
                                  capture_output=True, timeout=90)
        good = run(["批量检索，仅读本地", "工作流脚本化，仅读本地"])
        self.assertEqual(0, good.returncode, good.stderr)
        replay = json.loads(good.stdout)
        self.assertEqual(["forward", "reverse"], [v["order"] for v in replay["paired_runs"]])
        for row in replay["paired_runs"]:
            self.assertEqual(row["single"]["result"], row["batch"]["result"])
            self.assertEqual((2, 1), (row["single"]["calls"], row["batch"]["calls"]))
        self.assertEqual(hashlib.sha256(Path(measure_batch.__file__).read_bytes()).hexdigest(),
                         replay["runner_sha256"])
        self.assertIsNone(replay["provider_tokens"])
        self.assertNotIn("PRIVATE_DATA", str(replay))
        bad = run(["only one"])
        self.assertNotEqual(0, bad.returncode)
        self.assertEqual(b"", bad.stdout)

    def test_measurement_rejects_a_changed_round_or_failed_command(self):
        count = 0
        def changed(*_):
            nonlocal count
            count += 1
            return dict(calls=1, stdout_bytes=42, elapsed_ns=1, result=str((count-1)//2))
        with self.assertRaisesRegex(ValueError, "inputs changed"):
            measure_batch.compare(self.root, ["A", "B"], 1, changed)
        with mock.patch.object(subprocess, "run", side_effect=subprocess.CalledProcessError(1, "test")):
            with self.assertRaises(subprocess.CalledProcessError):
                measure_batch.compare(self.root, ["A", "B"], 1)

    def source(self):
        return dict(url="https://example.org/method", kind="official", checked_on="2025-11-19",
                    license="test-only", method="test isolation", limitations="offline",
                    revision="v1", use="method", maintained=True, fit="suitable", review=self.proof("study"))

    def test_local_first_and_stale_source(self):
        result = self.discovery()
        self.assertEqual(1, len(result["candidates"]))
        self.assertNotIn(b"PRIVATE_DATA", history.encode(result))
        local = dict(result["candidates"][0], fit="sufficient")
        decision = dict(local=[local], search_id=result["search_id"])
        self.assertEqual("test-local", search.decide(result, decision, self.root)["decision"])
        local["test"] = self.proof("local")
        self.assertEqual("reuse-local", search.decide(result, decision, self.root)["decision"])
        (self.root / "README.md").write_text("changed", encoding="utf-8")
        with self.assertRaises(ValueError):
            search.decide(search.search("zabracadabra", self.root), decision, self.root)

    def test_order_authority_and_external_proof(self):
        result = self.discovery()
        row = self.source()
        decision = dict(local=[], search_id=result["search_id"], external=[row], gap=self.proof("gap"))
        read = lambda: search.decide(result, decision, self.root, self.now)["decision"]
        self.assertEqual("inspect-local", read())
        decision["local"] = [dict(result["candidates"][0], fit="gap", reason="scope")]
        self.assertEqual("test-external-method", read())
        row.update(test=decision["gap"], passed=True, scope="local", rollback="revert", owner="codex-learning")
        self.assertEqual("test-external-method", read())
        row["test"] = self.proof("experiment")
        self.assertEqual("adapt-locally", read())
        (self.root / "experiment").write_text("changed")
        self.assertEqual("test-external-method", read())
        row.update(fit="gap")
        self.assertEqual("custom-trial", read())
        row.update(url="https" + "://user:pass@example.org/PRIVATE_DATA")
        with self.assertRaises(ValueError):
            read()
        decision["external"] = []
        self.assertEqual("search-external", read())
        decision["constraint"] = "private"
        self.assertEqual("bounded-local-trial", read())
        self.assertTrue(search.search("只查本地，不要联网", self.root)["local_only"])

    def test_negative_scope_and_bilingual(self):
        for q, owner in [("经验复用", "codex-experience-capture"), ("查找已有开源项目", "codex-learning"),
                         ("演示文稿 PPT", "codex-office-cli"), ("历史错误积压", "codex-error-feedback")]:
            names = [i["path"] for i in search.search(q, self.root)["candidates"]]
            self.assertIn(f"skills/{owner}/SKILL.md", names)
        self.assertFalse(search.search("zabracadabra", self.root)["hits"])
        self.assertEqual("skipped", search.practice("不要读取历史", self.root, search.ARCH)["history"])

    def test_external_source_and_scope(self):
        for q in ("只分析本地夹具", "请不要联网", "do not browse", "local only"):
            self.assertTrue(search.search(q, self.root)["local_only"])
        for url in ("https://127.0.0.1/file", "https://machine.local/file", "https://a.com/path?key=x",
                    "https" + "://user:pass@example.org/file", "https://host.localhost/source"):
            with self.assertRaises(ValueError):
                search.public_source(dict(self.source(), url=url), self.now)
        self.assertFalse(search.public_source(dict(self.source(), use="code"), self.now))
        self.assertFalse(search.public_source(dict(self.source(), maintained=False), self.now))

    def test_silent_stall_and_recurrence(self):
        folder = self.root / ".codex/errors/old"
        folder.mkdir(parents=True)
        event = dict(id="ERR-20250110-12345678", module="project", component="render", incident_type_id="EFC-INC-015",
                     status="observed", severity="medium", repeat_count=2, created_at="2025-01-10T13:00:00Z")
        (folder / "report.json").write_bytes(history.encode(event))
        view = history.run(self.root)
        health = progress.health(view, today=self.now)
        self.assertEqual({"stale", "repeated"}, {i["signal"] for i in health["signals"]})
        self.assertEqual(1, health["pending"])
        early = progress.health(view, today=date(2025, 1, 11), age=30)
        self.assertEqual({"repeated"}, {i["signal"] for i in early["signals"]})
        self.assertEqual(event["id"], early["next_checks"][0]["id"])
        self.assertEqual("not-measured", progress.snapshot(self.root, Path("missing.json"), 30)["tasks"]["status"])

    def test_separate_ids_trigger_prevention_without_claiming_recurrence(self):
        for n in (1, 2):
            folder = self.root / ".codex/errors" / str(n)
            folder.mkdir(parents=True)
            event = dict(id=f"ERR-20250110-1234567{n}", module="project", component="check",
                         incident_type_id="EFC-INC-001", status="observed", severity="medium",
                         symptom="UTF-8 boundary", repeat_count=1)
            (folder / "report.json").write_bytes(history.encode(event))
        result = progress.health(history.run(self.root))
        self.assertEqual(["related-reports"], [s["signal"] for s in result["signals"]])
        self.assertEqual(2, result["common_checks"][0]["records"])
        self.assertEqual("utf8", result["common_checks"][0]["topic"])

    def test_no_error_does_not_mean_accepted(self):
        self.case["attempts"] = [self.attempt(1)]
        self.case["criteria"].append(dict(id="format", environment="native"))
        result = progress.outcomes(self.data, self.root)
        self.assertEqual({"partial": 1}, result["acceptance"])
        self.assertEqual(0, result["first_pass"])
        (self.root / "test").write_text("changed", encoding="utf8")
        self.assertEqual({"unverified": 1}, progress.outcomes(self.data, self.root)["acceptance"])

    def test_reuse_tracks_actual_step_and_latest_attempt(self):
        self.case["attempts"] = [self.attempt(1)]
        current = progress.project(self.data, self.root)["work_items"][0]
        rule = self.proof("lesson")
        use = dict(project_id="p", work_item_id="case", requirement_version=1, attempt_id="a1",
                   triggered=True, adopted=True, step_id="render", rule_sha256=rule["sha256"], evidence=self.proof("action"))
        self.data["lessons"] = [dict(lesson_id="step", project_id="p", step_id="render", tool_version="t1",
                                     criterion_id="page", requirement_version=1, evidence=rule,
                                     scope_sha256=current["scope_sha256"], observations=[use])]
        report = lambda: progress.outcomes(self.data, self.root)
        self.assertEqual(1, report()["reuse"]["successful"])
        use["adopted"] = False
        self.assertEqual(0, report()["reuse"]["adopted"])
        use["adopted"] = True
        self.case["attempts"].append(self.attempt(2, "failed", "bad"))
        self.assertEqual(0, report()["reuse"]["successful"])
        self.assertEqual(1, report()["retries"])
        self.assertNotIn("passed", report()["acceptance"])
        self.data["lessons"][0]["observations"].append(dict(use, attempt_id="a2"))
        self.assertIn("lesson-regression", [s["signal"] for s in report()["signals"]])

    def pairs(self):
        self.case["attempts"] = [self.attempt(1)]
        costs = {}
        for side in ("baseline", "candidate"):
            costs[side] = []
            for order in ("forward", "reverse"):
                measurement = dict(attempt_id="a1", input_tokens=10, output_tokens=5, safe=True, recovery_ok=True,
                                   calls=2, external_wait_ms=0, user_corrections=0,
                                   elapsed_ms=80 if side == "candidate" else 100)
                task = dict(self.case, attempts=[self.attempt(1, name=side + order)])
                costs[side].append(dict(case="fixture", order=order, model="local", route="fixture",
                                        effort="same", permissions="read-only", prompt_sha256="1"*64,
                                        fixture_sha256="2"*64, environment_sha256="3"*64,
                                        receipt=dict(schema_version=1, work_items=[task]), measurements=[measurement],
                                        task_type="engineering-delivery"))
        self.data["comparison"] = costs
        return costs

    def test_efficiency_requires_per_case_quality_and_matching_evidence(self):
        costs = self.pairs()
        report = lambda: progress.outcomes(self.data, self.root)
        self.assertEqual("measured", report()["decision"])
        self.assertEqual(160, report()["comparison"]["engineering-delivery"]["candidate"]["elapsed_ms"])
        costs["candidate"][0]["measurements"][0]["elapsed_ms"] = 112
        self.assertIn("cost-regression", [f["signal"] for f in report()["signals"]])
        costs["candidate"][0]["measurements"][0]["input_tokens"] = None
        self.assertIn("comparison-gap", [f["signal"] for f in report()["signals"]])
        costs["candidate"][0]["measurements"][0]["safe"] = False
        self.assertIn("unsafe-comparison", [f["signal"] for f in report()["signals"]])
        costs["candidate"][0]["environment_sha256"] = "4"*64
        with self.assertRaises(ValueError):
            report()

    def test_repeated_proof_incomplete_and_unrelated(self):
        costs = self.pairs()
        costs["candidate"][0]["receipt"] = copy.deepcopy(costs["baseline"][0]["receipt"])
        report = progress.outcomes(self.data, self.root)
        self.assertIn("duplicate-proof", [f["signal"] for f in report["signals"]])
        self.case["work_item_id"] = "different"
        with self.assertRaises(ValueError):
            progress.outcomes(self.data, self.root)

    def test_shared_review_rechecks_versions_and_never_crosses_projects(self):
        self.data["lessons"] = []
        self.case["attempts"] = [self.attempt(1)]
        receipt = history.PROJECT / "task-evidence.json"
        (self.root / receipt).parent.mkdir(parents=True)
        (self.root / receipt).write_bytes(history.encode(self.data))
        watch = []
        expected = progress.workflow_reuse.repeated_checks(self.root)
        with mock.patch.object(progress, "project", wraps=progress.project) as projection, \
                mock.patch.object(progress.evaluate_lesson, "project", side_effect=AssertionError), \
                mock.patch.object(progress.workflow_reuse.task_outcomes, "project", side_effect=AssertionError):
            result = progress.snapshot(self.root, receipt, 30, _watch=watch)
            checks = progress._repeat_check_reader(self.root, receipt, result["tasks"], watch)
            self.assertEqual(expected, progress.workflow_reuse.audit(self.root, _checks=checks)["repeated_checks"])
            self.assertEqual(1, projection.call_count)
        with self.assertRaisesRegex(ValueError, "project changed"):
            checks(self.root.parent)
        original = (self.root / "test").read_bytes()
        (self.root / "test").write_bytes(b"-" * len(original))
        with self.assertRaisesRegex(ValueError, "proof changed"):
            checks(self.root)
        self.assertEqual(1, progress.snapshot(self.root, receipt, 30)["tasks"]["acceptance"]["unverified"])
        (self.root / "test").write_bytes(original)
        (self.root / receipt).write_bytes(b"{}")
        with self.assertRaisesRegex(ValueError, "receipt changed"):
            checks(self.root)

    def test_observations_are_idempotent_and_changed_proofs_invalidate(self):
        self.case["attempts"] = [self.attempt(1)]
        receipt = Path("receipt.json")
        (self.root / receipt).write_bytes(history.encode(self.data))
        save = lambda: progress.record(self.root, progress.snapshot(self.root, receipt, 30))
        key = save()
        self.assertEqual(key, save())
        (self.root / "test").unlink()
        self.assertNotEqual(key, save())
        records = self.root / ".codex/project/outcome-reviews"
        self.assertEqual(3, len(list(records.glob("*.json"))))
        for p in records.glob("*.json"):
            self.assertNotIn(b"PRIVATE_DATA", p.read_bytes())
            self.assertNotIn(b"work_item_id", p.read_bytes())

    def test_new_backlog_and_like_for_like_trends(self):
        self.case["attempts"] = [self.attempt(1)]
        def current():
            return dict(history=progress.health(history.run(self.root)),
                        tasks=progress.outcomes(self.data, self.root))
        baseline = current()
        self.assertEqual("no-baseline", progress.change(self.root, baseline)["status"])
        progress.record(self.root, baseline)
        self.case["attempts"].append(self.attempt(2, "failed", "repeat"))
        old = self.root / ".codex/errors/record"
        old.mkdir(parents=True)
        item = dict(id="ERR-20251215-A0000001", component="one", module="project",
                    status="observed", incident_type_id="EFC-INC-008", severity="medium")
        (old / "report.json").write_bytes(history.encode(item))
        comparison = progress.change(self.root, current())
        self.assertEqual(["pending"], comparison["growing"])
        self.assertEqual(-1, comparison["tasks"]["accepted"])
        self.assertEqual(1, comparison["tasks"]["retries"])
        self.case["requirement_version"] = 2
        self.assertEqual("different-or-unmeasured", progress.change(self.root, current())["tasks"])
        (self.root / ".codex/project/outcome-reviews/latest.json").write_bytes(b"{}")
        self.assertEqual("unavailable", progress.change(self.root, current())["status"])


if __name__ == "__main__":
    unittest.main()
