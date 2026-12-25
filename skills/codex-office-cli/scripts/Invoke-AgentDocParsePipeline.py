#!/usr/bin/env python3
"""Owner-routed document parse pipeline for the Global Experience Agent.

This is a lightweight, stdlib-first adaptation of the seven-layer document
parse method learned from LesterYu0/feynman-build-workshop episode 03.  It is
not a dependency installer and it does not silently call OCR, VLM, MinerU, or
paid services.  Heavy parsers remain explicit owner-gated capabilities.
"""

from __future__ import annotations

import argparse
import hashlib
import runpy
import csv
import json
import re
import time
import zipfile
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any
from xml.etree import ElementTree as ET


NS = {
    "w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
    "a": "http://schemas.openxmlformats.org/drawingml/2006/main",
    "s": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
    "p": "http://schemas.openxmlformats.org/presentationml/2006/main",
    "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
}


@dataclass
class Chunk:
    text: str
    page: int = 0
    bbox: list[float] | None = None
    table_id: str | None = None
    line_no: int | None = None
    confidence: float = 1.0
    metadata: dict[str, Any] = field(default_factory=dict)


@dataclass
class ParsedDocument:
    file_path: str
    file_type: str
    strategy: str
    chunks: list[Chunk] = field(default_factory=list)
    parse_time_ms: int = 0
    page_count: int = 0
    error: str | None = None
    metadata: dict[str, Any] = field(default_factory=dict)

    @property
    def text(self) -> str:
        return "\n".join(chunk.text for chunk in self.chunks if chunk.text)

    def validate(self, keywords: list[str]) -> dict[str, Any]:
        full_text = self.text
        missing = [keyword for keyword in keywords if keyword not in full_text]
        pages = sorted({chunk.page for chunk in self.chunks if chunk.page})
        table_chunks = [chunk for chunk in self.chunks if chunk.table_id]
        bbox_chunks = [chunk for chunk in self.chunks if chunk.bbox]
        return {
            "passed": not missing and self.error is None,
            "found_keywords": len(keywords) - len(missing),
            "total_keywords": len(keywords),
            "missing_keywords": missing,
            "chunk_count": len(self.chunks),
            "table_count": len(table_chunks),
            "pages_observed": pages,
            "line_numbers_preserved": all(chunk.line_no is not None for chunk in table_chunks) if table_chunks else None,
            "bbox_chunks": len(bbox_chunks),
        }


def detect_file_type(path: Path) -> str:
    ext = path.suffix.lower()
    if ext == ".pdf":
        return "pdf"
    if ext in {".xlsx", ".xlsm", ".xltx"}:
        return "excel"
    if ext == ".pptx":
        return "presentation"
    if ext == ".docx":
        return "word"
    if ext in {".txt", ".md"}:
        return "text"
    if ext == ".csv":
        return "csv"
    if ext in {".png", ".jpg", ".jpeg", ".webp", ".tif", ".tiff"}:
        return "image"
    return "unknown"


def classify_pdf(path: Path) -> dict[str, Any]:
    with path.open("rb") as stream:
        data = stream.read(2_000_000)
    if b"%PDF-" not in data[:1024]:
        raise ValueError("invalid_pdf_header")
    text_markers = data.count(b"/Font") + data.count(b"BT") + data.count(b"/ToUnicode")
    image_markers = data.count(b"/Image") + data.count(b"/XObject")
    page_count = len(re.findall(rb"/Type\s*/Page\b", data))
    encrypted = b"/Encrypt" in data[:100_000]
    if encrypted:
        strategy = "blocked_encrypted"
        pdf_kind = "encrypted"
    elif image_markers > text_markers * 2 and image_markers > 2:
        strategy = "mineru_or_ocr_chain"
        pdf_kind = "scan_or_image_heavy"
    elif text_markers >= 1:
        strategy = "pdfplumber_optional"
        pdf_kind = "native_or_mixed"
    else:
        strategy = "pymupdf_optional_probe"
        pdf_kind = "unknown_or_sparse"
    return {
        "pdf_kind": pdf_kind,
        "recommended_strategy": strategy,
        "page_count_estimate": page_count,
        "text_markers": text_markers,
        "image_markers": image_markers,
        "encrypted": encrypted,
    }


def parse_text(path: Path) -> ParsedDocument:
    text = path.read_text(encoding="utf-8-sig")
    chunks = [
        Chunk(text=line, line_no=index, metadata={"source": "line"})
        for index, line in enumerate(text.splitlines(), start=1)
        if line.strip()
    ]
    return ParsedDocument(str(path), detect_file_type(path), "stdlib_text", chunks=chunks, page_count=1 if chunks else 0)


def parse_csv(path: Path) -> ParsedDocument:
    chunks: list[Chunk] = []
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.reader(handle)
        for line_no, row in enumerate(reader, start=1):
            chunks.append(Chunk(text=" | ".join(row), table_id=path.stem, line_no=line_no, metadata={"cells": row}))
    return ParsedDocument(str(path), "csv", "stdlib_csv", chunks=chunks, page_count=1 if chunks else 0)


def parse_docx(path: Path, package) -> ParsedDocument:
    chunks: list[Chunk] = []
    root = package.xml(package.main)
    paragraph_no = table_no = 0
    for position, child in enumerate(root.findall("./w:body/*", NS), 1):
        if child.tag.endswith("}p"):
            paragraph_no += 1
            text = "".join(t.text or "" for t in child.findall(".//w:t", NS)).strip()
            if text:
                style = child.find("./w:pPr/w:pStyle", NS)
                chunks.append(Chunk(text=text, line_no=paragraph_no,
                                    metadata={"body_index": position, "paragraph": paragraph_no,
                                              "style": style.get(f"{{{NS['w']}}}val") if style is not None else None}))
        elif child.tag.endswith("}tbl"):
            table_no += 1
            for row_no, row in enumerate(child.findall("./w:tr", NS), start=1):
                cells = ["".join(t.text or "" for t in cell.findall(".//w:t", NS)).strip() for cell in row.findall("./w:tc", NS)]
                if any(cells):
                    chunks.append(Chunk(text=" | ".join(cells), table_id=f"table-{table_no}", line_no=row_no,
                                        metadata={"cells": cells, "body_index": position}))
    # Logical paragraphs do not establish a rendered Word page count.
    return ParsedDocument(str(path), "word", "docx_zip_xml", chunks=chunks,
                          metadata={"page_count_basis": "requires_renderer"})


def sheet_text(element):
    return "".join(t.text or "" for t in element.findall(".//s:t", NS))


def parse_xlsx(path: Path, package) -> ParsedDocument:
    chunks: list[Chunk] = []
    shared_strings = []
    for kind, part in package.relationships(package.main).values():
        if kind == "sharedStrings" and part:
            shared_strings = [sheet_text(item) for item in package.xml(part).findall("./s:si", NS)]
    sheets = package.xml(package.main).findall("./s:sheets/s:sheet", NS)
    parts = package.ordered_parts(sheets, "worksheet")
    for sheet, part in zip(sheets, parts):
        sheet_name = sheet.get("name")
        if not sheet_name:
            raise ValueError("missing_sheet_name")
        root = package.xml(part)
        merged_ranges = [merge.get("ref") for merge in root.findall(".//s:mergeCell", NS)]
        for row_no, row in enumerate(root.findall("./s:sheetData/s:row", NS), 1):
            cells = []
            values = []
            for cell in row.findall("./s:c", NS):
                ref = cell.get("r")
                value = cell.findtext("./s:v", default="", namespaces=NS)
                formula = cell.findtext("./s:f", namespaces=NS)
                if cell.get("t") == "s":
                    if not value.isdigit() or int(value) >= len(shared_strings):
                        raise ValueError("invalid_shared_string")
                    value = shared_strings[int(value)]
                elif cell.get("t") == "inlineStr":
                    value = sheet_text(cell)
                values.append(value or ("=" + formula if formula else ""))
                cells.append({"ref": ref, "value": value, "formula": formula})
            if any(value.strip() for value in values):
                chunks.append(Chunk(text=" | ".join(values), table_id=sheet_name, line_no=int(row.get("r") or row_no),
                                    metadata={"cells": cells, "merged_ranges": merged_ranges, "part": part}))
    return ParsedDocument(str(path), "excel", "xlsx_zip_xml", chunks=chunks, page_count=len(parts),
                          metadata={"page_count_basis": "sheets", "sheet_order": [s.get("name") for s in sheets]})


def parse_pptx(path: Path, package) -> ParsedDocument:
    nodes = package.xml(package.main).findall("./p:sldIdLst/p:sldId", NS)
    parts = package.ordered_parts(nodes, "slide")
    chunks = []
    for page, part in enumerate(parts, 1):
        root = package.xml(part)
        if root.tag != f"{{{NS['p']}}}sld":
            raise ValueError("invalid_slide_part")
        for line_no, para in enumerate(root.findall(".//a:p", NS), 1):
            text = "".join(t.text or "" for t in para.findall(".//a:t", NS)).strip()
            if text:
                chunks.append(Chunk(text=text, page=page, line_no=line_no, metadata={"part": part}))
    return ParsedDocument(str(path), "presentation", "pptx_zip_xml", chunks=chunks, page_count=len(parts),
                          metadata={"page_count_basis": "slides", "slide_order": parts})


def parse_office(path: Path, family: str) -> ParsedDocument:
    helpers = runpy.run_path(str(Path(__file__).with_name("office_package.py")))
    with zipfile.ZipFile(path) as archive:
        package = helpers["OfficePackage"](archive, family)
        doc = {"word": parse_docx, "excel": parse_xlsx, "presentation": parse_pptx}[family](path, package)
        doc.metadata["package"] = package.report()
        if package.external_images:
            doc.error = "external_image_requires_review"
        return doc


def parse_pdf(path: Path) -> ParsedDocument:
    profile = classify_pdf(path)
    doc = ParsedDocument(str(path), "pdf", profile["recommended_strategy"], page_count=profile["page_count_estimate"])
    doc.metadata["route"] = profile
    if profile["encrypted"]:
        doc.error = "encrypted_pdf_requires_explicit_password_or_owner_gate"
    else:
        doc.metadata["fallback_boundary"] = "Use codex-office-cli or project-local optional parsers for pypdf/pdfplumber/PyMuPDF; route OCR/MinerU/VLM through install/runtime/credential gates."
    return doc


def file_hash(path: Path) -> str:
    hasher = hashlib.sha256()
    with path.open("rb") as stream:
        for data in iter(lambda: stream.read(256 * 1024), b""):
            hasher.update(data)
    return hasher.hexdigest()


def parse_document(path: Path) -> ParsedDocument:
    path = path.resolve()
    if not path.exists():
        return ParsedDocument(str(path), "unknown", "missing", error="file_not_found")
    if not path.is_file():
        return ParsedDocument(str(path), "unknown", "directory", error="path_is_directory")
    if path.stat().st_size == 0:
        return ParsedDocument(str(path), detect_file_type(path), "preflight", error="empty_file")
    file_type = detect_file_type(path)
    try:
        if file_type == "pdf":
            return parse_pdf(path)
        if file_type == "image":
            return ParsedDocument(str(path), "image", "ocr_gate_required", error="image_requires_explicit_ocr_or_vlm_gate")
        if file_type not in {"word", "presentation", "excel", "text", "csv"}:
            return ParsedDocument(str(path), "unknown", "unsupported", error="unsupported_file_type")
        digest = file_hash(path)
        if file_type == "text":
            document = parse_text(path)
        elif file_type == "csv":
            document = parse_csv(path)
        else:
            document = parse_office(path, file_type)
        if file_hash(path) != digest:
            return ParsedDocument(str(path), file_type, "preflight", error="source_changed_during_parse")
        document.metadata["source_sha256"] = digest
        return document
    except zipfile.BadZipFile:
        return ParsedDocument(str(path), file_type, "preflight", error="corrupted_zip_container")
    except Exception as exc:
        return ParsedDocument(str(path), file_type, "preflight", error=f"parse_failed: {exc}")


def quality_gate(document: ParsedDocument, keywords: list[str], expected_slides=None, expected_images=(), expected_slide_images=()) -> dict[str, Any]:
    validation = document.validate(keywords)
    has_text = bool(document.text.strip())
    validation["passed"] = has_text and validation["passed"]
    mismatches = []
    if expected_slides is not None and (document.file_type != "presentation" or expected_slides != document.page_count):
        mismatches.append("slide_count_mismatch")
    media = document.metadata.get("package", {}).get("embedded_images", [])
    order = document.metadata.get("slide_order", [])
    on_slides = [f"{order.index(img['owner']) + 1}={img['sha256']}" for img in media if img["owner"] in order]
    for pair in expected_slide_images:
        if pair.lower() not in on_slides:
            mismatches.append("slide_image_mismatch")
        else:
            on_slides.remove(pair.lower())
    actual = [img["sha256"] for img in media]
    for expected in expected_images:
        if expected.lower() not in actual:
            mismatches.append("expected_embedded_image_missing")
        else:
            actual.remove(expected.lower())
    elapsed_ok = document.parse_time_ms < 30_000
    robust = document.error is None or document.error in {
        "empty_file",
        "corrupted_zip_container",
        "encrypted_pdf_requires_explicit_password_or_owner_gate",
        "image_requires_explicit_ocr_or_vlm_gate",
        "unsupported_file_type",
    }
    return {
        "content": validation,
        "structure": {
            "page_count": document.page_count,
            "line_number_chunks": len([chunk for chunk in document.chunks if chunk.line_no is not None]),
            "table_chunks": len([chunk for chunk in document.chunks if chunk.table_id]),
            "bbox_chunks": len([chunk for chunk in document.chunks if chunk.bbox]),
        },
        "performance": {
            "parse_time_ms": document.parse_time_ms,
            "within_default_budget": elapsed_ok,
        },
        "robustness": {
            "error": document.error,
            "handled_boundary": robust,
        },
        "content_available": has_text,
        "expectation_failures": mismatches,
        "passed": validation["passed"] and elapsed_ok and robust and not mismatches,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("path")
    parser.add_argument("--expected-slides", type=int)
    parser.add_argument("--expected-slide-image", action="append", default=[], metavar="N=SHA256")
    parser.add_argument("--expected-image-sha256", action="append", default=[])
    parser.add_argument("--keyword", action="append", default=[])
    parser.add_argument("--json", action="store_true", default=True)
    args = parser.parse_args()

    start = time.time()
    document = parse_document(Path(args.path))
    document.parse_time_ms = int((time.time() - start) * 1000)
    validation = quality_gate(document, args.keyword, args.expected_slides, args.expected_image_sha256, args.expected_slide_image)
    document.metadata["validation"] = validation
    routed = document.file_type == "pdf" and not document.error and not args.keyword and not validation["expectation_failures"]
    document.metadata["result"] = "preflight-only" if routed else "parsed" if validation["passed"] else "review-required"
    payload = asdict(document)
    payload["text"] = document.text
    print(json.dumps(payload, ensure_ascii=False, indent=2))
    return 0 if validation["passed"] or routed else 2


if __name__ == "__main__":
    raise SystemExit(main())
