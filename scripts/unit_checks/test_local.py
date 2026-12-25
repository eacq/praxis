"""Self-contained local records. All inputs are synthetic."""
import io
import importlib
import json
import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

from probe import case, sha


@case("skills/codex-conversation-continuity/scripts/build_context_inheritance.py", "交接文稿隐藏示例敏感字段，替换失败保留旧文件")
def handoff(t):
    m = t.load()
    text = m.redact("摘要\n令牌：private-fixture\nstatus")
    t.check("private-fixture" not in text and "摘要" in text and "status" in text, "Redact only affected line")
    path = t.tmp / "handoff.txt"
    m.write_private(path, text)
    with patch.object(os, "replace", side_effect=OSError("fixture")):
        t.expect(OSError, m.write_private, path, "next")
    t.check(path.read_text("utf-8") == text and not list(t.tmp.glob("*.tmp")), "Atomic handoff")


@case("skills/codex-conversation-continuity/scripts/build_conversation_catalog.py", "索引保留中文标题，写入中断保留原目录")
def catalog(t):
    m = t.load()
    name = "下一轮优化"
    t.check(m.normalize_title(name) == name, "Unicode title retained")
    path = t.tmp / "catalog.json"
    m.write_catalog({"title": name}, path)
    with patch.object(Path, "replace", side_effect=OSError("fixture")):
        t.expect(OSError, m.write_catalog, {}, path)
    t.check(json.loads(path.read_bytes()) == {"title": name} and not list(t.tmp.glob("*.tmp")), "No partial table")


@case("skills/codex-credential-management/subskills/imported-codex-home/api-provider-routing/upstream/scripts/audit_skill_api_routes.py", "路由审计只报告命中位置，忽略本地环境文件")
def audit_sources(t):
    m = t.load()
    t.expect(ValueError, m.audit, t.tmp, 0, 5)
    t.file("a.py", "base_url='local-example'")
    t.file("b.md", "API_KEY=private-fixture")
    t.file(".env", "API_KEY=ignored")
    a, b = m.audit(t.tmp, 0, 1), m.audit(t.tmp, 1, 1)
    t.check(a["scanned"] == a["matched_files"] == 2 and a["next_offset"] == 1, "Paged scope")
    t.check(b["next_offset"] is None and "private-fixture" not in str([a, b]), "No value exposure")


@case("skills/codex-credential-management/subskills/imported-codex-home/api-provider-routing/upstream/scripts/check_api_env.py", "环境查询只显示变量状态，显式禁用注册表读取")
def environment(t):
    with patch.dict(os.environ, {"ZCHAT_API_KEY": "private-fixture"}):
        text, _, _ = t.cli("--process-only", "ZCHAT_API_KEY")
    t.check("ZCHAT_API_KEY" in text and "private-fixture" not in text, "Name without value")
    t.cli("--process-only", "unregistered-fixture", status=None)


@case("skills/codex-credential-management/subskills/provider-routing/scripts/check_provider_routing.py", "模拟配置去掉引号与前缀并按值去重", "isolated")
def credentials(t):
    m = t.load()
    t.check(m.normalize_key(' "Bearer example" ') == "example", "Trim prefix")
    t.check(m.normalize_key(None) == "", "Missing value")
    with patch.dict(os.environ, {"FIXTURE_TOKEN": "demo"}, clear=True):
        keys = m.credential_candidates("FIXTURE_TOKEN")
        t.check(len(keys) == 1 and keys[0][1] == "demo", "Only synthetic data")


@case("skills/codex-credential-management/subskills/provider-transport-proxy/scripts/routing.json", "代理配置由真实消费者读取，只为匹配规则启用参数补丁", "configuration")
def route(t):
    m = importlib.import_module("deepseek_schema_proxy")
    m.load_rules(t.path)
    rules = json.loads(t.source)["rules"]
    t.check(len(m.RULES) == len(rules) and rules[-1]["provider"] == "*", "Default last")
    t.check(m.pick_rule("deepseek-test", "deepseek")["patches"] == ["root-type-object"], "Targeted patch")
    t.check(not m.pick_rule("deepseek-test", "other")["patches"], "Unrelated route")
    t.check(not m.pick_rule("other", "deepseek")["patches"], "Unrelated model")


@case("skills/codex-experience-capture/scripts/evaluate_lesson.py", "经验复用以有效证据和适用范围判定，重跑既有反例")
def lessons(t):
    m = t.load()
    row = dict(project_id="p", work_item_id="w", requirement_version=1, attempt_id="a")
    t.check(m.lookup(row) == ("p", "w", 1, "a"), "Version-specific identity")
    t.expect(ValueError, m.lookup, dict(row, requirement_version=0))
    suite = unittest.defaultTestLoader.loadTestsFromModule(importlib.import_module("test_evaluate_lesson"))
    result = unittest.TextTestRunner(stream=io.StringIO()).run(suite)
    t.check(result.testsRun >= 6 and result.wasSuccessful() and not result.skipped, "Existing lesson examples")


@case("skills/codex-image-workflow/scripts/migrate_markdown_images.py", "图片限于文档根目录，模拟中断回滚并保留原图和文档编码", "adapter")
def migration(t):
    m = t.load()
    base = t.tmp / "notes"
    local = t.file("notes/pic.png", b"local")
    other = t.file("assets/external.png", b"outside")
    doc = t.file("notes/a.md", "![[pic.png]]\n![](../assets/external.png)\n![](https://example.invalid/x.png)")
    ids = {p: sha(p) for p in (local, other, doc)}
    images, _ = m.discover(base)
    t.check(set(images) == {local}, "Explicit root by default")
    t.expect(ValueError, m.discover, base, other.parent)
    plan = json.loads(t.cli("--root", base)[0])
    t.check(plan["image_count"] == 1 and all(sha(p) == h for p, h in ids.items()), "Plan only")
    internal = t.file("notes/sub/new.jpg", b"sample")
    second = t.file("notes/b.md", b"\xef\xbb\xbftext\r\n![[sub/new.jpg]]\r\n")
    untouched = t.file("notes/same.md", b"unchanged\r\n")
    ids.update({p: sha(p) for p in (second, untouched, internal)})
    t.check(set(m.discover(base, internal.parent)[0]) == {internal}, "Narrower folder")
    original, calls = m._replace_text, []

    def interrupted(*args):
        calls.append(args[0])
        if len(calls) == 2:
            raise OSError("synthetic")
        return original(*args)

    env = {"BILIBILI_IMAGE_COOKIE":"fixture", "CODEX_IMAGE_QUARANTINE_ROOT": str(t.tmp / "quarantine")}
    remote = "https://example.invalid/local.png"
    with patch.object(m, "upload", return_value=remote), patch.dict(os.environ, env), \
            patch.object(sys, "argv", ["migrate", "--root", str(base), "--apply"]):
        with patch.object(m, "_replace_text", side_effect=interrupted):
            t.expect(OSError, m.main)
        t.check(len(calls) == 3 and calls[0] == calls[-1] and all(sha(p) == h for p,h in ids.items()), "Rollback")
        t.check(m.main() == 0 and all(sha(p) == ids[p] for p in (untouched, other, local, internal)), "Keep originals")
        t.check(second.read_bytes() == f"\ufefftext\r\n![new]({remote})\r\n".encode(), "BOM and CRLF")
        t.check("../assets/external.png" in doc.read_text("utf-8"), "Outside reference retained")


@case("skills/codex-knowledge-system/scripts/build_knowledge.py", "知识索引解析元数据和正文，无前言时不丢文本")
def knowledge(t):
    m = t.load()
    meta, text = m.parse(t.file("a.md", "---\ntitle: 示例\n---\n正文"))
    t.check(meta["title"] == "示例" and text.strip() == "正文", "Metadata and body")
    t.check(m.parse(t.file("b.md", "直接正文")) == ({}, "直接正文"), "Missing metadata")


@case("skills/codex-knowledge-system/scripts/build_mindmaps.py", "思维导图读取标题并隔离标签里的结构字符")
def maps(t):
    m = t.load()
    meta, text = m.parse(t.file("a.md", "---\ntitle: Test\n---\n正文"))
    t.check(meta["title"] == "Test" and text.strip() == "正文", "Metadata")
    t.check(not set(m.mermaid_label("[A](B){C}")) & set("[](){}"), "No accidental structure")


@case("skills/codex-self-evolution/subskills/imported-codex-home/codex-autoresearch/upstream/scripts/autoresearch_report.py", "历史数据导出区分数值和文本，带公式前缀的文本不能执行")
def history(t):
    m = t.load()
    t.check(m._metric(0) == "0" and m._metric(None) == "", "Zero is not absent")
    t.check(m._spreadsheet_text("=1+2") == "'=1+2", "Spreadsheet escaping")
    t.check(m._single_line("a\nb") == "a b", "Single-line labels")


@case("skills/codex-self-evolution/subskills/imported-codex-home/codex-autoresearch/upstream/tests/e2e-fixtures/counter_reduction/scripts/score.py", "计数实验只读取当前样例值，拒绝无效数字", "fixture")
def counter(t):
    src = t.file("src/value.txt", "7\n")
    t.check(t.cli()[0].strip() == "7", "Score from fixture")
    src.write_text("bad", encoding="utf-8")
    t.expect(ValueError, t.cli)


@case("skills/codex-self-evolution/subskills/imported-codex-home/codex-autoresearch/upstream/tests/e2e-fixtures/interactive_unittest_fix/scripts/score.py", "实验评分器能区分原始失败和修复后样例", "fixture")
def grader(t):
    for op, count in [("-", 1), ("+", 0)]:
        t.file("src/math_utils.py", f"def add(a,b): return a {op} b\n")
        t.check(json.loads(t.cli()[0]) == {"failure_count": count}, f"Detect {count} failing tests")


@case("skills/codex-self-evolution/subskills/imported-codex-home/codex-autoresearch/upstream/tests/e2e-fixtures/interactive_unittest_fix/src/math_utils.py", "保留故意失败的实验起点，确保评分器仍能发现错误", "fixture")
def negative_fixture(t):
    m = t.load()
    score = t.path.parents[1] / "scripts" / "score.py"
    t.file("src/math_utils.py", t.source)
    t.check(m.add(2, 3) != 5 and json.loads(t.cli(script=score)[0])["failure_count"] == 1, "Baseline fails")
    t.file("src/math_utils.py", "def add(a,b): return a + b\n")
    t.check(json.loads(t.cli(script=score)[0])["failure_count"] == 0, "Temporary repair passes")


@case("skills/codex-task-execution/scripts/task_outcomes.py", "任务结果按原件摘要核验，拦截变更、重复键和越界路径")
def results(t):
    m = t.load()
    f = t.file("sample.txt", "original")
    item = {"id": "demo", "path": f.name, "sha256": sha(f)}
    t.check(m.proof(item, t.tmp, {})["verification"] == "matched", "Evidence readback")
    f.write_bytes(b"new")
    t.check(m.proof(item, t.tmp, {})["verification"] == "changed", "Mutation detected")
    t.expect(ValueError, m.proof, dict(item, path="../x"), t.tmp, {})
    t.expect(ValueError, m.unique_object, [("id", 1), ("id", 2)])


@case("skills/codex-task-execution/subskills/imported-codex-home/jupyter-notebook/upstream/scripts/new_notebook.py", "笔记本标题替换保留其他单元，空模板不接受")
def notebook(t):
    m = t.load()
    data = {"cells": [{"cell_type": "markdown", "source": ["# Old\n"]}, {"source": ["x"]}]}
    m.update_title(data, "experiment", "Demo")
    t.check("Demo" in data["cells"][0]["source"][0] and data["cells"][1] == {"source": ["x"]}, "Header only")
    t.expect(SystemExit, m.update_title, {"cells": []}, "tutorial", "Test")


@case("skills/codex-task-execution/subskills/imported-codex-home/transcribe/upstream/scripts/transcribe_diarize.py", "转写工具仅验证本地选项，非法格式及缺少配置时不发送请求", "isolated")
def options(t):
    m = t.load()
    t.check(m._normalize_response_format(" JSON ") == "json", "Response format")
    t.expect(SystemExit, m._normalize_response_format, "other")
    with patch.dict(os.environ, {}, clear=True):
        m._ensure_api_key(True)
        t.expect(SystemExit, m._ensure_api_key, False)
