#!/usr/bin/env python3
"""Validate linked notes and build Obsidian indexes, graph data, and Anki TSV."""

from __future__ import annotations

import csv
import hashlib
import io
import json
import re
import argparse
from pathlib import Path

import yaml


ROOT = Path(__file__).parents[3]
VAULT = ROOT / "knowledge-vault"
LINK = re.compile(r"\[\[([^\]|#]+)(?:#[^\]|]+)?(?:\|[^\]]+)?\]\]")


def parse(path: Path) -> tuple[dict, str]:
    text = path.read_text(encoding="utf-8-sig")
    if not text.startswith("---\n"):
        return {}, text
    end = re.compile(r"^---[ \t]*(?:\n|$)", re.M).search(text, 4)
    if not end:
        raise ValueError(f"unclosed metadata in {path.name}")
    meta = yaml.safe_load(text[4:end.start()])
    if meta is None:
        meta = {}
    if not isinstance(meta, dict):
        raise ValueError(f"expected a metadata mapping in {path.name}")
    return meta, text[end.end():]


def historical_sources(vault):
    """Describe only exact archived editions, without editing or validating their claims."""
    index = vault / "90-Sources/historical-notes.json"
    if not index.exists():
        return {}
    manifest = json.loads(index.read_bytes())
    if manifest["schema_version"] != 1 or manifest["scope"] != "historical-source-only":
        raise ValueError("invalid archive scope")
    entries = {}
    for item in manifest["entries"]:
        path = item["path"]
        if path in entries or not re.fullmatch(r"30-Knowledge/(?:figures/)?[^/\\:]+\.md", path):
            raise ValueError("duplicate or invalid archive entry")
        entries[path] = item
    return entries


def check_audience(meta, name):
    audience = meta.get("learning_audience")
    question, answer = meta.get("anki_question"), meta.get("anki_answer")
    summary = meta.get("codex_learning")
    if audience not in (None, "codex", "user", "both"):
        raise ValueError(f"invalid learning_audience {audience}: {name}")
    if bool(question) != bool(answer):
        raise ValueError(f"incomplete user Anki fields: {name}")
    if question and audience not in ("user", "both"):
        raise ValueError(f"user Anki fields require learning_audience user or both: {name}")
    if audience in ("user", "both") and not (question and answer):
        raise ValueError(f"user learning requires anki_question and anki_answer: {name}")
    if summary and audience not in ("codex", "both"):
        raise ValueError(f"codex_learning requires learning_audience codex or both: {name}")
    if audience in ("codex", "both") and not summary:
        raise ValueError(f"Codex learning requires codex_learning summary: {name}")
    if "verified" in meta and type(meta["verified"]) is not bool:
        raise ValueError(f"verified must be boolean: {name}")
    source = meta.get("source")
    if meta.get("verified") and not (
        (isinstance(source, str) and source.strip())
        or (isinstance(source, list) and any(isinstance(s, str) and s.strip() for s in source))
    ):
        raise ValueError(f"verified note requires non-empty source (fields: verified, source): {name}")


def sources(vault):
    """One resolution rule for graph and maps. A display label never overrides a note."""
    archives = historical_sources(vault)
    notes, ids, lookup, redirects, qualified = [], set(), {}, {}, set()

    def bind(key, name):
        if not isinstance(key, str) or not key.strip() or lookup.setdefault(key.strip().casefold(), name) != name:
            raise ValueError(f"ambiguous note or alias: {key}")

    editions = {}
    names = {"knowledge index"}
    bind("Knowledge Index", "Knowledge Index")
    for path in sorted(vault.rglob("*.md")):
        rel = path.relative_to(vault)
        if set(rel.parts) & {".obsidian", "Templates", "40-Maps"} or rel.as_posix() == "00-Home/Knowledge Index.md":
            continue
        meta, text = parse(path)
        key = rel.with_suffix("").as_posix()
        item = archives.pop(rel.as_posix(), None)
        if item:
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            if (meta or digest != item["sha256"] or not re.fullmatch(r"R[0-9]+", item["edition"])
                    or item["edition"] not in path.stem.upper()):
                raise ValueError(f"archive changed, review the edition: {rel}")
            original = editions.setdefault((item["edition"], digest), key)
            if original != key:
                redirects[key] = original
                continue
            meta = dict(id="archive-" + item["edition"] + "-" + digest[:20], type="source", status="historical-only",
                        verified=False, source=rel.as_posix(), edition=item["edition"])
        if not item and rel.parent == Path("30-Knowledge") and any(
                field not in meta for field in ("type", "id", "status", "source", "verified")):
            raise ValueError(f"missing knowledge metadata: {rel}")
        if "redirect_to" in meta:
            target = meta["redirect_to"]
            if set(meta) != {"redirect_to"} or LINK.findall(text) != [target]:
                raise ValueError(f"redirect must point to a single canonical note: {rel}")
            redirects[key] = target
            qualified.add(path.stem.casefold())
            continue
        name = meta.get("link_name", path.stem)
        if name != path.stem:
            qualified.add(path.stem.casefold())
        check_audience(meta, rel)
        note_id = meta.get("id")
        if note_id:
            if not isinstance(note_id, str) or note_id.casefold() in ids:
                raise ValueError(f"duplicate id or invalid id {note_id}: {rel}")
            ids.add(note_id.casefold())
        if not isinstance(name, str) or name.casefold() in names:
            raise ValueError(f"ambiguous note name: {name}")
        names.add(name.casefold())
        bind(name, name)
        bind(key, name)
        aliases = meta.get("aliases", [])
        if isinstance(aliases, str):
            aliases = [aliases]
        if not isinstance(aliases, list):
            raise ValueError(f"invalid aliases: {rel}")
        for alias in aliases:
            bind(alias, name)
        notes.append((path, meta, name, key, LINK.findall(text)))
    if archives:
        raise ValueError("missing historical source")
    for key, target in redirects.items():
        if not isinstance(target, str) or target.casefold() not in lookup or target in redirects:
            raise ValueError(f"broken redirect from {key}")
        bind(key, lookup[target.casefold()])
        bind(Path(key).name, lookup[target.casefold()])
    result = []
    for path, meta, name, key, refs in notes:
        links = set()
        for ref in refs:
            target = lookup.get(ref.strip().removesuffix(".md").casefold())
            if not target:
                raise ValueError(f"missing link {ref} from {path.relative_to(vault)}")
            links.add(target)
        wiki = f"{key}|{name}" if path.stem.casefold() in qualified else name
        result.append((path, meta, name, wiki, sorted(links)))
    return result


def write_changed(path: Path, text: str):
    """Do not touch an identical generated output on repeated validation."""
    data = text.encode("utf-8")
    if not path.exists() or path.read_bytes().replace(b"\r\n", b"\n") != data.replace(b"\r\n", b"\n"):
        path.write_bytes(data)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check-only",
        "--dry-run",
        dest="check_only",
        action="store_true",
        help="Validate notes and report the generated artifact plan without writing or deleting files.",
    )
    args = parser.parse_args()

    if not VAULT.is_dir():
        print(f"Knowledge vault does not exist: {VAULT}")
        return 1
    learning_dir = VAULT / "50-Learning"
    try:
        notes = sources(VAULT)
    except (KeyError, TypeError, OSError, ValueError, yaml.YAMLError) as error:
        print(error)
        return 1
    records, user_cards, codex_learning, wiki = [], [], [], {}
    edges = set()
    for path, meta, name, target, links in notes:
        wiki[name] = target
        edges.update((name, link) for link in links)
        audience = meta.get("learning_audience")
        question, answer = meta.get("anki_question"), meta.get("anki_answer")
        codex_summary = meta.get("codex_learning")
        note_id = meta.get("id")
        record = {"name": name, "path": str(path.relative_to(VAULT)), "type": meta.get("type", "untyped"), "status": meta.get("status", "unknown"), "learning_audience": audience, "links": links}
        if "edition" in meta:
            record["edition"] = meta["edition"]
        records.append(record)
        if question and answer and audience in ("user", "both"):
            deck = str(meta.get("anki_deck", "Codex Knowledge"))
            tags = f"user-learning codex::{note_id or path.stem}"
            user_cards.append((str(question), str(answer), deck, tags))
        if codex_summary and audience in ("codex", "both"):
            codex_learning.append({
                "id": note_id or path.stem,
                "name": name,
                "path": str(path.relative_to(VAULT)),
                "summary": str(codex_summary),
                "source": meta.get("source"),
                "verified": bool(meta.get("verified")),
            })

    index = ["# Knowledge Index", "", "Generated by `build_knowledge.py`.", ""]
    for record in sorted(records, key=lambda item: (item["type"], item["name"])):
        index.append(f"- `{record['type']}` [[{wiki[record['name']]}]] ({len(record['links'])} links)")
    if not args.check_only:
        home = VAULT / "00-Home"
        home.mkdir(parents=True, exist_ok=True)
        learning_dir.mkdir(parents=True, exist_ok=True)
        write_changed(home / "Knowledge Index.md", "\n".join(index) + "\n")
        write_changed(home / "graph.json", json.dumps({"nodes": records, "edges": sorted(edges)}, ensure_ascii=False, indent=2) + "\n")
        handle = io.StringIO(newline="")
        writer = csv.writer(handle, delimiter="\t")
        writer.writerow(["Front", "Back", "Deck", "Tags"])
        writer.writerows(user_cards)
        write_changed(learning_dir / "user-anki-import.tsv", handle.getvalue())
        write_changed(learning_dir / "codex-learning.json", json.dumps(
            {"schema_version": 1, "audience": "codex", "entries": sorted(codex_learning, key=lambda item: item["id"])},
            ensure_ascii=False, indent=2) + "\n")
    legacy = VAULT / "50-Cards" / "anki-import.tsv"
    if legacy.exists() and not args.check_only:
        legacy.unlink()
    mode = "check-only" if args.check_only else "write"
    print(f"Validated {len(notes)} notes, {len(edges)} links, {len(codex_learning)} Codex learning entries, and {len(user_cards)} user Anki cards (mode={mode}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
