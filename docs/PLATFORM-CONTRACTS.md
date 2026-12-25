<!-- TERMINOLOGY-ADMISSION-GATE -->
# 平台契约与消费者清单

[English summary](#english-summary) · 中文说明见下文。

本文件是协作平台契约的消费者入口：列出已注册契约、版本、消费者与验证命令。投影与界面只读取本清单声明的契约版本，扩展点必须先注册后使用。

## 已注册契约

| 契约 | 路径 | 版本 | 消费者 |
| --- | --- | --- | --- |
| 优化评估 | `config/agent-optimization-assessment-contract.json` | 3 | 投影 `optimization_assessment`、执行检查器、CDP |
| 工项规划 | `config/agent-work-item-planning-contract.json` | 3 | 投影 `planning`、看板图节点、三端差异夹具 |
| 决策请求 | `config/agent-decision-request-contract.json` | 2 | 收件箱、动作桥、决策请求存储 |
| 资源证据 | `config/agent-resource-evidence-contract.json` | 1 | 投影 `resource_evidence`、资源面板、配额投影 |
| 能力描述符 | `config/agent-owner-capability-contract.json` | 1 | owner 卡片、路由说明、`Test-AgentOwnerCardSchema.ps1` |
| owner 卡片 | `config/agent-owner-card-contract.json` | 1 | 存储卡片 `config/agent-owner-cards.json`、漂移门禁 |

## 消费者约束

1. 消费者只使用上表声明的契约版本；版本不匹配时降级到空投影并在 `warnings` 中记录，不得静默猜测字段。
2. `extension_points` 中的扩展必须先登记在 `config/agent-collaboration-workspace-policy.json` 的 `extension_allowlist`，未登记的扩展被显式拒绝。
3. 投影、卡片、决策请求都是只读投影，不授予执行权、写面或工具闸门。
4. 消费者清单变更必须同步术语表与准入门禁，避免出现未登记的读取路径。

## 验证命令

- `scripts/Test-AgentWorkspaceConsistency.ps1`：契约 ↔ 策略注册 ↔ 投影 ↔ UI ↔ overlay 一致性。
- `scripts/Test-AgentWorkspacePolicy.ps1`：策略 v4、注册表、扩展白名单、动作标注与回滚提示。
- `scripts/Test-AgentOwnerCardSchema.ps1` / `scripts/Test-AgentOwnerCardDrift.ps1`：owner 卡片结构与漂移。
- `scripts/Test-AgentDecisionRequestStore.ps1` / `scripts/Test-AgentDecisionRecovery.ps1`：决策请求存储与崩溃恢复。
- `scripts/Compare-AgentWorkspaceSurfaces.ps1`：生成五面一致性报告 `.codex/project/collaboration-platform/consistency-report.json`。

## English summary

Use this inventory to trace each platform contract to its consumers and checks. Review both ends before changing a field or expanding an interface.
