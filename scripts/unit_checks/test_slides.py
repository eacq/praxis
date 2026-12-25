"""File-based slide workflow checks using test records and a tiny local deck."""
from contextlib import contextmanager
import importlib
import io
import json
from pathlib import Path
import sys
from unittest.mock import patch
import zipfile

from PIL import Image
from probe import ROOT, case, sha


@case("skills/codex-office-cli/subskills/imported-codex-home/nature-paper2ppt/upstream/scripts/audit_pptx_quality.py", "文稿质检按放映关系定位页面，损坏引用不能出具正常报告")
def slide_order(t):
    from pptx import Presentation
    from pptx.util import Inches
    m = t.load()
    prs = Presentation()
    for text in ("A", "第二页"):
        page = prs.slides.add_slide(prs.slide_layouts[6])
        page.shapes.add_textbox(Inches(1), Inches(1), Inches(2), Inches(1)).text = text
    sample = ROOT / "docs/assets/codebase-memory-mcp-labeled.png"
    prs.slides[0].shapes.add_picture(str(sample), Inches(3), Inches(2), width=Inches(2))
    order = prs.slides._sldIdLst
    order.append(order[0])
    src = t.tmp / "reordered.pptx"
    prs.save(str(src))
    result = m.audit_pptx(src)
    t.check([s["text_chars"] for s in result["slides"]] == [3, 1], "Actual first slide is slide2.xml")
    t.check([s["slide"] for s in result["slides"]] == [1, 2], "Visible numbering")
    bad = t.tmp / "missing.pptx"
    with zipfile.ZipFile(src) as reader, zipfile.ZipFile(bad, "w") as writer:
        for part in reader.namelist():
            if part != "ppt/slides/slide2.xml":
                writer.writestr(part, reader.read(part))
    t.expect(SystemExit, m.audit_pptx, bad)
    for missing in ("[Content_Types].xml", "ppt/media/image1.png", "ppt/slides/_rels/slide1.xml.rels"):
        with zipfile.ZipFile(src) as reader, zipfile.ZipFile(bad, "w") as writer:
            t.check(missing in reader.namelist(), "Expected " + missing)
            for part in reader.namelist():
                if part != missing:
                    writer.writestr(part, reader.read(part))
        t.expect(SystemExit, m.audit_pptx, bad)


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/assemble_ppt.py", "组装前按页码排序，兼容大小写并排除样张")
def images(t):
    m = t.load()
    t.check(m.get_slide_images(str(t.tmp)) == [], "No frames")
    for name in ("slide_10.png", "SLIDE_2.PNG", "sample_slide.png", "slide_1.png", "slide_x.png"):
        t.file("origin_image/" + name, b"local")
    names = [Path(f).name for f in m.get_slide_images(str(t.tmp))]
    t.check(names == ["slide_1.png", "SLIDE_2.PNG", "slide_10.png"], "Numeric page order")


def hosts(t, fn):
    t.check(fn("https://api.atlascloud.ai/v1") and fn("https://ATLASCloud.ai."), "Base and child domains")
    t.check(not fn("https://atlascloud.ai.example.org") and not fn("https://notatlascloud.ai"),
            "Reject substring-only matches")


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/codex_ppt_runtime.py", "运行时按域名边界识别服务，短配置值不出现在展示中", "isolated")
def runtime(t):
    m = t.load()
    t.check(m._mask_secret("demo") == "****", "Short value hidden")
    hosts(t, m._is_atlascloud_base_url)


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/image_gen.py", "命令行预览对服务域名的判定与运行时一致", "isolated")
def backend_preview(t):
    hosts(t, t.load()._is_atlascloud_base_url)


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/image_providers/__init__.py", "提供方包只公开工厂与接口，导入不初始化远程任务", "package")
def exports(t):
    sys.path.insert(0, str(t.path.parents[1]))
    m = importlib.import_module("image_providers")
    t.check(Path(m.__file__).resolve() == t.path and set(m.__all__) == {"ImageProvider", "create_image_provider"},
            "Declared exports")
    t.expect(AttributeError, getattr, m, "UnregisteredImageProvider")


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/image_providers/atlascloud.py", "编辑和生成操作的模型后缀归一，空响应不返回任务号", "isolated")
def operation(t):
    sys.path.insert(0, str(t.path.parents[1]))
    m = importlib.import_module("image_providers.atlascloud")
    t.check(m.atlascloud_model_for_operation("sample/text-to-image", "edit") == "openai/sample/edit", "Edit suffix")
    t.check(m.atlascloud_model_for_operation("a/b/edit", "generate") == "a/b/text-to-image", "No double suffix")
    t.check(not m._prediction_id({}), "Absent task ID")


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/image_providers/base.py", "接口要求单次、编辑和批量入口，缺项不能实例化")
def abstract(t):
    cls = t.load().ImageProvider
    t.check(cls.__abstractmethods__ == {"generate", "edit", "generate_batch"}, "Three abstract operations")
    t.expect(TypeError, cls)


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/image_providers/factory.py", "工厂与预览使用相同的地址边界，不创建真实客户端", "adapter")
def provider(t):
    sys.path.insert(0, str(t.path.parents[1]))
    m = importlib.import_module("image_providers.factory")
    with (patch.object(m, "AtlasCloudImageProvider", return_value="primary"),
          patch.object(m, "OpenAICompatibleImageProvider", return_value="other")):
        t.check(m.create_image_provider(api_key=None, base_url="https://api.atlascloud.ai") == "primary", "Route")
        t.check(m.create_image_provider(api_key=None, base_url="https://notatlascloud.ai") == "other", "Other")
    hosts(t, m._is_atlascloud_base_url)


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/image_providers/openai_compatible.py", "限流退避解析支持小数，普通错误无虚假重试时长", "isolated")
def retry(t):
    sys.path.insert(0, str(t.path.parents[1]))
    m = importlib.import_module("image_providers.openai_compatible")
    t.check(m._extract_retry_after_seconds(Exception("retry-after: 2.5")) == 2.5, "Decimal delay")
    t.check(m._extract_retry_after_seconds(Exception("invalid")) is None, "No delay")


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/prepare_slide_prompts.py", "页面资料保留图片路径和角色说明，纯文本不误作图片")
def source_images(t):
    m = t.load()
    ref = m._parse_markdown_image("图示： ![主视图](fig.png)")
    t.check(ref["path"] == "fig.png" and "主视图" in ref["role"], "Reference and role")
    t.check(m._parse_markdown_image("ordinary text") is None, "Plain text")


def deck(t, dispatched=False):
    prompt = t.file("inputs/1.json", '{"note":"test"}')
    one = {"number": 1, "slide_id": "slide_01", "job": "inputs/1.json", "status": "pending"}
    if dispatched:
        one.update(status="dispatched", dispatch={"agent_id": "owner", "prompt": one["job"],
                                                  "prompt_sha256": sha(prompt)})
    two = {"number": 2, "slide_id": "slide_02", "job": "inputs/1.json", "status": "pending"}
    three = {"number": 3, "slide_id": "slide_03", "status": "accepted"}
    rows = {"max_concurrent_slides": 1, "slides": [one, two, three], "unrelated": ["保留"]}
    path = t.file("slide_jobs.json", json.dumps(rows, ensure_ascii=False))
    return path, prompt


def jobs(path):
    return json.loads(path.read_text(encoding="utf-8"))


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/record_slide_blocker.py", "受阻登记只允许匹配的工作者，保留已验收页")
def block(t):
    path, prompt = deck(t, True)
    before = sha(path)
    args = ("--reason", "缺资料", "--agent-id")
    t.cli(t.tmp, "--slide", "3", *args, "owner", status=None)
    t.cli(t.tmp, "--slide", "1", *args, "other", status=None)
    t.check(sha(path) == before, "Wrong assignment or completed slide preserved")
    t.cli(t.tmp, "--slide", "1", *args, "owner")
    t.check(jobs(path)["slides"][0]["status"] == "blocked", "Assigned worker can block")


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/record_slide_dispatch.py", "派发在同一把锁内检查容量，禁止重复领取或越过上限")
def dispatch(t):
    path, prompt = deck(t)
    t.cli(t.tmp, "--slide", "1", "--agent-id", "owner")
    t.check(jobs(path)["slides"][0]["dispatch"]["prompt_sha256"] == sha(prompt), "Prompt fingerprint")
    previous = sha(path)
    for n in ("1", "2"):
        t.cli(t.tmp, "--slide", n, "--agent-id", "other", status=None)
    t.check(sha(path) == previous, "No duplicate or overbooked claim")


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/record_slide_result.py", "拒绝错人、旧任务和无效图片，只将匹配结果写入对应页面")
def record(t):
    path, prompt = deck(t, True)
    src = t.tmp / "sample.png"
    Image.new("RGB", (7, 4), "blue").save(src)
    args = [t.tmp, "--slide", "1", "--backend-used", "built-in image tool", "--selected-source", src,
            "--qa-note", "local file contract only", "--agent-id"]
    t.cli(*args, "other", status=None)
    previous = sha(path)
    original = prompt.read_bytes()
    prompt.write_bytes(b"{}")
    t.cli(*args, "owner", status=None)
    prompt.write_bytes(original)
    target = t.tmp / "origin_image/slide_01.png"
    t.check(sha(path) == previous and not target.exists(), "No stale result")
    good = src.read_bytes()
    src.write_bytes(b"not an image")
    t.cli(*args, "owner", status=None)
    t.check(sha(path) == previous and not target.exists(), "Bad source rejected")
    src.write_bytes(good)
    import slide_run_state
    t.file("origin_image/slide_01.png", b"earlier")
    with patch.object(slide_run_state, "write_json", side_effect=OSError("write rejected")):
        t.expect(OSError, t.cli, *args, "owner")
    t.check(target.read_bytes() == b"earlier" and sha(path) == previous, "Image rollback with ledger")
    t.cli(*args, "owner")
    record = jobs(path)["slides"][0]
    t.check(record["result"]["final_image_sha256"] == sha(target) == sha(src) and record["status"] == "recorded",
            "Result bound to image")
    t.cli(*args, "owner", status=None)


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/remove_chroma_key.py", "色键值按 RGB 解析，非法位数拒绝")
def colors(t):
    m = t.load()
    t.check(m._parse_key_color("#01fF02") == (1, 255, 2), "RGB bytes")
    t.expect(SystemExit, m._parse_key_color, "#FF")


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/slide_job_status.py", "任务统计准确显示并发占用，查询保持台账原样")
def status(t):
    path, _ = deck(t, True)
    before = sha(path)
    data = json.loads(t.cli(t.tmp, "--json")[0])
    t.check(data["dispatch_slots_available"] == 0 and data["active_dispatches"] == ["slide_01"], "Occupied")
    t.check(data["counts"] == {"accepted": 1, "pending": 1, "dispatched": 1} and sha(path) == before,
            "Read-only counts")


@case("skills/codex-office-cli/subskills/imported-codex-home/ningzimu-codex-ppt/upstream/scripts/slide_run_state.py", "写入中断后先恢复附件再解锁，重试保留无关字段")
def rollback(t):
    m = t.load()
    path, _ = deck(t)
    before = sha(path)
    try:
        with m.locked_jobs(t.tmp) as data:
            data["change"] = 1
            raise ValueError("abort")
    except ValueError as exc:
        t.check(str(exc) == "abort" and sha(path) == before, "Rollback on failure")
    with m.locked_jobs(t.tmp) as data:
        data["change"] = 2
    t.check(jobs(path)["change"] == 2 and jobs(path)["unrelated"] == ["保留"], "Retry after abort")
    t.check(not list(t.tmp.glob("*.tmp")), "No temporary residue")
    t.expect(ValueError, m.max_concurrent_slides, {"max_concurrent_slides": 0})

    # A failed JSON replacement must unwind the linked output under the same lock.
    original_lock = m.FileLock
    target = t.tmp / "attached.bin"
    target.write_bytes(b"old")
    before = sha(path)
    observed = []

    @contextmanager
    def watch_lock(name):
        with original_lock(name):
            try:
                yield
            finally:
                observed.append((target.read_bytes(), sha(path)))

    with patch.object(m, "FileLock", watch_lock), patch.object(m, "write_json", side_effect=OSError("replace")):
        try:
            with m.locked_jobs(t.tmp, with_files=True) as (data, files):
                files.callback(target.write_bytes, target.read_bytes())
                target.write_bytes(b"new")
                data["change"] = 3
        except OSError as exc:
            t.check(str(exc) == "replace", "Replacement error propagated")
    t.check(observed == [(b"old", before)] and jobs(path)["change"] == 2, "Attachment restored before unlock")
