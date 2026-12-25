"""Read back real local DOCX/OOXML and PDF containers. No publication."""
import json
from pathlib import Path
from xml.etree import ElementTree as ET

from docx import Document
from probe import case, sha


@case("skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/upstream/scripts/audit_citations_refs.py", "识别文内上标引文与普通编号，避免错认正文")
def citation(t):
    m = t.load()
    doc = Document()
    p = doc.add_paragraph()
    a, b = p.add_run("[2]"), p.add_run("[3]")
    a.font.superscript = True
    path = t.tmp / "source.docx"
    doc.save(path)
    with m.ZipFile(path) as z:
        node = m.etree.fromstring(z.read("word/document.xml")).find(".//w:p", m.NS)
    first, other = node.findall("w:r", m.NS)
    t.check(m.text_of(node) == "[2][3]" and m.is_super(first), "Superscript reference")
    t.check(not m.is_super(other) and not m.CIT_RE.search("[x]"), "Ordinary text")


@case("skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/upstream/scripts/audit_claims.py", "权利要求结构核对编号和引用，缺正文时返回异常")
def claims(t):
    m = t.load()
    items = m.split_claims("1. 示例。\n2. 根据权利要求1所述的方法。")
    t.check([x[0] for x in items] == [1, 2] and m.references(items[1][1]) == [1], "Ordered references")
    t.check(m.audit("摘要")[0].code == "NO_CLAIMS", "No claims")
    t.check(any(r.level == "ERROR" for r in m.audit("2. 示例。")), "Missing first claim")


@case("skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/upstream/scripts/extract_pdf_text.py", "批量提取保留子目录与页码，非 PDF 停止处理")
def extract(t):
    from pypdf import PdfWriter
    m = t.load()
    src = t.tmp / "in"
    dest = t.tmp / "out"
    pdf = src / "folder" / "paper.pdf"
    pdf.parent.mkdir(parents=True)
    w = PdfWriter()
    w.add_blank_page(width=100, height=100)
    w.write(str(pdf))
    result = m.output_path(pdf, src, dest)
    t.check(m.collect_pdfs(src) == [pdf] and result == dest / "folder/paper.txt", "Relative output")
    t.check(m.extract(pdf, result)[0] == 1 and "PAGE 1" in result.read_text("utf-8"), "Page marker")
    t.expect(ValueError, m.collect_pdfs, result)


@case("skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/upstream/scripts/math_to_omml.py", "原生公式保留分子分母，副本编辑不影响原式", "isolated")
def math(t):
    m = t.load()
    root = m._element("oMath")
    m._append_mathml(root, ET.fromstring('<math><mfrac><mi>x</mi><mn>2</mn></mfrac></math>'))
    terms = [n.text for n in root.iter() if n.tag.endswith("}t")]
    t.check(terms == ["x", "2"] and len(root.find(".//{*}f")) == 2, "Fraction structure")
    other = m.clone_omml(root)
    other.clear()
    t.check(len(root) == 1 and len(other) == 0, "Deep clone")


@case("skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/upstream/scripts/render_flowchart_svg.py", "流程图显示说明必须匹配，并拒绝孤立目标和自环")
def diagram(t):
    m = t.load()
    source = {"type": "methodology", "number": 1, "nodes": [{"id": "n1", "label": "采样"},
              {"id": "n2", "label": "核验"}], "edges": [{"from": "n1", "to": "n2"}]}
    t.check(not m.validate_figure(source, {}, ["图1 示例"]), "Connected diagram")
    bad = dict(source, edges=[{"from": "n1", "to": "n1"}, {"from": "n1", "to": "missing"}])
    errors = " ".join(m.validate_figure(bad, {}, []))
    t.check("self-loop" in errors and "missing" in errors and "图1" in errors, "Missing targets and legend")


@case("skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/upstream/scripts/render_patent_docx.py", "生成本地结构样例并回读 DOCX，空条目和跳号不接受")
def draft(t):
    m = t.load()
    data = {"title": "格式样例", "claims": [{"number": 1, "text": "示例条目。"}], "specification": {}, "abstract": "示例"}
    src = t.file("local.json", json.dumps(data))
    out = t.tmp / "part.docx"
    t.cli(src, "--output", out, "--part", "claims")
    t.check(any("示例条目" in p.text for p in Document(out).paragraphs), "Paragraph readback")
    t.expect(ValueError, m.validate, dict(data, claims=[{"number": 2, "text":"示例"}]))
    t.expect(ValueError, m.validate, dict(data, claims=[]))
    t.expect(ValueError, m.validate, dict(data, claims=[{"number": 1, "text":" "}]))
    before = sha(src)
    t.cli(src, "--output", src, status=None)
    t.check(sha(src) == before, "JSON input protected")


@case("skills/codex-text-style/subskills/imported-codex-home/nature-proposal-writer/upstream/scripts/build_proposal_docx.py", "项目书转换按后缀创建新文件，源文件及父目录名保持不变")
def proposal(t):
    source = t.file("notes.md.files/example.MD", "# 主题\n\n示例正文\n")
    before = sha(source)
    t.cli(source)
    target = source.with_suffix(".docx")
    t.check(target.exists() and any("示例正文" in p.text for p in Document(target).paragraphs), "Output readback")
    t.cli(source, source, status=None)
    t.check(sha(source) == before, "Source protected")
