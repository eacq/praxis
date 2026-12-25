"""Small graph invariants. No renderer, executable discovery or upstream writes."""
import base64
from urllib.parse import unquote
import xml.etree.ElementTree as ET
import zlib

from probe import case

XML = ('<mxfile><diagram id="a" name="工序"><mxGraphModel><root>'
       '<mxCell id="0"/><mxCell id="1" parent="0"/>'
       '<mxCell id="p" value="输入 20%" vertex="1" parent="1"><mxGeometry x="2" y="2" width="26" height="25" as="geometry"/></mxCell>'
       '<mxCell id="q" value="结果" vertex="1" parent="1"><mxGeometry x="70" y="2" width="26" height="25" as="geometry"/></mxCell>'
       '<mxCell id="e" edge="1" source="p" target="q" parent="1"/>'
       '</root></mxGraphModel></diagram></mxfile>')


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/autolayout.py", "图布局保留方向与边，拒绝无标识节点")
def graph_layout(t):
    m = t.load()
    dot = m.build_dot({"nodes": [{"id": "a"}, {"id": "b"}], "direction": "LR",
                       "edges": [{"source": "a", "target": "b"}]})
    t.check("rankdir=LR" in dot and '"a" -> "b"' in dot, "Directed edge retained")
    t.expect(KeyError, m.build_dot, {"nodes": [{}]})


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/buildup.py", "按依赖顺序显示，环路按原始顺序保留节点")
def reveal(t):
    m = t.load()
    t.check(m.reveal_order(["q", "p"], [("p", "q")]) == ["p", "q"], "Predecessor first")
    t.check(m.reveal_order(["b", "a", "b"], [("a", "b"), ("b", "a")]) == ["b", "a"], "Stable cycles")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/c4.py", "C4 标签区分角色与技术，处理空名称")
def c4(t):
    m = t.load()
    text = m.c4_label({"id": "db", "label": "库", "tech": "SQL", "desc": "试验"})
    t.check(text.startswith("库\n[") and "SQL" in text and text.endswith("\n试验"), "Three-part label")
    t.check(m.slug("!!!") == "page", "Empty slug fallback")
    t.expect(KeyError, m.c4_label, {})


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/ciimports.py", "流水线生成任务依赖并按矩阵维度计数")
def ci(t):
    m = t.load()
    nodes, edges = m.parse_actions({"jobs": {"build": {}, "test": {"needs": "build"}}}, "f", "ci", "g")
    t.check(any(e["source"] == "f//build" and e["target"] == "f//test" for e in edges), "Build precedes test")
    t.check(m.matrix_size({"matrix": {"arch": [1, 2], "cpu": [3, 4]}}) == 4, "Two axes")
    t.check(m.matrix_size({}) == 1, "No empty fanout")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/composeimports.py", "容器依赖区分别名、挂载来源与异常输入")
def compose(t):
    m = t.load()
    deps = m.dependencies({"depends_on": {"db": {}}, "links": ["api:alias"], "volumes_from": ["data:ro"]})
    t.check(deps == ["db", "api", "data"], "Resolve service names")
    t.check(m.dependencies({"depends_on": "bad"}) == [], "Scalar is not a list of characters")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/compress.py", "聚合重复跨组边，过滤内部连线")
def cluster(t):
    m = t.load()
    groups = {"a": 1, "b": 1, "c": 2}
    t.check(m.aggregate_edges([("a", "c"), ("b", "c")], groups) == {(1, 2): 2}, "Count crossings")
    t.check(not m.aggregate_edges([("b", "a")], groups), "Hide internal edges")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/dockerimports.py", "提取容器名与依赖，验证缺失配置的处理")
def docker(t):
    m = t.load()
    obj = {"Name": "/app", "Config": {"Labels": {"com.docker.compose.depends_on": "db:healthy,cache:x"}}}
    t.check(m.cname(obj) == "app" and m.depends_on(obj) == {"db", "cache"}, "Strip container prefixes")
    t.check(not m.depends_on({}) and m.cname({"Id": "abc"}) == "abc", "No inferred dependencies")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/drawio2mermaid.py", "转换流程图，保留中文节点与连线并拒绝非法方向")
def mermaid(t):
    page = ET.fromstring(XML).find("diagram")
    text = t.load().page_to_mermaid(page, "LR")
    t.check(text.startswith("flowchart LR") and "结果" in text and "-->" in text, "Labels and edge")
    t.cli(t.file("a.drawio", XML), "--direction", "BAD", status=None)


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/drawio2pptx.py", "按源图页序取名，检查 PNG 尺寸与文件标记")
def pptx(t):
    from PIL import Image
    m = t.load()
    Image.new("RGB", (5, 3)).save("test.png")
    t.check(m.page_names(t.file("a.drawio", XML)) == ["工序"], "Read page names")
    t.check(m.png_size("test.png") == (5, 3), "Read real PNG dimensions")
    export_check(t, m)
    t.expect(ValueError, m.png_size, t.file("bad.png", b"xyz"))
    data = (t.tmp / "test.png").read_bytes()
    t.expect(ValueError, m.png_size, t.file("signature", b"x"*16 + data[16:24]))
    t.expect(ValueError, m.png_size, t.file("checksum", data[:21] + bytes([data[21] ^ 1]) + data[22:]))
    zero = data[:16] + bytes(4) + data[20:29]
    zero += zlib.crc32(zero[12:]).to_bytes(4, "big") + data[33:]
    t.expect(ValueError, m.png_size, t.file("width", zero))
    t.expect(ValueError, m.png_size, t.file("truncated", data[:-5]))


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/drawiodiff.py", "差异图保留有向边，拒绝损坏 XML")
def diff(t):
    m = t.load()
    nodes, edges = m.parse(t.file("a.drawio", XML))
    t.check(nodes["q"][0] == "结果" and edges == {("p", "q")}, "Recover leaves and links")
    t.expect(SystemExit, m.parse, t.file("bad.drawio", "<bad"))


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/drawiohtml.py", "网页导出读取页面索引并处理 XML 声明")
def web(t):
    m = t.load()
    t.check(m.pages_of(t.file("a.drawio", XML)) == [("a", "工序")], "Page index")
    t.check(m.strip_prolog('<?xml version="1.0"?><svg/>') == "<svg/>", "No nested prolog")
    t.expect((ET.ParseError, SystemExit), m.pages_of, t.file("bad.drawio", "<broken"))


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/edgeports.py", "连线端口保留人工定位，缺任一坐标都不视为已定位")
def ports(t):
    m = t.load()
    t.check(m.has_port(m.set_style("dashed=1;", "source", 0.25, 1), "source"), "Set full exit")
    t.check(not m.has_port("exitX=0;", "source"), "Incomplete port")
    t.check(not m.has_port("exitX=0;exitY=0;", "target"), "Endpoint isolation")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/encode_drawio_url.py", "本地解码验证图形分享参数，区分浏览和编辑")
def url(t):
    m = t.load()
    data = m.encode(XML)
    body = base64.b64decode(unquote(data.split("#R")[1]))
    t.check(unquote(zlib.decompress(body, -15).decode()) == XML, "Lossless Unicode URL payload")
    t.check(m.edit_url(XML) != data and m.encode("") != data, "Distinct payloads and modes")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/explain.py", "图形说明保留节点内容，清除 HTML 干扰")
def explain(t):
    m = t.load()
    text = "\n".join(m.describe_page(ET.fromstring(XML).find("diagram")))
    t.check("输入" in text and "结果" in text, "Both labels described")
    t.check(m.clean("<b> A </b>   B") == "A B", "Markup stripped")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/goimports.py", "Go 导入只保留项目内已发现的包")
def golang(t):
    m = t.load()
    src = t.file("a.go", 'package p\nimport "root/db"\nimport "rooted/db"\nimport "fmt"\n')
    t.check(m.imports_of([src], "root", {"root/db", "rooted/db", "fmt"}) == {"root/db"}, "Module boundary")
    t.check(not m.imports_of([src], "root", {}), "Unresolved import")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/heatmap.py", "热图在上下界使用正确颜色，替换旧色不破坏其他样式")
def heat(t):
    m = t.load()
    colors = ["#000000", "#777777", "#ffffff"]
    t.check([m.ramp(colors, x) for x in (0, .5, 1)] == colors, "Exact anchors")
    res = m.set_style("rounded=1;fillColor=red;", "#aaa", "#bbb")
    t.check("red;" not in res and "rounded=1;" in res and res.count("fillColor=") == 1, "No stale fill")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/jsimports.py", "JavaScript 相对导入解析与外部依赖隔离")
def js(t):
    m = t.load()
    src = str(t.file("app.js", 'import "./lib"'))
    target = str(t.file("lib.js", "export default 1"))
    modules = {m.modid(target, str(t.tmp)): target}
    t.check(m.resolve("./lib", src, str(t.tmp), modules) == next(iter(modules)), "Relative import")
    t.check(m.resolve("lib", src, str(t.tmp), modules) is None, "External package ignored")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/k8simports.py", "读取新旧 Kubernetes 路由后端并过滤无关名称")
def kube(t):
    m = t.load()
    refs = m.ingress_backends({"spec": {"backends": [{"service": {"name": "api"}}, {"serviceName": "old"}]}})
    t.check(refs == {"api", "old"}, "Both API shapes")
    t.check(not m.ingress_backends({"spec": {"name": "not-a-service"}}), "No bare names")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/openapiimports.py", "识别嵌套规格引用，避免把描述文本误判成依赖")
def openapi(t):
    m = t.load()
    ref = "#/components/schemas/Box"
    t.check(list(m.find_refs({"data": [{"$ref": ref}]})) == ["Box"], "Nested local schema")
    t.check(not list(m.find_refs({"description": ref})), "Plain text not a reference")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/prdiff.py", "差异清单分开统计增删，空清单无虚构项")
def pr(t):
    m = t.load()
    text = m.render_markdown([{"path": "x", "status": "added"}, {"path": "y", "status": "removed"}], ".")
    t.check("+1 added" in text and "-1 removed" in text and "x" in text, "Changelog counts")
    t.check("0 file(s)" in m.render_markdown([], "."), "No files")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/pyclasses.py", "提取 Python 顶层继承关系，容忍语法残缺文件")
def classes(t):
    m = t.load()
    src = t.file("a.py", "class Child(Base):\n    class Nested: pass\n")
    t.check(m.classes_in("a", src) == [("a.Child", "Child", ["Base"])], "Top level only")
    t.check(m.classes_in("a", t.file("b.py", "class :")) == [], "Bad syntax")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/pyimports.py", "导入图匹配最长模块前缀并忽略无关包")
def pyimports(t):
    m = t.load()
    t.check(m.resolve("a.b.C", "caller", {"a", "a.b"}) == "a.b", "Longest import prefix")
    t.check(m.resolve("abc", "caller", {"a"}) is None, "Unrelated module")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/raster2drawio.py", "栅格转图的数据层保留几何与转义字符，缺坐标报错")
def raster(t):
    m = t.load()
    node = {"id": "x", "label": "A&B", "x": 2, "y": 3}
    tree = ET.fromstring(m.to_drawio([node], []))
    t.check(tree.find('.//mxCell[@id="x"]').get("value") == "A&B", "Label round trip")
    t.expect(KeyError, m.to_drawio, [{"id": "x"}], [])


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/relabel.py", "可修改的文字槽排除节点编号和连接属性")
def labels(t):
    m = t.load()
    slots = [(a.tag, key, a.get(key)) for a, key in m.label_slots(ET.ElementTree(ET.fromstring(XML)))]
    t.check(("diagram", "name", "工序") in slots and ("mxCell", "value", "结果") in slots, "Label slots")
    t.check(not any(k in ("id", "source", "target") for _, k, _ in slots), "No identifier rewrites")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/repair_png.py", "PNG 区分可修复的末尾缺失和损坏的主体")
def png(t):
    from PIL import Image
    m = t.load()
    Image.new("RGB", (4, 1)).save("f.png")
    data = (t.tmp / "f.png").read_bytes()
    t.check(not m.needs_repair(data) and m.needs_repair(data[:-8]), "Only truncated trailer")
    t.expect(ValueError, m.needs_repair, data[:24]+bytes([data[24] ^ 1])+data[25:])
    t.expect(ValueError, m.needs_repair, data[:30])


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/restyle.py", "重设样式只替换指定键，保留其他属性")
def restyle(t):
    m = t.load()
    text = m.set_keys("ellipse;rounded=1;fillColor=old;", fillColor="new")
    t.check("ellipse;" in text and "rounded=1;" in text and m.get_key(text, "fillColor") == "new", "Set fill")
    t.check("old" not in text and not m.get_key(text, "strokeColor"), "No unrelated value")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/runbook.py", "交互流程识别入口和后继，损坏图不生成结果")
def runbook(t):
    m = t.load()
    nodes, edges, start = m.parse(t.file("a.drawio", XML))
    t.check(start == "p" and nodes["q"]["label"] == "结果" and edges, "Start at zero indegree")
    t.expect((ET.ParseError, SystemExit), m.parse, t.file("b.drawio", "<<"))


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/rustimports.py", "Rust 解析采用已知最长模块，排除自身")
def rust(t):
    m = t.load()
    modules = {("a",), ("a", "b")}
    t.check(m.resolve(("a", "b", "C"), modules, ("d",)) == ("a", "b"), "Longest prefix")
    t.check(m.resolve(("a",), modules, ("a",)) is None, "Ignore self")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/seqlayout.py", "时序消息遵守参与者集合，拒绝未知对象")
def sequence(t):
    m = t.load()
    spec = {"participants": [{"id": "u"}, {"id": "v"}], "messages": [{"from": "u", "to": "v", "label": "请求"}]}
    t.check("请求" in m.layout(spec), "Valid message")
    spec["messages"][0]["to"] = "z"
    t.expect(SystemExit, m.layout, spec)


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/shapesearch.py", "图标检索按标签返回精确样式，空查询无结果")
def shapes(t):
    m = t.load()
    shapes = [{"title": "Box", "tags": "cube", "style": "box", "w": 30, "h": 20}]
    tags = m.build_tag_map(shapes)
    t.check(m.search(shapes, tags, "cube", 1)[0]["style"] == "box", "Exact tag")
    t.check(not m.search(shapes, tags, "", 1), "Empty query")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/sqlerd.py", "SQL 读取复合参数、主键和外键并略过注释")
def sql(t):
    m = t.load()
    result = m.parse_tables("CREATE TABLE A (id INT PRIMARY KEY, cost DECIMAL(9,2), b INT REFERENCES B(id));")
    t.check("id" in result["a"]["pks"] and ("b", "b") in result["a"]["fks"], "DDL references")
    t.check(not m.parse_tables("-- CREATE TABLE wrong (x INT);"), "Ignore comments")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/svgflow.py", "只为连线路径添加流向样式，反向时符号翻转")
def svg(t):
    m = t.load()
    svg = '<svg><path d="M0 0"/><path d="M0 1" pointer-events="stroke"/></svg>'
    data, count = m.animate(svg, 2, "1 2", False)
    other, _ = m.animate(svg, 2, "1 2", True)
    t.check(count == 1 and data.count('class="dio-flow"') == 1, "Only the edge path")
    t.check("-3" in data and "-3" not in other, "Reverse dash")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/tfimports.py", "Terraform 解析保留嵌套块并排除注释")
def terraform(t):
    m = t.load()
    text = 'resource "box" "main" { tags = { name = "demo" } }\n'
    rows = list(m.parse_blocks(text))
    t.check(len(rows) == 1 and rows[0][1:3] == ("box", "main") and "demo" in rows[0][3], "Nested block")
    t.check(not list(m.parse_blocks("# " + text)), "Ignore comments")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/tfstate.py", "状态文件按层遍历，跳过只读数据源")
def state(t):
    m = t.load()
    result = []
    m.walk_module({"resources": [{"mode": "data"}], "child_modules": [
        {"address": "module.sub", "resources": [{"address": "module.sub.a", "type": "box"}]}]}, result)
    t.check(len(result) == 1 and result[0][0] == "module.sub.a", "Managed only")
    t.check(result[0][4] == "module.sub", "Retained parent")
    m.walk_module({}, result)
    t.check(len(result) == 1, "Empty module")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/timelapse.py", "历史采样保留首尾，空历史返回空列表")
def history(t):
    m = t.load()
    ids = m.sample_indices(27, 6)
    t.check(len(set(ids)) == 6 and ids[0] == 0 and ids[-1] == 26, "Endpoint retention")
    t.check(m.sample_indices(0, 6) == [], "Empty history")


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/tubemap.py", "线路图只接受已定义站点，保留站名")
def metro(t):
    m = t.load()
    graph = {"stations": {"a": {"label": "入口", "gx": 0, "gy": 0}, "b": {"gx": 1, "gy": 1}},
             "lines": [{"name": "R", "stations": ["a", "b"], "color": "#123456"}]}
    xml, nodes, lines = m.build(graph)
    t.check(nodes == 2 and lines == 1 and "入口" in xml, "Connected stations")
    graph["lines"][0]["stations"].append("z")
    t.expect(SystemExit, m.build, graph)


@case("skills/codex-image-workflow/subskills/drawio-skill/scripts/validate.py", "图形校验区分空页面与空模型")
def lint(t):
    m = t.load()
    page = ET.fromstring(XML).find("diagram")
    t.check(not m.check_page(page)[0], "Valid graph structure")
    t.check(bool(m.check_page(ET.fromstring("<diagram/>"))[0]), "Missing graph model")


# Replayed on the same PNG target, with an in-memory export double only.
def export_check(t, m):
    import sys
    from unittest.mock import patch
    from pptx import Presentation
    from PIL import Image

    source = t.file("pair.drawio", '<mxfile><diagram name="甲"/><diagram name="乙"/></mxfile>')
    dest = t.file("pair.pptx", b"before")

    def write_page(path, index, out, scale):
        Image.new("RGB", (8, 4), (index, 42, 24)).save(out)
        return True

    argv = [str(t.path), str(source), "-o", str(dest)]
    with patch.object(sys, "argv", argv), patch.object(m, "export_page", write_page):
        m.main()
        pages = Presentation(dest).slides
        t.check([page.shapes[0].text for page in pages] == ["甲", "乙"], "Slides in requested order")
        copy = dest.read_bytes()
    with patch.object(sys, "argv", argv), patch.object(m, "export_page",
            lambda *args: args[1] == 1 and write_page(*args)):
        t.expect(SystemExit, m.main)
        t.check(dest.read_bytes() == copy, "A failed page cannot replace the complete presentation")
