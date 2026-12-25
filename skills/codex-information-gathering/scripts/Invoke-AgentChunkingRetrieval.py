#!/usr/bin/env python3
"""Agent chunking, retrieval, rerank, and calibration baseline.

Stdlib-only adaptation of feynman-build-workshop episode 04. It provides:
- recursive/fixed chunking over plain text or parsed Document JSON;
- JSONL chunk input;
- BM25-lite lexical retrieval with deterministic reranking;
- temperature-scaled confidence calibration plus refusal thresholding;
- recall@k, MRR, answer-accuracy, ECE, Brier, false-accept, and false-refusal evaluation.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import runpy
from bisect import bisect_right
import math
import re
import statistics
from collections import Counter
from dataclasses import dataclass, asdict
from pathlib import Path
from typing import Any


# Keep English identifiers intact. Han characters do not require word separators.
HAN = r"\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff\U00020000-\U000323af"
TOKEN_RE = re.compile(rf"[{HAN}]|[A-Za-z0-9_]+")
# Overlapping pairs keep order within a Han word without crossing punctuation.
HAN_PAIRS = re.compile(rf"(?=([{HAN}]{{2}}))")
SPAN_RE = re.compile(rf"[{HAN}]|[^\s{HAN}]+")


@dataclass
class Chunk:
    id: str
    text: str
    metadata: dict[str, Any]


def tokenize(text: str) -> list[str]:
    return [m.group(0).lower() for m in TOKEN_RE.finditer(text or "")]


def read_record(raw: str) -> dict[str, Any]:
    def unique(pairs):
        row = {}
        for key, value in pairs:
            if key in row:
                raise ValueError("duplicate JSON field")
            row[key] = value
        return row

    def reject_constant(_):
        raise ValueError("expected finite JSON numbers")

    item = json.loads(raw, object_pairs_hook=unique, parse_constant=reject_constant)
    if not isinstance(item, dict):
        raise ValueError("expected a JSON object")
    return item


def identifier(value: Any) -> str:
    if type(value) not in (int, str) or not str(value).strip():
        raise ValueError("expected a nonempty text or integer identifier")
    return str(value).strip()


def read_jsonl(path: Path) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    with path.open("r", encoding="utf-8-sig") as handle:
        for line in handle:
            line = line.strip()
            if line:
                rows.append(read_record(line))
    return rows


def chunk_spans(text: str, strategy: str, chunk_size: int, overlap: int):
    """Yield bounded source slices. An overlap is applied exactly once, even in a long paragraph."""
    if chunk_size <= 0 or not 0 <= overlap < chunk_size:
        raise ValueError("require 0 <= overlap < chunk_size")
    if strategy not in ("recursive", "fixed"):
        raise ValueError("unsupported chunking strategy")
    spans = [m.span() for m in SPAN_RE.finditer(text)]
    boundaries = []
    if strategy == "recursive":
        for i in range(1, len(spans)):
            if text[spans[i - 1][1]:spans[i][0]].count("\n") >= 2:
                boundaries.append(i)
    start = 0
    while start < len(spans):
        end = min(start + chunk_size, len(spans))
        if end < len(spans):
            bound = bisect_right(boundaries, end) - 1
            if bound >= 0 and boundaries[bound] > start + overlap:
                end = boundaries[bound]
        yield spans[start][0], spans[end - 1][1]
        if end == len(spans):
            break
        start = end - overlap


def recursive_chunk_text(text: str, chunk_size: int, overlap: int) -> list[str]:
    return [text[a:b] for a, b in chunk_spans(text, "recursive", chunk_size, overlap)]


def chunk_words(words: list[str], chunk_size: int, overlap: int) -> list[str]:
    text = " ".join(words)
    return [text[a:b] for a, b in chunk_spans(text, "fixed", chunk_size, overlap)]


def verify_parsed_source(parsed: dict[str, Any], source: Path) -> None:
    """Reparse only the explicitly supplied file. Never open a path taken from the JSON."""
    parser = Path(__file__).resolve().parents[2] / "codex-office-cli/scripts/Invoke-AgentDocParsePipeline.py"
    owner = runpy.run_path(str(parser))
    actual = owner["parse_document"](source)
    if actual.error or not actual.chunks or not owner["quality_gate"](actual, [])["passed"]:
        raise ValueError("source cannot be verified")
    original = asdict(actual)
    for field in ("file_path", "file_type", "strategy", "page_count", "chunks"):
        # Python otherwise considers True == 1 and False == 0 in nested lists.
        if json.dumps(parsed.get(field), sort_keys=True) != json.dumps(original[field], sort_keys=True):
            raise ValueError(f"source mismatch: {field}")
    if not isinstance(parsed.get("metadata"), dict) or parsed["metadata"].get("source_sha256") != actual.metadata["source_sha256"]:
        raise ValueError("source mismatch: source_sha256")


def structured_chunks(rows, path: Path, document=None, verified=False) -> list[Chunk]:
    document = document or {}
    root_meta = document.get("metadata", {})
    if not isinstance(root_meta, dict):
        raise ValueError("invalid document metadata")
    validation = root_meta.get("validation")
    if document.get("error") or (validation is not None and
            (not isinstance(validation, dict) or validation.get("passed") is not True or
             validation.get("content_available") is False)):
        raise ValueError("cannot retrieve from a failed or preflight-only document")
    chunks = []
    seen = set()
    for index, row in enumerate(rows, 1):
        if not isinstance(row, dict) or not isinstance(row.get("text"), str):
            raise ValueError(f"invalid chunk at row {index}")
        key = identifier(row.get("id", f"c{index:04d}"))
        if key in seen:
            raise ValueError(f"duplicate chunk id at row {index}")
        seen.add(key)
        if not row["text"].strip():
            continue
        if not isinstance(row.get("metadata", {}), dict):
            raise ValueError(f"invalid chunk metadata at row {index}")
        metadata = dict(row.get("metadata", {}))
        for field in ("page", "table_id", "line_no", "source_path", "source_sha256", "bbox"):
            supplied = row.get(field)
            # The document parser uses page 0 for a source without pagination.
            if supplied is None or (field == "page" and type(supplied) is int and supplied == 0):
                continue
            if field in metadata and (type(metadata[field]) is not type(supplied) or metadata[field] != supplied):
                raise ValueError(f"conflicting {field} at row {index}")
            metadata[field] = supplied
        for field in ("page", "line_no"):
            if field in metadata and (type(metadata[field]) is not int or metadata[field] < 1):
                raise ValueError(f"invalid {field} at row {index}")
        for field, value in (("source_path", document.get("file_path")),
                             ("source_sha256", root_meta.get("source_sha256"))):
            if value:
                if field in metadata and metadata[field] != value:
                    raise ValueError(f"conflicting {field} at row {index}")
                metadata[field] = value
        metadata["input_path"] = str(path)
        metadata["input_row"] = index
        metadata["source_status"] = "verified" if verified else "declared" if metadata.get("source_path") else "input-only"
        chunks.append(Chunk(str(key), row["text"], metadata))
    return chunks


def load_chunks_from_path(path: Path, strategy: str, chunk_size: int, overlap: int,
                          verify_source: Path | None = None) -> list[Chunk]:
    suffix = path.suffix.lower()
    if verify_source is not None and suffix != ".json":
        raise ValueError("source verification requires parsed Document JSON")
    if suffix == ".jsonl":
        return structured_chunks(read_jsonl(path), path)
    data = path.read_bytes()
    raw = data.decode("utf-8-sig")
    if suffix == ".json":
        parsed = read_record(raw)
        if not isinstance(parsed, dict) or not isinstance(parsed.get("chunks"), list):
            raise ValueError("a Document JSON object with a chunks array is required")
        if verify_source is not None:
            verify_parsed_source(parsed, verify_source)
        return structured_chunks(parsed["chunks"], path, parsed, verify_source is not None)

    raw = raw.replace("\r\n", "\n").replace("\r", "\n")
    digest = hashlib.sha256(data).hexdigest()
    lines = [i + 1 for i, c in enumerate(raw) if c == "\n"]
    return [
        Chunk(f"c{index:04d}", raw[a:b], {
            "source_path": str(path), "source_sha256": digest, "source_status": "direct",
            "line_no": 1 + bisect_right(lines, a), "end_line": 1 + bisect_right(lines, b - 1),
            "start_char": a, "end_char": b,
        })
        for index, (a, b) in enumerate(chunk_spans(raw, strategy, chunk_size, overlap), 1)
    ]


class RetrievalIndex:
    """Build once per request and reuse only for its own evaluation queries."""

    def __init__(self, chunks: list[Chunk]):
        self.by_id = {chunk.id: chunk for chunk in chunks}
        if len(self.by_id) != len(chunks) or any(not key.strip() for key in self.by_id):
            raise ValueError("missing or duplicate chunk id")
        self.rows = []
        df = Counter()
        total_length = 0
        for chunk in chunks:
            tokens = tokenize(chunk.text)
            counts = Counter(tokens)
            counts.update(HAN_PAIRS.findall(chunk.text))
            df.update(counts.keys())
            total_length += len(tokens)
            self.rows.append((chunk.id, counts, len(tokens), " " + " ".join(tokens) + " "))
        total = max(1, len(chunks))
        self.average_length = max(1, total_length / total)
        self.idf = {term: math.log(1 + (total - count + 0.5) / (count + 0.5)) for term, count in df.items()}

    def score(self, query: str) -> list[dict[str, Any]]:
        tokens = tokenize(query)
        if not tokens:
            return []
        pairs = set(HAN_PAIRS.findall(query))
        features = dict.fromkeys(tokens + sorted(pairs))
        phrase = " " + " ".join(tokens) + " "
        rows = []
        for key, counts, length, text in self.rows:
            if pairs and not any(pair in counts for pair in pairs):
                continue
            # Test only the query vocabulary, even for a long chunk.
            hits = [term for term in features if term in counts]
            if not hits:
                continue
            coverage = len(hits) / len(features)
            phrase_match = phrase in text and pairs.issubset(counts)
            k1, b = 1.2, 0.75
            offset = k1 * (1 - b + b * length / self.average_length)
            score = sum(self.idf[term] * counts[term] * (k1 + 1) / (counts[term] + offset) for term in hits)
            score += float(phrase_match) + coverage * 0.25
            rows.append({"id": key, "score": round(score, 6), "coverage": round(coverage, 6),
                         "phrase_match": phrase_match})
        rows.sort(key=lambda row: (-row["score"], row["id"]))
        return rows


def build_idf(chunks: list[Chunk]) -> dict[str, float]:
    return RetrievalIndex(chunks).idf


def bm25_scores(query: str, chunks: list[Chunk]) -> list[dict[str, Any]]:
    return RetrievalIndex(chunks).score(query)


def sigmoid(value: float) -> float:
    if value >= 50:
        return 1.0
    if value <= -50:
        return 0.0
    return 1.0 / (1.0 + math.exp(-value))


def calibrated_confidence(row: dict[str, Any], max_score: float, temperature: float) -> float:
    safe_temperature = max(0.05, temperature)
    normalized_score = float(row["score"]) / max(abs(max_score), 1e-9)
    phrase_bonus = 0.75 if row.get("phrase_match") else 0.0
    logit = (normalized_score * 3.0) + (float(row["coverage"]) * 2.0) + phrase_bonus - 2.75
    # A single shared term should not dominate a long query just because it ranked first.
    return round(sigmoid(logit / safe_temperature) * float(row["coverage"]), 6)


def retrieve(query: str, chunks: list[Chunk], top_k: int, temperature: float, refusal_threshold: float) -> list[dict[str, Any]]:
    return rank_index(query, RetrievalIndex(chunks), top_k, temperature, refusal_threshold)


def rank_index(query: str, index: RetrievalIndex, top_k: int, temperature: float, refusal_threshold: float) -> list[dict[str, Any]]:
    if top_k < 1 or not math.isfinite(temperature) or temperature <= 0 or not 0 <= refusal_threshold <= 1:
        raise ValueError("invalid retrieval parameters")
    ranked = index.score(query)
    max_score = max([float(row["score"]) for row in ranked] or [0.0])
    output: list[dict[str, Any]] = []
    for row in ranked[:top_k]:
        chunk = index.by_id[row["id"]]
        confidence = calibrated_confidence(row, max_score, temperature)
        output.append(
            {
                "id": chunk.id,
                "score": row["score"],
                "coverage": row["coverage"],
                "phrase_match": row.get("phrase_match", False),
                "calibrated_confidence": confidence,
                "decision": "accept" if confidence >= refusal_threshold else "refuse",
                "text": chunk.text,
                "metadata": chunk.metadata,
            }
        )
    return output


def recall_at_k(queries: list[dict[str, Any]], retrieved: dict[str, list[str]], k: int) -> float:
    recalls: list[float] = []
    for query in queries:
        relevant = set(query.get("relevant_chunk_ids") or [])
        if not relevant:
            continue
        top = set(retrieved.get(str(query.get("id")), [])[:k])
        recalls.append(len(relevant & top) / len(relevant))
    return statistics.mean(recalls) if recalls else 0.0


def mrr(queries: list[dict[str, Any]], retrieved: dict[str, list[str]]) -> float:
    scores: list[float] = []
    for query in queries:
        relevant = set(query.get("relevant_chunk_ids") or [])
        if not relevant:
            continue
        ranked = retrieved.get(str(query.get("id")), [])
        for index, chunk_id in enumerate(ranked, start=1):
            if chunk_id in relevant:
                scores.append(1.0 / index)
                break
        else:
            scores.append(0.0)
    return statistics.mean(scores) if scores else 0.0


def answer_accuracy(queries: list[dict[str, Any]], answers: dict[str, str]) -> float:
    total = 0
    correct = 0
    for query in queries:
        expected = str(query.get("expected_answer") or "").lower()
        if not expected:
            continue
        total += 1
        actual = answers.get(str(query.get("id")), "").lower()
        if expected in actual:
            correct += 1
    return correct / total if total else 0.0


def expected_calibration_error(confidence_labels: list[tuple[float, int]], bins: int = 5) -> float:
    if not confidence_labels:
        return 0.0
    total = len(confidence_labels)
    ece = 0.0
    for index in range(bins):
        low = index / bins
        high = (index + 1) / bins
        bucket = [(conf, label) for conf, label in confidence_labels if (conf >= low and (conf < high or index == bins - 1))]
        if not bucket:
            continue
        avg_conf = statistics.mean(conf for conf, _ in bucket)
        accuracy = statistics.mean(label for _, label in bucket)
        ece += (len(bucket) / total) * abs(avg_conf - accuracy)
    return ece


def brier_score(confidence_labels: list[tuple[float, int]]) -> float:
    if not confidence_labels:
        return 0.0
    return statistics.mean((conf - label) ** 2 for conf, label in confidence_labels)


def evaluate(queries: list[dict[str, Any]], chunks: list[Chunk], top_k: int, temperature: float, refusal_threshold: float) -> dict[str, Any]:
    return evaluate_index(queries, RetrievalIndex(chunks), top_k, temperature, refusal_threshold)


def evaluate_index(queries: list[dict[str, Any]], index: RetrievalIndex, top_k: int,
                   temperature: float, refusal_threshold: float) -> dict[str, Any]:
    retrieved: dict[str, list[str]] = {}
    answers: dict[str, str] = {}
    decisions: dict[str, str] = {}
    confidence_labels: list[tuple[float, int]] = []
    false_accepts = 0
    false_refusals = 0
    answerable_count = 0
    unanswerable_count = 0
    normalized = []
    for query in queries:
        query_id = identifier(query.get("id"))
        if query_id in retrieved:
            raise ValueError("duplicate evaluation query id")
        labels = query.get("relevant_chunk_ids", [])
        if not isinstance(labels, list):
            raise ValueError("expected a list of relevant chunk ids")
        references = [identifier(key) for key in labels]
        if len(set(references)) != len(references) or any(key not in index.by_id for key in references):
            raise ValueError("unknown or duplicate evaluation target")
        normalized.append({**query, "id": query_id, "relevant_chunk_ids": references})
        ranked = rank_index(str(query.get("question") or ""), index, max(top_k, 10), temperature, refusal_threshold)
        retrieved[query_id] = [row["id"] for row in ranked]
        top = ranked[0] if ranked else None
        decisions[query_id] = str(top.get("decision")) if top else "refuse"
        answers[query_id] = top["text"] if top and top.get("decision") == "accept" else ""
        relevant = set(references)
        label = 1 if top and top["id"] in relevant else 0
        confidence = float(top.get("calibrated_confidence", 0.0)) if top else 0.0
        confidence_labels.append((confidence, label))
        if relevant:
            answerable_count += 1
            if not top or top.get("decision") == "refuse":
                false_refusals += 1
        else:
            unanswerable_count += 1
            if top and top.get("decision") == "accept":
                false_accepts += 1
    queries = normalized
    return {
        "num_queries": len(queries),
        "recall_at_1": round(recall_at_k(queries, retrieved, 1), 4),
        "recall_at_3": round(recall_at_k(queries, retrieved, 3), 4),
        "recall_at_5": round(recall_at_k(queries, retrieved, 5), 4),
        "mrr": round(mrr(queries, retrieved), 4),
        "answer_accuracy": round(answer_accuracy(queries, answers), 4),
        "expected_calibration_error": round(expected_calibration_error(confidence_labels), 4),
        "brier_score": round(brier_score(confidence_labels), 4),
        "false_accept_rate": round(false_accepts / unanswerable_count, 4) if unanswerable_count else 0.0,
        "false_refusal_rate": round(false_refusals / answerable_count, 4) if answerable_count else 0.0,
        "retrieved": retrieved,
        "decisions": decisions,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Agent chunking and retrieval baseline")
    parser.add_argument("--input", dest="input_path", help="Text, parsed Document JSON, or chunks JSONL")
    parser.add_argument("--chunks", dest="chunks_path", help="Chunks JSONL")
    parser.add_argument("--verify-source", type=Path, help="Reparse this explicitly selected original and compare all chunk locations and text")
    parser.add_argument("--queries", dest="queries_path", help="Queries JSONL")
    parser.add_argument("--query", help="Single query")
    parser.add_argument("--strategy", choices=["recursive", "fixed"], default="recursive")
    parser.add_argument("--chunk-size", type=int, default=160)
    parser.add_argument("--overlap", type=int, default=24)
    parser.add_argument("--top-k", type=int, default=5)
    parser.add_argument("--temperature", type=float, default=1.0)
    parser.add_argument("--refusal-threshold", type=float, default=0.35)
    parser.add_argument("--output", dest="output_path")
    args = parser.parse_args()

    source_path = Path(args.chunks_path or args.input_path) if (args.chunks_path or args.input_path) else None
    if source_path is None:
        raise SystemExit("--input or --chunks is required")
    if args.input_path and args.chunks_path:
        parser.error("supply just one of --input or --chunks")
    if args.output_path and any(Path(args.output_path).resolve() == Path(item).resolve()
                                for item in (source_path, args.verify_source, args.queries_path) if item):
        parser.error("output cannot replace an input")
    try:
        chunks = load_chunks_from_path(source_path, args.strategy, args.chunk_size, args.overlap, args.verify_source)
    except (OSError, ValueError) as exc:
        parser.error(str(exc))
    if not chunks:
        raise SystemExit("no chunks available for retrieval")

    result: dict[str, Any] = {
        "model": "agent-chunking-retrieval",
        "strategy": args.strategy,
        "retrieval_method": "bm25-lite-lexical-rerank-calibrated",
        "rerank_method": "deterministic lexical cross-feature rerank",
        "calibration": {
            "method": "temperature-scaled-logistic",
            "temperature": args.temperature,
            "refusal_threshold": args.refusal_threshold,
        },
        "layer": "L1",
        "source": str(source_path),
        "chunk_count": len(chunks),
        "chunks": [asdict(chunk) for chunk in chunks],
        "retrieval": [],
        "evaluation": None,
        "gated_candidates": ["raptor", "graphrag", "ontology-rag", "external-reranker", "embedding-provider"],
    }

    try:
        if args.query or args.queries_path:
            index = RetrievalIndex(chunks)
        if args.query:
            result["retrieval"] = rank_index(args.query, index, args.top_k, args.temperature, args.refusal_threshold)
            result["decision"] = result["retrieval"][0]["decision"] if result["retrieval"] else "refuse"
        if args.queries_path:
            queries = read_jsonl(Path(args.queries_path))
            result["evaluation"] = evaluate_index(queries, index, args.top_k, args.temperature, args.refusal_threshold)

    except (ValueError, OSError) as exc:
        parser.error(str(exc))

    if args.output_path:
        Path(args.output_path).write_text(json.dumps(result, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
