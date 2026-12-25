# 把重复工作交给脚本

[English summary](#english-summary) · 中文说明见下文。

同一批问题要查四次历史时，可以把四个问题一次传入。脚本读取一次历史、分别匹配、返回按顺序展开所需的数据。模型负责选择适用办法和判断异常。原始结果随时可查。

## 日常用法

| 场景 | 使用的入口 | 核验 |
| --- | --- | --- |
| 开始需要保存进度的任务 | `StartBrief` | 一份保存点、完整结果路径和 `local_practice` |
| 启动时已知负责技能 | `StartAndRoute` | 先启动，再确认路由，保留两次授权决定 |
| 启动时有独立的检索问题 | `StartAndRetrieve` | 分别返回目标和问题对应的结果 |
| 同项目有多个问题 | `solution_search.py --entry --batch` | 对照单条结果，按 `order` 恢复重复问题和原顺序 |
| 查找重复操作和脚本缺口 | `workflow_reuse.py --summary` | 查看独立会话、遗漏原因、旧候选与实际实现 |

普通问答无需启动。持久任务遵循[入口规则](../skills/codex-self-evolution/references/executable-agent-harness.md)。从当前项目调用已安装入口时，可以先设置以下变量。

```powershell
$homeRoot = 'F:\codex'
$access = Join-Path $homeRoot 'skills/codex-experience-capture/scripts/Invoke-ExperienceAgentAccess.ps1'
$search = Join-Path $homeRoot 'skills/codex-learning/scripts/solution_search.py'
$review = Join-Path $homeRoot 'skills/codex-workflow-design/scripts/workflow_reuse.py'
$measure = Join-Path $homeRoot 'skills/codex-learning/scripts/measure_batch.py'
. (Join-Path $homeRoot 'scripts/Initialize-CodexUtf8Boundary.ps1')
```

### 按需找技能

直接描述要完成的工作即可。日常请求先找[一个负责的入口](SKILL-CATALOG.md)，再按任务读相应分支。比如“把几个检索问题一起处理”可以直接走下方批量脚本。只有结果不一致、耗时回退或需要改脚本时，才复查受影响的步骤。

已知原名称或只想看一个技能的分支时，可以从当前项目运行下面的只读查询。沿用上面的架构根目录和本机已有的项目 Python 环境。返回的路径都相对架构根目录，当前业务项目的工作目录保持不变。

~~~powershell
$python = Join-Path $homeRoot '.codex/runtime/env/python.exe'
$find = Join-Path $homeRoot 'skills/codex-skill-packaging/scripts/skill_discovery.py'
& $python -I -B -X utf8 $find --owner codex-self-evolution
& $python -I -B -X utf8 $find --lookup codex-autoresearch
~~~

按返回的 `entry` 读取说明。旧研究入口会指向 `outcome-directed-iteration`。导入能力先读所属技能的本地说明，需要细节时再读上游材料。点名和找到文件都不能覆盖用户禁用项。客户端可列出已安装的项目，日常请求只需带入默认入口。变更后用新会话分别检查清单、点名和实际正文。例外与回退见[打包规则](../skills/codex-skill-packaging/references/subskill-contract.md#check-packaging)。

### 只复查一次改动

维护本项目时，先在最近一次完整核对生成的索引中查影响范围。一次可以传入多个 `--changed`，路径相对架构根目录。

~~~powershell
$impact = Join-Path $homeRoot 'skills/codex-architecture-iteration/scripts/review_alignment.py'
& $python -I -B -X utf8 $impact --changed skills/codex-learning/scripts/measure_batch.py
~~~

先看 `affected` 和 `validators`，再对照当前代码运行相关检查。没有索引、索引失效或 `complete_review_required` 为真时，回到[完整审查](../skills/codex-architecture-iteration/SKILL.md)。完整迭代按来源和用途核对同一文件的多种职责。检验关联、通过测试、用户改判和正式推广分别记录。索引只给复查范围，不能据此认定本轮已经通过。

### 一次查多条

```powershell
$inputJson = @{queries=@('工作流脚本化','批量查询历史经验','复查优化效果')} | ConvertTo-Json -Compress
$raw = $inputJson | python -I -B -X utf8 $search --project $PWD.Path --entry --batch
if ($LASTEXITCODE) { throw 'Batch search failed' }
$batch = $raw | ConvertFrom-Json
$batch.shared
foreach ($i in $batch.order) { $batch.results[$i] }
```

JSON 输入为 1 至 32 个问题，每题最多 4,096 字符，总计最多 1 MiB。将 `shared` 的键合入每个 `results[order[i]]` 即可得到该问题的完整结果。只有每条都相同的健康、变化和成效字段会被共享。逐条遵守“不读历史”和“只看本地”。范围不允许同时读取其他问题时分批处理。下一批重新核对证据。

当前项目与公共技能库分开检索。外部项目还会查 `scripts` 和 `tools` 各前 512 个直接子项，按文件名匹配 Python、PowerShell、JavaScript 和 Shell 脚本，最多读取 3 个匹配的文本文件。超限及不可读项在 `skipped` 中提示。检查 `discovery.candidates`、`reuse.scripts`、原脚本参数和验证器。搜索不会运行外部项目里的代码，也不会发送查询。

### 简化一次任务启动

以下调用使用现有的本机注册入口并写入本地保存点，仅用于尚未启动的任务。三个入口选一个。例子假定已经明确要用流程设计技能。

```powershell
$work = & $access -Access StartAndRoute -Goal '检查重复工作流程' -Owner codex-workflow-design -Apply | ConvertFrom-Json
$work.steps
$work.local_practice
```

没有确定负责人时使用 `-Access StartBrief`，省略 `-Owner`。有独立检索问题时用 `-Access StartAndRetrieve -Query '需要查的内容'`。当前目录含 `.codex/project` 时会提供项目线索。直接使用 Python 入口时用 `--project` 明确指定项目。脚本不会替你选授权范围。

每步都有 `receipt` 指向完整 JSON。只在有需要时展开。第一步失败会停在原处，第二步失败保留已接受的第一步。涉及待执行队列、已存在的会话、不同权限或要根据第一步结果做决定时，使用原入口，沿用同一 `StateRoot` 和 `SessionId`。恢复时遵循[恢复步骤](../skills/codex-self-evolution/references/executable-agent-harness.md#resume-for-a-model-caller)。

## 怎样找到下一项值得做的优化

1. 任务入口先看项目已有实现。相同任务的重试、同一凭据的副本和失效版本不能证明多次独立需求。同一项目、验收条件和工具版本下有不同任务的独立通过证据时，`outcomes.signals` 提示 `repeated-checks`。相同验收条件只说明可以核查复用机会。
2. 全局迭代的脚本分析和主项目默认的 `review_progress.py --record` 会检查已结算会话。只统计事件链完整、相邻轮次均通过且保存点已接受的不同操作。每对操作每个会话至多一次。两个会话以上才列出，复制的保存点去重。范围只含本项目标准会话目录。旧的声明次数单列。日常启动不扫描全量会话。
3. 已实现的步骤定位到脚本和测试。对缺口，负责技能优先核对本地办法，再按允许范围查成熟方法。确认稳定输入、输出、失败行为、校验和回退后，将确定性部分写成小脚本。由执行者跑正例、反例和相同输入的前后对照。将入口、适用条件和验证器接入[脚本清单](../skills/codex-workflow-design/scripts/workflow_reuse.py)。脚本和测试变动会改变版本摘要，记录时显示 `changed_scripts`，需要重新核验。
4. 未知操作、写记忆、委派、安装、凭据、远程和发布等动作保留原有权限检查。复盘不执行日志里的字符串，不自动发布或修改用户代码。声明、命中、运行和验收分别计数。

```powershell
python -I -B -X utf8 $review --root $PWD.Path --summary
$inputJson | python -I -B -X utf8 $measure --project $PWD.Path --pairs 2
```

复盘默认只读。加 `--record` 在当前项目的 `.codex/project/workflow-reuse` 写本地版本和 `latest.json`。重复记录同样的结果不会新增版本。看完整输出时去掉 `--summary`。对照脚本每轮交换顺序，适用 2 至 12 个问题，记录启动至结果解包的时间、调用次数和标准输出字节数。结果不相等、输入变化或命令失败时停止比较。脚本不会调用模型。Token 消耗以提供方计数为准，缺失时保留空值。

## 随时改判

直接说“这个项目不要再推荐批量检索”“恢复自动选择”即可。用户决定优先。下列命令修改当前项目的推荐偏好，不改变验证、权限或手工调用能力。

```powershell
python -I -B -X utf8 $review --root $PWD.Path --asset batch-practice --decision exclude --record
python -I -B -X utf8 $review --root $PWD.Path --asset batch-practice --decision auto --record
```

`exclude` 停止推荐该项，`auto` 恢复默认，`prefer` 在适用的匹配项之间优先。历史问题本身的改判仍使用[历史记录入口](HISTORY-AND-REUSE.md)。脚本化后的做法若出现漏项、越权或变慢，保留原始凭据，先恢复原来的单步入口，再根据实际问题重验。

## English summary

Look up an owner or entry before loading a specialist guide. Batch related history queries and restore their order from the response. Compare answers in both execution orders before interpreting timing differences.
