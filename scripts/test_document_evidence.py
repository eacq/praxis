"""Offline checks for source attribution, Office order, media placement, and refusal."""
import hashlib
import json
import runpy
import tempfile
import unittest
from dataclasses import asdict
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
SCRATCH = ROOT / ".runtime" / "tmp"


def setUpModule():
    SCRATCH.mkdir(parents=True, exist_ok=True)


DOC = runpy.run_path(str(ROOT / "skills/codex-office-cli/scripts/Invoke-AgentDocParsePipeline.py"))
RET = runpy.run_path(str(ROOT / "skills/codex-information-gathering/scripts/Invoke-AgentChunkingRetrieval.py"))
OPC = runpy.run_path(str(ROOT / "skills/codex-office-cli/scripts/office_package.py"))
NS = DOC["NS"]
parse, gate = DOC["parse_document"], DOC["quality_gate"]
load, retrieve = RET["load_chunks_from_path"], RET["retrieve"]
IMAGE = ROOT / "docs/assets/codebase-memory-mcp-labeled.png"
PKG = "http://schemas.openxmlformats.org/package/2006/relationships"
CONTENT = "http://schemas.openxmlformats.org/package/2006/content-types"


def relationships(*rows):
    xml = [f'<Relationships xmlns="{PKG}">']
    for key, role, target, *external in rows:
        mode = ' TargetMode="External"' if external else ""
        xml.append(f'<Relationship Id="{key}" Type="{NS["r"]}/{role}" Target="{target}"{mode}/>')
    return "".join(xml) + "</Relationships>"


def base_parts(main):
    family = {"word/document.xml": "wordprocessingml.document", "xl/workbook.xml": "spreadsheetml.sheet",
              "ppt/presentation.xml": "presentationml.presentation"}[main]
    return {
        "_rels/.rels": relationships(("main", "officeDocument", "/" + main)),
        "[Content_Types].xml": (
            f'<Types xmlns="{CONTENT}"><Default Extension="png" ContentType="image/png"/>'
            f'<Default Extension="xml" ContentType="application/xml"/>'
            f'<Override PartName="/{main}" ContentType="application/vnd.openxmlformats-officedocument.{family}.main+xml"/></Types>'
        ),
    }


def presentation(image):
    parts = base_parts("ppt/presentation.xml")
    # The slide order intentionally differs from file name order.
    parts.update({
        "ppt/presentation.xml": f'<p:presentation xmlns:p="{NS["p"]}" xmlns:r="{NS["r"]}"><p:sldIdLst>'
                                '<p:sldId r:id="b"/><p:sldId r:id="a"/></p:sldIdLst></p:presentation>',
        "ppt/_rels/presentation.xml.rels": relationships(("a", "slide", "slides/slide1.xml"), ("b", "slide", "slides/slide2.xml")),
        "ppt/slides/_rels/slide2.xml.rels": relationships(("img", "image", "../media/figure.png")),
        "ppt/media/figure.png": image,
    })
    for i, value in enumerate(["验收记录", "砂轮补偿"], 1):
        blip = '<a:blip r:embed="img"/>' if i == 2 else ""
        parts[f"ppt/slides/slide{i}.xml"] = (
            f'<p:sld xmlns:p="{NS["p"]}" xmlns:a="{NS["a"]}" xmlns:r="{NS["r"]}">'
            f'<a:p><a:r><a:t>{value}</a:t></a:r></a:p>{blip}</p:sld>')
    return parts


class DeliveryEvidence(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(dir=SCRATCH)
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def package(self, extension, parts):
        path = self.folder / ("sample." + extension)
        with ZipFile(path, "w") as archive:
            for name, body in parts.items():
                archive.writestr(name, body)
        return path

    def test_order_media_and_page(self):
        raw = IMAGE.read_bytes()
        sha = hashlib.sha256(raw).hexdigest()
        parts = presentation(raw)
        doc = parse(self.package("pptx", parts))
        self.assertTrue(gate(doc, ["砂轮补偿"], 2, [sha], ["1=" + sha])["passed"])
        self.assertEqual([(1, "砂轮补偿"), (2, "验收记录")], [(x.page, x.text) for x in doc.chunks])
        for count, expected, placed in [(3, [], []), (2, ["0" * 64], []), (2, [sha, sha], []), (2, [], ["2=" + sha])]:
            self.assertFalse(gate(doc, [], count, expected, placed)["passed"])
        for name in ("ppt/media/figure.png", "ppt/slides/slide1.xml", "ppt/slides/_rels/slide2.xml.rels",
                     "[Content_Types].xml", "_rels/.rels"):
            with self.subTest(omitted=name):
                self.assertFalse(gate(parse(self.package("pptx", {k:v for k,v in parts.items() if k != name})), [])["passed"])

    def test_orphan_corrupt_and_external_images(self):
        parts = presentation(IMAGE.read_bytes())
        key = "ppt/slides/slide2.xml"
        media = parts["ppt/media/figure.png"]
        digest = hashlib.sha256(media).hexdigest()
        self.assertFalse(gate(parse(self.package("pptx", {**parts, "ppt/media/figure.png": b"bad"})), [])["passed"])
        orphan = {**parts, key: parts[key].replace('<a:blip r:embed="img"/>', "")}
        doc = parse(self.package("pptx", orphan))
        self.assertFalse(gate(doc, [], 2, [digest])["passed"])
        parts[key] = parts[key].replace("r:embed", "r:link")
        parts["ppt/slides/_rels/slide2.xml.rels"] = relationships(("img", "image", "https://example.invalid/img", True))
        self.assertEqual("external_image_requires_review", parse(self.package("pptx", parts)).error)
        with self.assertRaises(ValueError):
            OPC["resolve_target"]("ppt/slides/slide1.xml", "../../../outside")

    def test_workbook_order_inline_strings_and_formulas(self):
        main = "xl/workbook.xml"
        parts = base_parts(main)
        parts[main] = (f'<workbook xmlns="{NS["s"]}" xmlns:r="{NS["r"]}"><sheets><sheet name="数据" r:id="a"/>'
                       '<sheet name="空表" r:id="b"/></sheets></workbook>')
        parts["xl/_rels/workbook.xml.rels"] = relationships(("a","worksheet","worksheets/sheet10.xml"),("b","worksheet","worksheets/sheet1.xml"))
        parts["xl/worksheets/sheet1.xml"] = f'<worksheet xmlns="{NS["s"]}"><sheetData/></worksheet>'
        parts["xl/worksheets/sheet10.xml"] = (
            f'<worksheet xmlns="{NS["s"]}"><sheetData><row r="7"><c r="A7" t="inlineStr"><is><t>砂轮</t></is></c>'
            '<c r="C7"><f>2+3</f><v>5</v></c></row></sheetData><mergeCells><mergeCell ref="A7:B7"/></mergeCells></worksheet>')
        doc = parse(self.package("xlsx", parts))
        self.assertEqual(2, doc.page_count)
        row, = doc.chunks
        self.assertEqual(("数据", 7, "砂轮 | 5"), (row.table_id, row.line_no, row.text))
        self.assertEqual({"formula":"2+3", "value":"5", "ref":"C7"}, row.metadata["cells"][1])
        self.assertEqual(["A7:B7"], row.metadata["merged_ranges"])

    def test_word_paragraphs_are_not_physical_pages(self):
        parts = base_parts("word/document.xml")
        parts["word/document.xml"] = (f'<w:document xmlns:w="{NS["w"]}"><w:body><w:p/><w:p><w:r><w:t>验收</w:t>'
                                     '</w:r></w:p></w:body></w:document>')
        doc = parse(self.package("docx", parts))
        self.assertEqual(2, doc.chunks[0].line_no)
        self.assertEqual("requires_renderer", doc.metadata["page_count_basis"])
        self.assertFalse(gate(parse(self.package("docx", {"word/document.xml": parts["word/document.xml"]})), [])["passed"])

    def test_document_source_round_trip(self):
        original = self.folder / "交付.txt"
        original.write_bytes("原图\r\n\r\n砂轮补偿需要验收\r\nmemory storage\r\n".encode())
        doc = parse(original)
        receipt = self.folder / "parsed.json"
        doc.metadata["validation"] = gate(doc, ["验收"])
        receipt.write_text(json.dumps(asdict(doc)), "utf8")
        chunks = load(receipt, "fixed", 5, 2, original)
        for query, line in (("砂轮补偿", 3), ("memory storage", 4)):
            hit = retrieve(query, chunks, 1, 1, .35)[0]
            self.assertEqual(("accept", "verified", line), (hit["decision"], hit["metadata"]["source_status"], hit["metadata"]["line_no"]))
            self.assertEqual(doc.metadata["source_sha256"], hit["metadata"]["source_sha256"])
        for key in ("text", "line_no", "page", "source_path"):
            payload = asdict(doc)
            payload["chunks"][0][key] = "tampered"
            receipt.write_text(json.dumps(payload), "utf8")
            with self.assertRaises(ValueError):
                load(receipt, "fixed", 5, 2, original)
        payload = asdict(doc)
        payload["chunks"][0]["line_no"] = True
        receipt.write_text(json.dumps(payload), "utf8")
        with self.assertRaises(ValueError):
            load(receipt, "fixed", 5, 2, original)
        receipt.write_text(json.dumps(asdict(doc)), "utf8")
        original.write_text("原图\n\n砂轮补偿需要验收\nmemory storage\n", encoding="utf8", newline="\n")
        with self.assertRaises(ValueError):
            load(receipt, "fixed", 5, 2, original)

    def test_malformed_failed_and_conflicting_evidence(self):
        doc = self.folder / "result.json"
        for body in ('{"chunks":[', '{}', '{"chunks":[{"text":"x"}],"metadata":{"validation":{"passed":false}}}',
                     '{"chunks":[{"text":"x","source_path":"one"}],"file_path":"two"}',
                     '{"chunks":[{"text":"x","text":"y"}]}',
                     '{"chunks":[{"text":"x","page":1,"metadata":{"page":2}}]}',
                     '{"chunks":[{"text":"x","line_no":true}]}',
                     '{"chunks":[{"text":"x","metadata":{"line_no":0}}]}',
                     '{"chunks":[{"id":"a","text":"one"},{"id":"a","text":"two"}]}'):
            doc.write_text(body, encoding="utf8")
            with self.assertRaises(ValueError):
                load(doc, "fixed", 5, 2)
        blank = self.folder / "blank.txt"
        blank.write_text(" \n\n", encoding="utf8")
        self.assertFalse(gate(parse(blank), [])["passed"])

    def test_overlap_and_chinese_offsets(self):
        text = self.folder / "x.txt"
        text.write_text("one two three four five six seven eight", encoding="utf8")
        self.assertEqual(["one two three four", "three four five six", "five six seven eight"],
                         [x.text for x in load(text, "recursive", 4, 2)])
        text.write_bytes("甲乙\r\n丙丁戊己".encode())
        chunks = load(text, "fixed", 3, 1)
        self.assertEqual(["甲乙\n丙", "丙丁戊", "戊己"], [x.text for x in chunks])
        self.assertEqual([(1, 2), (2, 2), (2, 2)], [(x.metadata["line_no"],x.metadata["end_line"]) for x in chunks])
        with self.assertRaises(ValueError):
            load(text, "recursive", 4, 4)

    def test_ordered_han_matches_and_repeated_queries(self):
        items = [RET["Chunk"]("a", "这份报告提到启用生产，不涉及消息。", {}),
                 RET["Chunk"]("b", "轮子落在砂石旁", {}),
                 RET["Chunk"]("c", "T1000 砂轮需要重新核对补偿方向", {})]
        self.assertFalse(any(x["decision"] == "accept" for x in retrieve("启用邮件告警", items, 3, 1, .35)))
        self.assertEqual([], retrieve("砂轮", items[1:2], 1, 1, .35))
        queries = ("砂轮", "T1000 砂轮补偿", "启用生产", "不存在的短语", "T1000")
        index = RET["RetrievalIndex"](items)
        for query in queries:
            self.assertEqual(retrieve(query, items, 3, 1, .35), RET["rank_index"](query, index, 3, 1, .35))
        hit = retrieve("T1000 砂轮补偿", items, 1, 1, .35)[0]
        self.assertEqual(("c", "accept"), (hit["id"], hit["decision"]))
        self.assertEqual([], retrieve("砂轮", [RET["Chunk"]("d", "砂、轮", {})], 1, 1, .35))

    def test_eval_identifiers_and_missing_references(self):
        query = {"id": 7, "question": "wheel", "relevant_chunk_ids": [8]}
        chunks = [RET["Chunk"]("8", "wheel", {})]
        score = RET["evaluate"]([query], chunks, 1, 1, .35)
        self.assertEqual(1, score["recall_at_1"])
        for change in ({"id": None}, {"id": False}, {"relevant_chunk_ids": "8"},
                       {"relevant_chunk_ids": ["missing"]}, {"relevant_chunk_ids": [8, "8"]}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                RET["evaluate"]([{**query, **change}], chunks, 1, 1, .35)

    def test_false_accepts_and_refusals(self):
        chunks = [RET["Chunk"]("a", "Escalation alerts", {})]
        for query in ("calation", "never seen", "雨量", ""):
            self.assertEqual([], retrieve(query, chunks, 2, 1, 0))
        with self.assertRaises(ValueError):
            retrieve("alerts", chunks + chunks, 2, 1, .35)
        cases = [{"id":"q", "question":"missing", "relevant_chunk_ids":["a"]}]
        metrics = RET["evaluate"](cases, chunks, 3, 1, .35)
        self.assertEqual(1.0, metrics["false_refusal_rate"])
        self.assertEqual(0, metrics["recall_at_1"])


if __name__ == "__main__":
    unittest.main()
