"""Compile a bounded list of project sources and inspect file calls without importing them."""
import ast
import hashlib
import json
from pathlib import Path
import sys
import warnings


def storage_effects(tree):
    """Conservative call-site markers, never evidence that a write actually happened."""
    found = set()
    for call in ast.walk(tree):
        if not isinstance(call, ast.Call):
            continue
        fn = call.func
        method = fn.attr if isinstance(fn, ast.Attribute) else getattr(fn, "id", "")
        owner = fn.value.id if isinstance(fn, ast.Attribute) and isinstance(fn.value, ast.Name) else ""
        if method in {"write_text", "write_bytes", "mkdir", "makedirs", "touch", "symlink_to", "hardlink_to",
                      "NamedTemporaryFile", "TemporaryDirectory", "mkdtemp", "mkstemp", "savefig"}:
            found.add("filesystem-write")
        if method in {"unlink", "rmdir", "rmtree", "rename", "renames"} or (
                method == "replace" and (owner == "os" or len(call.args) == 1
                                         or any(kw.arg == "target" for kw in call.keywords))) or (
                owner in {"os", "shutil"} and method in {"remove", "move", "unlink"}):
            found.update(("filesystem-write", "installation-or-destructive-intent"))
        if owner == "shutil" and method.startswith("copy"):
            found.add("filesystem-write")
        if method == "open" and owner == "os":
            flags = next((kw.value for kw in call.keywords if kw.arg == "flags"), None)
            if flags is None and len(call.args) > 1:
                flags = call.args[1]
            if flags is not None and any(
                isinstance(node, (ast.Attribute, ast.Name))
                and getattr(node, "attr", getattr(node, "id", "")) in
                {"O_WRONLY", "O_RDWR", "O_APPEND", "O_CREAT", "O_TRUNC", "O_EXCL"}
                for node in ast.walk(flags)
            ):
                found.add("filesystem-write")
        elif method in {"open", "fdopen", "ZipFile"}:
            is_path = method == "open" and isinstance(fn, ast.Attribute) and owner not in {"io", "os", "codecs", "builtins"}
            slot = 0 if is_path else 1
            mode = next((kw.value for kw in call.keywords if kw.arg == "mode"), None)
            if mode is None and len(call.args) > slot:
                mode = call.args[slot]
            if isinstance(mode, ast.Constant) and isinstance(mode.value, str):
                if len(mode.value) <= 5 and set(mode.value) <= set("rwax+btU") and set(mode.value) & set("wax+"):
                    found.add("filesystem-write")
    return sorted(found)


def used_modules(tree):
    """Candidate direct sibling imports. Resolve against the actual inventory at the caller."""
    loaded = {node.id for node in ast.walk(tree)
              if isinstance(node, ast.Name) and isinstance(node.ctx, ast.Load)}
    modules = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            modules.update(a.name for a in node.names if "." not in a.name and (a.asname or a.name) in loaded)
        elif (isinstance(node, ast.ImportFrom) and node.level <= 1 and node.module
              and "." not in node.module and any((a.asname or a.name) in loaded for a in node.names)):
            modules.add(node.module)
    return sorted(modules)


def inspect_batch(root, files):
    root = Path(root).resolve(strict=True)
    if not isinstance(files, list) or not all(isinstance(f, str) for f in files):
        raise ValueError("expected an array of Python paths")
    seen = set()
    for name in files:
        rel = Path(name)
        path = (root / rel).resolve()
        if (rel.is_absolute() or ".." in rel.parts or not path.is_relative_to(root)
                or path.suffix.lower() != ".py" or path in seen):
            raise ValueError("invalid or duplicate Python review path")
        seen.add(path)
        digest = None
        effects, modules = [], []
        errors = []
        try:
            data = path.read_bytes()
            digest = hashlib.sha256(data).hexdigest()
            # Parsing alone accepts e.g. top-level return. Compile too, but never execute.
            with warnings.catch_warnings():
                warnings.simplefilter("ignore", SyntaxWarning)
                tree = ast.parse(data, filename=name)
                compile(tree, name, "exec", dont_inherit=True)
            effects = storage_effects(tree)
            if "upstream" not in rel.parts:
                modules = used_modules(tree)
        except (OSError, ValueError, SyntaxError, OverflowError, RecursionError) as error:
            errors.append({"type": type(error).__name__, "line": getattr(error, "lineno", None),
                           "message": getattr(error, "msg", "source could not be compiled")})
        yield {"path": name, "sha256": digest, "storage_effects": effects, "used_modules": modules,
               "syntax": {"status": "failed" if errors else "passed", "error_count": len(errors), "errors": errors}}


if __name__ == "__main__":
    print(json.dumps(list(inspect_batch(sys.argv[1], json.load(sys.stdin))), ensure_ascii=True))
