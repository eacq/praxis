"""Measure the local solution search workflow from CLI launch through decoding.

Validation requires the same ordered results and unchanged code in both orders.
This read-only check starts local Python processes. It cannot measure provider
tokens or demonstrate the acceptance of a different project or model task.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
from statistics import median
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from solution_search import encode, fingerprint, parse, workflow_reuse


def run_command(project, queries, grouped):
    argv = [sys.executable, "-I", "-B", "-X", "utf8", str(HERE / "solution_search.py"),
            "--project", str(project), "--entry"]
    if grouped:
        argv.append("--batch")
    payloads = [encode(dict(queries=queries))] if grouped else [q.encode("utf-8") for q in queries]
    started = time.perf_counter_ns()
    responses, length = [], 0
    for payload in payloads:
        raw = subprocess.run(argv, input=payload, stdout=subprocess.PIPE, check=True, timeout=60).stdout
        result = parse(raw)
        length += len(raw)
        if grouped:
            responses.extend(dict(result["shared"], **result["results"][i]) for i in result["order"])
        else:
            responses.append(result)
    elapsed = time.perf_counter_ns() - started
    for result in responses:
        if (result.get("status") not in ("ok", "no-reports")
                or result.get("project", {}).get("status") == "unavailable"
                or result.get("project", {}).get("health", {}).get("source") == "incomplete"
                or result.get("outcomes", {}).get("status") == "unavailable"
                or result.get("reuse", {}).get("action") == "repair-local-preferences"):
            raise ValueError("incomplete evidence")
    if len(responses) != len(queries):
        raise ValueError("missing response")
    return dict(calls=len(payloads), stdout_bytes=length, elapsed_ns=elapsed, result=fingerprint(responses))


def compare(project, queries, pairs, run=run_command):
    if not isinstance(queries, list) or not 2 <= len(queries) <= 12 or any(
            not isinstance(q, str) or not q.strip() or len(q) > 4096 for q in queries):
        raise ValueError("supply 2 to 12 non-empty questions")
    if not 1 <= pairs <= 5:
        raise ValueError("use 1 to 5 pairs")
    asset = workflow_reuse.ASSETS["batch-practice"]
    def inputs():
        return (asset.locate(workflow_reuse.ARCH)["version"],
                hashlib.sha256(Path(__file__).read_bytes()).hexdigest())
    version, runner = inputs()
    rows, gains = [], []
    for _ in range(pairs):
        for reverse in (False, True):
            side = {}
            for grouped in ((True, False) if reverse else (False, True)):
                side["batch" if grouped else "single"] = run(project, queries, grouped)
            if side["batch"]["result"] != side["single"]["result"]:
                raise ValueError("unequal results")
            gains.append(side["batch"]["elapsed_ns"] < side["single"]["elapsed_ns"])
            rows.append(dict(order="reverse" if reverse else "forward", **side))
    if (version, runner) != inputs():
        raise ValueError("script changed during measurement")
    if len({row["batch"]["result"] for row in rows}) != 1:
        raise ValueError("inputs changed during comparison")
    summary = {name: {metric: median(row[name][metric] for row in rows)
                      for metric in ("calls", "elapsed_ns", "stdout_bytes")} for name in ("single", "batch")}
    return dict(schema_version=1, asset="batch-practice", version=version, runner_sha256=runner,
                paired_runs=rows,
                queries=len(queries), case=fingerprint(queries), equal_results=True,
                median=summary, faster_in_all_runs=all(gains), model_calls=0,
                provider_tokens=None, token_savings=None, boundary="local CLI start through response unpacking")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--pairs", type=int, default=1)
    args = parser.parse_args()
    raw = sys.stdin.buffer.read(1_048_577)
    if len(raw) > 1_048_576:
        raise ValueError("input too large")
    data = parse(raw)
    if set(data) != {"queries"}:
        raise ValueError("unexpected fields")
    report = compare(args.project.resolve(strict=True), data["queries"], args.pairs)
    print(json.dumps(report, separators=(",", ":")))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, AttributeError, IndexError, subprocess.SubprocessError):
        sys.exit("Comparison refused. Check input, evidence, command and result equality.")
