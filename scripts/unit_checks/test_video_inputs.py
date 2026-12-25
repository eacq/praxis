"""Local video input and state checks. No media output or external requests."""
from contextlib import redirect_stdout
from io import StringIO
import json
from pathlib import Path
import subprocess
import sys
from types import ModuleType
from unittest.mock import patch

from probe import case


@case("skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/generate_ppt_video.py", "视频输入按数字页码排序并排除样张", "isolated")
def pages(t):
    m = t.selected(["scan_slide_images"], Path=Path)
    t.expect(FileNotFoundError, m.scan_slide_images, str(t.tmp))
    for name in ("slide-10.png", "slide-2.png", "slide-sample.png", "figure-1.png"):
        t.file(name, b"dummy")
    result = [Path(p).name for p in m.scan_slide_images(str(t.tmp))]
    t.check(result == ["slide-2.png", "slide-10.png"], "Numerical slide order")


@case("skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/kling_api.py", "视频客户端缺少配置时停止，输出不显示模拟标识", "adapter")
def client(t):
    requests = ModuleType("requests")
    requests.Response = object
    with patch.dict(sys.modules, {"jwt": ModuleType("jwt"), "requests": requests}):
        m = t.load()
        t.expect(m.KlingConfigError, m.KlingVideoGenerator)
        log = StringIO()
        with redirect_stdout(log):
            m.KlingVideoGenerator("DEMO_MARKER_123456", "FIXTURE_ONLY")
        t.check("DEMO" not in log.getvalue() and "3456" not in log.getvalue(), "No access value fragments")


@case("skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/prompt_file_reader.py", "转场说明只匹配指定页对，不将正文写到日志")
def transitions(t):
    m = t.load()
    data = {"transitions": [{"from_slide": 2, "to_slide": 3, "prompt": "fixture-note"}]}
    reader = m.PromptFileReader(str(t.file("examples.json", json.dumps(data))))
    capture = StringIO()
    with redirect_stdout(capture):
        result = reader.generate_prompt("slide-02.png", "slide-03.png")
    t.check(result == "fixture-note", "Directed pair")
    t.expect(ValueError, reader.generate_prompt, "slide-03.png", "slide-02.png")
    t.check("fixture-note" not in capture.getvalue(), "Only status in logs")


@case("skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/simple_transition_prompt_generator.py", "通用与预览模板分开选择，不读取不存在的页面，日志保留状态", "isolated")
def templates(t):
    m = t.load()
    tool = m.SimpleTransitionPromptGenerator()
    output = StringIO()
    with redirect_stdout(output):
        a = tool.generate_prompt("none", "missing")
        b = tool.generate_preview_prompt("none")
    t.check(a not in output.getvalue() and b not in output.getvalue(), "Template text absent from logs")
    t.check(a == m.DEFAULT_TRANSITION_PROMPT and a != b, "Transition only")
    t.check(b == m.DEFAULT_PREVIEW_PROMPT and not list(t.tmp.iterdir()), "Preview without file writes")


@case("skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/transition_prompt_generator.py", "请求区分文字和图片，缺字段拒绝，模拟生成的两类正文不写入日志", "isolated")
def message(t):
    m = t.load()
    convert = m.TransitionPromptGenerator._to_openai_content
    rows = convert([{"type": "text", "text": "sample"}, {"type": "image",
                    "source": {"media_type": "image/png", "data": "eA=="}}])
    t.check(rows[0]["text"] == "sample" and rows[1]["image_url"]["url"] == "data:image/png;base64,eA==",
            "Order and media type")
    t.expect(KeyError, convert, [{"type": "image"}])
    # Use distinct local responses to check that neither path discloses generated text.
    tool = m.TransitionPromptGenerator.__new__(m.TransitionPromptGenerator)
    tool.provider = "local"
    tool.template = "example"
    output = StringIO()
    with patch.object(tool, "_encode_image", return_value=("eA==", "image/png")), \
            patch.object(tool, "_call_model", side_effect=["private-transition", "private-preview"]) as stub, \
            redirect_stdout(output):
        first = tool.generate_prompt("a.png", "b.png")
        second = tool.generate_preview_prompt("a.png")
    t.check(stub.call_count == 2 and (first, second) == ("private-transition", "private-preview"), "Returned both results")
    t.check(first not in output.getvalue() and second not in output.getvalue(), "Both results absent from logs")


@case("skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/video_composer.py", "合成器区分成功、非零退出和超时，不启动编码器", "adapter")
def encoder(t):
    m = t.load()
    obj = m.VideoComposer.__new__(m.VideoComposer)
    for code in (0, 2):
        with patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], code, "", "fixture")) as call:
            t.check(obj._run_ffmpeg(["example"]) is (code == 0), f"Status {code}")
            t.check(call.call_args.kwargs["timeout"] == m.FFMPEG_TIMEOUT, "Bounded time")
    with patch.object(subprocess, "run", side_effect=subprocess.TimeoutExpired("fixture", 1)):
        t.check(not obj._run_ffmpeg(["example"]), "Timeout not successful")


@case("skills/codex-office-cli/subskills/imported-codex-home/ppt-generator/upstream/video_materials.py", "素材元数据读写保留中文，缺少转场方案时拒绝", "adapter")
def materials(t):
    stub = ModuleType("kling_api")
    stub.KlingVideoGenerator = object
    with patch.dict(sys.modules, {"kling_api": stub}):
        m = t.load()
        t.expect(ValueError, m.VideoMaterialsGenerator, kling_client=object())
        obj = m.VideoMaterialsGenerator(kling_client=object(), prompt_generator=object())
        result = Path(obj.save_metadata(str(t.tmp), {"source": "本地资料"}))
        t.check(result.parent == t.tmp and json.loads(result.read_bytes()) == {"source": "本地资料"}, "Readback")
