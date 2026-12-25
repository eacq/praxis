# 经验 Agent 资源优化基线

[English summary](#english-summary) · 中文说明见下文。

本文件是工作台持续迭代的资源与时间优化运行手册。它只描述可观测的
投影、验证和回滚边界，不创建第二个控制器，也不把优化建议变成执行授权。

## 目标与不变量

资源优化的目标是减少用户等待、重复模型上下文、工具往返和无效协调，
同时保持以下不变量：

- 演示端、projection、CDP 验证器和 Native 融合端继续共享
  `Optimization Assessment v2`、`Task Summary v2`、`Work Item Planning v2`。
- 质量底线、权限边界、隐私脱敏、证据边界、恢复边界和 typed exit 不得降低。
- 估算值必须标记为 estimate；只有带来源的运行数据才可标记为 observed。
- 任何推荐、skill、owner 或 next action 都是只读投影，不是授权。
- 关闭工作台时必须以精确 executable path、用户数据 profile 和父子树证明
  Native/CDP 测试树无残留，同时证明官方 WindowsApps Codex 树仍在运行。

## 三阶段判断

| 阶段 | 适用窗口 | 默认动作 | 可接受证据 | 退出条件 |
| --- | --- | --- | --- | --- |
| 短期优化 | 当前迭代或 0-2 周 | `trial` | 单次有界运行、窄范围验证、可恢复保存点 | 不改变 contract，失败可立即回滚 |
| 中期优化 | 1-3 个月 | `review` | 至少两次等价观察、同一验收包、失败记录完整 | 没有质量、权限或恢复回归 |
| 长期优化 | 3-12 个月 | `defer` | 跨迭代趋势、owner/authority 审查、迁移与回滚证据 | 明确收益大于维护和迁移成本 |

阶段决策必须写入 Optimization Assessment 的 `stages`，并同时保留
`decision`、`confidence`、`evidence_kind`、`basis`、`next_review` 和
`invalidated_by`。长期判断不能绕过架构、术语准入、发布或人工复核门禁。

## 单段执行流程

每次自动化唤醒最多执行一个有界段：

1. 恢复同一个 GEA session，确认 `phase=idle` 且 pending writes 为零；执行
   一次真实 `F-codex` MCP 读取。
2. 用当前 LoopX adapter 执行 identity-scoped `quota should-run`。只有
   `should_run=true` 才能继续，且必须选择已 claim 的一个 todo。
3. 在写入前记录目标、范围、预期收益、质量底线、失败条件和回滚点。
4. 先复用本地 projection 与已有学习记录，再执行最窄验证；独立的只读检查
   可以批量，但不同 owner 或共享写面不得并行写入。
5. 将 artifact、验证结果、耗时层级和失败尝试写回同一 session；刷新 LoopX
   projection 后才允许 spend 一个 quota slot。

推荐的验证顺序保持不变：

```text
4173 演示端 -> 1440x900 / 390x844 CDP -> Native 融合端真实窗口 -> save point
```

## 指标与来源

使用 `config/loopx-resource-policy.json` 的等价功能集合比较运行，不把更快
但缺少验证的运行视为改进。至少记录以下层级：

- 用户结果：`customer_visible_complete_seconds`、客户端任务墙钟时间。
- Agent 会话：`agent_session_wall_clock_time`、子 Agent 时间、恢复重试时间。
- 控制器：`controller_wall_clock_time`、工具往返、未归因时间。
- 验证写回：各窄检查耗时、`step_time_sum_seconds`、必需验证结果。
- 资源版本：`economy`、`balanced` 或 `full`，以及选择该级别的证据缺口。

已有脚本作为测量入口：

- `scripts/Invoke-CodexVerification.ps1`：按 changed paths 选择验证级别并输出
  分层 timing。
- `scripts/Invoke-CodexTimingOptimization.ps1`：聚合任务、GEA、验证和迭代
  记录，生成 timing baseline。
- `scripts/Invoke-HistoricalTimingAnalysis.ps1`：对等价历史运行做趋势分析。
- `skills/codex-error-feedback/scripts/Register-TaskFailure.ps1`：记录异常
  命令、工具、验证或工作流失败，不把失败尝试伪装成成功经验。

## 保留与回滚规则

短期单次改善只能作为 candidate。只有两次满足下列条件的等价观察都改善
声明的层级，且没有损害任何质量底线，才能进入中期 `review`：

- 相同 required function set、authority scope、acceptance criteria 和
  validation profile；
- 相同三端 contract 版本与相同浅色主题、多视口验收要求；
- 没有减少错误记录、save point、残留进程检查或 typed action 审计；
- 改善值、数据来源、运行时间和失效条件均可回读。

出现以下任一情况，停止当前段并回到最近 accepted save point：验证失败、
transport/restart-required、GEA 状态不一致、quota 身份不匹配、越过 write
scope、权限不足，或测试窗口残留无法按精确 profile 归属。记录 Error Feedback，
保留失败命令和修复尝试；不要 spend quota，也不要自动重试非幂等操作。

回滚（`rollback`）边界按风险从小到大：

1. 丢弃未接受的 projection/artifact candidate。
2. 恢复本段变更前的文档或脚本版本，并保留失败报告。
3. 若涉及 contract、runtime、Native release 或共享 owner，暂停并交由对应
   authority gate；本自动化不得自行覆盖、发布或修改官方 Codex。

## 工作台展示约定

工作台可以将这些指标映射到 `Task Summary v2.resources` 和
`Optimization Assessment.stages`，但必须显示来源与状态：

```text
短期 trial / observed  1 次运行  预计 8 分钟  实测 6.4 分钟
中期 review / unknown  还需 1 次等价观察
长期 defer / estimated  需跨迭代趋势与 owner 审查
```

“预计”与“实测”应有不同视觉状态；缺少数据时显示 `unknown`，不得用默认值
伪造进度。任务聚焦时优先显示当前阶段、轮次、资源来源、失败记录入口和下一
个 typed action；摘要仍然是 projection，只读，不自动执行 next action。

## 当前后续

本基线完成后，下一段应在不改变三份 v2 contract 的前提下，使用已有 timing
脚本生成一组受控本地 baseline，并以 1440x900 与 390x844 的演示端 CDP 结果
作为 UI 资源字段的来源校验。Native 只在有真实窗口与精确残留检查证据时纳入
同一轮结论；静态源码检查不得替代现场证据。

## English summary

Use this baseline to compare measured time and resources for workspace changes. Record the validation conditions and retain a rollback path before changing a default.
