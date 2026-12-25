"""Pixel-level fixtures only. No visual generation backend or real artwork."""
import base64
from io import BytesIO
import json
import sys
from unittest.mock import patch

from PIL import Image
from probe import case


@case("skills/codex-image-workflow/subskills/imported-codex-home/academic-figure-generation/upstream/scripts/check_runtime.py", "运行环境按完整依赖名称检查，拒绝仅有父包的误报")
def dependencies(t):
    m = t.load()
    t.check(m.has_module("json.decoder"), "Present submodule")
    t.check(not m.has_module("json.missing_submodule"), "Missing submodule")
    t.check(not m.has_module("missing_parent.missing_submodule"), "Missing parent")
    with patch.object(m, "REQUIRED_MODULES", ["json", "sys"]):
        t.check(m.main() == 0, "All dependencies pass")
    with patch.object(m, "REQUIRED_MODULES", ["nonexistent_module_for_test"]):
        t.check(m.main() == 1, "Failure exit")


@case("skills/codex-image-workflow/subskills/imported-codex-home/academic-figure-generation/upstream/scripts/generate.py", "本地图像载荷解码并拒绝无效内容，不连接生成服务", "isolated")
def image_payload(t):
    m = t.load()
    buf = BytesIO()
    Image.new("RGB", (2, 3)).save(buf, format="JPEG")
    result = m._b64_to_png_bytes(base64.b64encode(buf.getvalue()).decode())
    with Image.open(BytesIO(result)) as im:
        t.check(im.size == (2, 3) and im.format == "PNG", "Valid decoded size")
    t.expect(OSError, m._b64_to_png_bytes, "eA==")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/assemble_extended_atlas.py", "大尺寸单元等比放入固定网格并识别空单元")
def fit(t):
    m = t.load()
    image = Image.new("RGBA", (400, 200), "red")
    out = m.fit_to_cell(image)
    t.check(out.size == (192, 208) and m.edge_alpha_count(out, 2) == 0, "Contained cell")
    t.check(m.fit_to_cell(Image.new("RGBA", (3, 3))).getbbox() is None, "No invented pixels")


def vote(pair="p", a="screen-left", b="screen-right"):
    return {"pair": pair, "A": a, "B": b}


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/combine_direction_blind_verdicts.py", "盲评按独立文件多数表决，拒绝重复、空白和缺项")
def consensus(t):
    f = [t.file(f"{i}.json", json.dumps({"pairs": [v]})) for i, v in enumerate(
        [vote(), vote(), vote(a="ambiguous")])]
    dest = t.tmp / "votes.json"

    def combine(paths, status=0):
        t.cli(*(a for p in paths for a in ("--verdicts", p)), "--json-out", dest, status=status)

    combine(f)
    t.check(json.loads(dest.read_bytes())["pairs"][0]["A"] == "screen-left", "Two of three")
    t.file("1.json", json.dumps({"pairs": [vote(a="screen-right")]}))
    combine(f)
    data = dest.read_bytes()
    t.check(json.loads(data)["pairs"][0]["A"] == "ambiguous", "No majority")
    combine(f[:2], None)
    combine([f[0]]*3, None)
    for invalid in ([], [vote(), vote()], [vote("q")], [{"pair": "p"}], [vote(a="other")]):
        t.file("2.json", json.dumps({"pairs": invalid}))
        combine(f, None)
    t.check(dest.read_bytes() == data, "Invalid ballots never replace output")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/compose_atlas.py", "透明像素清理不影响可见区域，拒绝错误画布尺寸")
def transparency(t):
    m = t.load()
    im = Image.new("RGBA", (2, 1), (1, 2, 3, 0))
    im.putpixel((1, 0), (1, 2, 3, 4))
    im.save("pixel.png")
    out = m.clear_transparent_rgb(im)
    t.check(out.tobytes() == bytes([0, 0, 0, 0, 1, 2, 3, 4]), "Only clear invisible colors")
    t.expect(SystemExit, m.compose_from_source_atlas, t.tmp / "pixel.png", False)


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/compose_cardinal_anchor_strip.py", "四向参考按顺序拼接，缺失和空白时保留原输出")
def strip(t):
    dest = t.tmp / "strip.png"
    args = ("--anchors-dir", t.tmp, "--output", dest)
    t.cli(*args, status=None)
    for i, label in enumerate(["000", "090", "180", "270"]):
        Image.new("RGBA", (192, 208), (1+i, 0, 0, 255)).save(label+".png")
    t.cli(*args)
    with Image.open(dest) as im:
        t.check(im.size == (768, 208) and [im.getpixel((192*i, 1))[0] for i in range(4)] == [1, 2, 3, 4],
                "Cardinal order")
    old = dest.read_bytes()
    Image.new("RGBA", (192, 208)).save("180.png")
    t.cli(*args, status=None)
    t.check(dest.read_bytes() == old, "Rejected empty reference")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/derive_running_left_from_running_right.py", "逐格镜像保持帧序和原图，不允许未经确认覆盖")
def mirror_cells(t):
    m = t.load()
    im = Image.new("RGBA", (4, 1))
    im.putdata([(x, 0, 0, 255) for x in (1, 2, 3, 4)])
    out = m.mirror_strip_preserving_frame_order(im, 2)
    t.check(out.tobytes()[::4] == bytes([2, 1, 4, 3]), "Per cell mirror")
    t.check(im.tobytes()[::4] == bytes([1, 2, 3, 4]), "Source retained")
    t.cli("--run-dir", t.tmp, status=None)


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/despill_chroma_edges.py", "去色溢出不改透明度，拒绝强度越界")
def spill(t):
    m = t.load()
    key = (0, 255, 0)
    im = Image.new("RGBA", (12, 8), (4, 7, 20, 255))
    result, meta = m.decontaminate_image(im, chroma_key=key, strength=0)
    t.check(result.tobytes() == im.tobytes() and meta["strength"] == 0, "Zero correction")
    t.expect(ValueError, m.decontaminate_image, im, chroma_key=key, strength=2)


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/extract_cardinal_anchors.py", "按阈值去除纯色背景，前景和边界分开计数")
def chroma(t):
    m = t.load()
    image = Image.new("RGBA", (8, 8), (20, 237, 2, 255))
    image.putpixel((3, 3), (255, 0, 0, 255))
    out = m.remove_chroma_background(image, (20, 237, 2), 2)
    t.check(out.getbbox() == (3, 3, 4, 4), "Keep center")
    t.check(m.edge_alpha_count(out, 1) == 0 and m.alpha_count(out) == 1, "No edge leak")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/extract_strip_frames.py", "提取帧时只接受声明过的状态")
def extraction(t):
    m = t.load()
    t.check(m.parse_states("all") == list(m.ROW_FRAME_COUNTS) and "idle" in m.parse_states("all"), "All rows")
    t.check(m.parse_states(" idle ") == ["idle"], "Trim state")
    t.expect(SystemExit, m.parse_states, "idle,unknown")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/inspect_frames.py", "检查非透明像素和越界像素，拒绝未登记状态")
def inspect(t):
    m = t.load()
    im = Image.new("RGBA", (8, 8))
    im.putpixel((0, 4), (1, 2, 3, 4))
    t.check(m.alpha_nonzero_count(im) == 1 and m.edge_alpha_count(im, 1) == 1, "Detect edge")
    t.expect(SystemExit, m.parse_states, "unknown")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/make_contact_sheet.py", "预览网格区分常规格与扩展中性格")
def contact(t):
    m = t.load()
    r, c = m.EXTENDED_NEUTRAL_LOOK_FRAME
    t.check(m.is_used_cell(11, r, c) and "neutral" in m.frame_count_label(11, r), "Neutral frame")
    t.check(not m.is_used_cell(9, 0, 8), "Out of row")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/make_direction_blind_qa_sheet.py", "盲评取格按角度定位，未知方向报错")
def blind_cell(t):
    m = t.load()
    atlas = Image.new("RGBA", (1536, 2288))
    atlas.putpixel((1, 9*208+3), (25, 0, 0, 255))
    t.check(m.atlas_cell(atlas, "000").getbbox() == (1, 3, 2, 4), "Correct quadrant")
    t.expect(ValueError, m.atlas_cell, atlas, "undefined")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/make_direction_qa_sheet.py", "焦点裁切保留上部信息，透明单元保持为空")
def crop(t):
    m = t.load()
    cell = Image.new("RGBA", (192, 208))
    t.check(m.focused_head_cell(cell).getbbox() is None, "No foreground")
    cell.paste((255, 0, 0, 255), (70, 0, 100, 10))
    cell.paste((0, 0, 255, 255), (70, 195, 100, 208))
    out = m.focused_head_cell(cell)
    t.check(out.getchannel("R").getbbox() and not out.getchannel("B").getbbox(), "Upper region only")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/measure_direction_continuity.py", "相邻帧度量保留位移和面积，空帧不伪造比例")
def continuity(t):
    m = t.load()
    a, b = Image.new("RGBA", (8, 8)), Image.new("RGBA", (8, 8))
    a.putpixel((1, 1), (9, 0, 0, 255))
    empty = m.pair_metric(a, b)
    t.check(empty["centerDelta"] is None and empty["areaRatio"] is None, "Undefined ratio")
    b.putpixel((4, 5), (9, 0, 0, 255))
    pair = m.pair_metric(a, b)
    t.check(pair["centerDelta"] == 5 and pair["diffPixels"] == 2 and pair["areaRatio"] == 1, "3-4-5 shift")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/prepare_pet_run.py", "任务标识规范化并去除目录字符")
def pet_id(t):
    m = t.load()
    t.check(m.slugify(" A --- B! ") == "a-b" and m.display_from_slug("a-b") == "A B", "ID to display")
    t.check(m.slugify("../a\\b") == "a-b" and m.slugify("../") == "", "No directory traversal")


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/render_animation_previews.py", "预览按文件顺序读帧，数量不符停止")
def frames(t):
    m = t.load()
    row = t.tmp / "idle"
    row.mkdir()
    for n in [2, 1]:
        Image.new("RGBA", (192, 208), (n, 0, 0, 255)).save(row / f"{n:02}.png")
    t.check([im.getpixel((1, 1))[0] for im in m.load_frames(t.tmp, "idle", 2)] == [1, 2], "Sorted input")
    t.expect(SystemExit, m.load_frames, t.tmp, "idle", 3)


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/validate_atlas.py", "图集验收识别透明区残留，拒绝尺寸不符")
def atlas(t):
    m = t.load()
    image = Image.new("RGBA", (2, 1), (0, 0, 0, 0))
    image.putpixel((0, 0), (2, 2, 3, 0))
    image.save("bad.png")
    t.check(m.transparent_rgb_residue_count(image) == 1 and m.alpha_nonzero_count(image) == 0,
            "Invisible residue")
    t.cli("bad.png", "--json-out", "check.json", status=None)


@case("skills/codex-image-workflow/subskills/imported-codex-home/hatch-pet/upstream/scripts/validate_direction_blind_verdicts.py", "盲评结果必须包含完整且唯一的方向对，硬性歧义阻止通过")
def verdict(t):
    expected = {"pair": "p", "A": {"expected_direction": "screen-left", "source_direction": "270"},
                "B": {"expected_direction": "screen-right", "source_direction": "090"}}

    def run(keys, votes, valid):
        key = t.file("key.json", json.dumps({"pairs": keys}))
        choice = t.file("votes.json", json.dumps({"pairs": votes}))
        t.cli("--answer-key", key, "--verdicts", choice, "--json-out", "out.json", status=0 if valid else 1)
        output = json.loads((t.tmp / "out.json").read_text(encoding="utf-8"))
        t.check(output["ok"] is valid, "Verdict must match exit status")
        return output
    run([expected], [vote()], True)
    t.check(run([expected], [vote(a="ambiguous")], False)["unconfirmed"], "Hard ambiguity")
    review = run([dict(expected, gate="review")], [vote(a="ambiguous")], True)
    t.check(review["reviewRequired"] and not review["unconfirmed"], "Advisory warning retained")
    for keys, votes in [([dict(expected, axis="bad")], [vote()]), ([dict(expected, A={})], [vote()]),
                        ([expected], [vote(a=[])]), ([], []), ([expected], []), ([expected, expected], [vote()]),
                        ([expected], [vote(), vote()]), ([expected], [vote(), vote("q")])]:
        t.check(run(keys, votes, False)["errors"], "Invalid correspondence")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/scripts/generate_openrouter_schematic.py", "本地参考输入编码与缺文件拒绝，不发送外部请求", "isolated")
def reference(t):
    m = t.load()
    ref = t.file("test.png", b"unit")
    data = m.reference_to_payload(str(ref))
    t.check(data["image_url"]["url"] == "data:image/png;base64,dW5pdA==", "Local payload")
    t.expect(SystemExit, m.reference_to_payload, "missing.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/scripts/nature_figure_backend.py", "临时后端配置读写，拒绝无效后端并保留其他设置")
def backend(t):
    m = t.load()
    path = t.file("config.json", '{"keep":1}')
    m.set_backend(path, "Python")
    t.check(m.read_config(path) == {"keep": 1, "backend": "python"}, "Config merge")
    t.expect(SystemExit, m.set_backend, path, "other")
    m.clear_backend(path)
    t.check(m.read_config(path) == {"keep": 1}, "Config restored")
