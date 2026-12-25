# Codex 全局经验 Agent

[English](README.en.md) · [按任务找文档](docs/catalog.md) · [排查故障](docs/troubleshooting/README.md)

**知行 1.0 · Praxis**　[当前版本 1.0.0.0](docs/release-notes/praxis-v1.0.0.0.md) · [更新日志](CHANGELOG.md)

这套工具让 Codex 在新项目里复用已经验证过的做法。比如你要批量查历史经验，它先找本地脚本，把重复的问题合并，再按原顺序返回结果。只有当现有做法解决不了问题时，才需要比较外部方法或自己写实现。

## 先试一次只读查询

在仓库根目录打开 PowerShell。下面的示例使用 Python 3.12 和 PyYAML，无需安装全局技能。

```powershell
$find = 'skills/codex-skill-packaging/scripts/skill_discovery.py'
python -I -B -X utf8 $find --lookup codex-autoresearch
```

在输出中找 `entry`。旧名称会指向 [outcome-directed-iteration](skills/codex-self-evolution/subskills/outcome-directed-iteration/SKILL.md)，由 `codex-self-evolution` 负责。这个查询只列出入口，不执行技能。把最后两个参数换成 `--owner codex-self-evolution` 就能列出它负责的分支。

## 选一条开始路径

| 你想做什么 | 从这里开始 |
|---|---|
| 从另一个项目查找工具、批量检索历史 | [跨项目示例](docs/release-notes/praxis-v1.0.0.0.md#从另一个项目调用) |
| 找到技能、查看模板和依赖 | [技能目录](docs/SKILL-CATALOG.md) · [依赖与替代路径](docs/SKILL-DEPENDENCIES.md) |
| 把反复执行的步骤改成脚本 | [工作流复用与耗时对照](docs/WORKFLOW-REUSE.md) |
| 复查旧经验、改判或跟踪效果 | [历史记录与方案复用](docs/HISTORY-AND-REUSE.md) |
| 核对文档、插图和引用位置 | [文档核验示例](docs/DOCUMENT-EVIDENCE.md) |

## 一次任务怎样完成

1. **先查本地。** 读取项目约束、已验证的经验和现成工具。普通问答直接回答，需要保存进度的任务才写入记录。
2. **按需读技能。** 默认入口对应 23 个负责技能。另有 136 个分支按需读取，2 个旧名称负责指路。显式禁用的能力仍保持禁用。
3. **确认缺口。** 本地方案不足时，在授权范围内比较维护中的公开项目和方法。重复、稳定的操作交给脚本，保留判断异常和验证结果所需的信息。
4. **用结果修正经验。** 对照任务的验收条件，记录通过、部分通过、失败和未验证的部分。旧记录可以自动归类，你可以随时改判。项目特有的经验留在本项目，跨项目复用前还要独立验证。

![用户、技能、工具与验证如何协作](docs/assets/readme-collaboration-loop-labeled.png)

## 怎样判断改动有效

先核对答案、证据和权限边界，再比较速度与资源。把重试与失败一起计入成本。缺少模型用量时标为未知，不从字节数或耗时推算 token。详见[上下文效率对照](docs/CONTEXT-EFFICIENCY.md)、[任务验收示例](skills/codex-task-execution/references/task-evidence.md)和[模块复核指南](docs/LOCAL-UNIT-CHECKS.md)。

[运行时与目录说明](agent/README.md)列出了各模块的职责。[迭代状态](docs/ITERATION-STATUS.md)记录当前代码版本。维护者可以按[变更复核流程](skills/codex-architecture-iteration/references/architecture-gates.md#terminology-normalization-and-admission)检查改动影响。

<details>
<summary>查看架构、依赖和文件恢复流程</summary>

图示用于了解结构，实际数量以当前注册表和检查结果为准。普通查询无需刷新图谱。

![全局经验 Agent 的模块分布](docs/assets/global-experience-agent-current-architecture-imagegen.png)

![路由、知识、验证与学习](docs/assets/readme-architecture-overview-labeled.png)

![Codebase Memory MCP 架构图谱](docs/assets/codebase-memory-mcp-graph.png)

全局迭代在独立目录准备副本与备份，验证通过后再替换并复查。检索结果不会授予发布、覆盖文件或使用凭据的权限。

![文件隔离、验证与恢复](docs/assets/file-organization-architecture-labeled.png)

![收集、分类、保护与归档](docs/assets/file-organization-concept-labeled.png)

</details>

## 安装前先预览

Windows 下可用 PowerShell 7 预览全局入口。已有安装先运行 `.\scripts\validate-global-install.ps1`。确认目标路径和改动范围后再决定是否去掉 `-WhatIf`。

```powershell
.\scripts\install-global.ps1 -Mode Junction -WhatIf
```

正式安装后重新验证并开启新会话。现有会话可能保留旧的技能清单。

[检查发现接口](docs/CODEX-HOME-SKILL-CONSOLIDATION.md) · [可移植配置](docs/PORTABLE-SKILL-DISTRIBUTION.md) · [版本规则](docs/EXPERIENCE-VERSIONING.md) · [发布流程](docs/GITHUB-PUBLISHING.md)

<details>
<summary>查看正式发布记录（含上一系列）</summary>

<!-- BEGIN MANAGED BLOCK: latest-release -->
## Latest Release / 最新发布

- Version: `2.0.0.0`
- Channel: `Public` / 公开
- Release note: [docs/release-notes/v2.0.0.0.md](docs/release-notes/v2.0.0.0.md)
- Highlights: Release documentation, Skill architecture
- Visual: [docs/assets/release-visual-highlights-labeled.png](docs/assets/release-visual-highlights-labeled.png)
- README optimization: audited with github-readme-presentation; provenance: [docs/release-readme-audits/v2.0.0.0.json](docs/release-readme-audits/v2.0.0.0.json)
- README 优化已通过已安装的 GitHub README 与 Profile 展示工作流复核；不引入无证据的指标或跟踪组件。
- 中文：本次发布会同步刷新 README、发布说明和必要的图示/排版材料。
<!-- END MANAGED BLOCK: latest-release -->

</details>
