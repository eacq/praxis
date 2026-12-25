"""Find existing approaches first. Never upload a query, execute a lead or install software."""
from __future__ import annotations

import argparse
from datetime import date, datetime, timezone
from pathlib import Path
import re
import sys
from urllib.parse import urlsplit

SKILLS = Path(__file__).resolve().parents[2]
ARCH = SKILLS.parent
sys.path.insert(0, str(SKILLS / "codex-experience-capture/scripts"))
sys.path.insert(0, str(SKILLS / "codex-workflow-design/scripts"))
import review_progress as progress
import workflow_reuse
from feedback_history import local, parse, encode, digest, fingerprint, recommend, run
from task_outcomes import proof, identifier

PROJECT_FILES = ("README.md", ".codex/project/EXPERIENCE.md", ".codex/project/WORKFLOWS.md",
                 ".codex/project/REQUIREMENTS.md", "pyproject.toml", "requirements.txt", "package.json",
                 "Cargo.toml", "go.mod", "docs/catalog.md", "docs/troubleshooting/README.md")
INDEX = "knowledge-vault/50-Learning/codex-learning.json"
NO_WEB = (r"(?:不(?:要|允许|能)?|禁止|别)(?:联网|上网|查外部|用网络|访问外部)|"
          r"(?:仅|只)(?:限|查|看|用|使用|分析)?本地|离线(?:处理|执行|分析|完成)|"
          r"\b(?:offline only|local only|do not browse|no (?:web|network|internet))\b")
NO_HISTORY = r"(?:不(?:要)?|别|禁止)(?:读(?:取)?|参考|使用|用|查)(?:之前的)?历史|\bno history\b"
# Add bilingual aliases to the search terms, never to the evidence itself.
ALIASES = {
    "codex-architecture-iteration": ("职责边界", "架构评审", "信息元", "功能元", "架构迭代", "架构设计", "模块职责归属", "边界调整", "调用关系", "合并模块", "模块拆分", "能力重叠", "上下游依赖",
        "owner boundary", "module boundary", "architecture review", "merge modules", "adapter modules", "design trade-off", "module boundaries", "ownership conflict",
        "boundary decision", "module ownership", "service boundary", "architectural decision"),
    "codex-credential-management": ("凭据管理", "提供商路由", "密钥配置", "身份认证", "令牌轮换", "密钥更换", "登录故障", "凭据泄露", "鉴权", "访问令牌", "路由配置",
        "provider route", "api credential", "api key", "oauth token", "token rotation", "login", "browser auth"),
    "codex-knowledge-system": ("知识库", "元数据", "知识索引", "知识图谱", "zotero", "anki", "知识笔记", "学习卡片", "双向链接", "实验记录", "来源标注", "合并笔记", "笔记去重",
        "knowledge index", "knowledge graph", "graph links", "derived views", "source records", "knowledge note"),
    "codex-project-optimization": ("项目优化", "项目对齐", "项目初始化", "项目启动", "创建项目", "项目工作约定", "里程碑检查", "新建工程", "新项目初始化", "项目维护", "建立规范",
        "工程初始化", "新建项目", "新工程", "接手项目", "工程规范", "项目规范", "项目记录",
        "initialize the project", "project bootstrap", "lifecycle state", "lifecycle checkpoint", "initial lifecycle", "new project"),
    "codex-requirement-authoring": ("需求梳理", "澄清需求", "职业规划", "求职规划", "深度访谈", "验收标准", "验收条件", "确认需求", "用户目标", "明确范围", "需求文档", "用户故事", "职业方向", "面试准备",
        "draft requirements", "unclear scope", "missing requirements", "acceptance criteria", "define scope", "define the scope", "boundaries and constraints"),
    "codex-skill-packaging": ("技能打包", "按需加载", "技能整合", "技能合并", "技能目录", "skill_discovery", "添加技能", "技能调整", "拆分技能", "重合技能", "技能重叠", "隐藏技能", "技能入口", "技能加载", "整理技能", "技能精简",
        "子技能", "主技能", "技能封装", "技能去重", "技能注册", "技能按需", "技能重复", "重复技能",
        "skill description", "skill metadata", "skill packaging", "skills overlap", "subskill", "overlapping skills", "skill catalog"),
    "codex-skill-portability": ("可移植包", "跨机迁移", "技能分发", "迁移技能", "技能迁移", "复制技能", "移植技能", "换台电脑", "另一台机器", "打包带走", "公开版本",
        "portable skill", "skill portability", "public skill bundle"),
    "codex-task-execution": ("任务验收", "检查交付", "批量转录", "jupyter", "caveman", "回归测试", "交付结果", "失败用例", "实现功能", "修复缺陷", "编写测试", "验收交付", "测试覆盖", "代码修改",
        "regression test", "targeted test", "completion claim", "proof of completion", "prove completion", "proves completion", "task is done", "focused build", "acceptance check"),
    "codex-text-style": ("论文润色", "学术表达", "中文润色", "修改文风", "审稿回复", "论文写作", "学术论文", "润色中文", "中文论文", "论文修改", "修改措辞", "改写段落", "自然表达", "论文翻译", "学术写作", "去除机器感",
        "polish", "translation", "paragraph wording", "abstract sentences", "word choice", "revise the prose", "academic prose",
        "journal style", "caption text", "bilingual captions", "copyediting"),
    "codex-tool-installation": ("安装工具", "工具安装", "软件更新", "安装插件", "安装软件", "下载安装", "工具升级", "更新插件", "软件工具", "可用性检查",
        "install", "upgrade the tool", "plugin", "pinned dependency"),
    "codex-error-feedback": ("故障", "错误反馈", "复发", "积压", "重复报错", "历史错误", "排查报错", "乱码", "异常复发", "再次报错", "故障诊断", "修复记录", "排错经验", "同样问题", "报错历史", "错误原因",
        "故障重现", "重现步骤", "复现步骤", "错误修复", "修复过程", "错误追踪", "问题复现",
        "error feedback", "recurring failure", "redacted report", "repeated error", "failure report", "root cause",
        "defect", "bug report", "recurring issue", "repair history", "reported failure"),
    "codex-experience-capture": ("经验复用", "经验沉淀", "成效", "优化效果", "经验反馈", "经验提取", "复盘", "经验总结", "经验评估", "经验有效性", "经验验证", "复用效果", "经验整理", "候选报告", "经验对比", "经验回顾", "返工次数", "减少返工", "首次通过率", "重试次数", "返工成本", "效果跟踪",
        "以往经验", "经验教训", "复用经验", "沿用做法", "改进成效", "复用情况", "上次做法", "过往做法",
        "lessons learned", "reuse experience", "capture a lesson", "workflow learning"),
    "codex-learning": ("开源项目", "外部学习", "借鉴", "成熟方案", "外部项目", "现有方案", "开源方案", "已有方法", "现成工具", "本机实践", "学习方法", "最佳实践", "成熟方法", "吸收经验", "开源社区", "参考实现",
        "开源工具", "工具对比", "技术选型", "已有实现", "类似项目", "类似实现",
        "learn", "study", "adopt", "compare methods", "mature solutions"),
    "codex-workflow-design": ("脚本化", "流程复用", "重复工作", "重复流程", "流程自动化", "workflow automation", "可复用脚本", "重复步骤", "批量处理", "重复操作", "脚本维护", "自动化流程", "流程改进", "步骤复用", "流程设计",
        "slices", "runbook", "reusable project", "sequencing", "checkpoints", "workflow design", "script reuse",
        "each slice", "ordered slices", "stopping point", "slicing", "task decomposition"),
    "codex-office-cli": ("演示文稿", "幻灯片", "论文转幻灯片", "pdf", "表格", "电子表格", "文档解析", "pptx", "ppt", "汇报材料", "演讲稿", "汇报幻灯片", "解析文档", "表格公式", "修改工作簿",
        "workbook", "slide deck", "spreadsheet", "slide layout", "presentation", "powerpoint",
        "new docx", "create a docx", "create a document", "document generation"),
    "codex-exact-word-layout": ("简历排版", "精确排版", "原版式", "word排版", "文档套版", "页眉", "页脚", "页码", "分页", "分节符", "模板排版", "题注格式", "版式还原",
        "pagination", "locked template", "word layout", "header frame",
        "table of contents", "page breaks", "page numbers", "word template", "docx template"),
    "codex-image-workflow": ("绘图", "画图", "科研插图", "论文图表", "drawio", "draw.io", "图片生成", "图像生成", "架构图", "流程图", "界面渲染", "图片编辑", "绘制图表", "科研图表", "对比图", "曲线图", "编辑图片", "示意图", "论文插图", "插图精修", "修图",
        "screenshots", "figure asset", "regenerate the figure", "scientific figure", "figure generation"),
    "codex-information-gathering": ("查资料", "文献检索", "全文获取", "文献综述", "引用核查", "代码图谱", "资料搜集", "信息检索", "查参考文献", "核实出处", "文献查找", "检索论文", "全文下载", "搜索论文", "引用来源", "核验引用", "代码检索",
        "compare evidence", "gather evidence", "rank evidence", "supporting references", "literature search", "full text"),
    "codex-runtime-environments": ("虚拟环境", "环境隔离", "依赖管理", "解释器", "依赖缺失", "环境配置", "缺少依赖", "安装依赖", "环境检查", "依赖版本", "conda", "venv",
        "python environment", "virtual environment", "dependency conflict",
        "interpreter path", "rebuild the environment", "interpreter version", "virtualenv"),
    "codex-conversation-continuity": ("对话恢复", "接续对话", "对话接续", "上下文继承", "昨天对话", "历史对话", "任务接续", "查找聊天", "对话记录", "继续昨天", "恢复之前", "聊天历史", "切换账号",
        "chat history", "conversation history", "prior conversation", "session catalog"),
    "codex-git-operations": ("暂存", "分支合并", "提交代码", "回退版本", "发布版本", "远端分支", "本地分支", "版本提交", "拉取代码", "提交记录", "推送远端", "分支对比", "分支同步", "git",
        "committed", "git history", "rebase", "cherry-pick", "pull request",
        "release branch", "release tag", "git push", "merge conflict", "release notes", "tag a release", "git merge"),
    "codex-file-organization": ("归档文件", "整理文件", "整理目录", "文件整理", "文件归档", "目录归档", "归档目录", "重复文件", "文件分类", "整理资料", "目录结构", "归类文件", "文件命名", "整理磁盘",
        "file inventory", "inventory", "directory layout", "organize files", "rename files", "folder structure"),
    "codex-self-evolution": ("自我优化", "生命周期", "自我迭代", "codex-autoresearch", "恢复会话", "自动改进", "资源消耗", "耗时分析", "自我改进", "自动复查", "迭代机制", "自动发现", "自我修正", "发现问题", "改进循环", "自动迭代", "自动优化", "任务恢复",
        "恢复点", "跨技能协作", "任务分工", "保存进度", "技能调度", "主责分配", "能力路由",
        "resume", "routing gate", "resource gate", "self-evolution", "lifecycle and owner", "cross-owner", "paused task", "owner handoff",
        "route the task", "owner selection", "correct owner", "skill routing"),
}
STOP = set("codex the for from and existing this with task work repository file local please project using only "
           "that have should before after these those which help tell does want without about across while need some "
           "任务 项目 需要 如何 可以 帮我 进行 一下 当前 处理 一个 实现 方案 已有 本地 重新 开始 优化 这个".split())


def terms(text):
    words = set()
    for x in re.findall(r"[a-z0-9][a-z0-9._-]{2,64}|[\u3400-\u9fff]{2,}", text.casefold()):
        if x[0].isascii():
            words.add(x.strip("._-"))
            words.update(t for t in re.split(r"[._-]", x) if len(t) >= 4)
        else:
            words.update(x[i:i+2] for i in range(len(x)-1))
    return words - STOP


# The English owner bodies contain few Chinese clues. Index their short aliases
# by overlapping Chinese bigrams as well. Do not count common terms as votes.
HINTS = {owner: {w for alias in aliases for w in terms(alias) if not w.isascii()}
         for owner, aliases in ALIASES.items()}
FREQUENCY = {w: sum(w in hints for hints in HINTS.values()) for w in set().union(*HINTS.values())}


def owner_score(owner, query, words):
    exact = max((12 if " " in alias else 10 for alias in ALIASES.get(owner, ())
                 if alias in query and (not alias.isascii() or re.search(
                     r"(?<![a-z0-9])" + re.escape(alias) + r"s?(?![a-z0-9])", query))), default=0)
    signals = words.intersection(HINTS.get(owner, ()))
    weight = sum(3 if FREQUENCY[w] == 1 else 2 if FREQUENCY[w] == 2 else 0 for w in signals)
    # A lone fragment or generic noun is not a route. Cap repeated surface hints.
    if not exact and weight < 5:
        return 0
    return max(exact, min(9, weight)) + (min(4, weight // 3) if exact else 0)


def owner_description(text):
    """Limit keyword ranking to the public description, with the source line.

    The registry and packaging checks own YAML validation. A mention in a
    permission rule or a handoff must not turn into a competing owner.
    """
    lines = text.splitlines()
    if lines[:1] != ["---"]:
        return
    in_description = False
    for number, row in enumerate(lines[1:256], 2):
        if row.strip() == "---":
            break
        if row.startswith("description:"):
            in_description = True
            yield number, row[len("description:"):]
        elif in_description:
            if row and not row[0].isspace():
                break
            yield number, row


def search(query, project, architecture=ARCH, use_history=True):
    """Return bounded, locally resolvable pointers. A match is not an adoption."""
    words = terms(query)
    folded = query.casefold()
    results = []
    scanned = 0
    skipped = 0

    def add(root, name, kind, *, title="", boost=0):
        nonlocal scanned, skipped
        try:
            path = local(root, Path(name))
            if not path.is_file():
                return
            if path.stat().st_size > 2_000_000:
                skipped += 1
                return
            raw = path.read_bytes()
            text = raw.decode("utf-8-sig")
        except (OSError, ValueError):
            skipped += 1
            return
        scanned += 1
        anchors = words & terms(title)
        # Project notes are returned by approved fixed names, never by excerpts.
        best, line = 0, None
        rows = owner_description(text) if kind == "skill" else enumerate(text.splitlines(), 1)
        for n, row in rows:
            folded = row.casefold()
            if not any(w in folded for w in words):
                continue
            hits = words.intersection(terms(row))
            score = sum(2 if t.isascii() or len(t) > 2 else 1 for t in hits)
            if score > best:
                best, line = score, n
        score = boost + 3 * len(anchors) + best
        if score < 2:
            return
        results.append(dict(origin=kind, path=Path(name).as_posix(), line=line or 1,
                            score=score, sha256=digest(raw)))

    for name in PROJECT_FILES:
        if use_history or not name.endswith("EXPERIENCE.md"):
            add(project, name, "project")
    # For another project only inspect direct script names and bounded, matching
    # source files. A hit is a locator, never a claim that a script ran or passed.
    if project != architecture and words:
        matches = []
        for directory in ("scripts", "tools"):
            try:
                folder = local(project, Path(directory))
                if not folder.is_dir():
                    continue
                for i, script in enumerate(folder.iterdir()):
                    if i >= 512:
                        skipped += 1
                        break
                    if not re.fullmatch(r"[\w.-]{1,96}\.(?:py|ps1|js|sh)", script.name, re.I):
                        continue
                    title = re.sub(r"([a-z])([A-Z])", r"\1 \2", script.stem)
                    score = len(words & (terms(script.name) | terms(title)))
                    if score >= 2 or script.name.casefold() in words:
                        matches.append((-score, script.relative_to(project).as_posix(), title))
            except (OSError, ValueError):
                skipped += 1
        for _, name, title in sorted(matches)[:3]:
            add(project, name, "project-script", title=title, boost=10)
        skipped += max(0, len(matches) - 3)
    registry = parse((architecture / "module-registry.json").read_bytes())
    for unit in registry["modules"]:
        name = unit["name"]
        if unit["status"] != "active" or not re.fullmatch(r"codex-[a-z0-9-]+", name):
            continue
        boost = owner_score(name, folded, words)
        add(architecture, "skills/" + name + "/SKILL.md", "skill", title=name, boost=boost)
    # A local script may already solve the problem even when the owner
    # description has no matching vocabulary. Match names only in the
    # canonical repository, without executing a script or crawling plugins.
    if words:
        candidates = []
        for folder in [architecture / "scripts", *sorted((architecture / "skills").glob("codex-*/scripts"))]:
            folder = local(architecture, folder.relative_to(architecture))
            if not folder.is_dir():
                continue
            for file in folder.iterdir():
                if (file.suffix.lower() not in (".py", ".ps1", ".js") or
                        not re.fullmatch(r"[A-Za-z0-9_.-]{1,96}", file.name)):
                    continue
                titles = re.sub(r"([a-z])([A-Z])", r"\1 \2", file.stem)
                weight = len(words & (terms(file.name) | terms(titles)))
                if weight >= 2 or file.name.lower() in words:
                    candidates.append((-weight, file.relative_to(architecture).as_posix()))
        for _, path in sorted(candidates)[:5]:
            add(architecture, path, "script", title=Path(path).stem)
    if use_history:
        add(architecture, "knowledge/experience-ledger.md", "experience")
        index = local(architecture, Path(INDEX))
        if index.is_file():
            for item in parse(index.read_bytes())["entries"]:
                if item.get("verified") is not True:
                    continue
                name = item["path"].replace("\\", "/")
                if not re.fullmatch(r"[0-9]+-[a-zA-Z-]+/[\w .()（）-]+\.md", name):
                    skipped += 1
                    continue
                if words.intersection(terms(item["name"] + " " + item["summary"])):
                    add(architecture, "knowledge-vault/" + name, "knowledge", title=item["name"])
    results.sort(key=lambda r: (-r["score"], r["path"]))
    # Reserve space for a project-specific match despite a high skill score.
    first = next((item for item in results if item["origin"] in ("project", "project-script")), None)
    if first and first not in results[:5]:
        results.remove(first)
        results.insert(4, first)
    scope = fingerprint(str(project), query, results, skipped)
    return dict(search_id=scope, searched=scanned, skipped=skipped, hits=len(results),
                candidates=results[:5], local_only=bool(re.search(NO_WEB, query, re.I)),
                next_step="inspect-local" if results else "check-local-gaps")


def practice(query, project, architecture=ARCH):
    return _practice(query, project, architecture, {})


def _practice(query, project, architecture, memo):
    # The memo belongs only to this invocation. Never cache query-specific
    # choices, read files for a history opt-out, or trust a previous batch.
    def once(key, operation, *args):
        if key not in memo:
            memo[key] = operation(*args)
        return memo[key]

    query = query.strip()[:4096]
    use_history = not re.search(NO_HISTORY, query, re.I)
    findings = search(query, project, architecture, use_history)
    # A host performs public research on a sanitized capability description
    # after checking local applicability. No prompt is exported here.
    findings["after_local"] = ("local-only" if findings["local_only"] else
                               "compare-maintained-sources-before-custom-work")
    if not use_history:
        return dict(status="ok", history="skipped", discovery=findings)
    view = once(("view", architecture), run, architecture)
    result = recommend(view, query)
    result.update(discovery=findings, health=once(("health", architecture), progress.health, view))
    reuse = workflow_reuse.suggest(query, project, architecture)
    if reuse:
        result["reuse"] = reuse
    project_health = result["health"]
    if project != architecture:
        result["change"] = once(("change", architecture), progress.change, architecture,
                                dict(history=result["health"], tasks={}))
        try:
            pview = once(("view", project), run, project)
            result["project"] = dict(health=once(("health", project), progress.health, pview),
                                     matches=recommend(pview, query))
            project_health = result["project"]["health"]
        except (OSError, KeyError, TypeError, ValueError, RuntimeError, AttributeError, IndexError, OverflowError):
            result["project"] = dict(status="unavailable", action="check-project-evidence")
            project_health = None
    path = Path(".codex/project/task-evidence.json")
    try:
        tasks = once(("tasks", project), progress.inspect_receipt, project, path)
        if project_health:
            result.get("project", result)["change"] = once(("change", project), progress.change, project,
                                                            dict(history=project_health, tasks=tasks))
        if tasks["status"] == "checked":
            result["outcomes"] = {k: tasks[k] for k in ("current_tasks", "acceptance", "first_pass", "retries",
                                                       "signals", "decision")}
    except (OSError, KeyError, AttributeError, TypeError, ValueError, RuntimeError, IndexError, OverflowError):
        result["outcomes"] = dict(status="unavailable", action="repair-receipt")
    return result


def batch(queries, project, architecture=ARCH):
    """Return normal results in input order. Store shared fields and exact repeats once."""
    if not isinstance(queries, list) or not 1 <= len(queries) <= 32 or any(
            not isinstance(q, str) or not q.strip() or len(q) > 4096 for q in queries):
        raise ValueError("expected 1 to 32 non-empty queries")
    memo, indices, items, order = {}, {}, [], []
    for q in queries:
        if q not in indices:
            indices[q] = len(items)
            items.append(_practice(q, project, architecture, memo))
        order.append(indices[q])
    common = {}
    if len(items) > 1:
        for key in ("health", "outcomes", "change"):
            if key in items[0] and all(item.get(key) == items[0][key] for item in items):
                common[key] = items[0][key]
                for item in items:
                    del item[key]
    return dict(schema_version=1, order=order, shared=common, results=items)


def public_source(row, today):
    """Validate source descriptors only. This routine never follows a URL."""
    raw = row["url"]
    url = urlsplit(raw)
    if (url.scheme != "https" or not url.hostname or "." not in url.hostname or url.username is not None
            or url.port not in (None, 443) or url.query or url.fragment or not url.path.strip("/")
            or any(part in ("", "localhost", "local", "internal", "invalid", "test", "home", "lan")
                   or not re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", part)
                   for part in url.hostname.split("."))
            or not re.fullmatch(r"[a-z]{2,63}", url.hostname.split(".")[-1])
            or "\\" in raw or any(ord(c) < 33 for c in raw)):
        raise ValueError("invalid public source descriptor")
    if row["kind"] not in ("official", "repository", "paper", "standard"):
        raise ValueError("unknown source kind")
    if date.fromisoformat(row["checked_on"]) > today:
        raise ValueError("future review")
    if not all(isinstance(row[key], str) and row[key].strip()
               for key in ("revision", "method", "license", "limitations")):
        raise ValueError("missing comparison")
    if row["use"] not in ("method", "code") or type(row["maintained"]) is not bool:
        raise ValueError("source status")
    return row["maintained"] and (row["use"] == "method" or row.get("license_compatible") is True)


def decide(found, review, evidence_root, today=None):
    """Choose a bounded next action, without treating popularity as proof."""
    if review["search_id"] != found["search_id"]:
        raise ValueError("stale discovery")
    today = today or datetime.now(timezone.utc).date()
    checks = {}
    def verified(row, name):
        p = proof(row.get(name), evidence_root, checks)
        return p.get("sha256") if p["verification"] == "matched" else None

    def result(decision, reason):
        return dict(decision=decision, basis=reason, automatic_promotion=False, external_action=False)
    local_rows = review["local"]
    current = {(i["origin"], i["path"]): i["sha256"] for i in found["candidates"]}
    seen = set()
    for item in local_rows:
        key = item["origin"], item["path"]
        if key not in current or current[key] != item["sha256"] or key in seen:
            raise ValueError("unknown or repeated lead")
        seen.add(key)
        if item["fit"] == "sufficient":
            if verified(item, "test") and verified(item, "test") != current[key]:
                return result("reuse-local", "scope-tested")
            return result("test-local", "unproven-match")
        if item["fit"] != "gap" or not item["reason"].strip():
            raise ValueError("local disposition")
    if seen != set(current) or not verified(review, "gap"):
        return result("inspect-local", "incomplete-local-comparison")
    if (found["skipped"] or found["hits"] > len(current)) and not verified(review, "coverage"):
        return result("inspect-local", "follow-up-on-unreviewed-matches")
    if found["local_only"] or review.get("constraint") in ("local-only", "private", "network-unavailable"):
        return result("bounded-local-trial", "external-comparison-unavailable")
    external = review["external"]
    if not external:
        return result("search-external", "compare-official-repositories-or-methods")
    seen_urls = set()
    experiment = False
    for item in external:
        usable = public_source(item, today)
        if item["url"] in seen_urls:
            raise ValueError("duplicate source")
        seen_urls.add(item["url"])
        evidence = verified(item, "review")
        if not evidence or evidence == verified(review, "gap"):
            return result("search-external", "missing-source-review")
        if item["fit"] == "gap":
            continue
        if item["fit"] != "suitable":
            raise ValueError("external disposition")
        if not usable:
            return result("search-external", "maintenance-or-license-gap")
        trial = verified(item, "test")
        if (trial and trial not in (evidence, verified(review, "gap")) and item.get("passed") is True
                and item.get("scope") and item.get("rollback") and item.get("owner")):
            if not re.fullmatch(r"codex-[a-z0-9-]+", identifier(item["owner"])) or not (
                    SKILLS / item["owner"] / "SKILL.md").is_file():
                raise ValueError("unknown receiving owner")
            return result("adapt-locally", "scoped-test-and-rollback")
        experiment = True
    if experiment:
        return result("test-external-method", "bounded-comparison-required")
    return result("custom-trial", "documented-remaining-gap")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=Path.cwd())
    parser.add_argument("--review", type=Path)
    parser.add_argument("--entry", action="store_true", help="Include historical checks and task results")
    parser.add_argument("--batch", action="store_true",
                        help='With --entry, read {"queries":["first","second"]} from UTF-8 stdin')
    args = parser.parse_args()
    root = args.project.resolve(strict=True)
    if not root.is_dir():
        raise ValueError("project root")
    if args.batch:
        if not args.entry or args.review:
            parser.error("--batch requires --entry and does not take --review")
        raw = sys.stdin.buffer.read(1_048_577)
        if len(raw) > 1_048_576:
            raise ValueError("batch too large")
        data = parse(raw)
        if set(data) != {"queries"}:
            raise ValueError("unexpected batch fields")
        print(encode(batch(data["queries"], root)).decode())
        return
    query = sys.stdin.buffer.read(32768).decode("utf-8-sig").strip()[:4096]
    if args.entry:
        report = practice(query, root)
    else:
        report = search(query, root, use_history=not re.search(NO_HISTORY, query, re.I))
    if args.review:
        source = args.review.resolve(strict=True)
        report["decision"] = decide(report.get("discovery", report), parse(source.read_bytes()), source.parent)
    print(encode(report).decode())


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, AttributeError, RuntimeError, KeyError, IndexError, OverflowError):
        sys.exit("Invalid local evidence or unavailable search inputs")
