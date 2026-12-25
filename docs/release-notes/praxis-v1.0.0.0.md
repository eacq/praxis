# 知行 1.0 · Praxis 1.0

[中文首页](../../README.md) · [English README](../../README.en.md) · [版本规则](../EXPERIENCE-VERSIONING.md)

## 中文说明

**当前工程版本为 `1.0.0.0`。** 知行是从现有工程继续开发的新版本系列。旧版提交、标签和说明保留在原处。升级现有工作区时保留个人设置与项目资料，先预览安装，再决定是否更新全局入口。

- **查得少，也能找到原来的技能。** 默认提供 23 个入口，136 个分支按需读取，2 个旧名称提供跳转。用 `--lookup` 找到入口后，再按任务读取相应说明。
- **重复操作可以单独运行。** 查历史时能合并重复问题。修改公共步骤后，可以沿依赖关系复查受影响的调用者。
- **保留经验的适用范围。** 历史资料与现行规则分开。自动归类可以改判，后续任务用验收结果、复发和耗时对照判断改进是否有效。
- **隔离本机状态。** 仓库使用合成示例测试历史资料是否缺失或有改动。业务资料、会话、凭据和安装状态由原项目保管。外部项目的示例绑定仅用于演示，使用真实图谱前先登记名称与根目录。

### 从另一个项目调用

在架构仓库根目录记下路径，然后切换到实际项目。将第二行的示例目录换成已有目录，在同一个 PowerShell 7 窗口执行。Python 环境需要 PyYAML。以下查询只读，不执行检索到的技能。

```powershell
$agent = (Get-Location).Path
Set-Location -LiteralPath 'D:\work\example'
$search = Join-Path $agent 'skills/codex-learning/scripts/solution_search.py'
$inputJson = @{queries=@('工作流脚本化','批量查询历史经验','工作流脚本化')} | ConvertTo-Json -Compress
$reply = $inputJson | python -I -B -X utf8 $search --project $PWD.Path --entry --batch
if ($LASTEXITCODE) { throw 'Check the Python environment and project path.' }
$data = $reply | ConvertFrom-Json
$data.order
$data.order | ForEach-Object { $data.results[$_] }
```

预期 `order` 为 `[0, 1, 0]`。两项独立结果对应三个输入，第一项和第三项复用同一条。匹配内容随项目变化。首次使用还可以运行[技能查询](../../README.md#先试一次只读查询)与[本地检查](../LOCAL-UNIT-CHECKS.md)。

### 如何理解效率数据

在维护环境的一组对照中，技能目录从 155 项缩减为 23 项，对应输入行从 17,505 字节缩减到 1,607 字节。另一次对四个本地问题的三轮对照中，逐条执行的耗时中位数约为 3.31 秒，合并查询约为 0.90 秒。两组结果分别反映输入大小和耗时，无法据此推算模型 token、费用或其他机器上的表现。可按[批量对照步骤](../WORKFLOW-REUSE.md)在自己的项目复测。

## English

**The workspace version is `1.0.0.0`.** Praxis restarts numbering from the existing codebase. Older commits, tags and release notes stay available. Preserve local settings and project data, then preview any changes to installed skills.

- Discover 23 owners, 136 on-demand entries and two redirects. Look up an entry before reading its instructions.
- Run repeatable steps independently. Batch duplicate history queries and inspect callers affected by a shared change.
- Keep historical references separate from current rules. Override automated decisions and assess later outcomes, recurrence and elapsed time.
- Test archives with synthetic examples. Project files, sessions, credentials and installed state stay local. Replace example graph bindings with registered names and paths before use.

### Use from another project

Run the [PowerShell example above](#从另一个项目调用) from the architecture checkout, replacing the sample directory with an existing project. Use PowerShell 7 and a Python environment with PyYAML. The read-only lookup returns two distinct results. The order `[0, 1, 0]` reconstructs all three inputs. Matches vary with the project.

### What the measurements cover

One maintenance comparison reduced the listed skills from 155 to 23 and the corresponding input line from 17,505 to 1,607 bytes. In a separate three-round local comparison of four queries, median elapsed time was 3.31 seconds for individual calls and 0.90 seconds for one batch. These observations measure bytes and time. Token usage, cost and performance on other machines require separate measurements. See [how to repeat the comparison](../WORKFLOW-REUSE.md).

<!-- BEGIN MANAGED BLOCK: release-readme-visual-refresh -->
## What's new / 本次更新

### English

- Follow 50 handoffs between 23 skills in the [expandable README](../../README.en.md#how-the-skills-connect). Search the [branch index](../SKILL-NETWORK.md) or download the [offline explorer](../skill-map.html) to highlight a single route.

### 中文

- 在[首页](../../README.md#技能如何协作)展开 23 个主技能，查看 50 条交接的方向和内容。可按任务查阅[分支索引](../SKILL-NETWORK.md)，也可下载[离线交互版](../skill-map.html)搜索分支、高亮单条路径。

## Verification / 验证

- Full repository validation, global-interface validation, and release metadata checks passed.
- 已通过完整仓库验证、全局接口验证与发布元数据检查。
- Presentation review: [docs/release-readme-audits/praxis-v1.0.0.0.json](../release-readme-audits/praxis-v1.0.0.0.json).
<!-- END MANAGED BLOCK: release-readme-visual-refresh -->
