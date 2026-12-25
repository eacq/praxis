"""Read a page from one authorized local UTF-8 source. No file or state writes.

Examples: read_evidence.py source.cs --find Compute --context 3
          read_evidence.py test.log --lines 340:390
          read_evidence.py results.json --pointer /tests/0/status
          read_evidence.py results.json --pointer /tests --item 1 --field status --field id
Repeat --find, --lines, --pointer or --field for several facts from one snapshot.
Text selections merge in source order, including overlapping context. Distinct
JSON selectors produce one object keyed by the requested pointers or literal
field names. Identical selectors coalesce. A missing JSON target fails the request.
Use --brief for a local view without the file path or full digest. Retain
the normal response when you need the exact source and its SHA-256.
Repeat with the same selector and --cursor NEXT to expand. A limit applies
to the payload in Unicode characters, excluding metadata and JSON escaping.
Text mode scans once and buffers the requested page and nearby lines. A
long line still needs to fit in memory. JSON mode parses the entire document.
"""
import argparse
import codecs
import hashlib
import json
import os
from pathlib import Path
import re
import sys


def select_json(value, pointer):
    if pointer and not pointer.startswith("/"):
        raise ValueError("use a JSON Pointer starting with /")
    for part in pointer.split("/")[1:]:
        if re.search(r"~(?![01])", part):
            raise ValueError("invalid JSON Pointer escape")
        key = part.replace("~1", "/").replace("~0", "~")
        if isinstance(value, dict) and key in value:
            value = value[key]
        elif isinstance(value, list) and re.fullmatch(r"0|[1-9][0-9]*", key) and int(key) < len(value):
            value = value[int(key)]
        else:
            raise ValueError("JSON Pointer does not resolve")
    return value


def invalid_constant(_):
    raise ValueError("non-standard JSON number")


def unique_object(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError("duplicate JSON key")
    return obj


def source_blocks(raw, hasher):
    """Split complete lines in batches. Keep CRLF and split UTF-8 intact."""
    decode = codecs.getincrementaldecoder("utf-8")().decode
    first = True
    tail = []
    while block := raw.read(64 * 1024):
        hasher.update(block)
        text = decode(block)
        if first and text:
            text = text.removeprefix("\ufeff")
            first = False
        if "\0" in text:
            raise ValueError("binary input")
        # Use a safe cut even for CR-only files. A pending CR may be half of CRLF.
        cut = text.rfind("\n") + 1
        if not cut:
            cut = text.rfind("\r", 0, -1) + 1
        if not cut:
            # Keep batches bounded for UTF-8 logs with Unicode-only line breaks.
            cut = max(text.rfind(ch) for ch in "\v\f\x1c\x1d\x1e\x85\u2028\u2029") + 1
        if not cut:
            tail.append(text)
            continue
        tail.append(text[:cut])
        yield "".join(tail).splitlines()
        tail = [text[cut:]]
    tail.append(decode(b"", final=True))
    if any(tail):
        yield "".join(tail).splitlines()


def normalize(value):
    """Keep the single-selector type and cursor identity used by existing callers."""
    if value is None or isinstance(value, str):
        return value
    if not isinstance(value, (list, tuple)) or not value or not all(isinstance(v, str) for v in value):
        raise ValueError("expected a string or nonempty sequence of selectors")
    unique = tuple(dict.fromkeys(value))
    return unique[0] if len(unique) == 1 else unique


def merged_ranges(lines):
    spans = []
    for spec in (lines,) if isinstance(lines, str) else lines:
        if not re.fullmatch(r"[1-9][0-9]*:[1-9][0-9]*", spec):
            raise ValueError("use inclusive line numbers FIRST:LAST")
        first, last = map(int, spec.split(":"))
        if first > last:
            raise ValueError("line range is reversed")
        spans.append((first, last))
    merged = []
    for first, last in sorted(spans):
        if merged and first <= merged[-1][1] + 1:
            merged[-1] = (merged[-1][0], max(last, merged[-1][1]))
        else:
            merged.append((first, last))
    return merged


def numbered_chunks(stream, result, find, lines, context):
    if find is not None:
        literals = (find,) if isinstance(find, str) else find
        if any(not v or v.splitlines() != [v] for v in literals):
            raise ValueError("use a nonempty single-line literal")
        result["matching_lines"] = 0
        if len(literals) > 1:
            result["matches_by_literal"] = counts = [0] * len(literals)
    else:
        ranges = merged_ranges(lines)
        span = 0
    # Retain only unreported leading context and merge overlapping hit windows.
    prior = []
    number = through = 0
    for rows in stream:
        if find is None:
            end = number + len(rows)
            while span < len(ranges) and ranges[span][0] <= end:
                first, last = ranges[span]
                for i in range(max(0, first - number - 1), min(len(rows), last - number)):
                    yield f"{number + i + 1}: {rows[i]}\n"
                if last > end:
                    break
                span += 1
            number = end
            continue

        offset = number - len(prior)
        batch = prior + rows if prior else rows
        number += len(rows)
        # Finish context following a match at the end of the previous block.
        next_row = 0
        while next_row < len(batch) and offset + next_row < through:
            yield f"{offset + next_row + 1}: {batch[next_row]}\n"
            next_row += 1
        for i, row in enumerate(rows, len(prior)):
            if len(literals) == 1:
                if literals[0] not in row:
                    continue
            else:
                matched = False
                for j, literal in enumerate(literals):
                    if literal in row:
                        counts[j] += 1
                        matched = True
                if not matched:
                    continue
            result["matching_lines"] += 1
            through = offset + i + context + 1
            lo = max(next_row, i - context)
            next_row = min(len(batch), i + context + 1)
            for j in range(lo, next_row):
                yield f"{offset + j + 1}: {batch[j]}\n"
        if context:
            prior = batch[max(next_row, len(batch) - context):]
    result["lines"] = number
    if lines is not None and span != len(ranges):
        raise ValueError(f"range exceeds source or is reversed ({number} lines)")


def collect_page(chunks, start, limit):
    # Finish the scan even when the page is full, to count hits, validate
    # trailing input and detect changes anywhere in the source.
    pieces = []
    length = 0
    for chunk in chunks:
        end = length + len(chunk)
        if end > start and length < start + limit:
            pieces.append(chunk[max(0, start - length):start + limit - length])
        length = end
    return length, "".join(pieces)


def snapshot(stat):
    return stat.st_dev, stat.st_ino, stat.st_size, stat.st_mtime_ns


def read_page(path, *, find=None, lines=None, pointer=None, item=None, field=None,
              context=0, limit=3000, cursor=None):
    find, lines, pointer, field = map(normalize, (find, lines, pointer, field))
    if item is not None and isinstance(pointer, tuple):
        raise ValueError("--item requires a single array pointer")
    if limit < 1 or context < 0 or (context and not find):
        raise ValueError("positive limit required; context is only for --find")
    if sum(x is not None for x in (find, lines, pointer)) != 1:
        raise ValueError("choose one selector")
    if item is not None and (pointer is None or type(item) is not int or item < 1):
        raise ValueError("--item is a positive one-based position in the array selected by --pointer")
    if field is not None and item is None:
        raise ValueError("--field requires --item")
    path = path.resolve(strict=True)
    if not path.is_file():
        raise ValueError("expected a regular file")
    start = 0
    if cursor is not None:
        token, _, offset = cursor.partition(":")
        if not offset.isdecimal():
            raise ValueError("invalid cursor offset")
        start = int(offset)
    hasher = hashlib.sha256()
    result = {"file": str(path)}
    with path.open("rb", buffering=0) as raw:
        identity = snapshot(os.fstat(raw.fileno()))
        if pointer is None:
            blocks = source_blocks(raw, hasher)
            chunks = numbered_chunks(blocks, result, find, lines, context)
        else:
            data = raw.read()
            hasher.update(data)
            obj = json.loads(data.decode("utf-8-sig"), object_pairs_hook=unique_object,
                             parse_constant=invalid_constant)
            if isinstance(pointer, tuple):
                selected = {key: select_json(obj, key) for key in pointer}
                result["pointer_count"] = len(pointer)
            else:
                selected = select_json(obj, pointer)
                result["pointer"] = pointer
            if item is not None:
                if not isinstance(selected, list) or item > len(selected):
                    raise ValueError("--item requires an array containing that position")
                selected = selected[item - 1]
                result["pointer"] += f"/{item - 1}"
                result["item"] = item
                if field is not None:
                    keys = (field,) if isinstance(field, str) else field
                    if not isinstance(selected, dict) or any(k not in selected for k in keys):
                        raise ValueError("field missing from selected item")
                    if len(keys) == 1:
                        selected = selected[field]
                        result["pointer"] += "/" + field.replace("~", "~0").replace("/", "~1")
                    else:
                        prefix = result["pointer"] + "/"
                        result["field_paths"] = [prefix + k.replace("~", "~0").replace("/", "~1") for k in keys]
                        selected = {k: selected[k] for k in keys}
                        result["field_count"] = len(keys)
            encoder = json.JSONEncoder(ensure_ascii=False, allow_nan=False, separators=(",", ":"))
            chunks = encoder.iterencode(selected)
        length, text = collect_page(chunks, start, limit)
        if snapshot(os.fstat(raw.fileno())) != identity or snapshot(path.stat()) != identity:
            raise ValueError("source changed during read; restart with the current source")
    digest = hasher.hexdigest()
    selector = [str(path), digest, find, lines, pointer, context]
    if item is not None:
        selector.extend([item, field])
    tag = hashlib.sha256(json.dumps(selector).encode()).hexdigest()[:24]
    if cursor is not None:
        if token != tag:
            raise ValueError("stale or invalid cursor; restart with the current source and selector")
        if not 0 < start < length:
            raise ValueError("invalid cursor offset")
    end = start + len(text)
    return dict(result, sha256=digest, chars=length, offset=start, text=text,
                next=f"{tag}:{end}" if end < length else None)


def brief_view(page):
    """Put the evidence first. The shortened revision is a hint, never a verification hash."""
    result = {"text": page["text"]}
    for key in ("pointer", "field_paths", "matches_by_literal", "matching_lines"):
        if key in page:
            result[key] = page[key]
    if page["offset"] or page["next"]:
        result.update(offset=page["offset"], chars=page["chars"])
    result.update(next=page["next"], revision=page["sha256"][:16])
    return result


class Once(argparse.Action):
    def __call__(self, parser, namespace, values, option_string=None):
        if hasattr(namespace, self.dest):
            raise argparse.ArgumentError(self, "supply this option only once")
        setattr(namespace, self.dest, values)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("path", type=Path)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--find", action="append", help="case-sensitive literal")
    mode.add_argument("--lines", action="append", help="inclusive FIRST:LAST")
    mode.add_argument("--pointer", action="append", help="JSON Pointer, e.g. /tests/0/status")
    parser.add_argument("--item", action=Once, default=argparse.SUPPRESS, type=int, help="one-based position in the array at --pointer")
    parser.add_argument("--field", action="append", help="return only this exact key from the selected --item")
    parser.add_argument("--context", action=Once, default=argparse.SUPPRESS, type=int)
    parser.add_argument("--limit", action=Once, default=argparse.SUPPRESS, type=int)
    parser.add_argument("--cursor", action=Once, default=argparse.SUPPRESS)
    parser.add_argument("--brief", action="store_true", help="evidence first, omit path and full hash")
    args = parser.parse_args()
    brief = vars(args).pop("brief")
    try:
        result = read_page(**vars(args))
        if brief:
            result = brief_view(result)
        print(json.dumps(result, ensure_ascii=False, separators=(",", ":")))
    except (OSError, ValueError, RecursionError) as exc:
        print(json.dumps({"error": str(exc)}), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
