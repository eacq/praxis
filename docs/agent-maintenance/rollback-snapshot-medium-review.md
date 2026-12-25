# Rollback Snapshot Medium Review

[English summary](#english-summary) · 中文说明见下文。

日期：2026-08-13

`rollback_snapshot_seconds` 已完成第二次同配置等价复测，进入中期 `review` 观察状态。该结论只说明候选值得继续观察，不授权改变默认线程数，也不触发发布、生产同步或官方 Codex 修改。

## 两次受控观察

| 观察 | 秒数 | 文件 | 目录 | 线程 | warning |
| --- | ---: | ---: | ---: | ---: | ---: |
| 独立复测 1 | 194.884 | 2635 | 756 | 32 | 0 |
| 独立复测 2 | 195.306 | 2636 | 756 | 32 | 0 |

第二次文件数增加 1，差异来自上一轮新增的 `docs/agent-maintenance/rollback-snapshot-independent-retest.md`，不属于运行时残留。两次均生成 manifest 和 `restore.ps1`，均使用 `filesystem-protected-pruned`、`robocopy-filtered-tree` 和 `dotnet-sha256-stream`，robocopy 信息码 `1` 被保留为元数据，脚本最终返回 `0`。

## 决策与边界

- 中期决策：`review`，继续保持观察。
- 不自动改变默认线程数；候选仍不是生产配置。
- 下一次只接受同配置等价复测，或在证据不足时明确 `defer`。
- 不读取快照中的用户内容，不读取凭据，不执行 Git 写操作，不修改三份 v2 contract。

## English summary

This review compares two equivalent runs of the rollback snapshot process. The observations justify further review within the tested conditions.
