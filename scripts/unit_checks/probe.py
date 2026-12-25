"""Helpers for local module checks. No credentials, live providers or system installs."""
from __future__ import annotations

import ast
import contextlib
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import types
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CASES = {}


def scratch_root(shell="pwsh"):
    """Use only the disposable project root, even when a user profile redirects other work."""
    expected = ROOT / ".runtime" / "tmp"
    if os.name == "nt":
        script = ROOT / "scripts" / "Resolve-CodexRunRoot.ps1"
        result = subprocess.run([shell, "-NoLogo", "-NoProfile", "-NonInteractive", "-File", str(script),
                                 "-ArchitectureRoot", str(ROOT), "-Kind", "tmp", "-IgnoreConfiguredRoot"],
                                cwd=ROOT, capture_output=True, check=True, timeout=30, encoding="utf-8")
        if Path(result.stdout.strip()) != expected:
            raise RuntimeError("Unexpected temporary directory from project resolver")
    if expected.resolve() != expected:
        raise RuntimeError("Linked project temporary directory")
    expected.mkdir(parents=True, exist_ok=True)
    if expected.resolve(strict=True) != expected:
        raise RuntimeError("Temporary directory changed during setup")
    return expected


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def case(target, description, mode="local"):
    def add(function):
        if target in CASES:
            raise ValueError("Duplicate check for " + target)
        CASES[target] = function, description, mode
        return function
    return add


class Probe:
    def __init__(self, path, tmp):
        self.path = path
        self.tmp = tmp
        self.checks = []

    def check(self, result, message):
        if not result:
            raise AssertionError(message)
        self.checks.append(message)

    def expect(self, exception, call, *args, **kwargs):
        try:
            call(*args, **kwargs)
        except exception as exc:
            self.checks.append(f"{call.__name__} rejected input with {type(exc).__name__}")
            return exc
        raise AssertionError(f"Expected {exception} from {call.__name__}")

    def file(self, name, data):
        path = self.tmp / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(data, bytes):
            path.write_bytes(data)
        else:
            path.write_text(data, encoding="utf-8")
        return path

    @property
    def source(self):
        return self.path.read_text(encoding="utf-8-sig")

    def load(self, name=None):
        name = name or "_subject_" + self.path.stem.replace("-", "_")
        spec = importlib.util.spec_from_file_location(name, self.path)
        module = importlib.util.module_from_spec(spec)
        sys.modules[name] = module
        spec.loader.exec_module(module)
        return module

    def selected(self, names, **context):
        """Run named, unmodified definitions in isolation for optional provider dependencies."""
        tree = ast.parse(self.source, filename=str(self.path))
        tree.body = [node for node in tree.body if getattr(node, "name", None) in names]
        if {n.name for n in tree.body} != set(names):
            raise ValueError("Missing implementation of " + str(names))
        module = types.ModuleType("_fixture")
        module.__dict__.update(context, __file__=str(self.path))
        exec(compile(tree, str(self.path), "exec"), module.__dict__)
        return module

    def cli(self, *args, status=0, script=None):
        path = script or self.path
        out = io.StringIO()
        err = io.StringIO()
        code = 0
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            with patch.object(sys, "argv", [str(path), *map(str, args)]):
                try:
                    runpy.run_path(str(path), run_name="__main__")
                except SystemExit as exc:
                    code = exc.code if exc.code is not None else 0
        if status is None:
            self.check(code != 0, "Invalid command failed")
        elif code != status:
            raise AssertionError(f"Command returned {code!r}, expected {status}: {err.getvalue()[-300:]}")
        return out.getvalue(), err.getvalue(), code


def guard(scratch):
    """Catch accidental writes in Python probes. This is not an OS sandbox."""
    def check_path(path):
        if isinstance(path, int):
            return
        actual = Path(os.fsdecode(path)).resolve()
        if not actual.is_relative_to(scratch):
            raise PermissionError("Check attempted a write outside its workspace: " + actual.name)

    def audit(event, args):
        if event == "open" and isinstance(args[2], int):
            if args[2] & (os.O_WRONLY | os.O_RDWR | os.O_CREAT | os.O_TRUNC | os.O_APPEND):
                if args[0] != os.devnull:
                    check_path(args[0])
        if event in {"os.remove", "os.mkdir", "os.rmdir", "os.truncate", "os.chmod", "os.utime", "os.rename"}:
            check_path(args[0])
            if event == "os.rename":
                check_path(args[1])
        if event in {"os.link", "os.symlink", "os.system", "os.startfile", "subprocess.Popen",
                     "socket.connect", "socket.bind", "socket.getaddrinfo", "socket.sendto"}:
            raise PermissionError("Forbidden operation in local check: " + event)

    sys.addaudithook(audit)


@contextlib.contextmanager
def in_case(path, tmp):
    old_dir, old_path, old_env = Path.cwd(), sys.path[:], os.environ.copy()
    old_modules = dict(sys.modules)
    try:
        tmp.mkdir()
        os.chdir(tmp)
        sys.path.insert(0, str(path.parent))
        yield Probe(path, tmp)
    finally:
        os.chdir(old_dir)
        sys.path[:] = old_path
        os.environ.clear()
        os.environ.update(old_env)
        for key, module in list(sys.modules.items()):
            if key in old_modules and old_modules[key] is module:
                continue
            src = getattr(module, "__file__", None)
            if src and Path(src).resolve().is_relative_to(ROOT):
                if key in old_modules:
                    sys.modules[key] = old_modules[key]
                else:
                    sys.modules.pop(key, None)
