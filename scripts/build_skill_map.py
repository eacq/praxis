"""Build the two skill maps and the cross-linked catalog from repository sources.

Run this file with --check for a read-only comparison. --write requires PySide6
and the fonts listed in the diagram provenance. Review the results before
accepting new hashes in docs/readme-design-system.json.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys
from html import escape
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PUBLIC_REPO = "https://github.com/eacq/praxis"
ASSETS = ROOT / "docs/assets/praxis"
sys.path.insert(0, str(ROOT / "skills/codex-skill-packaging/scripts"))
from skill_discovery import catalog

# Coordinates are for readability only. The registry determines every edge.
# Short IDs remain stable even if the registry entries are reordered.
LAYOUT = [
    ("self-evolution", "自我迭代", "Self-evolution", 2, 1.88),
    ("requirement-authoring", "需求定义", "Requirements", 3.92, .04),
    ("workflow-design", "工作流设计", "Workflow design", 4, 4.72),
    ("task-execution", "任务执行", "Task execution", 2, 7.10),
    ("architecture-iteration", "架构迭代", "Architecture", 2, 2.99),
    ("information-gathering", "信息搜集", "Research", 3.12, 2),
    ("learning", "方法学习", "Learning", 3.12, 3.50),
    ("conversation-continuity", "对话衔接", "Continuity", .75, .04),
    ("experience-capture", "经验提炼", "Capture", 2, 5.51),
    ("knowledge-system", "知识管理", "Knowledge", 2, 4.25),
    ("error-feedback", "错误反馈", "Error feedback", 2.98, 5.03),
    ("exact-word-layout", "Word 精排", "Word layout", 0, 5.49),
    ("image-workflow", "图像工作流", "Images", .85, 6.94),
    ("office-cli", "办公文档", "Office CLI", 1, 5.49),
    ("text-style", "文本风格", "Text style", 1, 8.53),
    ("file-organization", "文件整理", "File handling", 0, 4.16),
    ("credential-management", "凭据管理", "Credentials", 3.85, 8.62),
    ("tool-installation", "工具安装", "Install tools", 3.05, 7.48),
    ("runtime-environments", "运行环境", "Environments", 4, 6.70),
    ("git-operations", "Git 操作", "Git operations", 0, 2.60),
    ("project-optimization", "项目优化", "Project setup", 2.22, .89),
    ("skill-packaging", "技能封装", "Packaging", .98, 2.75),
    ("skill-portability", "技能迁移", "Portability", .94, 1.64),
]
PLANES = {
    "control": ("任务控制", "Control", "#112A46"),
    "evidence": ("证据与经验", "Evidence", "#006966"),
    "capability": ("内容交付", "Delivery", "#964619"),
    "platform": ("工程支撑", "Platform", "#365DA4"),
}
W, H = 2400, 2770
INK, PAPER, GRAY = "#112A46", "#FBFAF7", "#486078"
IDS = {"codex-" + node[0]: i for i, node in enumerate(LAYOUT, 1)}


def data():
    config = json.loads((ROOT / "config/agent-owner-connections.json").read_text("utf-8-sig"))
    rows = list(catalog(ROOT).values())
    owners = {item["owner"]: item for item in config["owners"]}
    if set(owners) != set(IDS) or set(IDS) != {x["owner"] for x in rows if x["role"] == "owner"}:
        raise ValueError("Review layout after a change to the registered owners")
    nodes = []
    for name, number in IDS.items():
        key, zh, en, x, y = LAYOUT[number - 1]
        subs = [item for item in rows if item["owner"] == name and item["role"] != "owner"]
        node = owners[name]
        nodes.append(dict(id=number, name=name, zh=zh, en=en, plane=node["plane"],
                          x=254+473*x, y=400+247*y, skill=node["skill"], branches=subs,
                          count=sum(s["mode"] == "on-demand" for s in subs)))
    edges = [dict(a=IDS[e["from"]], b=IDS[e["to"]], event=e["event"], artifact=e["artifact"])
             for e in config["connections"]]
    if len({(e["a"], e["b"]) for e in edges}) != len(edges):
        raise ValueError("Review parallel handoffs before rendering")
    return nodes, edges


def svg(nodes, edges, lang):
    zh = lang == "zh"
    def tr(cn, en):
        return cn if zh else en

    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">']
    def box(x, y, w, h, fill, radius=0, border="none", size=0):
        parts.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{fill}" rx="{radius}" stroke="{border}" stroke-width="{size}"/>')

    def text(x, y, value, size, color=INK, anchor="middle", weight=700, mono=False):
        font = "Consolas" if mono else ("Segoe UI" if str(value).isascii() else "Microsoft YaHei UI")
        parts.append(f'<text x="{x}" y="{y}" font-family="{font}" font-size="{size}" font-weight="{weight}" fill="{color}" text-anchor="{anchor}">{escape(str(value))}</text>')

    box(0, 0, W, H, PAPER)
    box(0, 0, W, 18, "#0A8F8B")
    text(60, 135, tr("技能协作全图", "Skill connections"), 89, anchor="start")
    total = sum(n["count"] for n in nodes)
    caption = tr(f'{len(nodes)} 个主技能    /    {len(edges)} 条交接    /    {total} 个按需分支',
                 f'{len(nodes)} owners    /    {len(edges)} handoffs    /    {total} on demand')
    text(W-60, 125, caption, 46, GRAY, "end")
    for i, group in enumerate(PLANES.values()):
        x = 65 + i*582
        box(x, 206, 57, 46, group[2], 12)
        text(x+82, 246, tr(group[0], group[1]), 48, anchor="start")
    box(55, 309, W-110, 3, "#C4D3DC")

    def arrow(x, y, ux, uy, color):
        base_x, base_y = x-ux*28, y-uy*28
        parts.append(f'<path d="M{x:.1f} {y:.1f} L{base_x-uy*16:.1f} {base_y+ux*16:.1f} L{base_x+uy*16:.1f} {base_y-ux*16:.1f} Z" fill="{color}"/>')

    def connection(a, b, both):
        ax, ay = a
        bx, by = b
        dx, dy = bx-ax, by-ay
        length = math.hypot(dx, dy)
        ux, uy = dx/length, dy/length
        if length < 49:
            raise ValueError(f"Not enough arrow space between {a} and {b}")
        color = "#006A66" if both else "#496584"
        for stroke, thick in [(PAPER, 29), (color, 9)]:
            parts.append(f'<path d="M{ax+ux*(15 if both else 0):.1f} {ay+uy*(15 if both else 0):.1f} L{bx-ux*14:.1f} {by-uy*14:.1f}" fill="none" stroke="{stroke}" stroke-width="{thick}"/>')
        arrow(bx, by, ux, uy, color)
        if both:
            arrow(ax, ay, -ux, -uy, color)

    def endpoint(a, b):
        dx, dy = b["x"]-a["x"], b["y"]-a["y"]
        t = 1 / max(abs(dx)/196, abs(dy)/77)
        return a["x"]+t*dx, a["y"]+t*dy

    pairs = {(e["a"], e["b"]) for e in edges}
    for a, b in sorted(pairs):
        both = (b, a) in pairs
        if both and b < a:
            continue
        start, end = nodes[a-1], nodes[b-1]
        parts.append(f'<g id="edge-{a}-{b}">')
        if (a, b) == (17, 4):
            # Keep the credential route below the separate installer handoff.
            tip_x, tip_y = end["x"] + 92, end["y"] + 77
            parts.append(f'<path d="M{start["x"]-196} {start["y"]} Q{tip_x+177} {start["y"]} {tip_x+9} {tip_y+15}" fill="none" stroke="#496584" stroke-width="9"/>')
            arrow(tip_x, tip_y, -.5145, -.8575, "#496584")
        else:
            connection(endpoint(start, end), endpoint(end, start), both)
        parts.append("</g>")
    for n in nodes:
        x, y = n["x"], n["y"]
        col = PLANES[n["plane"]][2]
        parts.append(f'<g id="skill-{n["id"]}">')
        box(x-192, y-73, 384, 146, col, 19)
        label = n[lang]
        text(x, y-6, label, min(55, int(595 / len(label))) if not zh else 54, "#FFFFFF")
        number = f'{n["id"]:02d}'
        text(x-157, y+50, number, 39, "#FFFFFF", "start", 400, True)
        text(x+156, y+49, tr(f'{n["count"]} 分支', str(n["count"]) + (" branch" if n["count"] == 1 else " branches")), 36, "#FFFFFF", "end", 400)
        parts.append("</g>")
    box(55, 2632, W-110, 3, "#C4D3DC")
    connection((65, 2701), (192, 2701), False)
    text(220, 2718, tr("单向交接", "One way"), 45, anchor="start")
    connection((606, 2701), (740, 2701), True)
    text(770, 2718, tr("双向交接", "Both ways"), 45, anchor="start")
    text(2340, 2718, tr("左下为技能编号，右下为按需分支数", "Owner ID at left, on-demand count at right"), 43, GRAY, "end", 400)
    parts.append("</svg>")
    return "\n".join(parts)+"\n"

# Descriptions are keyed by the exact artifact, not the order of the edges.
ARTIFACTS = {
    "project-entry state": "项目启动状态",
    "lifecycle scaffold": "项目生命周期配置",
    "bounded context": "任务上下文",
    "evidence questions": "待核实的问题",
    "capability-gap evidence": "能力缺口的证据",
    "adapted method record": "适配后的方法记录",
    "runtime requirements": "运行环境要求",
    "runtime provider boundary": "服务提供方的配置边界",
    "redacted capability state": "脱敏后的可用能力",
    "installation proof": "安装验证结果",
    "text delivery brief": "文本交付要求",
    "visual handoff brief": "配图需求",
    "visual asset and provenance": "图片与来源记录",
    "structured office artifact": "结构化办公文档",
    "render-verified deliverable": "经渲染核对的交付文件",
    "rollback-ready file state": "可回退的文件状态",
    "Git milestone evidence": "Git 里程碑证据",
    "unexpected-result candidate": "异常结果候选",
    "verified repair lesson": "已验证的修复经验",
    "governing knowledge": "适用的知识规则",
    "validated skill package": "已验证的技能包",
    "portability boundary evidence": "可移植范围的验证结果",
    "verified architecture decision": "已验证的架构决策",
    "ranked evidence bundle": "按相关性排序的证据",
    "normalized requirement brief": "整理后的需求说明",
    "owner handoff chain": "各技能的交接顺序",
    "visual delivery brief": "图像交付要求",
    "office operation brief or document parse request": "办公操作或解析请求",
    "exact-layout brief": "精确排版要求",
    "failed proving check": "失败的验证项",
    "verified repair path": "已验证的修复路径",
    "constraint-preserving revision": "保留约束的修订稿",
    "verified visual asset": "已核对的图片",
    "validated Office artifact or Document/Chunk parse record": "已验证的办公文件或解析记录",
    "validated Document/Chunk parse record": "已核对的文档和分块记录",
    "document parse validation result": "文档解析验证结果",
    "render-verified DOCX": "经渲染核对的 DOCX",
    "verified deliverable evidence": "已验证的交付证据",
    "verified experience": "已验证的经验",
    "known-method context": "现有方法背景",
    "linked topology evidence": "知识关联的结构证据",
    "owner-fit comparison": "技能归属对照",
    "environment proof": "运行环境验证结果",
    "redacted provider route": "脱敏后的服务调用路径",
    "installed executable boundary": "已安装的可执行文件及其使用范围",
    "replacement and rollback proof": "替换与恢复结果",
    "repository checkpoint": "仓库检查点",
    "project requirements surface": "项目需求说明",
    "validated discovery interface": "经验证的技能发现入口",
    "first-use profile": "首次使用配置"
}


def markdown(nodes, edges):
    lines = [
        "# 技能协作图与分支索引 / Skill network",
        "",
        "中文说明　编号与首页一致。沿箭头看交接方向，点技能名查看入口和分支。双向线表示两个方向都有记录。图中只展示可用的交接关系，每次任务按需选择。",
        "",
        "Numbers match the README. Follow arrows to recipients and open an owner for its branches. Two arrowheads represent two registered handoffs. A task uses only the applicable routes.",
        "",
        "![主技能之间的交接方向和各自的分支数量](assets/praxis/network-zh.png)",
        "",
        "[English map](assets/praxis/network-en.png) · [交接登记表 / Registry](../config/agent-owner-connections.json) · [检索方法 / Lookup](WORKFLOW-REUSE.md)",
        "",
        "例如，任务执行把配图需求交给图像工作流，图像工作流可以返回已核对的图片，也可以把图片与来源交给办公文档技能。单独列出的导入入口和上游文件是同一能力的两份目录记录。旧名只提供跳转。",
        "",
        "For example, image work can return an asset to task execution or hand it to Office with its provenance. Imported wrappers and upstream files count as separate catalog entries for a single capability. Legacy names only redirect.",
        "",
        "| 编号 | 主技能 / Owner | 领域 / Group | 按需 / On demand | 交入 / In | 交出 / Out |",
        "|---|---|---|---:|---:|---:|",
    ]
    def link(i):
        n = nodes[i-1]
        return f'[{i:02d} {n["zh"]} · {n["en"]}](#{i:02d}-{n["name"]})'

    for n in nodes:
        j = n["id"]
        incoming = sum(x["b"] == j for x in edges)
        outgoing = sum(x["a"] == j for x in edges)
        group = PLANES[n["plane"]]
        lines.append(f'| {j:02d} | {link(j)} | {group[0]} / {group[1]} | {n["count"]} | {incoming} | {outgoing} |')

    for n in nodes:
        i = n["id"]
        incoming = " · ".join(link(e["a"]) for e in edges if e["b"] == i)
        lines += ["", f'## {i:02d} {n["name"]}', "",
                  f'[{n["zh"]} / {n["en"]}](../{n["skill"]})', "",
                  "**接收自 / From**　" + incoming, "",
                  "| 交给 / To | 交付内容 / Handoff | 触发事件 / Event |",
                  "|---|---|---|"]
        for edge in edges:
            if edge["a"] == i:
                artifact = edge["artifact"]
                lines.append(f'| {link(edge["b"])} | {ARTIFACTS[artifact]} · {artifact} | `{edge["event"]}` |')
        if n["branches"]:
            lines += ["", "| 分支 / Entry | 类型 / Kind | 实际入口 / Route |", "|---|---|---|"]
        for branch in n["branches"]:
            kind = {"local": "本地 / Local", "wrapper": "导入 / Wrapper", "upstream": "上游 / Upstream"}[branch["role"]]
            if branch["mode"] == "retired-pointer":
                kind = "旧名 / Redirect"
            route = branch["entry"]
            destination = branch.get("successor", "打开 / Open")
            lines.append(f'| [`{branch["name"]}`](../{branch["path"]}) | {kind} | [{destination}](../{route}) |')
    return "\n".join(lines)+"\n"


def explorer(nodes, edges, lang):
    """Use native disclosures so the network is navigable on GitHub without JS."""
    zh = lang == "zh"
    def tr(cn, en):
        return cn if zh else en

    def route(i):
        n = nodes[i-1]
        return f'[{i:02d} {n[lang]}](docs/SKILL-NETWORK.md#{i:02d}-{n["name"]})'

    lines = ["<!-- BEGIN MANAGED BLOCK: skill-explorer -->",
             tr("**在首页查交接**　展开一组，再选技能。点击交接对象可查看它的全部分支。",
                "**Explore handoffs here**　Expand a group, then a skill. Follow a recipient to its branch list."), ""]
    for group, (cn, en, _) in PLANES.items():
        members = [n for n in nodes if n["plane"] == group]
        names = " · ".join(n[lang] for n in members)
        lines += ["<details>", f"<summary><b>{tr(cn, en)}</b>　{names}</summary>", ""]
        for node in members:
            i = node["id"]
            inbound = [e for e in edges if e["b"] == i]
            outbound = [e for e in edges if e["a"] == i]
            counts = tr(f'接收 {len(inbound)} · 交出 {len(outbound)} · 按需 {node["count"]}',
                        f'{len(inbound)} in · {len(outbound)} out · {node["count"]} on demand')
            lines += ["<details>", f'<summary>{i:02d} {node[lang]}　{counts}</summary>', "",
                      f'[`{node["name"]}`]({node["skill"]}) · {route(i)}', "",
                      tr("| 方向 | 协作技能 | 传递内容 |", "| Direction | Skill | Handoff |"), "|---|---|---|"]
            for e in inbound + outbound:
                incoming = e["b"] == i
                other = e["a"] if incoming else e["b"]
                direction = tr("接收自", "From") if incoming else tr("交给", "To")
                lines.append(f'| {direction} | {route(other)} | {tr(ARTIFACTS[e["artifact"]], e["artifact"])} |')
            lines += ["", "</details>", ""]
        lines += ["</details>", ""]
    lines += [tr(f"[下载完整交互版]({PUBLIC_REPO}/raw/refs/heads/main/docs/skill-map.html) · [查看仓库内的文件](docs/skill-map.html)。在浏览器中打开下载的 HTML，可以搜索分支、缩放和高亮上下游。",
                 f"[Download the interactive map]({PUBLIC_REPO}/raw/refs/heads/main/docs/skill-map.html) · [View the file](docs/skill-map.html). Open the saved HTML in a browser to search, zoom and highlight connections. The standalone controls are in Chinese."),
              "<!-- END MANAGED BLOCK: skill-explorer -->"]
    return "\n".join(lines)


def replace_block(text, start, end, replacement):
    if text.count(start) != 1 or text.count(end) != 1:
        raise ValueError(f"Missing or duplicated block {start}")
    before, rest = text.split(start)
    _, after = rest.split(end)
    return before + replacement + after


def interactive(nodes, edges):
    target = ROOT / "docs/skill-map.html"
    data_json = json.dumps(dict(nodes=nodes, edges=[dict(e, zh=ARTIFACTS[e["artifact"]]) for e in edges]),
                           ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")
    art = svg(nodes, edges, "zh").replace(f'width="{W}" height="{H}"', 'preserveAspectRatio="xMidYMin meet"')
    page = replace_block(target.read_text("utf-8"), "<svg ", "</svg>", art.strip())
    page = replace_block(page, "a.href='", "'+path.split", f"a.href='{PUBLIC_REPO}/blob/main/'+path.split")
    return replace_block(page, "const data=", "\nconst {nodes,edges}=data", "const data="+data_json+"\nconst {nodes,edges}=data")


def render(raw, path):
    from PySide6.QtGui import QImage, QPainter
    from PySide6.QtSvg import QSvgRenderer

    renderer = QSvgRenderer(raw)
    if not renderer.isValid():
        raise ValueError("Invalid network SVG")
    image = QImage(W, H, QImage.Format_RGB32)
    image.fill(0xFFFFFF)
    painter = QPainter(image)
    renderer.render(painter)
    painter.end()
    if not image.save(str(path)):
        raise OSError(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--write", action="store_true", help="regenerate the map sources, PNGs and index")
    mode.add_argument("--check", action="store_true", help="compare the sources and index without writing")
    args = parser.parse_args()
    nodes, edges = data()
    outputs = {ASSETS / f"network-{lang}.svg": svg(nodes, edges, lang) for lang in ("zh", "en")}
    outputs[ROOT / "docs/SKILL-NETWORK.md"] = markdown(nodes, edges)
    outputs[ROOT / "docs/skill-map.html"] = interactive(nodes, edges)
    for lang, name in [("zh", "README.md"), ("en", "README.en.md")]:
        path = ROOT / name
        outputs[path] = replace_block(path.read_text("utf-8"), "<!-- BEGIN MANAGED BLOCK: skill-explorer -->",
                                      "<!-- END MANAGED BLOCK: skill-explorer -->", explorer(nodes, edges, lang))
    if args.write:
        from PySide6.QtGui import QFontDatabase, QGuiApplication
        app = QGuiApplication([])
        # Qt's offscreen backend may not enumerate installed Windows fonts.
        if sys.platform == "win32" and os.environ.get("SystemRoot"):
            directory = Path(os.environ["SystemRoot"]) / "Fonts"
            for face in ("msyh.ttc", "msyhbd.ttc", "segoeui.ttf", "segoeuib.ttf", "consola.ttf"):
                if (directory / face).is_file():
                    QFontDatabase.addApplicationFont(str(directory / face))
        required = {"Segoe UI", "Microsoft YaHei UI", "Consolas"}
        missing = required.difference(QFontDatabase.families())
        if missing:
            raise ValueError(f"Install the specified fonts before rendering: {sorted(missing)}")
    for path, text in outputs.items():
        if args.write:
            if not path.exists() or path.read_text("utf-8") != text:
                ending = "\r\n" if path.exists() and b"\r\n" in path.read_bytes() else "\n"
                path.write_bytes(text.replace("\n", ending).encode("utf-8"))
            if path.suffix == ".svg":
                render(text.encode("utf-8"), path.with_suffix(".png"))
        elif path.read_text("utf-8") != text:
            raise ValueError(f"Refresh the skill map and review the exports: {path.name}")
    print(json.dumps({"owners": len(nodes), "connections": len(edges),
                      "branches": sum(n["count"] for n in nodes), "wrote": args.write}))


if __name__ == "__main__":
    main()
