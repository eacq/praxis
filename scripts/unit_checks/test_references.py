"""Local sample records and simulated service boundaries for bibliography tools."""
from contextlib import contextmanager
import importlib
import io
import json
import logging
from pathlib import Path
import re
import sys
from types import ModuleType
from unittest.mock import patch
import xml.etree.ElementTree as ET

from probe import case


@case("skills/codex-information-gathering/scripts/read_evidence.py", "按键定位含特殊字符的资料，拒绝重复键和不可达路径")
def evidence(t):
    m = t.load()
    t.check(m.select_json({"a/b": ["报告"]}, "/a~1b/0") == "报告", "Escaped path")
    t.expect(ValueError, m.select_json, {"a": []}, "/a/0")
    t.expect(ValueError, m.read_page, t.file("bad.json", '{"a":1,"a":2}'), pointer="/a")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/academic_search_server.py", "区分来源标识符并拦截未知类型", "isolated")
def identifiers(t):
    m = t.selected(["_detect_id_type", "_resolve_id_type"], re=re)
    for value, expected in (("10.1234/x", "doi"), ("12345678", "pmid"), ("2401.11111v3", "arxiv")):
        t.check(m._resolve_id_type(value, "auto") == expected, "Detect " + expected)
    t.expect(ValueError, m._resolve_id_type, "paper", "auto")
    t.expect(ValueError, m._resolve_id_type, "paper", "unsupported")


def stub(**fields):
    obj = ModuleType("fixture")
    vars(obj).update(fields)
    return obj


def denied(*args, **kwargs):
    raise AssertionError("This fixture must not request a live provider")


@contextmanager
def academic(t):
    """Exercise real parser code without starting an MCP or using a provider SDK."""
    path = t.path.parents[1]
    sys.path.insert(0, str(path))
    symbols = "AbstractRetrieval AffiliationRetrieval AuthorRetrieval CitationOverview PlumXMetrics SerialTitleISSN"
    replacements = {
        "pybliometrics": stub(init=denied),
        "pybliometrics.scopus": stub(**dict.fromkeys(symbols.split(), denied)),
        "pybliometrics.utils": stub(URLS={}, get_content=denied),
        "pybliometrics.utils.constants": stub(CONFIG_FILE=t.tmp / "ignored"),
    }
    # Keep requests imports and logging classes stable across package probes.
    import requests
    with patch.dict(sys.modules, replacements):
        name = t.path.parent.name
        if t.path.name != "__init__.py":
            name += "." + t.path.stem
        m = importlib.import_module(name)
        t.check(Path(m.__file__).resolve() == t.path, "Exact local parser")
        yield m


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/sources/__init__.py", "学术检索包导出五个本地来源，导入期间不请求服务", "adapter")
def sources(t):
    with academic(t) as m:
        names = {"CrossRefSource", "PubMedSource", "ArxivSource", "ScopusSource", "ScienceDirectSource"}
        t.check(set(m.__all__) == names and all(callable(getattr(m, k)) for k in names), "All source classes")
        t.expect(AttributeError, getattr, m, "UnregisteredSource")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/sources/arxiv.py", "预印本编号去除版本尾缀，坏日期不冒充年份", "adapter")
def arxiv(t):
    with academic(t) as m:
        t.check(m.ArxivSource._normalize_id("https://arxiv.org/abs/2401.12345v3") == "2401.12345", "Version")
        t.check(m._extract_year("2024-02-03") == 2024 and m._extract_year("bad") is None, "Unknown year")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/sources/crossref.py", "书目元数据保留题名和年份，缺字段不补造", "adapter")
def crossref(t):
    with academic(t) as m:
        cfg = sys.modules["utils.config"]
        with patch.object(cfg, "__file__", str(t.tmp / "utils/config.py")):
            source = m.CrossRefSource()
        t.check(source._timeout == 15, "Built-in default when no config file is present")
        record = source._normalize_search_item({"DOI": "10.1234/a", "title": ["工序"],
                                                "published-print": {"date-parts": [[2023]]}})
        t.check((record["title"], record["doi"], record["year"]) == ("工序", "10.1234/a", 2023), "Record")
        t.check(source._normalize_search_item({})["year"] is None, "Missing year")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/sources/elsevier_common.py", "供应方记录保留有效作者，跳过空值和非法年份", "adapter")
def metadata(t):
    with academic(t) as m:
        t.check(m.split_semicolon("A; ; B") == ["A", "B"], "List normalization")
        t.check(m.year_from_date("2024-06") == 2024 and m.year_from_date("N/A") is None, "Invalid year")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/sources/pubmed.py", "文献 XML 缺引文节点时按来源报错", "adapter")
def pubmed(t):
    with academic(t) as m:
        xml = ("<PubmedArticle><MedlineCitation><PMID>12345678</PMID><Article>"
               "<ArticleTitle>示例</ArticleTitle></Article></MedlineCitation></PubmedArticle>")
        item = m._parse_article(ET.fromstring(xml))
        t.check(item["pmid"] == "12345678" and item["title"] == "示例", "Record extraction")
        t.expect(m.DataSourceError, m._parse_article, ET.fromstring("<bad/>"))


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/sources/sciencedirect.py", "优先返回显式 DOI，不把其他标识误当作 DOI", "adapter")
def article_id(t):
    with academic(t) as m:
        t.check(m._doi({"prism:doi": "10.1234/a", "dc:identifier": "doi:10.1234/b"}) == "10.1234/a", "Priority")
        t.check(m._doi({"dc:identifier": "other:2"}) is None, "Foreign namespace")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/sources/scopus.py", "作者条目适配单条和列表，不虚构缺失作者", "adapter")
def authors(t):
    with academic(t) as m:
        t.check(m._extract_authors({"author": {"authname": "Example"}}) == ["Example"], "Single author")
        t.check(m._extract_authors({}) == [] and m._int_or_none("n/a") is None, "Absent fields")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/tests/__init__.py", "测试包只提供发现入口，导入不会启动线上测试", "package")
def package(t):
    import ast
    import pkgutil
    m = t.load("_academic_tests")
    names = {item.name for item in pkgutil.iter_modules(m.__path__)}
    t.check({"test_sources", "test_mcp_tools", "test_elsevier_live"} <= names, "Discoverable test modules")
    t.check(not any(k.startswith(m.__name__ + ".") for k in sys.modules), "No automatic live tests")
    t.check(not any(isinstance(node, ast.Call) for node in ast.walk(ast.parse(t.source))), "No startup invocation")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/utils/__init__.py", "工具包导出配置、日志与异常接口，不公开其他实现", "adapter")
def utility(t):
    with academic(t) as m:
        t.check(all(name in m.__all__ for name in ("get_config", "DataSourceError", "setup_logging")), "Public API")
        t.check(set(m.__all__) == {name for name in m.__all__ if callable(getattr(m, name))}, "Callable")
        t.check("toml" not in m.__all__, "Internal dependency")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/utils/config.py", "隔离配置读取、默认值和不存在的配置路径", "adapter")
def config(t):
    with academic(t) as m:
        cfg = m.Config(t.file("test.toml", "[general]\ndefault_rows=8\n"))
        t.check(cfg.default_rows == 8 and cfg.crossref_timeout == 15, "Override with fallback")
        t.expect(FileNotFoundError, m.Config, "absent.toml")
        t.expect(ValueError, m.Config, t.file("bad.toml", "[test"))


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/utils/errors.py", "数据源错误保留原始异常并区分超时")
def errors(t):
    m = t.load()
    cause = ValueError("bad format")
    err = m.DataSourceError("sample", "metadata", cause)
    t.check(err.original_error is cause and "sample" in str(err), "Owner and original error")
    t.check(isinstance(err, m.AcademicSearchError) and not isinstance(err, m.TimeoutError), "Error class")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/mcp-server/utils/logging.py", "结构化日志保留零结果并排除缺失属性")
def logs(t):
    m = t.load()
    row = logging.LogRecord("example", logging.WARNING, "example", 2, "示例 %s", ("A",), None)
    row.results_count = 0
    obj = json.loads(m.JSONFormatter().format(row))
    t.check(obj["message"] == "示例 A" and obj["results_count"] == 0, "Do not lose zero")
    t.check("query" not in obj and "exception" not in obj, "No unrelated details")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/scripts/academic_search.py", "按最近机构区分同名作者，历史单位不误选")
def affiliation(t):
    m = t.load()
    author = {"last_known_institutions": [{"display_name": "A University"}],
              "affiliations": [{"institution": {"display_name": "Former University"}}]}
    t.check(m._aff_match(author, "a university"), "Current institution")
    t.check(not m._aff_match(author, "Former"), "Old institution")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/scripts/converters.py", "引文转换保留跨行题名和多个作者，缺 DOI 时保持为空")
def medline(t):
    m = t.load()
    data = m.parse_medline_fields("PMID- 12345678\nTI  - alpha\n      beta\nAU  - A\nAU  - B\n\n")
    ris = m.medline_to_ris(data)
    t.check("alpha beta" in ris and data["AU"] == ["A", "B"], "Multi-value record")
    t.check(not m._extract_doi(data), "Unknown identifier")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/scripts/format-converter.py", "查询解析模拟响应，损坏 XML 不返回伪造结果", "adapter")
def convert(t):
    m = t.load()
    with patch.object(m, "urlopen", return_value=io.BytesIO(b"<x><IdList><Id>17</Id></IdList></x>")) as send:
        t.check(m.esearch("A&B", 1) == ["17"] and "A%26B" in send.call_args.args[0], "Query and result")
    with patch.object(m, "urlopen", return_value=io.BytesIO(b"<x>")):
        t.check(m.esearch("query") == [], "Invalid response")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-academic-search/upstream/scripts/preflight.py", "服务检查区分指定响应码和未预期响应", "adapter")
def connectivity(t):
    m = t.load()
    for code in (200, 404):
        response = io.BytesIO(b"body")
        response.status = code
        with patch.object(m, "urlopen", return_value=response):
            ok, elapsed, error = m.check_single("demo", "https://example.invalid/", 1, 200)
            t.check(ok == (code == 200) and elapsed >= 0 and bool(error) != ok, f"HTTP {code}")


@case("skills/codex-information-gathering/subskills/imported-codex-home/nature-citation/upstream/scripts/nature_citation.py", "引文格式与扩展名映射，近似标题保持可区分")
def citation(t):
    m = t.load()
    t.check(m.infer_export_format(Path("a.RIS")) == "ris" and m.normalize_export_format("rdf") == "zotero-rdf",
            "Format inference")
    t.check(m.normalize_title("Alpha 2") != m.normalize_title("Alpha 3"), "Distinct numeric titles")
