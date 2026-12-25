#!/usr/bin/env python3
"""Combine independent blind direction verdicts by strict per-cell majority."""

from __future__ import annotations

import argparse
import json
from collections import Counter
from pathlib import Path


def load_pairs(path: str) -> dict[str, dict[str, object]]:
    payload = json.loads(Path(path).expanduser().resolve().read_text(encoding="utf-8"))
    entries = payload.get("pairs") if isinstance(payload, dict) else None
    if not isinstance(entries, list) or not entries:
        raise SystemExit("each verdict file needs a non-empty pairs list")
    pairs = {}
    for entry in entries:
        pair = entry.get("pair") if isinstance(entry, dict) else None
        if not isinstance(pair, str) or not pair.strip() or pair in pairs:
            raise SystemExit("invalid or repeated blind pair id")
        for slot in ("A", "B"):
            if entry.get(slot) not in ("screen-left", "screen-right", "up", "down", "ambiguous"):
                raise SystemExit(f"missing or invalid choice for {pair} {slot}")
        pairs[pair] = entry
    return pairs


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verdicts", action="append", required=True)
    parser.add_argument("--json-out", required=True)
    args = parser.parse_args()

    if len(args.verdicts) < 3 or len(args.verdicts) % 2 == 0:
        raise SystemExit("provide an odd number of at least three verdict files")

    paths = [Path(path).expanduser().resolve() for path in args.verdicts]
    for index, path in enumerate(paths):
        if any(path.samefile(other) for other in paths[:index]):
            raise SystemExit("independent verdicts require distinct input files")
    destination = Path(args.json_out).expanduser().resolve()
    if destination.exists() and any(destination.samefile(path) for path in paths):
        raise SystemExit("the output must not replace a verdict")
    reviews = [load_pairs(path) for path in args.verdicts]
    pair_ids = set(reviews[0])
    if any(set(review) != pair_ids for review in reviews[1:]):
        raise SystemExit("all verdict files must contain the same pair ids")

    threshold = len(reviews) // 2 + 1
    combined = []
    for pair_id in reviews[0]:
        result: dict[str, object] = {"pair": pair_id}
        vote_summary: dict[str, object] = {}
        for slot in ("A", "B"):
            votes = [review[pair_id].get(slot) for review in reviews]
            counts = Counter(votes)
            direction, count = counts.most_common(1)[0]
            result[slot] = direction if count >= threshold else "ambiguous"
            vote_summary[slot] = dict(counts)
        result["reason"] = "strict majority of independent blind reviews"
        result["votes"] = vote_summary
        combined.append(result)

    output = destination
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps({"pairs": combined}, indent=2) + "\n", encoding="utf-8")
    print(output)


if __name__ == "__main__":
    main()
