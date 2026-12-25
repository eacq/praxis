"""Exercise archived evidence without requiring another project's private source files."""
import json
import runpy

from probe import ROOT, case, sha


def check_reference(t, note_id, status):
    meta = t.source.split("---", 2)[1].splitlines()
    policy = json.loads((ROOT / "config/owner-self-iteration-policy.json").read_bytes())
    t.check("id: " + note_id in meta and "status: " + status in meta, "Historical identity and status")
    t.check(note_id in policy["reference_only"]["historical-learning"], "Historical references stay read-only")


@case("knowledge-vault/30-Knowledge/2026-08-06 全书架重新学习记录.md", "历史书架笔记须保留验证边界和仅供参考的标记", "historical")
def bookshelf(t):
    check_reference(t, "evidence-book-shelf-relearning-20260806", "guarded-derived-learning")
    t.check("## 当前状态与验证边界" in t.source, "Review limits are explicit")


@case("knowledge-vault/30-Knowledge/2026-08-06 历史学习资产全面复训记录.md", "历史学习索引需回指当前源文件与验证依据", "historical")
def reconciliation(t):
    check_reference(t, "historical-learning-reconciliation-20260806", "verified")
    t.check("旧摘要只能作为索引" in t.source and "当前源文件和功能证据" in t.source, "Summary cannot replace evidence")


@case("knowledge-vault/90-Sources/historical-notes.json", "归档样例只按清单读取，拒绝缺失、篡改、重复和越界引用", "historical")
def archive(t):
    api = runpy.run_path(str(ROOT / "skills/codex-knowledge-system/scripts/build_knowledge.py"))
    published = api["historical_sources"](t.path.parents[1])
    t.check(len(published) == len(json.loads(t.source)["entries"]), "Reviewed inventory is unambiguous")
    path = "30-Knowledge/Example R1.md"
    index = "90-Sources/historical-notes.json"
    source = t.file(path, "Archived example")
    entry = dict(path=path, edition="R1", sha256=sha(source))

    def manifest(*rows):
        t.file(index, json.dumps(dict(schema_version=1, scope="historical-source-only", entries=rows)))

    manifest(entry)
    [(file, meta, *_)] = api["sources"](t.tmp)
    t.check(file == source and meta["status"] == "historical-only" and meta["verified"] is False,
            "Archive is not evidence of current behavior")
    t.file(path, "Modified")
    t.expect(ValueError, api["sources"], t.tmp)
    source.unlink()
    t.expect(ValueError, api["sources"], t.tmp)
    manifest(entry, entry)
    t.expect(ValueError, api["historical_sources"], t.tmp)
    manifest(dict(entry, path="../outside.md"))
    t.expect(ValueError, api["historical_sources"], t.tmp)
