"""Offline tests of skill_discovery.py. Only temporary fixtures are mutated."""
from pathlib import Path
import json
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import skill_discovery as discovery


class Discovery(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name).resolve()
        self.owner = "codex-fixture"
        self.policy = dict(default="active-owners", internal="explicit-or-owner",
                           implicit_exceptions={}, retired_routes={})
        self.save_policy()
        (self.root / "module-registry.json").write_text(json.dumps(dict(
            modules=[dict(name=self.owner, status="active")])), encoding="utf-8")
        self.parent = self.root / "skills" / self.owner
        self.mode = self.parent / "subskills/example"
        self.pkg = self.parent / "subskills/imported-codex-home/old"
        self.source = self.pkg / "upstream"
        for path, name in [(self.parent, self.owner), (self.mode, "example"),
                           (self.pkg, "imported-old"), (self.source, "legacy")]:
            self.skill(path, name)

    def skill(self, path, name):
        path.mkdir(parents=True, exist_ok=True)
        (path / "SKILL.md").write_text(f"---\nname: {name}\ndescription: Example\n---\n"
            f"**Owner:** {self.owner}\nReference ../../../example/SKILL.md\n", encoding="utf-8")

    def save_policy(self):
        dest = self.root / "config/agent-skill-invocation-policy.json"
        dest.parent.mkdir(exist_ok=True)
        dest.write_text(json.dumps(dict(discovery=self.policy)), encoding="utf-8")

    def diff(self):
        return discovery.differences(self.root, discovery.catalog(self.root))

    def test_one_owner_and_explicit_modes(self):
        rows = discovery.catalog(self.root, self.owner)
        self.assertEqual(["codex-fixture"], [k for k, row in rows.items() if row["mode"] == "default"])
        self.assertEqual(2, len(discovery.routes(rows)))
        self.assertEqual(rows["imported-old"]["path"], discovery.routes(rows, "legacy")["entry"])
        with self.assertRaises(ValueError):
            discovery.routes(rows, "../other")
        with self.assertRaises(ValueError):
            discovery.catalog(self.root, "../other")
        self.assertFalse((self.mode / "agents").exists())

    def test_preserve_interface_and_idempotence(self):
        interface = self.mode / "agents/openai.yaml"
        interface.parent.mkdir()
        raw = b'interface:\r\n  display_name: "Personal"\r\n'
        interface.write_bytes(raw)
        updates = self.diff()
        self.assertEqual(3, len(updates))
        discovery.apply(self.root, updates)
        self.assertTrue(interface.read_bytes().startswith(raw))
        self.assertFalse(self.diff())
        self.policy["implicit_exceptions"]["example"] = "Explicitly requested for fixture"
        self.save_policy()
        self.assertEqual([interface], list(self.diff()))
        discovery.apply(self.root, self.diff())
        self.assertTrue(interface.read_bytes().endswith(discovery.render(True)))
        self.policy["implicit_exceptions"] = {}
        self.save_policy()
        discovery.apply(self.root, self.diff())
        self.assertEqual(raw + discovery.render(False), interface.read_bytes())

    def test_tampered_custom_and_duplicate(self):
        changes = self.diff()
        first = next(iter(changes))
        first.parent.mkdir()
        data = b"policy:\n  allow_implicit_invocation: true\n"
        first.write_bytes(data)
        with self.assertRaisesRegex(ValueError, "source changed"):
            discovery.apply(self.root, changes)
        with self.assertRaisesRegex(ValueError, "custom policy"):
            self.diff()
        self.assertEqual(data, first.read_bytes())
        self.skill(self.source, "example")
        with self.assertRaisesRegex(ValueError, "duplicate skill"):
            self.diff()

    def test_retirement_and_missing_pair(self):
        self.policy["retired_routes"]["legacy"] = "example"
        self.save_policy()
        rows = discovery.catalog(self.root)
        for name in ("legacy", "imported-old"):
            self.assertEqual("retired-pointer", rows[name]["mode"])
            self.assertEqual(rows["example"]["path"], rows[name]["entry"])
        self.policy["retired_routes"]["legacy"] = "absent"
        self.save_policy()
        with self.assertRaisesRegex(ValueError, "successor"):
            self.diff()
        (self.source / "SKILL.md").unlink()
        with self.assertRaisesRegex(ValueError, "unpaired"):
            self.diff()

    def test_only_native_suffix_may_differ(self):
        src = self.root / "incoming/agents/openai.yaml"
        dst = self.source / "agents/openai.yaml"
        src.parent.mkdir(parents=True)
        dst.parent.mkdir()
        dst.write_bytes(discovery.render(False))
        self.assertTrue(discovery.interface_matches(src, dst))
        src.write_bytes(b"interface:\n  display_name: custom\n")
        self.assertFalse(discovery.interface_matches(src, dst))
        dst.write_bytes(src.read_bytes() + discovery.render(False))
        self.assertTrue(discovery.interface_matches(src, dst))
        for suffix in (discovery.render(True), discovery.render(False) + b"extra: true\n"):
            dst.write_bytes(src.read_bytes() + suffix)
            self.assertFalse(discovery.interface_matches(src, dst))

    def test_real_owner_redirect_and_catalog(self):
        rows = discovery.catalog()
        self.assertFalse(discovery.differences(discovery.ROOT, rows))
        for name, row in rows.items():
            for path in [row["path"], row["entry"]]:
                self.assertTrue((discovery.ROOT / path).is_file(), name)
            if row["role"] == "wrapper":
                self.assertTrue((discovery.ROOT / row["source"]).is_file())
        self.assertEqual("outcome-directed-iteration", rows["codex-autoresearch"]["successor"])
        self.assertNotEqual("default", rows["imported-caveman"]["mode"])
        self.assertIn("explicit", (discovery.ROOT / rows["caveman"]["entry"]).read_text("utf-8-sig").lower())


if __name__ == "__main__":
    unittest.main()
