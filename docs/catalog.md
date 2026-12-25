# Codex 文档导航

[中文首页](../README.md) · [English](../README.en.md) · [当前版本与模块](ITERATION-STATUS.md) · [故障排查](troubleshooting/README.md)

先找要做的事，只读对应一行。历史记录用于解释当时的选择。当前行为以项目约束、注册入口、现行实现和实际验证为准。

[知行 1.0 使用示例](release-notes/praxis-v1.0.0.0.md) · [查看版本编号规则](EXPERIENCE-VERSIONING.md)

## 当前工作

| 要解决的问题 | 从这里开始 | 需要时再查 |
|---|---|---|
| 查现有方案、改判旧记录和复查优化效果 | [从历史记录到任务验收](HISTORY-AND-REUSE.md) | [任务凭据](../skills/codex-task-execution/references/task-evidence.md) |
| 找专业分支、使用原技能名、核对改动范围 | [按需找技能](WORKFLOW-REUSE.md#按需找技能) | [只复查一次改动](WORKFLOW-REUSE.md#只复查一次改动) |
| 减少重复操作、批量查询和验证耗时 | [工作流脚本化](WORKFLOW-REUSE.md) | [上下文效率](CONTEXT-EFFICIENCY.md) |
| 核对检索来源、插图与页序 | [从检索结果回到原件](DOCUMENT-EVIDENCE.md) | [文档验收](../skills/codex-office-cli/SKILL.md#delivery-gate) |
| 核对模块是否通过本地测试 | [用例、范围与复跑方法](LOCAL-UNIT-CHECKS.md) | [已审记录](../scripts/unit_checks/reviewed.json) |
| 选择技能或核实能否使用 | [技能目录](SKILL-CATALOG.md) | [触发反例](skill-trigger-cases.md) · [缺件与替代路径](SKILL-DEPENDENCIES.md) · [术语](SKILL-TERMINOLOGY.md) |
| 开始、接续或恢复 | [中文使用说明](经验Agent-中文使用说明.md) | [持久控制器](../skills/codex-self-evolution/references/executable-agent-harness.md) · [跨线程接续](../skills/codex-conversation-continuity/SKILL.md) |
| 确认需求、拆解和交付 | [需求手册](REQUIREMENTS-MANUAL.md) | [澄清](../skills/codex-requirement-authoring/SKILL.md) · [工作流](../skills/codex-workflow-design/SKILL.md) · [执行](../skills/codex-task-execution/SKILL.md) |
| 查证据、减少返工 | [上下文效率与样例](CONTEXT-EFFICIENCY.md) | [局部读取](../skills/codex-information-gathering/scripts/read_evidence.py) · [配对比较](../skills/codex-self-evolution/subskills/resource-economy/compare_context.py) |
| 查失败、避免重试 | [按现象排查](troubleshooting/README.md) | [错误处理](../skills/codex-error-feedback/SKILL.md) · [记录结构](../skills/codex-error-feedback/references/report-schema.md) |
| 检查环境与文件归属 | [路径配置](PATH-CONFIGURATION.md) | [环境管理](../skills/codex-runtime-environments/SKILL.md) · [文件命名与存储](file-storage-and-naming-standard.md) |
| 变更技能或架构 | [架构总览](../ARCHITECTURE.md) | [注册表](../module-registry.json) · [打包](../skills/codex-skill-packaging/SKILL.md) · [迁移边界](CODEX-HOME-SKILL-CONSOLIDATION.md) |
| 检查 Agent 与工作台 | [Agent 架构](AGENT-ARCHITECTURE.md) | [平台契约](PLATFORM-CONTRACTS.md) · [工作台](agent-collaboration-workspace-usage.zh-CN.md) |
| 候选经验与公开转换 | [候选预览和归档](../skills/codex-experience-capture/references/candidate-processing.md) | [公开转换](PRIVATE-TO-PUBLIC-CONVERSION.md) · [可移植配置](PORTABLE-SKILL-DISTRIBUTION.md) |
| Git 检查、版本与发布 | [Git 入口](../skills/codex-git-operations/SKILL.md) | [版本规则](EXPERIENCE-VERSIONING.md) · [双仓发布](DUAL-REPOSITORY-RELEASE.md) · [交付检查](../skills/codex-git-operations/references/experience-system-git.md) |

## 历史和设计依据

- [更新日志](../CHANGELOG.md)区分未发布改动与历史版本。按版本查 `docs/release-notes/`。核对线上状态需独立的发布证据。
- [原始技能优化基线](SKILL-OPTIMIZATION-BASELINE.md)保留过去的尺寸、方案和分工。[历史资源评估](agent-maintenance/resource-optimization-baseline.md)是当时的样本。
- [命名与存储决策](decisions/ADR-0001-file-storage-and-naming-standard.md)解释规则来源。[工作台规划](agent-collaboration-platform-next-phase-plan.md)中的拟议文件以实际交付为准。
- [回滚试验](agent-maintenance/rollback-snapshot-trial.md)和[复核决定](agent-maintenance/rollback-snapshot-review-decision.md)用于追溯依据。当前目录和验证结果优先。

## 维护约定

- 同一条命令只在所属操作说明维护完整示例。入口给出触发条件、边界和链接。变更脚本时核对帮助、调用方、测试、双语首页和状态生成器。
- 原始会话、历史错误明细和运行回执放在各自获准的本机位置。导航页只保留方法与来源。既有删除、暂存以及未跟踪文件分别核对。
- [技能目录生成器](../scripts/Build-SkillCatalog.ps1)与[状态页生成器](../scripts/Sync-IterationDocumentation.ps1)负责派生内容。生成两次应一致。现行规范写在所属入口，旧记录保留版本与证据边界。
