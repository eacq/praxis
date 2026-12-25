# Changelog / 更新日志

## 1.0.0.0 [praxis] - 2026-12-25

### English

- Renamed the project to Praxis. The README, skill map and release links now use the new repository addresses.
- [Praxis 1.0](https://github.com/eacq/praxis/releases/tag/praxis-v1.0) starts a new release series at `1.0.0.0`. Earlier snapshots remain available by tag.
- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Mapped all 23 skill owners and 50 handoffs with expandable handoff tables, a branch index and a standalone interactive map. Redrew six additional diagrams in English and Chinese. Checks now verify image language, order, source and export against the reviewed inventory.

- Start [Praxis 1.0](docs/release-notes/praxis-v1.0.0.0.md) from the existing codebase. Keep prior tags and audit files intact. Only matching series entries advance the version.
- Separate historical examples from local project assets. Isolate each iteration so previews leave existing workspaces untouched.

- Isolated workspace store and projection tests. Workspace refresh now verifies the returned session and output path.
- Kept the registered owners as default entries. Added on-demand lookup, compatibility routes, bilingual retrieval checks and a change-impact query. Unified workflow evidence checks, task result reads and knowledge parsing. Separated archived sources from current rules.

- Added bounded script discovery, repeat checks, shorter startup receipts and batch history search. The comparison tool verifies each answer in both run orders and records elapsed time and output size.

- The repository scan now distinguishes .NET assembly metadata from credential assignments and still checks adjacent fields.
- Verified explicit encoding coverage for project files and accounted for Git deletions separately. Rejected invalid text paths that silently reduced coverage.
- Added local incident triage with reversible user choices. Task startup now checks existing approaches. Recheck missing acceptance, recurrence, evidence of reuse and costs before attributing gains.
- Kept local recurrences in their original scope and returned the actual inbox write result. Concurrent writers append records without rewriting prior lines.
- Added reproducible offline checks for module behavior and archived evidence. Reviews now discard stale observations and track the relevant test and scope.
- Preserved uncommitted files in organization and recovery, checked slide integrity and concurrent dispatch, and tightened preview and failure handling for downloads, document tools and Git operations.
- Added source verification for Chinese and English retrieval. Document checks now follow slide and sheet order and can verify image bytes on a specific slide.
- Bound shared admission to reviewed identities and previous content. Graph selection now rejects duplicate roots and incorrectly cased names. Skill ownership and validator references have separate checks.
- Included Python and JavaScript in changed-file syntax checks and extended encoding checks to module and UI sources.
- Linked acceptance to task revisions and evidence. Recheck child results at merge, distinguish repeated errors from copies, and compare elapsed time and retries under matched conditions.
- Bound architecture reviews to the current sources and validators, checked graph selections before launch, and accelerated normalized text digests.

- Verified user-level and per-owner skill links separately. Installation previews preserve existing files and never duplicate the active root.
- Added [task navigation](docs/catalog.md) and [troubleshooting by symptom](docs/troubleshooting/README.md) with separate guidance for live reports, historical snapshots and inbox events.
- Added [read-only examples](docs/CONTEXT-EFFICIENCY.md) for multi-field evidence lookup and comparing matched outcomes. Included failures, retries and missing cache data in the guidance.
- Documented [incomplete imports and alternatives](docs/SKILL-DEPENDENCIES.md). Extended validation to nested skills, repaired frontmatter and kept existing invocation names.
- Aligned project handoffs, candidate previews, runtime checks and generated bilingual status. Fixed relative review links in release notes and their generator. Previously removed files stay absent.

### 中文

- 项目定名为知行（Praxis）。首页、技能协作图与发布说明统一使用新仓库地址。
- [知行 1.0](https://github.com/eacq/praxis/releases/tag/praxis-v1.0) 从新系列的首个版本 `1.0.0.0` 开始，旧版源码仍可按历史标签查阅。
- 新增 23 个主技能、50 条交接关系的协作图、首页折叠表、分支索引和离线交互版，另重绘六组中英文图示，补充技能分布、批量检索与调用关系示例。自动核对语言、顺序、源图和导出文件。

- [知行 1.0](docs/release-notes/praxis-v1.0.0.0.md) 从当前代码重新编号。保留原有标签与审查记录，后续版本仅按同系列记录递增。
- 将历史验证样例与本机项目资料分开。每次迭代使用独立目录，预览保留之前的工作副本。

- 工作区存储和视图测试使用独立目录。刷新视图时核对本次回执的会话与输出路径。
- 保留负责技能作为默认入口，增加按需查询、旧名转接、中英文检索检查和变更影响查询。工作流证据统一核验，任务结果和知识文件复用同一份解析。历史资料与当前规则分开标记。

- 增加项目脚本查找、重复步骤复查、精简启动和批量历史检索。对照工具交换执行顺序，逐条核对回答并记录耗时和返回量。

- 仓库扫描识别 .NET 程序集的公开标识，仍检查同一行的其他字段，遇到无法核实的格式保留告警。
- 编码检查核实工程内绝对路径的实扫范围，单独统计 Git 已删除文件，阻止误拼文本路径造成无声漏检。
- 历史反馈自动分流，用户可改判和撤回。任务开始时先查已有做法，必要时比较外部方法。收尾时核查漏验、复发、真实复用和同条件成本。
- 重复报错沿用原有归因和指定收件箱，按实际写入结果返回回执。并发写入逐条追加，保留既有记录。
- 模块本地检查可复跑，记录逐项关联用例和适用范围。源码、测试与历史附件变化后，相应证据失效。
- 文件整理与恢复保护未提交内容。演示文稿增加页序、图片完整性和并发派发检查。下载、文档工具与 Git 操作补齐预览和失败处理。
- 中英文检索可核对原件，文档按放映顺序和工作表顺序读取，并能验证指定页实际嵌入的原图。
- 共享准入核对每条记录与旧基线。图谱拒绝同根别名和大小写不符的名称。技能归属与实际验证证据分开审查。
- 快速验证补查 Python 和 JavaScript 语法，编码检查覆盖模块和界面源码。
- 按需求版本和交付凭据核实验收。合并前复核子任务证据，区分错误副本与复发，在相同条件下对照耗时和重试。
- 让架构复审与当前源码和验证器保持同版，启动图谱前核对项目绑定，加快文本摘要计算。

- 分别验证用户整体联接与逐项联接。安装预览不写文件，已有正确入口时不重复安装。
- 增加[文档导航](docs/catalog.md)与[按现象排查](docs/troubleshooting/README.md)，区分原报告、历史索引和收件箱事件。
- 增加[多字段取证与配对比较示例](docs/CONTEXT-EFFICIENCY.md)，说明失败、重试和缓存缺测的计量口径。
- 列出[导入包缺件及替代路径](docs/SKILL-DEPENDENCIES.md)。校验覆盖子技能，修正入口元数据，保留现有调用名。
- 同步项目交接、候选预览、运行环境和双语迭代状态。修正历史发布说明中的审查链接和生成逻辑。保留此前删除的文件状态。

## 1.0.1.0 - 2026-08-09

### English

- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 1.0.0.0 - 2026-08-08

### Post-release maintenance - 2026-08-09

- Scope the isolated-iteration rollback Git bundle to `HEAD` by default while
  retaining `-IncludeAllGitRefs` for explicit full-ref recovery; the exact
  file snapshot and SHA-256 manifest remain authoritative.
- Make customer-visible Codex task wall-clock time the primary LoopX
  optimization metric with the highest weighted objective, while retaining
  quality, privacy, authority, rollback, and validation as hard floors.
- Use the Codex app `read_thread` timing fields (`startedAt`, `completedAt`,
  `durationMs`) as the preferred customer-time source. Compute customer wall
  clock from interval union for parallel turns, retain `durationMs` sum as
  active-work only, and cross-check with independent monotonic and screenshot
  suboperation timing without storing conversation content.
- Require explicit turn scope before accepting a thread timing snapshot, so
  historical turns from the same Codex conversation cannot inflate a task.
- Parameterize rollback snapshot copy concurrency and set the default to
  robocopy `/MT:32`; file inventory and source/target SHA-256 verification are
  unchanged.

### English

- Reset the private and public experience-system repositories to the current
  Global Experience Agent architecture as the new `1.0` baseline.
- Include the verified root Agent, concept and specialist Agent manifests,
  child-Agent contracts, LoopX control-plane integration, lifecycle gates,
  knowledge workflows, and validation tooling.
- Preserve the private/public release boundary: `private-v1.0` for the private
  repository and `v1.0` for the public repository.
- Fix Windows `core.autocrlf` line-ending conversion so structural optimization
  baseline hashes remain stable across Git checkout and runtime validation.
- Distill the `msitarzewski/agency-agents` specialist-design method into an
  owner-internal reference under `codex-experience-capture` (specialist
  contract anatomy, evidence discipline, minimal-change scope self-check) with
  a linked knowledge note and deterministic distillation test; upstream
  installers and bulk agent TOML installs are explicitly rejected.
- Add diversified historical timing analysis across all past Agent sessions
  (system total time, session wall clock, active span, controller operation,
  idle, validation writeback, task and host-worked layers) via
  `scripts/Invoke-HistoricalTimingAnalysis.ps1`, and persist the full GEA
  timing block into durable session state at every save point so every future
  task retains complete timing metrics.
- Add safe-by-default task-process release
  (`skills/codex-runtime-environments/scripts/Release-UsedTaskProcesses.ps1`)
  with a protected-process list and deterministic contract test.
- Record Codex actual runtime as a first-class timing metric: task wall clock
  is measured from the caller task-start anchor (save-point resume boundary)
  to the accepted save point, host-reported worked time is captured when the
  host exposes it, and `scripts/Invoke-HistoricalTimingAnalysis.ps1` reports a
  `codex_runtime` layer with measured-task count, totals, and an optimization
  target.
- Add complete hierarchical timing records (session -> step/operation ->
  functional unit/tool call, each with completion status and duration), a
  composite time metric (external Codex wall clock vs internal timers, capped
  index relative to the system median), and a script-control aggregation that
  feeds `skills/codex-runtime-environments/scripts/Invoke-ScriptResourceRelease.ps1`
  for releasing task-scoped processes and disposable tmp files (dry-run first;
  workspaces stay advisory).
- Enable automatic resource cleanup at task-end boundaries: `Invoke-CompleteGlobalExperienceIteration.ps1` and `Invoke-VerifiedPrivateCommit.ps1` now run `Invoke-ScriptResourceRelease.ps1 -Apply -SkipProcesses` (disposable tmp only, processes stay manual) and record the cleanup result in the iteration proof / commit plan.
- Add a full data-lifecycle policy and controller: `config/data-lifecycle-policy.json` defines an orderly local storage layout and retention (tmp hours, workspace advisory days, backup-snapshot and iteration-log keep-latest windows, protected durable roots); `skills/codex-runtime-environments/scripts/Invoke-DataLifecycleCleanup.ps1` prunes old tmp, old backup snapshots, and old logs at task-end and never auto-deletes sessions, memory, timing evidence, archives, reports, proofs, gates, envelopes, or release backups. Iteration and verified-Git-commit controllers call it automatically and record the result.

### Chinese / 中文

- 将私有与公共经验系统仓库重置为当前全局经验 Agent 架构的全新 `1.0` 基线。
- 纳入已验证的根 Agent、概念与专业 Agent 清单、子 Agent 契约、LoopX 控制平面、
  生命周期门禁、知识工作流和验证工具。
- 保留私有/公共发布边界：私有仓库使用 `private-v1.0`，公共仓库使用 `v1.0`。
- 同步 README、发布说明与可视化材料至 `1.0.0.0`，并将迭代状态与发布审计刷新为公共发布模式。
- 将 `msitarzewski/agency-agents` 的专业 Agent 设计方法蒸馏为
  `codex-experience-capture` 下的 owner-internal 参考（专业契约结构、证据纪律、
  最小变更范围自检），并配套知识笔记与确定性蒸馏测试；明确拒绝上游安装器与批量
  Agent TOML 安装。
- 新增覆盖全部历史 Agent 会话的多样化计时分析（系统全时间、会话墙钟、活跃跨度、
  控制器操作、空闲、验证写回、任务与宿主工作时长分层），
  并让每次保存点把完整 GEA 计时块持久化进会话状态，使未来每个任务都保留完整计时指标。
- 新增保守默认的任务进程释放脚本（进程名+范围令牌+最小年龄+保护名单，默认 dry-run）
  及其确定性契约测试。
- 将 Codex 实际运行时间作为一等计时指标记录：任务墙钟从调用方任务起始锚点
  （保存点续跑边界）测到接受的保存点，宿主上报工作时长在宿主暴露时记录；
  `scripts/Invoke-HistoricalTimingAnalysis.ps1` 输出 `codex_runtime` 分层
  （已测任务数、总量与优化目标）。
- 新增全层级计时记录（会话 -> 步骤/操作 -> 功能元/工具调用，均含完成状态与耗时）、
  综合时间指标（外部 Codex 墙钟 vs 内部计时器，相对系统中位数的封顶指数），
  以及脚本控制聚合，供
  `skills/codex-runtime-environments/scripts/Invoke-ScriptResourceRelease.ps1`
  释放任务进程与一次性临时文件（默认 dry-run；工作区仅建议不自动删除）。
- 在任务结束边界启用自动资源清理：`Invoke-CompleteGlobalExperienceIteration.ps1` 与
  `Invoke-VerifiedPrivateCommit.ps1` 现在自动运行
  `Invoke-ScriptResourceRelease.ps1 -Apply -SkipProcesses`（仅一次性 tmp，
  进程释放保持人工），并把清理结果记入迭代证明/提交计划。
- 新增完整数据生命周期策略与控制器：`config/data-lifecycle-policy.json` 定义有序的本地
  存储布局与保留规则（tmp 小时数、工作区建议天数、备份快照与迭代日志的保留窗口、
  受保护的持久根）；`skills/codex-runtime-environments/scripts/Invoke-DataLifecycleCleanup.ps1`
  在任务结束清理旧 tmp、旧备份快照与旧日志，绝不自动删除会话、记忆、计时证据、归档、
  报告、证明、门禁、信封或发布备份。迭代与已验证 Git 提交控制器自动调用并记录结果。

## 2.1.0.0 - 2026-07-23

### English

- Rebase the private release line so the current Agent architecture is published as the unified `2.1` baseline.
- Upgrade the Global Experience Agent with local book-shelf learning from `F:/codex/book`, storing only derived metadata and review lenses while source books remain private and ignored.
- Add Darwin/SkillOpt-style skill-evolution optimization with strict improvement scoring, safety checks, deterministic tests, and a Brian Arthur technology-evolution lens.
- Add `ReviewAgent` and the `agent-reviewed` typed exit for book-derived review checkpoints without direct structural mutation.
- Unify Codebase Memory MCP/UI on `127.0.0.1:9749`, enforce the canonical `F-codex` cache, and clean stale non-`F-codex` indexes.
- Regenerate Agent architecture diagrams and mappings for four interfaces, nine typed exits, 23 specialist Agents, five concept Agents, and 50 handoffs.

### Chinese / 中文

- 将私有发布线重新归一：以当前 Agent 架构内容作为统一的 `2.1` 基线发布。
- 为全局经验 Agent 增加 `F:/codex/book` 本地书架学习，只保存派生元数据和评审透镜，书籍原文继续保持私有并被忽略。
- 新增 Darwin/SkillOpt 风格的 skill 演化优化，包含严格提升评分、安全检查、确定性测试和布莱恩·阿瑟技术演化透镜。
- 新增 `ReviewAgent` 与 `agent-reviewed` 类型出口，用于承接书籍派生的评审检查点，且不直接修改结构。
- 统一 Codebase Memory MCP/UI 到 `127.0.0.1:9749`，强制使用 canonical `F-codex` 缓存并清理陈旧的非 `F-codex` 索引。
- 重新生成 Agent 架构图与映射，覆盖 4 类接口、9 个类型出口、23 个 specialist Agents、5 个 concept Agents 与 50 条 handoff。

## 2.15.1.0 - 2026-07-23

### English

- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.15.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.14.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## Unreleased

### English

- Add a Global Experience Agent skill-evolution optimization subskill adapted
  from `alchaincyf/darwin-skill` and `microsoft/SkillOpt`, including
  Darwin-style review loops, SkillOpt-style strict-improvement scoring, and a
  deterministic adoption gate.
- Extend skill-evolution optimization with a Brian Arthur technology-evolution
  lens so Agent improvements first map reusable components, captured effects,
  recursive assemblies, local domains, needs, and solution-created risks.
- Add a private book-shelf learning scanner for `F:/codex/book` so the
  experience Agent can learn from local books as derived metadata and
  multi-model lenses without committing source texts.
- Add a Global Experience Agent methodology-distillation subskill adapted from
  `kangarooking/cangjie-skill`, with source grounding, triple verification,
  RIA++ shaping, linking, and trigger pressure-test rules for experience-system
  skills.
- Add a minimal Agent architecture template and planner so the Global Experience Agent can design bounded child Agents for other tasks before optionally delegating through the root runtime.
- Add `codex-experience-capture/experience-agent-access`, an owner-internal skill and PowerShell adapter for convenient Codex access to the Global Experience Agent without creating a second controller or bypassing gates.

### Chinese / 中文

- 新增基于 `alchaincyf/darwin-skill` 与 `microsoft/SkillOpt` 适配的全局经验
  Agent skill 演化优化子 skill，包含 Darwin 式评审循环、SkillOpt 式严格提升
  评分和确定性采纳门控。
- 基于布莱恩·阿瑟的技术演化观点扩展 skill 演化优化：Agent 改进需要先映射
  可复用组件、被捕获的效应、递归装配、本地域、需求以及方案引入的新风险。
- 新增 `F:/codex/book` 私有书架学习扫描器，使经验 Agent 能以派生元数据和
  多模型透镜学习本地书籍，同时不把书籍原文纳入 Git 或发布物。
- 新增基于 `kangarooking/cangjie-skill` 提炼的全局经验 Agent 方法论蒸馏子
  skill，用源证据、三重验证、RIA++ 成形、链接和触发压力测试整理经验系统
  skill。
- 新增最小 Agent 架构模板与规划器，使全局经验 Agent 能先为其他任务设计有边界的子 Agent，并在需要时再通过根 runtime 委派。
- 新增 `codex-experience-capture/experience-agent-access`：用于 Codex 便捷接入全局经验 Agent 的 owner 内部 skill 与 PowerShell 适配器，不创建第二控制器，也不绕过门禁。

## 2.13.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Add parent-skill refinement packaging so broad owner skills can stay concise while detailed gates move into owner-internal subskills.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Install the academic figure optimizer as a data-faithful figure-rendering skill with publication-format checks.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。
- 安装并记录学术图形优化能力，保持数据、尺寸、格式与质量检查边界。

## 2.12.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.11.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.10.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.9.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.8.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.7.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.6.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Record verified automatic Release iteration updates for the scoped changed paths.
- Optimize global iteration file-organization by skipping tracked canonical files during the organization candidate pass and by avoiding empty-reference scans when there are no moves.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 优化全局迭代文件整理：候选整理阶段跳过已跟踪的 canonical 文件，并在无移动候选时跳过空引用扫描。

## 2.5.0.0 - 2026-07-23

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Record verified automatic Release iteration updates for the scoped changed paths.
- Repair the scoped GitHub helper so experience Agent release evidence can use `gh --json` field lists from PowerShell without malformed field binding.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 修复受控 GitHub 命令包装器，确保经验 Agent 的 release 证据查询在 PowerShell 中使用 `gh --json` 字段列表时不会被错误绑定。

## 2.4.7.1 - 2026-07-23

### English

- Record verified automatic Refinement iteration updates for the scoped changed paths.
- Complete the Git workflow entry-path synchronization by including the actual skill contract, version, and release note surfaces in the final scoped commit.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 补齐 Git workflow 入口路径同步，将实际技能契约、版本和发布说明纳入最终受控提交范围。

## 2.4.7.0 - 2026-07-23

### English

- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.4.6.0 - 2026-07-23

### English

- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.4.5.1 - 2026-07-23

### English

- Record verified automatic Refinement iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.4.5.0 - 2026-07-23

### English

- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.4.4.0 - 2026-07-23

### English

- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.4.3.0 - 2026-07-23

### English

- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.4.2.0 - 2026-07-23

### English

- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 2.4.1.0 - 2026-07-23

### English

- Adapt LesterYu0/feynman-build-workshop episode 03 into an owner-routed Agent document parse pipeline under `codex-office-cli`.
- Add a stdlib-first `Document`/`Chunk` parser surface with text/CSV/basic Office intake, PDF strategy preflight, typed robustness errors, and content/structure/performance/robustness validation.
- Expose the document parse pipeline in Global Experience Agent state, resources, owner connections, generated Agent manifests, knowledge, and validation.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 将 LesterYu0/feynman-build-workshop 第 03 集文档解析管线适配为 `codex-office-cli` owner 内部的 Agent 文档解析能力。
- 新增 stdlib-first 的 `Document`/`Chunk` 解析入口，覆盖文本、CSV、基础 Office、PDF 策略预检、类型化健壮性错误，以及内容/结构/性能/健壮性四象限验证。
- 将文档解析管线同步暴露到 Global Experience Agent 状态、资源、owner 连接、生成的 Agent manifest、知识与验证门禁。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.4.0.0 - 2026-07-22

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.3.1.0 - 2026-07-22

### English

- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.3.0.0 - 2026-07-22

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.2.0.0 - 2026-07-21

### English

- Add a paper-style white-background Global Experience Agent architecture PNG, driven by the same verified registry and owner mapping as the canonical diagram, with a deterministic fallback after the optional reference-guided generation channel failed.
- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 新增论文式白底全局经验 Agent 架构 PNG，与权威架构图共享经过验证的 Agent 注册表和 Owner 映射；可选参考图生成通道失败后使用确定性渲染回退，避免名称与连接失真。
- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。

## 2.1.0.1 - 2026-07-21

### English

- Repair the private release resume path so remote reference probes use the scoped GitHub network helper, then preserve the `2.1` private synchronization line.

### Chinese / 中文

- 修复私有发布恢复路径，使远端引用探测统一走受控 GitHub 网络 helper，并保持 `2.1` 私有同步版本线。

## Legacy private baseline 2.1.0.0 - 2026-07-21

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.0.1.0 - 2026-07-21

### English

- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 2.0.0.0 - 2026-07-21

### English

- Publish the verified autonomous capability selection and timing optimization iteration to the public repository (2026-08-09).
- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Record verified automatic Release iteration updates for the scoped changed paths.
- Repair the public release safety path by allowing `.env.example` templates, sanitizing local home paths and private repository links before public publication, and adding a regression test for the snapshot rules.

### Chinese / 中文

- 公开发布已验证的自主能力选择与计时优化迭代（2026-08-09）。
- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 修复公开发布安全路径：允许 `.env.example` 模板，在公开发布前脱敏本机用户目录与私有仓库链接，并加入快照规则回归测试。

## Unreleased

### English

- Tighten Agent-like skill economy: parent skills stay as specialist Agent entry surfaces, owner-internal subskills carry branch procedures, and Concept Agents compose existing owners without expanding authority.
- Shorten model-visible skill descriptions and validate top-level, owner-internal, and imported-wrapper trigger surfaces separately.
- Apply the skill economy rule to Codex Home imported compatibility wrappers: generated wrapper descriptions are now short owner-routed pointers, and validation prevents them from becoming top-level discovery entries.
- Fix private release evidence lifecycle writeback so `last_commit_version` is synchronized with the verified release version.
- Streamline the model-visible global owner skill surface: keep 23 active owner boundaries, shorten top-level trigger descriptions, add a 360-character economy guard, and repair the owner self-iteration review default root resolution.
- Harden Global Experience Agent invocation by disabling positional parameter binding on both entry scripts, documenting named array transport, and adding a registry regression guard so cross-process array expansion cannot create a wrong owner route or state root.
- Rebuild the global experience system as one caller/model-neutral durable root Agent with five concept Agents, all 23 owners as specialist Agents, cross-caller Continue/Resume, and executable delegated/completed/joined/cancelled child-Agent lifecycle.
- Reconnect iteration, self-evolution, Git/release, experience, knowledge, error feedback, runtime, credentials, and delivery modules as registry-selected Agent capabilities while preserving every existing owner and authority gate.
- Regenerate the mapping-driven architecture PNG and extend topology, harness, registry, portability, subagent-lifecycle, and diagram tests to prove the current Agent architecture.
- Convert the global experience system from an agent-shaped verifier into an executable local agent: durable Run/Resume/Abort sessions, immutable turn snapshots, queue and pending-write semantics, registered operation dispatch, conservative recovery, and save-point settlement now have behavioral tests.
- Align future global experience-system entry and exit with the global experience agent contract, including harness transfer, save-point closeout, human-review decisions, and repeatable eval surfaces.
- Expand the global experience agent contract to cover Pi-aligned runtime config, turn snapshots, queues, pending writes, tool/model registries, hooks, observability, durable recovery, session schema, abort, and compaction/branching semantics.
- Add the global experience agent architecture contract matrix, deterministic PNG diagram generator, diagram QA test, bilingual architecture guide, and provenance record.
- Add a Pi-style executable global experience agent surface: `config/agent-system.json`, harness-state projection, topology validation, and `Invoke-GlobalExperienceAgent.ps1` now make the agent loop, resource selection, tool gates, observation, and save point verifiable.
- Repair the private auto-Git guide's Chinese text so the automatic local-commit boundary is readable and aligned with the current gate.
- Fix the verified private commit eligibility check so an already-current `docs/ITERATION-STATUS.md` satisfies implementation metadata without forcing a no-diff file into the selected staged path set.
- Fix the verified private commit JSON contract by suppressing raw `git commit` and push command output before returning the controller result to parent auto-commit workflows.
- Suppress successful publication-metadata output inside the verified private commit controller so parent auto-commit workflows receive only the final JSON result.
- Allow publication metadata validation to reuse an existing matching current-version presentation audit when the audit content has no new diff.
- Refresh the committed Codebase Memory graph artifact after the verified auto-Git iteration so the shared `F-codex` index matches the final source state.
- Add `codex-image-workflow/solution-visualization`: a Chinese problem-solving visual mode with an executable format selector, reusable prompt template, and validation contract for relationship, procedure, geometry, and quantitative explanations.

### Chinese / 中文

- 按 Agent 类似原则收紧 skill 经济性：母 skill 保持 specialist Agent 入口，owner 内部子 skill 承载分支流程，Concept Agent 只组合现有 owner 不扩权。
- 精简模型可见 skill 描述，并分别验证顶层、owner 内部与 imported wrapper 的触发表面。
- 将 skill economy 规则扩展到 Codex Home 导入兼容 wrapper：生成描述改为短 owner-routed 指针，并由验证阻止其变成顶层发现入口。
- 修复私有 release evidence 的生命周期写回，使 `last_commit_version` 与已验证发布版本同步。
- 精简模型可见的全局 owner skill 表面：保留 23 个 active owner 边界，压缩顶层触发描述，新增 360 字符经济性门禁，并修复 owner 自迭代审计的默认根目录解析。
- 加固全局经验 Agent 调用：两个入口脚本均禁用位置参数绑定，文档明确数组的命名传递方式，并加入注册表回归门禁，防止跨进程数组展开生成错误 Owner 路由或状态根目录。
- 将全局经验系统重构为一个不绑定调用者或模型的持久根 Agent：包含五个概念 Agent、全部 23 个专业 Agent、跨调用者 Continue/Resume，以及 delegated/completed/joined/cancelled 的可执行子 Agent 生命周期。
- 将迭代、自我进化、Git/发布、经验、知识、错误反馈、运行环境、凭据和交付模块重新连接为由 Agent 注册表选择的能力，同时保留全部 Owner 与授权门禁。
- 重新生成由映射驱动的架构 PNG，并扩展拓扑、Harness、注册表、可移植性、子 Agent 生命周期和架构图测试，证明当前 Agent 架构。
- 将全局经验系统从“agent 形态验证器”升级为可执行本地 agent：新增持久 Run/Resume/Abort 会话、不可变回合快照、队列与 pending-write 语义、注册操作调度、保守恢复和保存点收敛，并加入行为回归测试。
- 将以后全局经验系统工作的入口和出口对齐到全局经验 agent 合同，覆盖 harness 转移、保存点收束、人审决策和可重复 eval 面。
- 扩展全局经验 agent 合同，覆盖与 Pi 对齐的运行时配置、turn snapshot、队列、pending writes、工具/模型注册表、hook、观测、持久恢复、会话 schema、abort 以及压缩/分支语义。
- 新增全局经验 agent 架构约束矩阵、确定性 PNG 架构图生成脚本、图像 QA 测试、双语架构说明和 provenance 记录。
- 新增 Pi 风格的可执行全局经验 agent 表面：`config/agent-system.json`、harness 状态投影、拓扑验证与 `Invoke-GlobalExperienceAgent.ps1` 让 agent 循环、资源选择、工具门禁、观察和保存点可验证。
- 修复私有自动 Git 指南的中文文本，使自动本地提交边界可读并与当前门禁一致。
- 修复已验证私有提交的资格判断：当 `docs/ITERATION-STATUS.md` 已经是最新且没有 diff 时，也能满足实现类元数据门禁，不再强制把无差异文件塞进 staged 路径集。
- 修复已验证私有提交的 JSON 契约：返回父级自动提交流程前屏蔽原始 `git commit` 与 push 命令输出。
- 在已验证私有提交控制器内屏蔽成功的发布元数据输出，确保父级自动提交流程只收到最终 JSON 结果。
- 允许发布元数据校验复用当前版本中已经匹配的 presentation audit，避免 audit 内容无新 diff 时阻塞自动提交。
- 在已验证自动 Git 迭代后刷新并提交 Codebase Memory 图谱 artifact，使共享的 `F-codex` 索引匹配最终源码状态。
- 在 `codex-image-workflow` 下增加 `solution-visualization`：为关系、流程、几何和数量题提供中文解题图模式、可执行格式选择器、复用提示词模板和语义核验契约。

## 1.1.0.0 - 2026-07-19

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Reset current private release metadata and associated user-facing files to `1.1.0.0 / v1.1`.
- Record the verified global-iteration speed work in the private release summary: protected ignored roots are excluded at the Git pathspec layer before cleanup and rollback candidate collection, candidate report processing prefilters for `status: candidate`, and the full replacement proof remains safety-gated.
- Allow `resource-economy` to autonomously use `caveman-lite` for low-risk routine chat progress and repetitive global-experience-system work while keeping full clarity for safety, reports, release notes, error feedback, and ordered instructions.
- Allow the global experience system to autonomously route material unresolved workflow, skill, learning, experience, or architecture choices through `brainstorming-lite` without turning bounded reversible work into mandatory interviews.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。
- 将当前 Private 发布元数据和关联用户可见文件重置并同步为 `1.1.0.0 / v1.1`。
- 将已验证的全局迭代提速工作纳入 Private 发布摘要：cleanup 与 rollback 候选收集前先在 Git pathspec 层排除受保护 ignored 根，候选报告处理先按 `status: candidate` 预过滤，并继续保留完整替换 proof 的安全门禁。
- 允许 `resource-economy` 在低风险例行进度与重复性全局经验系统工作中自主使用 `caveman-lite` 压缩聊天表达，同时对安全、报告、release notes、错误反馈和有序操作说明保留完整清晰表达。
- 允许全局经验系统在工作流、skill、学习、经验或架构变更存在关键未决选择时自主路由到 `brainstorming-lite`，但不把有界可逆工作变成强制访谈。

## 1.12.6.2 - 2026-07-19

### English

- Record verified automatic Refinement iteration updates for the scoped changed paths.
- Filter protected ignored roots at the Git pathspec layer before rollback snapshot and cleanup candidate collection, while retaining existing protected-path checks.
- Verify the speed iteration with a complete replacement pass; isolated replacement time measured 76.296s versus the previous 84.469s proof.
- Speed up candidate-report and authorized-candidate processing by prefiltering error-feedback JSON for `status: candidate` before full JSON parsing.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 在 rollback snapshot 与 cleanup 候选收集前，通过 Git pathspec 提前排除受保护 ignored 根，同时保留既有 protected-path 检查。
- 通过完整替换迭代验证本轮提速；isolated replacement 实测 76.296 秒，上一轮 proof 为 84.469 秒。
- 在完整 JSON 解析前先以 `status: candidate` 预过滤错误反馈报告，加速候选报告和授权候选处理。

## 1.12.6.1 - 2026-07-19

### English

- Record verified automatic Refinement iteration updates for the scoped changed paths.
- Speed up pre-iteration rollback snapshot hashing with a .NET streaming SHA-256 helper and list-backed manifest accumulation while preserving source and snapshot hash verification.
- Shorten rollback snapshot directory names to preserve Windows path budget for deep tracked files during off-root backup verification.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 将 pre-iteration rollback snapshot 的哈希计算改为 .NET 流式 SHA-256，并使用 List 累积 manifest，在保留源文件与快照文件双重哈希验证的同时减少 PowerShell 开销。
- 缩短 rollback snapshot 目录名前缀，为深层 tracked 文件保留 Windows 路径长度预算，避免离根备份验证时因路径过长漏检。

## 1.12.6.0 - 2026-07-19

### English

- Record verified automatic Feature iteration updates for the scoped changed paths.
- Preserve the repository checkout conversion policy during shared sandbox clone so the faster changed-path overlay does not leave line-ending-only dirty status after active replacement.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 共享沙箱克隆保留仓库检出换行策略，避免 changed-path overlay 提速后在主工作区留下仅换行状态导致的脏状态噪声。

## 1.12.5.0 - 2026-07-19

### English

- Record verified automatic Feature iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.12.4.0 - 2026-07-19

### English

- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。

## 1.12.3.0 - 2026-07-19

### English

- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。

## 1.12.2.0 - 2026-07-19

### English

- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。

## 1.12.1.0 - 2026-07-19

### English

- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。

## 1.12.0.0 - 2026-07-19

### English

- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.11.0.0 - 2026-07-18

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Add parent-skill refinement packaging so broad owner skills can stay concise while detailed gates move into owner-internal subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 1.10.0.0 - 2026-07-18

### English

- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Install the core `JuliusBrussee/caveman` skill locally and integrate its verified brevity principle as an opt-in presentation policy under resource economy.
- Preserve normal clear prose for safety, irreversible actions, ambiguous procedures, and formal reader-facing documents; do not install upstream hooks, MCP middleware, or multi-agent helpers.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。
- 本机安装 `JuliusBrussee/caveman` 核心 skill，并将其经验证的简洁表达原则纳入资源经济模块的显式选择策略。
- 在安全、不可逆操作、存在歧义的步骤和正式面向读者的文档中保持清晰表达；不安装上游 hooks、MCP 中间件或多代理辅助程序。

## 1.9.0.0 - 2026-07-18

### English

- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.8.0.0 - 2026-07-18

### English

- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.7.0.0 - 2026-07-18

### English

- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.6.0.0 - 2026-07-18

### English

- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.5.0.0 - 2026-07-18

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.4.2.2 - 2026-07-18

### English

- Record verified automatic Refinement iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.4.2.1 - 2026-07-18

### English

- Record verified automatic Refinement iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.4.2.0 - 2026-07-18

### English

- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## Unreleased / 未发布

### English

- Speed up repository validation by batching skill frontmatter checks into one Python process while preserving the system quick-validator rules and per-skill output.
- Speed up repository placeholder/secret scanning by using Git tracked plus non-ignored untracked path authority and a protected-root-pruned filesystem fallback, avoiding traversal of local `.codex` and runtime state.
- Speed up isolated global iteration sandbox creation by replacing full-tree active overlay with a protected changed-path overlay on top of the shared Git clone.
- Add a publication envelope for verified private commits: publication gates now bind the staged Git surface, privacy boundary, version, release note, presentation audit, and current complete-iteration proof, so retries can reuse an identical complete proof instead of rerunning replacement.
- Optimize complete global iteration safety paths by using Git-backed untracked/ignored cleanup discovery, candidate-parent active cleanup, and a privacy-filtered robocopy rollback snapshot with manifest hash verification.
- Add internal step timing telemetry to complete replacement iterations and make the non-staged publication gate count untracked paths, so optimization can target measured bottlenecks without hiding local files from safety checks.
- Add a candidate-only global iteration fast path for authorized local candidate-record processing: it records timing telemetry and validates candidate handling/global interfaces without replacing the active tree, while Git publication gates still reject candidate-only proof.
- Add a scoped GitHub/OpenAI network-proxy workflow for Windows: child-process Git/GitHub proxying can use YouTu on `127.0.0.1:7892` while system proxy and TUN stay off to protect games and other high-volume apps from proxy traffic.
- Add a verified global-iteration `-AutoCommit` gate: it creates a local commit only after an explicit staged scope, complete iteration proof, metadata validation, and a no-out-of-scope-change check; automatic push, tag, release, and background scheduling remain blocked.
- Add an automatic advisory candidate report after every completed global experience iteration. It aggregates candidate evidence and authorization boundaries for user review without auto-promoting, installing, updating, configuring, publishing, or deleting anything. The Markdown report is Chinese-primary and appends stable English model-reading fields while preserving source wording for auditability.
- Promote `content-production` to a formal owner-internal capability under `codex-task-execution`, with source-aware briefs, claim constraints, traceable handoffs, and separate publication authority; efficacy remains measured on real content tasks.
- Add a source-aware `content-production` subskill under `codex-task-execution`: articles, social series, newsletters, explainers, cover/infographic/comic briefs, and slide narratives now use a brief, evidence constraints, outline, draft, handoff, and review package; publication remains separately authorized.
- Route reader-facing visuals through the delivery-led format gate and Office deliverables through their existing owners; correct stale SVG/Mermaid fallback wording in file organization and workflow design, with structured error-feedback closure.
- Add a visual-format selection gate to `codex-image-workflow`: Mermaid/SVG are conditional text or editable-vector choices, while ordinary generated, screenshot, cover, and raster deliveries select PNG or JPG from transparency, fidelity, compatibility, and size needs; every final asset receives final-size render QA.
- Make self-evolution outcome-directed: material iterations must translate the user/local-experience/model terminal goal into testable capability, collaboration, economy, safety, and evolution checks, with baseline evidence and no-regression proof. Candidates without a demonstrated net contribution stop at evidence review.
- Deprecate `codex-cost-optimization` as a standalone owner. New resource decisions route through `codex-self-evolution` → `resource-economy`; the old skill remains a one-release compatibility entry while active owner count becomes 25.
- Refine the authorized top-level `codex-project-optimization` owner into a project-lifecycle initializer and reconciler, with explicit handoffs that prevent overlap with global routing, execution, workflow design, and experience promotion.
- Add a per-iteration authorization gate for top-level owner optimization. Owner additions, merges, splits, material revisions, deprecations, and deletions now require explicit current user authority, a boundary decision record, rollback or migration conditions, and validation.
- Clarify the global-iteration runtime budget: one resumable controller owns long isolated transactions; a stopped caller requires lifecycle/proof inspection rather than a duplicate run.
- Add a collaborative operating model under `codex-self-evolution`: user authority, local experience, and model work now route through a small task contract with role boundaries, resource-aware escalation, isolated writes, and verification handoffs. It does not auto-spawn agents or external services.
- Refine the MCP startup preflight: when the tool surface is deferred or namespaced, check the task's callable capability registry before treating `codebase-memory-mcp` as unavailable.
- Require explicit user authorization before a newly detected external MCP, skill, package, or project release is downloaded, upgraded, reconfigured, or substantively re-learned.

### Chinese / 中文

- 将 skill frontmatter 校验合并到单个 Python 进程中，在保留系统 quick-validator 规则和逐 skill 输出的同时加快仓库验证。
- 仓库 placeholder/secret 扫描改用 Git tracked 加非 ignored untracked 路径权威，并保留剪枝版文件系统 fallback，避免遍历本地 `.codex` 和 runtime 状态。
- isolated 全局迭代的 sandbox 创建改为 shared Git clone 之上的受保护 changed-path overlay，不再把 active tree 整体复制到 sandbox。
- 为已验证私有提交新增 publication envelope：发布门禁绑定 staged Git 发布面、隐私边界、版本、release note、presentation audit 和当前完整迭代证明；指纹一致的重试可复用完整 proof，不再重复替换。
- 优化完整全局迭代的安全路径：cleanup 改用 Git 未跟踪/忽略候选发现和候选父目录清理，rollback snapshot 改用隐私过滤后的 robocopy 复制并继续按 manifest 哈希验证。
- 为完整替换迭代新增内部阶段耗时记录，并让非 staged 发布门禁计入未跟踪路径；后续优化可以针对实测瓶颈，同时避免本地文件被空 diff 掩盖。
- 新增候选记录专用的全局迭代快路径：在已授权且仓库工作树无改动时，只处理本地候选、记录阶段耗时并验证候选处理/全局接口，不替换 active tree；Git 发布门禁仍拒绝 candidate-only 证明。
- 为 Windows 上的 GitHub/OpenAI 网络访问新增受限代理工作流：Git/GitHub 子进程可按需使用 `127.0.0.1:7892` 的 YouTu 本地代理，同时保持系统代理与 TUN 关闭，避免游戏和其它大流量应用消耗代理流量。
- 增加已验证的全局迭代 `-AutoCommit` 门禁：仅在暂存范围明确、完整迭代证明、元数据校验和无范围外改动均通过后创建本地提交；自动推送、标签、发布和后台调度仍被禁止。
- 每次完成的全局经验迭代后自动生成候选汇总报告：中文主报告用于用户审阅与授权决策，末尾附字段稳定的英文经验系统附录；保留候选来源原文以便审计，不会自动晋升、安装、更新、配置、发布或删除任何内容。
- 将 `content-production` 晋升为 `codex-task-execution` 下的正式内部能力：使用来源感知简要包、主张约束、可追溯交接和独立发布授权；实际内容任务继续度量其效果。
- 在 `codex-task-execution` 下新增来源感知的 `content-production` 内部子流程：文章、社媒系列、简报、科普说明、封面/信息图/漫画简报和幻灯叙事均使用简要包、证据约束、提纲、草稿、交接与复核记录；发布仍须单独授权。
- 面向读者的视觉经由交付导向格式门，Office 交付继续交给既有 owner；同时修复文件整理与工作流设计中残留的 SVG/Mermaid 兜底表述，并闭合结构化错误反馈。
- 为 `codex-image-workflow` 增加视觉格式选择门：Mermaid/SVG 仅在文本化或可编辑矢量结构确有优势时使用；普通生成图、截图、封面和栅格交付按透明度、保真度、兼容性和文件大小选择 PNG/JPG，并在最终展示尺寸完成渲染 QA。
- 将自我迭代改为终极目标导向：物料性迭代必须把用户/本地经验/模型协作的终极目标转化为能力、协作、资源、安全和演进的可检验要求，并保留基线证据和无回归证明；无法显示净贡献的候选止步于证据审查。
- 弃用独立的 `codex-cost-optimization` owner：新的资源决策改由 `codex-self-evolution` → `resource-economy` 负责；旧 skill 保留一版兼容入口，活跃 owner 数降为 25。
- 精炼已获授权的顶层 `codex-project-optimization` owner：它现在明确负责项目生命周期初始化和协调，并通过交接避免与全局路由、执行、工作流设计和经验晋升重叠。
- 为顶层 owner 优化增加按迭代授权门：新增、合并、拆分、实质修改、弃用和删除均需当前用户明确授权、边界决策记录、回滚或迁移条件与验证。
- 明确全局迭代的运行预算：长时间隔离事务由单一可恢复控制器负责；调用方停止等待后必须先检查生命周期和证明，不能重复启动。
- 在 `codex-self-evolution` 下新增协作运行模型：用户授权、本地经验与模型工作通过小型任务契约进行路由，明确角色边界、资源升级、隔离写入和验证交接；它不会自动启动代理或外部服务。
- 精炼 MCP 启动预检：当工具以延迟或命名空间形式暴露时，先检查任务的可调用能力注册表，再判定 `codebase-memory-mcp` 不可用。
- 对已发现更新的外部 MCP、skill、软件包或项目，在下载、升级、重新配置或实质性重新学习前必须获得用户明确授权。

## 1.4.1.0 - 2026-07-18

### English

- Add parent-skill refinement packaging so broad owner skills can stay concise while detailed gates move into owner-internal subskills.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。

## 1.4.0.0 - 2026-07-18

### English

- Publish the verified experience-system release metadata, private tag, and release notes for the current version.
- Learn from `Yeachan-Heo/oh-my-codex` and `IamHBW/omx-lite`, comparing full runtime takeover against lite methodology packaging before any external skill installation.
- Refine external package gates with manifest, dry-run/check, backup, size-budget, conflict-marker, explicit-invocation, rollback, and real smoke-test criteria.
- Install the lightweight external-methodology subset as owner-internal subskills: `deep-interview-lite`, `consensus-plan-lite`, and `persistent-completion-lite`.
- Add parent-skill refinement packaging so broad owner skills can stay concise while detailed gates move into owner-internal subskills.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步发布当前版本的经验系统发布元数据、私有标签与发布说明。
- 学习 `Yeachan-Heo/oh-my-codex` 与 `IamHBW/omx-lite`，在安装任何外部 skill 前先比较“完整运行时接管”与“轻量方法包”的差异。
- 精炼外部包门禁：manifest、dry-run/check、备份、尺寸预算、冲突标记、显式调用、回滚和真实 smoke test 都进入兼容性判断。
- 将轻量外部方法子集安装为 owner 内部 subskill：`deep-interview-lite`、`consensus-plan-lite` 与 `persistent-completion-lite`。
- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。

## 1.3.1.0 - 2026-07-18

### English

- Record verified automatic Feature iteration updates for the scoped changed paths.
- Define the global experience system as a coordinated loop across self-evolution, experience capture, error feedback, knowledge, and architecture iteration, packaged as an owner-internal experience-capture mode rather than a new top-level skill.
- Learn from `mattpocock/skills` and refine `codex-skill-packaging` with invocation-load, information-hierarchy, completion-criterion, and pruning rules without importing the upstream skill set.
- Clarify external skill learning: installation is allowed when necessary and valuable, but must be adapted through the experience system's compatibility, privacy, profile, and validation gates instead of raw copying.
- Relearn `mattpocock/skills` together with `DeusData/codebase-memory-mcp`: external skill repositories are now treated as graph-indexed source evidence when MCP is available, and Codebase Memory guidance records allowed-root, graph artifact, auto-index, and diagnostics boundaries.
- Repair experience-system private sync by moving release path-set resolution into a tested helper; the gate now recomputes actual changed/untracked paths after generated release artifacts and blocks any unselected dirty path.
- Refine `codex-office-cli` with the verified OfficeCLI MCP delivery gate: load the per-format OfficeCLI skill when MCP is exposed, use installed `help` as schema authority, and verify save/issues/validate before handoff.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 将“全局经验系统”定义为 self-evolution、experience capture、error feedback、knowledge 与 architecture iteration 的协同闭环，并封装为 experience-capture 内部模式，而不是新增顶层 skill。
- 学习 `mattpocock/skills`，将调用负载、信息层级、完成标准和剪枝规则吸收到 `codex-skill-packaging`，但不导入上游整套 skill。
- 澄清外部 skill 学习规则：必要且有价值时可以安装，但必须经过经验系统的兼容性、隐私、profile 与验证门禁适配，不能原样照抄。
- 重新联动学习 `mattpocock/skills` 与 `DeusData/codebase-memory-mcp`：当 MCP 可用时，外部 skill 仓库按图谱索引的源码证据处理，并在 Codebase Memory 指南中记录 allowed-root、图谱 artifact、auto-index 与 diagnostics 边界。
- 修复经验系统私有同步：将 release 路径集解析拆为带测试的 helper，生成 release artifact 后重新计算实际 changed/untracked 路径，并阻断任何未纳入 scope 的脏文件。
- 精炼 `codex-office-cli`：在 MCP 暴露时先读取 OfficeCLI 自带格式指南，以已安装 `help` 为 schema 权威，并在交付前验证 save/issues/validate 门禁。

## 1.3.0.0 - 2026-07-18

### English

- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.2.2.0 - 2026-07-18

### English

- Record verified automatic Feature iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.2.1.0 - 2026-07-18

### English

- Add an owner-internal MCP startup preflight under `codex-self-evolution`.
- Require source-repository project entry to proactively run fast `index_repository` when `codebase-memory-mcp` tools are exposed.
- Update global AGENTS guidance, README files, MCP graph evidence workflow, Codebase Memory MCP knowledge, and the experience ledger with the startup preflight rule and fallback boundary.

### Chinese / 中文

- 在 `codex-self-evolution` 下新增 owner 内部 MCP 启动预热子 skill。
- 要求源码仓库项目入口在 `codebase-memory-mcp` 工具已暴露时主动运行 fast `index_repository`。
- 同步更新全局 AGENTS、双语 README、MCP 图谱取证工作流、Codebase Memory MCP 知识和经验账本，记录启动预热规则与不可用时的回退边界。

## 1.2.0.0 - 2026-07-18

### English

- Publish the verified Codebase Graph Evidence workflow and `codex-information-gathering` subskill through the private experience-system release channel.
- Fix private release sync so release-scoped context paths can remain broad while the commit step receives only actually changed or untracked files.
- Fix the global incoming error-feedback gate to evaluate the latest append-only status per report instead of blocking on stale earlier entries.
- Repair lifecycle helpers so normal no-op paths return to their parent controller, and preserve the GitHub `origin` identity in isolated release validation.

### Chinese / 中文

- 通过 private 经验系统发布通道同步已验证的 Codebase Graph Evidence 工作流与 `codex-information-gathering` 子 skill。
- 修复 private release 同步：发布范围路径可以保持完整，提交步骤只接收实际变化或未跟踪文件。
- 修复全局 incoming error-feedback 门禁：按每个报告的最新 append-only 状态判断，避免被旧状态误阻塞。
- 修复生命周期辅助脚本的正常空操作返回逻辑，并在隔离发布校验中保留 GitHub `origin` 身份。

## 1.1.2.0 - 2026-07-18

### English

- Validate live `codebase-memory-mcp` MCP tools inside Codex, including indexing, schema, architecture, graph search, code search, trace, snippet, and Cypher query paths.
- Add an owner-internal `codex-information-gathering` subskill for codebase graph evidence.
- Add a Codebase Graph Evidence workflow and update Codebase Memory MCP knowledge with observed strengths and limits.
- Record that graph evidence routes repository investigation but final behavior or absence claims still require source-file verification.
### Chinese / 中文

- 在 Codex 内验证 `codebase-memory-mcp` MCP 工具，包括索引、schema、架构概览、图谱搜索、代码搜索、调用追踪、片段读取和 Cypher 查询路径。
- 为 `codex-information-gathering` 新增代码图谱取证 owner 内部子 skill。
- 新增 Codebase Graph Evidence 工作流，并更新 Codebase Memory MCP 知识笔记中的工具优势与限制。
- 记录图谱证据用于路由仓库调查，最终行为或缺失结论仍必须核验源文件。

## 1.1.1.0 - 2026-07-18

### English

- Install `codebase-memory-mcp` as a local MCP-backed codebase memory engine for graph-first repository orientation.
- Add `codex-information-gathering` guidance to index repositories, query graph evidence, and verify cited source files before behavior claims.
- Record a verified Codebase Memory MCP knowledge note and local installation evidence, including checksum, cache, and privacy boundaries.
- Verify the architecture repository index in fast mode with 1145 nodes and 1156 edges at the current private-release head.

### Chinese / 中文

- 安装 `codebase-memory-mcp` 作为本地 MCP 代码库记忆引擎，用于图谱优先的仓库理解。
- 为 `codex-information-gathering` 增加先索引、再查询图谱证据、最后核验源文件的取证规则。
- 记录已验证的 Codebase Memory MCP 知识笔记和本机安装证据，包括校验和、缓存与隐私边界。
- 使用 fast 模式验证规范架构仓库索引，在当前私有发布 head 上得到 1145 个节点和 1156 条边。

## 1.1.0.0 - 2026-07-18

### English

- Record verified automatic Release iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.0.5.1 - 2026-07-18

### English

- Record verified automatic Refinement iteration updates for the scoped changed paths.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。

## 1.0.5.0 - 2026-07-18

### English

- Add parent-skill refinement packaging so broad owner skills can stay concise while detailed gates move into owner-internal subskills.
- Refine the self-evolution controller into a routing parent with internal global-iteration and publication-gate subskills.
- Package experience capture, knowledge, and error-feedback modes as owner-internal subskills while preserving their parent discovery surfaces.
- Install the academic figure optimizer as a data-faithful figure-rendering skill with publication-format checks.
- Add continuous diagnosis support for safe fail-repair-retest global iteration workflows.
- Regenerate linked knowledge, learning outputs, and mind-map artifacts for the verified architecture changes.

### Chinese / 中文

- 同步记录本次已验证的经验系统迭代，确保更新日志与版本化行为一致。
- 新增母 skill 提炼与内部子 skill 门禁拆分规则，减少顶层入口膨胀。
- 将经验、知识与错误反馈的长流程下沉为 owner 内部子 skill，并保留父入口发现边界。
- 安装并记录学术图形优化能力，保持数据、尺寸、格式与质量检查边界。

## 1.0.4.0 - 2026-07-16

### English

- Add a named continuous-diagnosis mode for file-organization and complete-global-iteration failures.
- Record every owned probe failure, invoke an explicit safe repair action, and restart the complete selected probe until it passes.
- Keep unlimited safe repair attempts distinct from safety bypass: rollback failure, repair-action failure, and new-authority boundaries remain blockers.
- Add owner-routing and fail-repair-retest regression coverage, lifecycle rules, bilingual README/release documentation, linked knowledge and experience, and an updated deterministic workflow diagram.
- Add a UTF-8 file-input path and regression test so multilingual user error wording survives shell argument encoding boundaries.

### 中文对照

- 为文件整理与完整全局迭代失败新增明确的“持续诊断模式”。
- 记录每次探针失败及其责任模块，调用显式的安全修复动作，并从头重跑所选完整探针直至通过。
- 将“不限制安全修复次数”与“绕过安全边界”严格区分：回退失败、修复动作失败以及需要新增授权的操作仍然属于阻断项。
- 新增责任路由与“失败—修复—复测”回归测试，同步生命周期规则、中英文 README/发布说明、关联知识与经验，并更新确定性工作流图。
- 新增 UTF-8 文件输入通道与回归测试，避免多语言错误原话在 shell 参数编码边界被损坏。

## 1.0.3.0 - 2026-07-16

### English

- Add an exact off-root pre-iteration rollback snapshot for all replaceable tracked and untracked files, with directory inventory and SHA-256 verification.
- On post-replacement failure, restore modified/deleted files, remove iteration-added non-protected files, refresh global interfaces, record the failure, and require owner repair plus a complete rerun.
- Treat rollback failure as a critical blocker; pre-replacement failures leave the active system unchanged and clear transient pending state while retaining the failure record.
- Add fixture and real fault-injection verification, rollback-aware Git gates, bilingual documentation, workflow knowledge/experience, and an updated deterministic architecture diagram.

### 中文对照

- 为所有可能被替换的受跟踪和未跟踪文件加入根目录外精确迭代前快照，并保存目录清单与 SHA-256 校验。
- 替换后失败时，恢复被修改或删除的文件、移除迭代新增的非受保护文件、刷新全局接口、记录失败，并要求修复责任模块后完整重跑。
- 回退失败属于严重阻断；替换前失败时当前系统保持不变，清除临时等待状态但保留失败记录。
- 加入夹具与真实故障注入验证、支持回退证明的 Git 门禁、中英说明、工作流知识/经验和更新后的确定性架构图。

## 1.0.2.0 - 2026-07-16

### English

- Add evidence-based cleanup to isolated global iteration: only originally untracked allowlisted temporary/cache artifacts and truly empty non-protected directories are eligible.
- Copy every file candidate to an off-root quarantine and verify SHA-256 before deletion; recompute and quarantine active candidates after replacement and again after validation instead of propagating stale sandbox hashes.
- After replacement, validate the active repository twice, refresh and validate the real global skill interfaces, then write aggregate cleanup/replacement evidence and lifecycle state.
- Extend the pre-Git proof gate, tests, bilingual documentation, deterministic architecture diagram, knowledge, experience, and workflow contracts for the new completion boundary.

### 中文对照

- 为隔离全局迭代加入基于证据的清理：只有原始未跟踪且位于明确临时/缓存白名单中的文件，以及真正为空的非受保护目录才可进入清理。
- 每个候选文件删除前都复制到根目录外隔离区并校验 SHA-256；替换后及验证后都会重新计算并隔离当前候选，不传播沙箱中的陈旧哈希。
- 替换后连续验证当前仓库两次，刷新并验证真实全局 Skill 接口，最后写回清理/替换聚合证据和生命周期状态。
- 扩展 Git 前证明门禁、测试、中英说明、确定性架构图、知识、经验与工作流契约，使其覆盖新的完成边界。

## 1.0.1.3 - 2026-07-16

### English

- Make global self-iteration transactional: isolated copy, recoverable off-root backup, full eligible-file organization, verified reference repair, canonical Git-layout restoration, full validation, and replace only after success.
- Repair the discovered scaling and recovery failures, including large archive timeout, quadratic reference scans, path normalization, line-ending drift, stale-reference checks, moved restore tools, and incomplete untracked restoration.
- Make validation select the first PyYAML-capable runtime from explicit configuration, the repository foundation environment, or portable system Python; remove the machine-specific runtime fallback from isolated iteration.
- Make the complete pre-Git iteration own the isolated replacement workflow; the later integration gate now verifies the replacement proof without reorganizing the active repository.
- Synchronize the bilingual README, file-organization contract, workflow knowledge and experience, architecture diagram, changelog, and release notes with the verified behavior.

### 中文对照

- 将全局自身迭代改为事务式流程：隔离复制、根目录外可恢复备份、全量合格文件整理、已验证引用修复、Git 规范布局恢复、完整验证，并且仅在成功后替换。
- 修复本次暴露的扩展性与恢复错误，包括大归档超时、二次复杂度引用扫描、路径规范化、换行漂移、陈旧引用检查、恢复工具被移动以及未跟踪文件恢复不完整。
- 验证入口会从显式配置、仓库基础运行时和可移植系统 Python 中选择首个支持 PyYAML 的运行时；隔离迭代不再包含机器专属运行时回退路径。
- 由 Git 前完整迭代统一负责隔离替换；后续集成门禁只验证替换证明，不再整理当前仓库。
- 同步更新中英 README、文件整理契约、工作流知识与经验、架构图、更新日志和发行说明，使其与验证后的实际行为一致。

## 1.0.1.2 - 2026-07-16

### English

- Add a preview-first, privacy-aware global file-organization skill with lifecycle folders, a Mermaid architecture diagram, and GPT-first visual guidance.
- Couple file organization to global iterations, project initialization, ongoing work, backup readiness, workflow learning, knowledge, experience, visual provenance, and the pre-Git integration gate. Taxonomy changes now follow evidence-backed retain/refine/add/merge/split/deprecate/remove decisions.
- Upgrade file organization from a preview-only review to an automatic safe managed-root executor: archive before every planned change, analyze and repair supported references, move only after backup success, and validate configured project commands.
- Allow every non-protected folder to enter managed scope and restore Git-tracked paths/configuration from the local-only move manifest before staging; credentials remain secure-store references only.
- Reset the verified Codex Operating Architecture release line at v1.0.
- Provide lifecycle routing, linked knowledge and experience capture, GPT-first privacy-safe visual planning, README iteration alignment, and safe public-release checks.

### 中文对照

- 加入先预览、注重隐私的全局文件整理 skill，提供生命周期文件夹、Mermaid 架构图和 GPT 生图优先指引。
- 将文件整理接入全局迭代、项目初始化、后续工作、备份就绪、工作流学习、知识、经验、图片溯源及 Git 前集成闸门；分类法现按证据执行保留、精炼、增加、合并、拆分、弃用或移除。
- 将文件整理从仅预览审查升级为自动安全受管理根目录执行器：每项计划变更前归档、分析并修复受支持引用，仅在备份成功后移动，并运行配置的项目验证命令。
- 允许所有非受保护目录加入受管理范围；Git 前自动从本地迁移清单恢复受跟踪路径与配置引用，凭据仅保留安全存储引用。
- 将经过验证的 Codex Operating Architecture 发布线重置为 v1.0。
- 提供生命周期路由、关联知识与经验捕获、GPT 优先的隐私安全可视化规划、README 迭代一致性检查和安全的公开发布检查。
