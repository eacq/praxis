#!/usr/bin/env python3
"""Build a private, bounded handoff from compacted messages and redacted current context."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import tempfile

# A header or assignment can hold several words or cookies. Mask its entire tail.
SECRET = re.compile(
    r"(?i)(?:authorization|cookie|password|passwd|passphrase|secret|api[-_ ]?key|"
    r"token|credential|密码|密钥|令牌|口令)[\"'`* ]*\s*[:=：]|\bbearer\s+"
)
KEY = re.compile(r"(?i)(?:\bsk-[a-z0-9_-]{12,}|\bgh[pousr]_[a-z0-9]{16,}|"
                 r"\bgithub_pat_[a-z0-9_]{16,}|https?://[^\s/@]+:[^\s/@]+@)")
RAW = re.compile(r"(?i)\b(?:replacement_history|encrypted_content|encrypted_reasoning|raw_prompt|"
                 r"tool_payload|function_call_output|response_item)\b|<\|(?:user|system|assistant)\|>")
FACT = re.compile(
    r"^(?:[-*+•] |\d+[.)、]\s*|(?:Current|User|Source|Verification|Constraint|Decision|Status|"
    r"Scope|Repair|QA|Path|Hash|Rule|Goal|Risk|Next|Task|Evidence|Result|Verified|Do not|"
    r"Open|Pending|Progress|Remaining|Blocked|Authority|Action|Must|Keep|Use|Updated)\b|"
    r"当前|用户|来源|证据|验证|约束|决定|决策|状态|范围|修复|路径|哈希|规则|任务|目标|"
    r"已|未|下一步|授权|禁止|不要|不能|风险|问题|完成|待|进度|结论|更正|纠正|保留)", re.I
)
PRIORITY = re.compile(r"^(?:[-*+•] )?(?:更正|修正|最新|用户要求|禁止|不得|未授权|权限|约束|不要|"
                      r"correction|updated decision|user instruction|must not|do not|authority|constraint)", re.I)
ID = re.compile(r"[A-Za-z0-9_.:-]{1,96}")


def safe_id(value) -> str:
    text = str(value or "")
    return text if ID.fullmatch(text) and not KEY.search(text) and not SECRET.search(text) else "unknown"


def redact(text: str) -> str:
    masked = []
    for line in text.splitlines():
        match = SECRET.search(line)
        if match:
            line = line[:match.start()] + "[REDACTED]"
        masked.append(KEY.sub("[REDACTED]", line))
    return "\n".join(masked)


def read_jsonl(path: Path) -> list[dict]:
    """Project a single pass onto identity and compacted messages. Never retain chat payloads."""
    selected = []
    skipped = 0
    with path.open("rb") as handle:
        for line in handle:
            if not line.strip():
                continue
            try:
                item = json.loads(line.decode("utf-8-sig"))
            except (UnicodeError, ValueError, RecursionError):
                skipped += 1
                continue
            if not isinstance(item, dict):
                skipped += 1
                continue
            kind = item.get("type")
            if kind not in ("session_meta", "compacted"):
                continue
            p = item.get("payload")
            if not isinstance(p, dict):
                skipped += 1
                continue
            if kind == "session_meta":
                keep = {"id": safe_id(p.get("id") or p.get("session_id"))}
            elif isinstance(p.get("message"), str):
                keep = {key: safe_id(p.get(key)) for key in ("previous_window_id", "window_id", "window_number")}
                keep["message"] = p["message"]
            else:
                skipped += 1
                continue
            selected.append({"type": kind, "payload": keep})
    if skipped:
        selected.append({"type": "skipped", "count": skipped})
    return selected


def session_id(records: list[dict]) -> str:
    for record in records:
        p = record.get("payload")
        if record.get("type") == "session_meta" and isinstance(p, dict):
            return safe_id(p.get("id") or p.get("session_id"))
    return "unknown"


def compactions(records: list[dict]) -> list[dict]:
    return [p for record in records if record.get("type") == "compacted"
            and isinstance(p := record.get("payload"), dict) and isinstance(p.get("message"), str)]


def semantic_lines(text: str, current: bool = False):
    """Ignore framing, raw fields and code. Plain current notes are already redacted inputs."""
    if not current and "## Handoff Summary" in text:
        text = text.split("## Handoff Summary", 1)[1]
    fence = heading = ""
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith(("```", "~~~")):
            if not fence:
                fence = line[:3]
            elif line.startswith(fence):
                fence = ""
            continue
        if fence or not line or line.startswith(("Another language model started", "## Handoff Summary")):
            continue
        if RAW.search(line) or line.startswith(("{", "[{", "<")):
            continue
        if line.startswith("#"):
            heading = redact(line)
        elif current or FACT.match(line):
            yield heading, redact(line)
            heading = ""


def bounded(text: str, limit: int, seen: set, current: bool):
    """Keep complete facts only. Deduplicate exactly, preserving case-sensitive paths and values."""
    available = limit
    chosen, kept = {}, set()
    cut = repeated = False
    facts = enumerate(semantic_lines(text, current))
    if current:
        # Reserve room for late corrections. Render retained statements in original order.
        facts = sorted(facts, key=lambda pair: (not PRIORITY.match(pair[1][1]), -pair[0]))
    for index, (heading, line) in facts:
        key = re.sub(r"^[-*+•] ", "", line)
        if key in seen or key in kept:
            repeated = True
            continue
        if len(line) + bool(chosen) > available:
            cut = True
            continue
        if heading and len(heading) + 1 + len(line) + bool(chosen) <= available:
            line = heading + "\n" + line
        available -= len(line) + bool(chosen)
        chosen[index] = line
        kept.add(key)
    lines = [chosen[i] for i in sorted(chosen)]
    if not lines and not cut:
        lines.append("- Repeated facts omitted." if repeated else "- No eligible facts.")
    return "\n".join(lines), kept, cut


def clean_lines(text: str, limit: int) -> str:
    body, _, _ = bounded(text, limit, set(), False)
    return body if len(body) <= limit else ""


def render(args: argparse.Namespace, records: list[dict]) -> str:
    sid = session_id(records)
    lineage = compactions(records)
    skipped = sum(r.get("count", 0) for r in records if r.get("type") == "skipped")
    blocks = []
    for title, p in (("post-recovery", args.current_after), ("pre-compression", args.current_before)):
        if p is not None:
            blocks.append((f"### Current {title} context", p.read_text(encoding="utf-8-sig"), True))
    for p in reversed(lineage):
        prev, win = safe_id(p.get("previous_window_id")), safe_id(p.get("window_id"))
        title = f"### Historical compaction window {safe_id(p.get('window_number'))} (`{prev}` → `{win}`)"
        blocks.append((title, p["message"], False))

    def header(omitted, partial):
        return f"""# Inheritance Compaction Input

- Source session: `{sid}`
- Compaction windows discovered: {len(lineage)}
- Character budget: {args.max_chars}
- Omitted blocks due to budget: {omitted}
- Partial blocks: {partial}. Malformed records skipped: {skipped}.

Use current user instruction > verified current project pointers/hashes > current context > historical summaries.
Write one private summary. Keep goal, decisions, constraints, authority, checked artifacts, open risks and next action.
Flag conflicts. Cite session/window IDs. Interrupted work is unverified. Exclude raw history and credentials.
"""

    # Allocate newest first, then render retained blocks in chronological order.
    left = args.max_chars - len(header(len(blocks), len(blocks)))
    result, seen, partial = [], set(), 0
    for title, text, current in blocks:
        cap = min(args.per_block_chars, left - len(title) - 3)
        if cap <= 0:
            continue
        body, keys, cut = bounded(text, cap, seen, current)
        if not body or len(body) > cap:
            continue
        result.append(f"\n{title}\n{body}\n")
        seen.update(keys)
        partial += int(cut)
        left -= len(result[-1])
    return header(len(blocks) - len(result), partial) + "".join(reversed(result))


def write_private(target: Path, value: str) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    fd, temp = tempfile.mkstemp(dir=target.parent, prefix=".handoff-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
            f.write(value)
        os.replace(temp, target)
    finally:
        Path(temp).unlink(missing_ok=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("session", type=Path, help="Matched local session JSONL file.")
    parser.add_argument("--current-before", type=Path, help="Redacted context before compression.")
    parser.add_argument("--current-after", type=Path, help="Redacted current corrections and state.")
    parser.add_argument("--out", type=Path, required=True, help="Private derived Markdown output.")
    parser.add_argument("--max-chars", type=int, default=14000)
    parser.add_argument("--per-block-chars", type=int, default=1400)
    args = parser.parse_args()
    if args.max_chars < 1000 or args.per_block_chars < 200:
        parser.error("--max-chars must be >= 1000 and --per-block-chars must be >= 200")
    if args.out.is_symlink() or args.out.suffix.lower() == ".jsonl":
        parser.error("Use a separate private Markdown file.")
    for path in (args.session, args.current_before, args.current_after):
        if path is None:
            continue
        if not path.is_file():
            parser.error(f"Missing input: {path}")
        if args.out.exists() and (not args.out.is_file() or args.out.samefile(path)):
            parser.error("Output must not replace an input or directory.")
    records = read_jsonl(args.session)
    output = render(args, records)
    write_private(args.out, output)
    print(json.dumps({"out": str(args.out), "characters": len(output), "session": session_id(records),
                      "malformed": sum(r["count"] for r in records if r["type"] == "skipped")}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
