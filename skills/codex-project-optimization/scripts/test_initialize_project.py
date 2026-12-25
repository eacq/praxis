"""Offline regressions for non-destructive project initialization."""

import io
import json
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import initialize_project as init


class ProjectInitializationTests(unittest.TestCase):
    def test_mixed_line_endings_and_unmanaged_bytes(self):
        before = b"\xef\xbb\xbf# Local  \n\r\n"
        after = b"\nTail  \r\n"
        block = init.render_agents(before + init.BEGIN.encode() + b"\nold\n" + init.END.encode() + after)
        self.assertTrue(block.startswith(before) and block.endswith(after))
        self.assertEqual(init.render_agents(block), block)
        self.assertTrue(init.render_agents(before).startswith(before))

    def test_first_use_has_no_implicit_hook_and_keeps_extensions(self):
        with tempfile.TemporaryDirectory() as p:
            root = Path(p)
            state = root / ".codex/project/state.json"
            state.parent.mkdir(parents=True)
            old = {"initialized_at": "old", "extension": {"state": 14}, "last_completed_iteration": "kept"}
            state.write_text(json.dumps(old), encoding="utf-8")
            with patch("sys.argv", ["initialize_project.py", "--project-root", p]), \
                 patch.object(init, "install_hook", side_effect=AssertionError("unrequested hook")), \
                 patch.object(init.subprocess, "run", side_effect=AssertionError("inherited parent")), \
                 redirect_stdout(io.StringIO()):
                self.assertEqual(init.main(), 0)
                first = (root / "AGENTS.md").read_bytes()
                self.assertEqual(init.main(), 0)
                self.assertEqual(first, (root / "AGENTS.md").read_bytes())
            new = json.loads(state.read_text(encoding="utf-8"))
            self.assertEqual({k: new[k] for k in old}, old)
            self.assertIsNone(new["last_observed_head"])

    def test_bad_markers_never_start_initialization(self):
        with tempfile.TemporaryDirectory() as p:
            root = Path(p)
            for msg in (init.BEGIN, init.END, init.END + init.BEGIN, init.MANAGED * 2):
                (root / "AGENTS.md").write_text(msg, encoding="utf-8")
                with patch("sys.argv", ["initialize_project.py", "--project-root", p]):
                    with self.assertRaisesRegex(ValueError, "markers"):
                        init.main()
                self.assertFalse((root / ".codex").exists())
                self.assertEqual((root / "AGENTS.md").read_text(encoding="utf-8"), msg)

    def test_only_exact_git_root_can_supply_head(self):
        with tempfile.TemporaryDirectory() as p:
            root = Path(p).resolve()
            (root / ".git").write_text("inert fixture", encoding="utf-8")
            marker = "a" * 40
            for parent, expected in ((root.parent, None), (root, marker)):
                result = SimpleNamespace(stdout=f"{parent}\n{marker}\n", returncode=0)
                with patch.object(init.subprocess, "run", return_value=result) as call:
                    self.assertEqual(init.git_head(root), expected)
                    self.assertIn("--no-optional-locks", call.call_args.args[0])


if __name__ == "__main__":
    unittest.main()
