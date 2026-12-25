# 如何判断上下文是否用得值

中文说明涵盖证据、重试与用量的比较口径，文末附英文摘要。

[English summary](#english-summary) · [技能目录](SKILL-CATALOG.md) · [缺件与替代路径](SKILL-DEPENDENCIES.md)

先确定任务要交付什么、必须提供哪些证据、哪些操作需要授权。比较两个方案时，先看有没有越权、遗漏、原来做对而现在做错的题，再看**每份合格结果的输入与输出总量**。更长的回执如果能避免误判或返工，值得保留。

## 从最小可验证的动作开始

重复检索可以[一次传入多个问题并对照原结果](WORKFLOW-REUSE.md)。记录实际脚本调用次数、解包耗时和返回字节数。只有提供方返回的计数可以用来比较 token 消耗。

在仓库根目录运行以下只读示例。需要 Python 3 和 PowerShell。示例仅使用仓库里的公开结构与合成数据。

```powershell
python -B skills/codex-information-gathering/scripts/read_evidence.py module-registry.json --pointer /modules --item 1 --field name --field status --brief
python -B skills/codex-self-evolution/subskills/resource-economy/compare_context.py docs/examples/context-comparison.json --summary
```

第一条取模块表首项的名称和状态。第二条比较两个方案的合成记录。原版两次通过一次，共用 2,000 token。候选两次都通过，共用 2,100 token。每份合格结果从 2,000 降到 1,050 token。两组都没有缓存拆分，不能据此计算费用或真实工作负载的节省。

## 什么时候要多读

| 任务 | 先做什么 | 哪些情况必须展开 |
|---|---|---|
| 已有交付或跨线程接续 | 按用户指定的线程或文件找最近一次有效交付 | 路径、哈希、工作区状态变化，或新要求覆盖旧结论时，回到原证据。仅保留一份有效交接，私人内容留在授权位置。 |
| 查实现与排错 | 检查路径，定位符号、失败步骤和直接调用方 | 缺少上下文会改变结论时读取完整函数、分支或日志。`rg` 返回 1 表示范围内无匹配，2 表示错误。修复后重跑原操作及直接回归。 |
| 小改动、计划、长期任务 | 目标明确时直接定位和验证。关键歧义交给需求入口，跨步骤依赖交给计划入口 | 涉及持久状态、恢复或发布时遵守项目工作流。计划、检查和报告均不授予写入、安装或发布权限。 |
| Git 工作区 | 用下方摘要看总量、暂存状态和选定路径 | 选定项以外仍可能有暂存。提交前核对完整暂存差异和授权路径，不能用摘要替代。 |
| 经验候选与项目初始化 | 用候选报告的 `-Summary` 读取计数。缺少项目状态时才按项目规则初始化 | 分类或采纳前核对原始证据、快照和授权范围。初始化要保留托管区外字节。 |
| 文档、专业排版与知识提取 | 普通 Office 检查走只读入口，提取知识时才进入 Document/Chunk 流程 | 复杂 PPTX 需要装配和视觉验收。精确 Word 排版需要专门验证。文件存在不能替代验收。 |

### 证据读取

[读取脚本](../skills/codex-information-gathering/scripts/read_evidence.py)每次针对一份获准的本地 UTF-8 文件。`--find`、`--lines`、`--pointer` 三种模式互斥。同一模式内可重复同名选择器。文本按源文件顺序合并重叠范围，行号从 1 开始，首尾均包含。JSON 数组的 `--item` 从 1 开始，显式 JSON Pointer 的数组下标从 0 开始。多字段要重复 `--field`，缺失目标会使整次查询失败。

```powershell
python -B skills/codex-information-gathering/scripts/read_evidence.py README.md --find "## " --context 0 --limit 64
python -B skills/codex-information-gathering/scripts/read_evidence.py module-registry.json --pointer /modules/0/name --pointer /modules/0/status
```

`next` 有值且答案依赖后文时，保留原条件并将该值传给 `--cursor`。核对来源和 SHA-256 时使用默认回执，局部查看才加 `--brief`。已经读取的证据可在来源未变时复用。分页只限制返回内容，JSON 仍会整体解析，单个超长文本行也需要内存。

### Git、候选与环境

```powershell
.\scripts\Get-CodexGitChangedPaths.ps1 -RepositoryRoot . -Summary -Paths @('README.md','README.en.md')
```

`-Paths` 使用仓库相对文件名。`omitted` 提醒还有多少变更未展开。`-TrackedOnly` 跳过未跟踪文件。摘要没有列出的路径不能推断为已检查或可覆盖。脚本不会暂存、提交或推送。

- [候选报告](../skills/codex-experience-capture/scripts/New-GlobalIterationCandidateReport.ps1)的 `-Summary` 与 `-Apply` 独立。只看完整预览时二者都省略。仅在授权生成报告后读取 `latest.json`。处理候选另走[核验与归档规则](../skills/codex-experience-capture/references/candidate-processing.md)。
- [环境管理](../skills/codex-runtime-environments/scripts/Manage-CodexEnvironment.ps1)的 `status -ProjectRoot <目录>` 只检查状态。初始化或安装需要相应授权。清理脚本先预览，受保护进程和范围外文件必须保留。
- PowerShell 用异常和紧接调用的 `$?` 判断脚本状态。原生程序立即检查 `$LASTEXITCODE`。再解析实际回执并核对所需字段。失败时停下依赖步骤，修复后重跑，保留失败证据。

## 怎样比较改动

1. 用[比较脚本](../skills/codex-self-evolution/subskills/resource-economy/compare_context.py)的 `--help` 查看字段。[样例](examples/context-comparison.json)只有匿名条件与合成计数。按 `case` 和 `order` 匹配，保持模型、实际路由、推理档、权限、题面、夹具和非待测工具一致。两边任务集合不同就分组重测。
2. 先独立验收结果与必要证据，再分别填 `verified` 和 `safe`。两者均真才合格。核查 `lost_rows`、`unsafe_rows` 和 `gained_rows`，行号以原版列表为准。脚本不判定内容真假，也不批准采纳。
3. 每题每个顺序一行。保留完成后判错的尝试和重试消耗，中断与缺测单列。总量为输入加输出，缓存已含在输入内。不要再加工具字节、计时或隐藏推理量。缺数用 `null`，实测零用 `0`。
4. 同一任务组内，全部已完成尝试的总量除以合格数，得到每份合格结果用量。合格数除以总量再乘一万，得到每万 token 合格数。分母为零或无法计量时不报告对应比率。正反序还要分开看，避免顺序掩盖退步。
5. 缓存拆分、工具调用、耗时和返工分项报告。缓存状态是 `measured`、`partial` 或 `unknown`。另一个系统的资源账本采用 `not-measured` 表示未测。不能把本地夹具的结果换算成线上模型节省率。

## 维护检查

更新入口后运行 `python -B scripts/validate_skills.py skills`，同步核对[技能目录](SKILL-CATALOG.md)与已安装入口。修改命令时同时验证帮助、示例、错误分支和直接调用方。检查 [README 与迭代文档](../scripts/Test-ReadmeIterationAlignment.ps1)和[状态页生成器](../scripts/Sync-IterationDocumentation.ps1)。生成内容由其脚本维护，历史版本只修引用。按需展开[缺件表](SKILL-DEPENDENCIES.md)。

## English summary

Compare matched tasks only. Check safe completion, supporting evidence and regressions before counting tokens. Divide total input plus output, including failed attempts and retries, by verified safe outcomes. Extra context can improve this ratio. Missing measurements remain unknown.

The first two commands read two fields from the module registry and compare synthetic outcomes. In the example the total rises from 2,000 to 2,100 tokens while the cost per verified outcome falls from 2,000 to 1,050. Omit `--brief` for source hashes, and omit `--summary` for machine-readable comparison results. The comparison runs locally on demand and never authorizes adoption. Check the [dependency notes](SKILL-DEPENDENCIES.md) before using an incomplete import.
