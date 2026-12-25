# Rollback Snapshot Independent Retest

[English summary](#english-summary) · 中文说明见下文。

日期：2026-08-13

本次对 `rollback_snapshot_seconds` 进行了独立受控复测。候选仍保持为中期 `review`，没有自动改变默认线程数，也没有发布或生产同步。

## 结果

- 实际耗时：`194.884s`
- 文件数量：`2635`
- 目录数量：`756`
- 复制线程：`32`
- 文件清单：`filesystem-protected-pruned`
- 复制引擎：`robocopy-filtered-tree`
- 哈希引擎：`dotnet-sha256-stream`
- `warning_count`：`0`
- `copy_exit_code`：`1`，robocopy 成功信息码，脚本最终显式返回 `0`
- manifest：`F:\codex-rollback-snapshots\pre-20260813-141853\manifest.json`
- restore 脚本：同一快照目录下的 `restore.ps1`

## 边界与复盘

此前的 `Filename too long` 来自 Git 清单命令提前遍历 `.runtime` 深层依赖树；脚本现已统一使用会在发现阶段裁剪受保护目录的本地枚举，因此复测无该警告。此前一次 Apply 还暴露出 robocopy 信息码被 PowerShell 传播的问题，脚本现在保留 `copy_exit_code` 元数据并在 manifest/hash 校验完成后显式返回 0。

本次只读取公开元数据、文件数量和哈希结果；未读取用户内容、凭据或快照文件内容。Git 工作树未被修改，默认线程配置未改变。fixture 回滚、UTF-8 门禁、dry-run 和三份 v2 contract 解析均作为窄范围验证。

## English summary

This independent retest records one rollback snapshot comparison. It keeps the candidate under review and leaves the default thread count unchanged.
