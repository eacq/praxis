# 回滚快照短期试点评估

[English summary](#english-summary) · 中文说明见下文。

状态：`trial-candidate`。本记录只评估可回滚的验证写回候选，不自动修改
`New-PreIterationRollbackSnapshot.ps1`，不替换运行时实现，也不改变三端 v2
contract。

## 试点对象

- 指标：`rollback_snapshot_seconds`
- 层级：`validation_writeback`
- 来源：`New-PreIterationRollbackSnapshot.ps1`
- 项目：`F:\codex`
- 等价性：2245 个文件、650 个目录、dotnet SHA-256 stream、robocopy filtered
  tree，以及相同的文件清单、复制和源/目标 SHA-256 校验语义。
- 变量：复制线程数从 8 增加到 32。

## 两组等价观察

| 组别 | 运行 | 秒数 | 线程 | 结果 |
| --- | --- | ---: | ---: | --- |
| baseline | `baseline-short-1` | 232.956 | 8 | 可比 |
| baseline | `baseline-short-2` | 173.692 | 8 | 可比 |
| candidate | `candidate-mt32-1` | 152.873 | 32 | 校验通过 |
| candidate | `candidate-mt32-2` | 156.994 | 32 | 校验通过 |

计算结果：baseline 平均 `203.324s`，candidate 平均 `154.934s`，平均减少
`48.39s`，相对减少 `23.8%`。两次 candidate 观察方向一致，满足短期试点的
“至少两次等价观察”要求；仍不足以直接完成中期采用。

## 质量与权限底线

- `rollback_manifest_and_hash_contract_unchanged=true`
- `candidate_validation=passed`
- 未读取用户内容或凭据。
- 未修改 Git 历史。
- 没有把速度估计写入 Task Summary 的 observed 资源值。
- 没有将 Optimization Assessment 的 recommendation 当作执行授权。

## 阶段判断

```text
短期：trial / high confidence / adopt for an isolated reversible trial
中期：review / medium / requires an independent equivalent run
长期：defer / unknown / requires cross-iteration trend and owner review
```

当前只接受短期 `trial-candidate`。候选必须继续通过原有 manifest、hash、
权限、隐私和 typed exit 检查；任一检查失败即回到 8 线程或最近 accepted
save point，并登记 Error Feedback。试点不得改变全局默认线程数，除非后续
明确完成独立等价复测、回滚演练和对应 owner review。

## 验收证据

- `.codex/project/timing-evidence/20260809-rollback-copy-concurrency.json`
- `.codex/project/timing-optimization-baseline.json`
- `.codex/project/timing-optimization-baseline.md`
- `config/loopx-resource-policy.json`
- 本轮 GEA `StoreMemory` accepted save point

下一步：在同一 contract 和相同验证语义下进行一次独立受控复测；若收益仍
成立，再把短期试点升级为中期 `review` 候选。没有独立复测前，不做默认行为
变更，不发布，不同步生产。

## English summary

This short trial evaluates a reversible candidate for snapshot verification. Check the measured scope and rollback conditions before considering adoption.
