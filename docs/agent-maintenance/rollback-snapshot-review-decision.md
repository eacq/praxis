# Rollback Snapshot Review Decision

[English summary](#english-summary) · 中文说明见下文。

日期：2026-08-13

## 决策

`rollback_snapshot_seconds` 的两次同配置复测已经足以证明候选在当前工作树和当前策略下具有稳定的运行表现，但还不足以授权修改默认线程数。因此当前决策为中期 `review`，并暂停无变化条件下的重复复测。

| 观察 | 耗时 | 文件 | 目录 | 线程 | warning |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 | 194.884s | 2635 | 756 | 32 | 0 |
| 2 | 195.306s | 2636 | 756 | 32 | 0 |

两次耗时差为 `0.422s`，相对第一次约 `0.217%`；文件数量变化由上一轮新增维护文档解释，目录数量、线程数、清单引擎、哈希引擎和 warning 状态一致。两次均有 manifest、SHA-256 校验和 restore 脚本证据。

## 继续条件

仅在以下条件之一成立时重新运行同配置复测：

- 快照脚本、受保护路径规则、robocopy 参数或哈希实现发生变化；
- 工作树规模或文件分类发生材料变化；
- 资源策略、验收 contract 或回滚边界发生变化；
- 出现新的残留进程、路径过长、清单缺失或 hash mismatch 证据。

在这些条件未发生前，候选保持 `review` 并 `defer` 重复测量；不自动改变默认线程数，不发布，不同步生产，不修改官方 Codex、Native v1.83 或 9335。

## Successor 条件

后续观察项在受保护路径规则、快照脚本、复制/哈希引擎、工作树规模和失败证据均未变化时保持 defer，不重复运行复测。仅当上述材料发生变化，或出现新的残留进程、路径过长、清单缺失或 hash mismatch 证据时，才重新执行同配置等价复测。

重新复测必须生成新的 timing-evidence 记录，并再次通过 manifest、SHA-256、restore 和 warning 检查后，才允许重新评估默认线程数候选。该条件只是观察规则，不构成修改默认线程数、发布、生产同步或修改官方 Codex、Native v1.83、9335 的授权。

## English summary

The review retained the current snapshot defaults. Repeat the experiment only when the input or the decision criteria change.
