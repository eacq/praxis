"""Run one or more offline contract suites. Records results only beneath artifacts."""
import argparse
import contextlib
import io
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import time
import traceback

from verify_records import supporting_files
from probe import CASES, HERE, ROOT, guard, in_case, scratch_root, sha


def run_group(source, scratch, select):
    guard(scratch)
    runpy.run_path(str(source))
    if not CASES:
        raise RuntimeError("No cases registered")
    results = []
    for index, (name, (fn, summary, mode)) in enumerate(CASES.items()):
        if select and not any(part in name for part in select):
            continue
        target = (ROOT / name).resolve(strict=True)
        if not target.is_relative_to(ROOT):
            raise ValueError(name)
        start = time.perf_counter()
        tmp = scratch / str(index)
        row = dict(target=name, sha256=sha(target), case=fn.__name__, scope=mode, summary=summary)
        out, err = io.StringIO(), io.StringIO()
        try:
            with in_case(target, tmp) as t, contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                fn(t)
                if len(set(t.checks)) < 2:
                    raise ValueError("Expected at least two distinct checks")
                if sha(target) != row["sha256"]:
                    raise ValueError("Source changed")
                row.update(status="passed", checks=t.checks)
        except (Exception, SystemExit) as exc:
            row.update(status="failed", reason=str(exc)[:500], trace=traceback.format_exc()[-1200:])
        row["elapsed"] = round(time.perf_counter()-start, 5)
        row["outputs"] = [f.relative_to(tmp).as_posix() for f in sorted(tmp.rglob("*")) if f.is_file()]
        results.append(row)
    return results


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("suites", nargs="*")
    p.add_argument("--output", type=Path)
    p.add_argument("--only", action="append")
    p.add_argument("--worker", action="store_true")
    args = p.parse_args()
    base = (ROOT / "artifacts").resolve()
    if not base.is_relative_to(ROOT):
        raise ValueError("External artifact directory")
    if args.worker:
        scratch = Path.cwd().resolve()
        if (scratch.parent != ROOT / ".runtime/tmp" or not scratch.name.startswith("unit-")
                or os.environ.get("USERPROFILE") != str(scratch)):
            raise RuntimeError("Worker needs an isolated scratch directory")
        script = HERE / ("test_" + args.suites[0] + ".py")
        if script.resolve().parent != HERE:
            raise ValueError(script)
        data = run_group(script, scratch, args.only)
        print(json.dumps(data, ensure_ascii=True))
        return 0

    suites = {p.stem[5:]: p for p in sorted(HERE.glob("test_*.py"))}
    names = args.suites or list(suites)
    if not names or len(names) != len(set(names)) or set(names)-suites.keys():
        p.error("Expected unique suite names from " + ", ".join(suites))
    out = (args.output or base / "module-checks").resolve()
    if not out.is_relative_to(base):
        p.error("Output must stay beneath artifacts")
    out.mkdir(parents=True, exist_ok=True)
    work_parent = scratch_root()
    failed = total = 0
    for name in names:
        inputs = supporting_files(suites[name])
        with tempfile.TemporaryDirectory(dir=work_parent, prefix="unit-") as sandbox:
            env = {k: v for k, v in os.environ.items() if k.upper() in {
                "PATH", "PATHEXT", "SYSTEMDRIVE", "SYSTEMROOT", "WINDIR", "COMSPEC", "LANG", "NUMBER_OF_PROCESSORS",
                "PROCESSOR_ARCHITECTURE", "PSMODULEPATH", "PROGRAMFILES", "PROGRAMFILES(X86)", "PYTHONUSERBASE"}}
            if os.name == "nt" and "PYTHONUSERBASE" not in env:
                import site
                env["PYTHONUSERBASE"] = site.getuserbase()
            env.update(HOME=sandbox, USERPROFILE=sandbox, APPDATA=sandbox, LOCALAPPDATA=sandbox,
                       TMP=sandbox, TEMP=sandbox, TMPDIR=sandbox, MPLCONFIGDIR=sandbox, MPLBACKEND="Agg",
                       PYTHONDONTWRITEBYTECODE="1", PYTHONUTF8="1", GIT_CONFIG_NOSYSTEM="1",
                       GIT_CONFIG_GLOBAL=os.devnull, GIT_TERMINAL_PROMPT="0")
            cmd = [sys.executable, "-B", "-X", "utf8", str(HERE / "run_checks.py"), "--worker", name]
            for token in args.only or []:
                cmd += ["--only", token]
            start = time.perf_counter()
            proc = subprocess.run(cmd, cwd=sandbox, env=env, capture_output=True, timeout=240, encoding="utf-8")
            if proc.returncode:
                raise RuntimeError(name + ": " + proc.stderr[-1200:])
            rows = json.loads(proc.stdout)
        if not rows and args.only:
            continue
        bad = [r for r in rows if r["status"] != "passed"]
        total += len(rows)
        failed += len(bad)
        if inputs != supporting_files(suites[name]):
            raise RuntimeError("Validator inputs changed during " + name)
        payload = dict(suite=name, inputs=inputs, validator=sha(suites[name]), python=sys.version.split()[0],
                       elapsed=round(time.perf_counter()-start, 4), rows=rows)
        dest = out / (name + (".partial" if args.only else "") + ".json")
        if dest.is_symlink() or dest.resolve().parent != out:
            raise ValueError(dest)
        temp = dest.with_suffix(".tmp")
        with temp.open("x", encoding="utf-8") as handle:
            json.dump(payload, handle, indent=2, ensure_ascii=False)
        temp.replace(dest)
        print(f"{name}: {len(rows)-len(bad)}/{len(rows)} passed", flush=True)
        for row in bad:
            print(row["case"], row["trace"][-400:], flush=True)
    if not total:
        p.error("No matching cases")
    return int(bool(failed))


if __name__ == "__main__":
    sys.exit(main())
