# 历史记录、方案复用与效果检查

[English summary](#english-summary) · 中文说明见下文。

已有相同任务时，先核对上次怎么做、这次条件是否相同、怎样验证。能在授权内复现和修复的问题由执行者直接处理。用户随时可以改判。既有的安装、凭据、发布、不可逆操作等权限边界保持不变。

## 开始一项任务

多个问题可用[批量检索](WORKFLOW-REUSE.md)共用本批历史。遇到 `reuse.scripts`，先核对脚本版本、输入和检查方法。收到 `repeated-checks` 信号后，检查能否把反复执行的步骤写成可复用脚本。

1. 对需要持久状态的工作，通过[已注册入口](../skills/codex-self-evolution/references/executable-agent-harness.md)执行 `StartWork`。查看 `work.local_practice`。接续时用 `RetrieveContext` 查询新问题，优先读本次 `tool_result.local_practice`。普通问答不增加启动步骤。
2. 先检查 `discovery.candidates` 指向的当前项目文档、清单、已登记技能、脚本名和已核实知识。命中给出来源、位置和摘要值。检索只展示前五项，覆盖范围由 `searched`、`hits`、`skipped` 表示。检查项目自己的实现、测试和未覆盖项后再下结论。不能用关键词排名替代适用性判断。
3. `checks` 提供当前[排查表](troubleshooting/README.md)或维护中的检查方法。`historical` 指向末次尝试有验收说明的历史记录。`proof_type` 区分执行记录和文字记载，都须对本次输入重新验收。`follow_up` 指向应核查的旧问题。原始命令和用户原话不会传入建议。
4. 检查 `health`、`change` 和可用的 `outcomes`。优先核实与本任务有关的高风险、复发、未验收和成本上升项。先重现，再做最小可逆修复和回归。缺条件时保留明确的触发条件与待补证据。异常沿用[错误反馈](../skills/codex-error-feedback/SKILL.md)。不要要求用户逐条分拣。
5. 本地不能满足要求时，按下节比较成熟方法。用户要求离线、只读或不用历史时以用户范围为准。只读查询不改外部项目，也不会发起联网或执行候选脚本。

外部工程可以从项目根目录调用已注册入口。当前目录有 `.codex/project` 时另读该项目，未初始化的目录可直接指定 `--project`。以下示例在架构根目录执行，`$project` 可以改为获准的工程根目录。查询通过 UTF-8 标准输入传入。

```powershell
. ./scripts/Initialize-CodexUtf8Boundary.ps1
$project = (Get-Location).Path
$search = 'skills/codex-learning/scripts/solution_search.py'
$history = 'skills/codex-error-feedback/scripts/feedback_history.py'
$review = 'skills/codex-experience-capture/scripts/review_progress.py'
'演示文稿的图片顺序与渲染' | python -I -B -X utf8 $search --project $project --entry
python -I -B -X utf8 $history --root $project
python -I -B -X utf8 $review --root $project
```

复用历史检查时还要核对覆盖范围。例如重跑编码检查时，向 `-ChangedPath` 一次传入字符串数组 `@('scripts/validate.ps1','README.md')`。可以用工程内绝对路径。核对本次受检文本的去重数量、已删除数量 `removed_text_paths` 和排除项。空白前缀、误拼在一起的文本路径、越界路径或无法解释的缺件需先纠正。仅有命令退出成功，无法证明检查覆盖了预期文件。

## 判断现成方案是否值得用

按[学习流程](../skills/codex-learning/SKILL.md)由执行者查阅资料和做试验。公开检索只描述通用能力，不提交项目路径、私有源码、原始日志或会话。优先检查官方文档、维护中的 GitHub 项目、标准、论文和可复现实验。记录版本、许可、实际维护状况、输入输出、边界、代价与不适用条件。先在隔离样例验证能解决哪个问题，再考虑适配。使用方法和引入代码分开判断。星数、摘要或一次成功都不能批准安装或推广。

有多个候选或需要复查时，执行者可给上面的查询加 `--review <记录文件>`，查询文本和工程保持一致。记录为 UTF-8 JSON，所有证据对象都包含 `id`、相对记录目录的 `path` 及实测 `sha256`。只读取事先核对过的本地证据。校验器核对记录完整性和文件摘要，来源内容与试验结论由执行者对照原文和结果核实。

| 记录字段 | 如何判定 |
|---|---|
| `search_id`、`local` | 复制本次候选的 `origin`、`path`、`sha256`。逐项给出 `fit`。`sufficient` 需要独立 `test` 才能建议本地复用。`gap` 要写明 `reason`。来源变更后重新查找。 |
| `gap`、`coverage` | 记录本地缺口的依据。命中超过展示上限或有跳过项时，另附扩展核对的证据。空结果也需要说明核对范围。 |
| `constraint` | 仅本地、隐私限制或无法联网分别填 `local-only`、`private`、`network-unavailable`，只进行有限本地试验并披露外部比较未完成。 |
| `external` | 每项给出公开 HTTPS `url`、`kind`（`official`、`repository`、`paper` 或 `standard`）、`revision`、`checked_on`、`method`、`license`、布尔值 `maintained`、`limitations`、`use`（`method` 或 `code`）、`fit`（`suitable` 或 `gap`）和 `review` 证据。用代码还要有 `license_compatible`。 |
| `test`、`passed`、`scope`、`rollback`、`owner` | 适合的方法需要独立试验证据、通过结果、适用范围、回退方法和现有责任技能。缺项时继续验证。都不适用且已说明缺口时再尝试自研。 |

## 自动处理和随时改判

[历史处理器](../skills/codex-error-feedback/scripts/feedback_history.py)每次从项目的 `.codex/errors` 和本地收件箱重算。相似事件同组排查，各自保留编号、状态和证据。重复副本不计复发，收件箱旧更新不新增报告。旧版无编号记录可投影出定位编号，仍须由原流程分类。出现冲突、残缺、无法读取或链接越界时保留原有快照，停止用这批记录推荐经验。

| 情况 | 自动处置 |
|---|---|
| 重复、高风险、状态冲突 | 优先核实实际范围和最后一次尝试。架构停机信号、收件箱阻断单独保留。 |
| 自动记录的一次工具、命令或验证失败 | 再次使用同类操作前核查环境和参数，重放相关的安全检查。不会批量执行老命令。 |
| 已改动、缺验收或旧标签缺证 | 补做原条件下的验收，缺证时继续保留。只有原报告流程可记录正式验证。 |
| 有历史验证 | 可以参考做法。环境、版本和预期产物变化时重新核对。 |

直接说“把这条提到最前”“这组先不复用”“重新检查这条”或“恢复自动处理”即可。执行者先把描述定位到编号，组操作核对当时的成员。可复查的等价命令如下，示例编号需替换为实际值。

```powershell
python -I -B -X utf8 $history --root $project --apply
python -I -B -X utf8 $history --root $project --id ERR-20260101-00000001 --decision recheck --apply
python -I -B -X utf8 $history --root $project --id ERR-20260101-00000001 --decision auto --apply
```

`priority` 提高优先级，`recheck` 暂停复用并复查，`defer` 暂缓一般项，`exclude` 排除推荐，`auto` 恢复自动判断。可重复指定 `--id` 或改用单个 `--group`。`.codex/project/error-history/decisions.json` 保留历次选择，`current.json` 是可重建视图。新成员不继承旧组决定，原记录更新后旧暂缓失效。改判不伪造验收结果，不消除原始风险。

### 系统如何发现早已恢复的调用

处理历史会话积压时，由执行者运行 `python -I -B -X utf8 skills/codex-error-feedback/scripts/session_evidence.py --root .`。只查报告明确提到且本地存在的一个会话，沿当前状态的事件链回溯。核对会话身份、操作、先后顺序、验收保存点、当前空闲状态和待写入项。默认在记录更新后 120 秒内找相同操作的证据，可用 `--seconds` 调整到 1 至 3600 秒。这是减少误配的查找范围，超过时限仍可另行核实。

结果只含编号、摘要、操作和间隔。不展示原会话内容。废弃分支、只有时间接近的事件、未稳定的会话不作为成功依据。多次命中或多条共用证据要单独核对。即使找到成功事件，也只能在原验收条件满足后由原流程写回，不能推断业务交付结果。

`common_checks` 按主题提示频繁出现的操作，`related-reports` 统计同范围内不同编号的相关组。它们与原记录明确标注的复发次数分开。检查会话前先查实际参数，`Resume` 与 `Continue` 都属于 `-Mode`。检查术语前先核对脚本位置和参数，准入控制器使用 `-ProjectRoot`，专项验证器使用 `-RepositoryRoot`。

## 收尾时看实际结果

由执行者保留[任务凭据](../skills/codex-task-execution/references/task-evidence.md)及独立证据。默认读 `.codex/project/task-evidence.json`，也可显式指定工程内的文件。无凭据时只报告历史检查和未测状态。重要优化、重复任务或交付需要持久证据时，在允许写入的项目运行以下检查。

```powershell
python -I -B -X utf8 $review --root $project --receipt .codex/project/task-evidence.json --record
```

- [效果检查](../skills/codex-experience-capture/scripts/review_progress.py)默认以 30 天作为提醒阈值，可用 `--age-days` 调整。它按最后更新时间提醒，不能据此断言缺陷持续存在。`on_use` 是同类任务再检查的数量，`next_checks` 只展示优先检查的前三项。
- 只统计当前需求版本。首次通过、重试、部分通过、失败、未验证分开。`lessons` 沿用 [evaluate_lesson.py](../skills/codex-experience-capture/scripts/evaluate_lesson.py) 的规则与实际动作证据。只找到、已过期、未执行或被后续尝试替代的记录不算成功复用。
- `comparison` 使用[同条件成本对比](../skills/codex-self-evolution/subskills/resource-economy/references/task-costs.md)的 `baseline` 和 `candidate` 两组，每次以原始 `receipt` 代替已计算的 `outcome`。对照应覆盖相同验收条件、正反顺序和每次尝试的实测值。缺测、复用同一验收文件、失败或回退不安全时不能宣称收益。
- `--record` 在 `.codex/project/outcome-reviews` 写入聚合快照及 `latest.json`。同一结果重复写入仍对应同一份快照。`change` 在更新前比较上次观察，只有任务范围一致才比较任务计数。待处理数增加需要排查流入，减少也不能单独证明质量提高。
- 核查后仍缺条件时，记录下一次可以验证的具体条件，保留已知限制。恢复旧实现时先核对文件摘要，只撤回本次变更。原始报告、改判记录和历史观测分别保留。

## English summary

Check the prior source and the conditions of the current task before reusing a decision. Group similar records, retain the reason for each disposition and allow later overrides. Evaluate reuse against actual acceptance results.
