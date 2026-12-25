"""Offline intake and local file state. External APIs and subscriptions are excluded."""
from contextlib import contextmanager
import importlib
from pathlib import Path
import sys
from types import ModuleType
from unittest.mock import patch

from probe import case


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/scripts/extract_pdf_text.py", "PDF 截取页数与总页数分别保存，坏文件不能通过")
def pdf_pages(t):
    from pypdf import PdfWriter
    from pypdf.errors import PdfReadError
    m = t.load()
    pdf = PdfWriter()
    for _ in range(2):
        pdf.add_blank_page(width=100, height=100)
    src = t.tmp / "source.pdf"
    pdf.write(str(src))
    total, result = m.extract_with_pypdf(src, 1)
    t.check(total == 2 and "PAGE 1" in result and "PAGE 2" not in result, "Page bound")
    t.expect(PdfReadError, m.extract_with_pypdf, t.file("broken.pdf", b"xxx"), 1)


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/src/health_check.py", "只在临时目录读写自检缓存，损坏内容按未命中处理")
def cache(t):
    m = t.load()
    m.CONFIG_DIR, m.CACHE_FILE = t.tmp, t.tmp / "cache.json"
    m._save_cache({"ok": False})
    t.check(m._load_cache() == {"ok": False}, "Keep negative result")
    t.file("cache.json", "{")
    t.check(m._load_cache() is None, "No partial cache")
    m._clear_cache()
    t.check(not m.CACHE_FILE.exists(), "Clear only fixture")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/src/schools_loader.py", "学校名称和别名匹配，未知输入不选学校")
def school(t):
    m = t.load()
    sample = 'schools:\n  - name: Example College\n    aliases: ["ECC"]\n'
    schools = m._load_schools_without_yaml(sample)
    with patch.object(m, "load_schools", return_value=schools):
        t.check(m.match_school("ecc")["name"] == "Example College", "Case-insensitive alias")
        t.check(m.match_school("other") is None and m.match_school(" ") is None, "No guess")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/src/validators.py", "院校名称与数据库列表在本地检查，拒绝空值和越界名称")
def fields(t):
    m = t.load()
    t.check(m.validate_school_name("  示例大学  ") == (True, "示例大学"), "Normalize name")
    t.check(not m.validate_school_name("x"*101)[0] and not m.validate_libraries([])[0], "Field limits")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-downloader/upstream/src/wizard.py", "向导区分公共资源页与含会话参数的回调", "isolated")
def entry(t):
    m = t.load()
    wizard = m.Wizard()
    t.check(wizard.handle_step1("")["next"] == "retry", "Empty input")
    t.check(wizard.handle_step1("https://library.example.org/?token=sample")["next"] == "retry", "No session links")
    t.check(m.infer_access_from_url("https://library.example.org/open")["entry_host"] == "library.example.org",
            "Public host")


@contextmanager
def package(t):
    import requests
    import pypdf
    replacements = {k: ModuleType(k) for k in ("bs4", "bs4.element", "pandas")}
    replacements["bs4"].BeautifulSoup = replacements["bs4.element"].Tag = object
    with patch.dict(sys.modules, replacements):
        if t.path.stem == "redownload_elsevier":
            m = t.load()
        else:
            sys.path.insert(0, str(t.path.parents[1]))
            name = "auto_paper_download"
            if t.path.stem != "__init__":
                name += "." + t.path.stem
            m = importlib.import_module(name)
        t.check(Path(m.__file__).resolve() == t.path, "Exact target loaded")
        yield m


@case("skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/scripts/auto_paper_download/__init__.py", "批量收集包公开预期入口，导入不启动下载", "adapter")
def clients(t):
    with package(t) as m:
        t.check({"download_from_savedrecs", "download_from_dois"} <= set(m.__all__), "Public entry points")
        t.check(all(callable(getattr(m, k)) for k in m.__all__), "Exports callable")
        t.expect(AttributeError, getattr, m, "UnregisteredClient")


@case("skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/scripts/auto_paper_download/__main__.py", "采集命令行保留预演参数，拒绝无效批量上限", "adapter")
def arguments(t):
    with package(t) as m:
        parser = m.build_parser()
        args = parser.parse_args(["--dry-run", "--savedrecs", "x.xls", "y.xls", "--max-per-publisher", "3"])
        t.check(args.dry_run and len(args.savedrecs) == 2 and not args.overwrite, "Dry run stays explicit")
        t.expect(SystemExit, parser.parse_args, ["--max-per-publisher", "abc"])


@case("skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/scripts/auto_paper_download/clients.py", "论文目录迁移保留现有目标，过滤路径分隔符", "adapter")
def names(t):
    with package(t) as m:
        key = m._safe_identifier("../../a:b")
        t.check(all(x not in key for x in "/\\:") and m._safe_identifier("..") == "article", "Filename")
        src = t.file("local/article.pdf", b"first")
        dest = m._article_destination(src.parent, key)
        t.check(dest.parent == src.parent and dest.read_bytes() == b"first", "Local migration")
        t.file("local/article.pdf", b"again")
        m._article_destination(src.parent, key)
        t.check(dest.read_bytes() == b"first" and src.read_bytes() == b"again", "No clobber")


@case("skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/scripts/auto_paper_download/downloader.py", "批量 DOI 保留首见顺序，去掉重复和无效输入", "adapter")
def distinct(t):
    with package(t) as m:
        text = "10.1000/test\n10.1000/test\t10.1234/new"
        t.check(m.extract_dois_from_text(text) == ["10.1000/test", "10.1234/new"], "Stable order")
        t.check(not m.extract_dois_from_text("10.abc/no"), "Invalid prefix")


@case("skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/scripts/auto_paper_download/publishers.py", "出版来源区分已知、未知和无效前缀", "adapter")
def publisher(t):
    with package(t) as m:
        t.check(m.classify_publisher("10.1016/sample").family.lower() == "elsevier", "Known family")
        t.check(m.classify_publisher("10.99999/sample").support == "unsupported", "Unknown publisher")
        t.check(m.classify_publisher("10.1016").family.lower() == "elsevier", "Bare prefix")
        t.check(m.classify_publisher("bad") is None, "Malformed identifier")
        t.check(m.classify_publisher("10.x/sample", "Example") is None, "Invalid before journal fallback")


@case("skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/scripts/auto_paper_download/supplements.py", "补充材料文件名保留扩展名并拦截跨目录输入", "adapter")
def filenames(t):
    with package(t) as m:
        clean = m._sanitize_filename("..\\folder/test:A.csv")
        t.check(clean.endswith(".csv") and not set(clean) & set("\\/:"), "Safe name")
        t.check(m._sanitize_filename("..") == "supplementary", "Empty name fallback")


@case("skills/codex-information-gathering/subskills/imported-codex-home/paper-fulltext-harvest/upstream/scripts/redownload_elsevier.py", "检查全文质量时保留旧文件名，缺失输入不创建目录", "adapter")
def readonly_quality(t):
    with package(t) as m:
        folder = t.tmp / "absent"
        doi = "10.1016/example"
        t.check(m.needs_xml_download(doi, folder)[0], "No valid source")
        t.check(not folder.exists(), "No directory creation on inspection")
        legacy = t.file("items/" + m._safe_identifier(doi) + "/article.pdf", b"%PDF-short")
        t.check(m.needs_xml_download(doi, t.tmp / "items")[0], "Truncated document")
        t.check(legacy.read_bytes() == b"%PDF-short", "No automatic rename")

        primary = legacy.parent / (m._safe_identifier(doi) + ".pdf")
        primary.write_bytes(b"new")
        t.check(m.get_pdf_path(t.tmp / "items", doi) == primary, "Prefer primary document")
        output = t.tmp / "output"
        with (patch.object(m, "load_env_file", side_effect=AssertionError("check should not use credentials")),
              patch.object(m, "extract_elsevier_dois", return_value=[doi]),
              patch.object(sys, "argv", ["check", "--check-only", "--excel", "input.xlsx",
                                        "--pdf-dir", str(folder), "--output-dir", str(output)])):
            m.main()
        t.check(not output.exists() and not folder.exists(), "Check-only command made no directories")

        class LocalClient:
            @staticmethod
            def download_structured_full_text(**kwargs):
                kwargs["destination"].write_bytes(b"<sample/>")

        path = m.download_one(doi, output, LocalClient())
        t.check(path.read_bytes() == b"<sample/>" and path.is_relative_to(output), "Explicit write creates parent")
