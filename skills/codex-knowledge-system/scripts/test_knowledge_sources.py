"""Exercise both exporters against the same bounded, offline note sources."""
import contextlib
import hashlib
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_knowledge as graph
import build_mindmaps as maps


class Sources(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.v = Path(self.temp.name)

    def note(self, name, contents):
        path = self.v / (name + ".md")
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(contents, encoding="utf-8")
        return path

    def build(self, ok):
        with patch.object(graph, "VAULT", self.v), patch.object(maps, "VAULT", self.v), \
                patch.object(maps, "MAP_DIR", self.v / "40-Maps"), \
                patch.object(maps, "HOSTABLE_DIR", self.v / "assets"), \
                patch.object(sys, "argv", ["builder"]), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(ok, graph.main() == 0)
            self.assertEqual(ok, maps.main() == 0)

    def test_links_redirects_audiences_and_idempotence(self):
        self.note("A/X", "\ufeff---\nid: x\naliases: [Old]\nlearning_audience: user\nanki_question: Q\nanki_answer: A\n---\nX\n")
        self.note("B/X", "---\nredirect_to: A/X\n---\n[[A/X|X]]")
        self.note("Y", "---\nid: y\nlearning_audience: codex\ncodex_learning: private-summary\n---\n"
                       "[[Old#title|old label]] [[B/X]] [[X]] [[A/X.md#foo]]")
        self.note("40-Maps/Generated", "[[invalid]]")
        self.note("Templates/Stub", "[[invalid]]")
        self.build(True)
        nodes = json.loads((self.v / "00-Home/graph.json").read_bytes())
        manifest = json.loads((self.v / "40-Maps/map-manifest.json").read_bytes())
        self.assertEqual([["Y", "X"]], nodes["edges"])
        self.assertEqual(2, len(nodes["nodes"]))
        self.assertEqual(["X", "Y"], [item["name"] for item in manifest["notes"]])
        self.assertNotIn(b"private-summary", (self.v / "50-Learning/user-anki-import.tsv").read_bytes())
        self.assertNotIn(b"anki_question", (self.v / "50-Learning/codex-learning.json").read_bytes())
        before = {p: p.stat().st_mtime_ns for p in self.v.rglob("*") if p.is_file()}
        self.build(True)
        self.assertEqual(before, {p: p.stat().st_mtime_ns for p in self.v.rglob("*") if p.is_file()})

    def test_distinct_claim_and_procedure(self):
        self.note("A/X", "---\nid: steps\n---\n[[B/X|Example]]")
        self.note("B/X", "---\nid: rule\nlink_name: Rule\n---\n[[A/X]]")
        self.build(True)
        self.assertEqual([["Rule", "X"], ["X", "Rule"]],
                         json.loads((self.v / "00-Home/graph.json").read_bytes())["edges"])

    def test_bad_links_or_metadata_fail_before_writing(self):
        self.note("X", "---\nid: X\n---\n")
        for contents in ("[[absent]]", "---\nid: x\n---\n", "---\nid: invalid", "---\n- row\n---\n",
                         "---\naliases: [x]\n---\n", "---\nverified: true\n---\n",
                         "---\nverified: 'false'\n---\n", "---\nlearning_audience: user\n---\n",
                         "---\nredirect_to: gone\n---\n[[gone]]"):
            with self.subTest(contents=contents):
                self.note("Y", contents)
                self.build(False)
                self.assertFalse((self.v / "00-Home").exists())
        self.note("Y", "ok")
        self.note("Sub/X", "distinct")
        self.build(False)

    def test_archive_is_bound_to_bytes_and_not_evidence_of_current_behavior(self):
        orig = self.note("30-Knowledge/Archive R2", "copy")
        self.note("30-Knowledge/Second R2", "copy")
        self.note("Entry", "[[Second R2]]")
        index = self.v / "90-Sources/historical-notes.json"
        index.parent.mkdir()
        entries = [dict(path=f"30-Knowledge/{name} R2.md", edition="R2",
                        sha256=hashlib.sha256(orig.read_bytes()).hexdigest()) for name in ("Archive", "Second")]
        index.write_text(json.dumps(dict(schema_version=1, scope="historical-source-only", entries=entries)), "utf-8")
        self.build(True)
        rows = graph.sources(self.v)
        self.assertEqual(2, len(rows))
        self.assertFalse(rows[0][1]["verified"])
        self.assertEqual(["Archive R2"], rows[1][-1])
        orig.write_text("change", "utf-8")
        self.build(False)
        orig.unlink()
        self.build(False)


if __name__ == "__main__":
    unittest.main()
