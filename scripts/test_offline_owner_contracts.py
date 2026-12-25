"""Offline regression coverage for local owner entry points and their bounded helpers."""
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
SCRATCH = ROOT / ".runtime" / "tmp"


def setUpModule():
    SCRATCH.mkdir(parents=True, exist_ok=True)


# Check the expected handoffs by both path and public name. Reading an upstream
# document never invokes it or grants its tools permission to run.
ENTRIES = {
    "skills/codex-exact-word-layout/SKILL.md": "codex-exact-word-layout",
    "skills/codex-knowledge-system/SKILL.md": "codex-knowledge-system",
    "skills/codex-skill-packaging/SKILL.md": "codex-skill-packaging",
    "skills/codex-tool-installation/SKILL.md": "codex-tool-installation",
    "skills/codex-knowledge-system/subskills/private-public-conversion/SKILL.md": "codex-knowledge-system-private-public-conversion",
    "skills/codex-knowledge-system/subskills/workflow-learning-record/SKILL.md": "codex-knowledge-system-workflow-learning-record",
    "skills/codex-skill-packaging/subskills/local-codex-home-consolidation/SKILL.md": "local-codex-home-consolidation",
}
IMPORTS = (
    ("skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/SKILL.md",
     "skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/upstream/SKILL.md"),
    ("skills/codex-knowledge-system/subskills/imported-codex-home/nature-experiment-log/SKILL.md",
     "skills/codex-knowledge-system/subskills/imported-codex-home/nature-experiment-log/upstream/SKILL.md"),
    ("skills/codex-knowledge-system/subskills/imported-codex-home/notion-knowledge-capture/SKILL.md",
     "skills/codex-knowledge-system/subskills/imported-codex-home/notion-knowledge-capture/upstream/SKILL.md"),
    ("skills/codex-knowledge-system/subskills/imported-codex-home/notion-research-documentation/SKILL.md",
     "skills/codex-knowledge-system/subskills/imported-codex-home/notion-research-documentation/upstream/SKILL.md"),
    ("skills/codex-knowledge-system/subskills/imported-codex-home/zotero-management/SKILL.md",
     "skills/codex-knowledge-system/subskills/imported-codex-home/zotero-management/upstream/SKILL.md"),
)


def read(path):
    return (ROOT / path).read_text(encoding="utf-8-sig")


def invoke(script, *args):
    return subprocess.run([sys.executable, "-B", "-X", "utf8", str(ROOT / script), *args],
                          cwd=ROOT, check=True, capture_output=True, encoding="utf8", timeout=45)


class OwnerContracts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.active = {x["name"] for x in json.loads(read("module-registry.json"))["modules"] if x["status"] == "active"}

    def check_entry(self, path, name):
        text = read(path)
        header, body = text.split("---", 2)[1:]
        self.assertTrue(body.strip())
        self.assertRegex(header, r"(?m)^description:\s*\S")
        self.assertEqual([name], re.findall(r"(?m)^name:[ \t]*(\S+)[ \t]*$", header))
        self.assertIn(path.split("/")[1], self.active)
        return text

    def test_active_routes(self):
        for route, name in ENTRIES.items():
            with self.subTest(route=route):
                body = self.check_entry(route, name)
                owner = route.split("/")[1]
                if "/subskills/" in route:
                    self.assertIn(route.split(owner + "/")[1], read(f"skills/{owner}/SKILL.md"))
                    self.assertNotIn(name, self.active)
                else:
                    self.assertIn(f'owner: "{owner}"', body.split("---", 2)[1])
                    self.assertIn("owner-skill", body.split("---", 2)[1])

    def test_owner_routed_imports(self):
        for wrapper, upstream in IMPORTS:
            with self.subTest(route=wrapper):
                owner = wrapper.split("/")[1]
                name = Path(wrapper).parent.name
                text = self.check_entry(wrapper, "imported-" + name)
                self.assertIn("**Owner:** " + owner, text)
                self.assertIn("owner-routed", text)
                self.assertIn("upstream/", text)
                self.assertNotIn(name, self.active)
                self.assertNotIn("imported-" + name, self.active)
                self.assertEqual(Path(wrapper).parent / "upstream/SKILL.md", Path(upstream))
                self.check_entry(upstream, name)

    def test_citation_audit(self):
        script = "skills/codex-exact-word-layout/subskills/imported-codex-home/jme-word-formatting/upstream/scripts/audit_citations_refs.py"

        def paragraph(text, upper=False):
            fmt = '<w:rPr><w:vertAlign w:val="superscript"/></w:rPr>' if upper else ""
            return f"<w:p><w:r>{fmt}<w:t>{text}</w:t></w:r></w:p>"

        with tempfile.TemporaryDirectory(dir=SCRATCH) as scratch:
            specimen = Path(scratch) / "paragraphs.docx"
            for invalid in (False, True):
                xml = ('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>'
                       + paragraph("[1-3]", not invalid) + paragraph("[0,1]", invalid)
                       + paragraph("参考文献") + paragraph("[1]", invalid) + "</w:body></w:document>")
                with ZipFile(specimen, "w") as archive:
                    archive.writestr("word/document.xml", xml)
                counts = {k:int(v) for k,v in re.findall(r"(?m)^(\w+)=(\d+)$", invoke(script, specimen).stdout)}
                self.assertEqual(dict(body_citation_runs=1, body_not_superscript=int(invalid),
                                      reference_superscript_runs=int(invalid), math_interval_superscript=int(invalid)), counts)

    def test_architecture_overview(self):
        try:
            from PIL import Image
        except ModuleNotFoundError:
            self.skipTest("Optional Pillow renderer is unavailable")
        with tempfile.TemporaryDirectory(dir=SCRATCH) as scratch:
            out = Path(scratch) / "figure.png"
            invoke("skills/codex-knowledge-system/scripts/build_architecture_overview.py", "--output", out)
            with Image.open(out) as image:
                self.assertEqual(("PNG", (1600, 900)), (image.format, image.size))
                self.assertIsNone(image.convert("RGB").getcolors(9))

    def test_patent_draft_validator(self):
        result = invoke("skills/codex-text-style/subskills/imported-codex-home/nature-paper-to-patent/upstream/tests/test_validation.py")
        self.assertRegex(result.stderr, r"Ran [1-9]\d* tests?")
        self.assertTrue(result.stderr.rstrip().endswith("OK"))


class AssemblyIdentityTests(unittest.TestCase):
    def scan(self, content, name="app.config"):
        import contextlib
        import io
        from unittest.mock import patch

        import scan_repository as scanner

        with tempfile.TemporaryDirectory(dir=SCRATCH) as folder:
            root = Path(folder)
            sample = root / name
            sample.write_text(content, encoding="utf-8")
            output = io.StringIO()
            with patch.object(scanner, "ROOT", root), patch.object(scanner, "iter_git_candidate_files",
                                                                 return_value=[sample]):
                with contextlib.redirect_stdout(output):
                    code = scanner.main()
            lines = output.getvalue()
            self.assertNotIn("0123456789abcdef", lines)
            return code, lines.count("assigned secret")

    @staticmethod
    def config(extra="", value="0123456789abcdef"):
        return ('<configuration><runtime><assemblyBinding xmlns="urn:schemas-microsoft-com:asm.v1">'
                '<dependentAssembly>\n  <assemblyIdentity name="Sample" publicKeyToken="' + value + '"'
                + extra + ' />\n</dependentAssembly></assemblyBinding></runtime></configuration>')

    def test_assembly_metadata_only(self):
        self.assertEqual(self.scan(self.config()), (0, 0))
        self.assertEqual(self.scan(self.config(value="ABCDEF0123456789")), (0, 0))
        for field in ("token", "password", "sessionToken", "secret", "apiKey"):
            with self.subTest(field=field):
                self.assertEqual(self.scan(self.config(' ' + field + '="0123456789abcdef"')), (1, 1))

    def test_uncertain_context_keeps_the_finding(self):
        sample = self.config()
        for invalid in (sample.replace("asm.v1", "unrelated"), sample.replace("assemblyIdentity", "data"),
                        sample.replace("publicKeyToken", "userPublicKeyToken"), sample[:-1],
                        sample.replace('name="Sample"', ''), self.config(value="0123456789abcdef00"),
                        self.config(value="0123456789abcdez"), "<!DOCTYPE configuration>" + sample,
                        sample.replace("<dependentAssembly>", "<dependentAssembly><!--").replace(
                            "</dependentAssembly>", "--></dependentAssembly>")):
            with self.subTest(case=invalid[:18]):
                self.assertEqual(self.scan(invalid), (1, 1))
        self.assertEqual(self.scan(sample, "sample.txt"), (1, 1))


if __name__ == "__main__":
    unittest.main(testRunner=unittest.TextTestRunner(stream=sys.stdout))
