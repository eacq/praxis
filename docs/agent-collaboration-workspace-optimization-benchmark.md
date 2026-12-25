# 智能体协作工作台：分阶段优化基准与设计决策

[English summary](#english-summary) · 中文说明见下文。

本记录用于支撑 Agent Collaboration Workspace 的前后端迭代，不把外部产品的功能或权限模型直接复制进 Global Experience Agent。外部项目只提供交互、队列、持久化、评估和扩展边界的参考；当前仓库的 durable state、owner gate、typed action bridge 和人工复核边界优先。

## 基准扫描

| 项目/产品 | 参考面 | 对本工作台的可用启发 | 不直接继承的边界 |
| --- | --- | --- | --- |
| Multica | Work Item、Attempt、团队协作层级 | 任务与执行尝试分离，紧凑工作板 | 不复制第二个根控制器 |
| Microsoft AutoGen | 多 Agent 对话与角色 | 角色关系和消息上下文可投影 | 不让消息层成为权限层 |
| CrewAI | crew、task、process | 角色与任务编排的可读性 | 不把 process 变成新的 durable truth |
| LangGraph | 状态图、checkpoint、interrupt | 保存点、恢复点、人工中断 | 不引入第二套状态存储 |
| LangChain | runnable、middleware、tracing | 功能单元和中间层扩展接口 | 不把链路抽象当作 owner 权限 |
| MetaGPT | SOP、角色分工、产物流 | owner 产物和验收标准应可见 | 不采用固定软件公司角色模板 |
| OpenHands | 任务执行、工具循环、回放 | Attempt 和工具事件需要可审计 | 不复制其运行时和权限模式 |
| SWE-agent | issue 到代码修改的闭环 | 工作项目标、验证和修复反馈 | 不让代码 Agent 绕过项目 gate |
| Devin | 长时任务、计划和状态 | 长任务需要阶段性复核与恢复 | 不继承封闭运行时 |
| Dify | 工作流、应用、知识库、可视化 | 工作流与知识单元可组合 | 不把平台编排替代 GEA |
| Flowise | 可视化 LLM flow | 扩展点应允许后续接入评估器 | 不引入任意节点执行权限 |
| Langflow | 组件化 flow、参数面板 | 配置与执行分开，接口可发现 | 不开放任意生产写入 |
| n8n | 节点、触发器、执行历史 | 触发器、执行记录和失败重试可观察 | 不引入后台 autopilot |
| Temporal | durable execution、workflow history | durable session、事件和恢复语义 | 不改用 Temporal 作为新状态源 |
| Apache Airflow | DAG、task instance、retry | 任务实例、依赖和重试证据 | 不把工作台改成 DAG 编辑器 |
| Prefect | flow、task、state、observability | 状态、重试和运行来源展示 | 不自动扩大调度权限 |
| Dagster | asset、run、partition、catalog | 产物、运行和证据目录化 | 不把 Agent 工作项强行资产化 |
| Ray | actor、task、集群资源 | 资源证据和 bounded concurrency | 不增加未测量的子 Agent 并发 |
| GitHub Projects | board、field、view、automation | 看板、字段和视图切换 | 不把 GitHub 事件当 GEA 真相 |
| Linear | issue、cycle、triage、command menu | 快捷操作、队列和 triage 体验 | 不复制外部账号或项目模型 |
| Jira | workflow、status、approval | 状态转换和审批边界 | 不让 UI label 授权 mutation |
| Asana | project、task、inbox、timeline | 任务、收件箱和时间维度 | 不引入独立协作数据库 |
| Notion | database、page、relation、knowledge | 信息单元、关系和知识预览 | 不把知识库替代 durable Agent state |
| Slack | channel、thread、notification | Attention 和上下文入口 | 不把即时消息当生命周期控制器 |
| Microsoft Teams | team、channel、approval | 团队、复核和通知分组 | 不接管外部通讯权限 |
| VS Code | command palette、panel、extension point | 统一命令入口、面板和插件边界 | 不允许任意扩展执行 |
| Cursor | agent mode、composer、review | 任务聚焦和复核体验 | 不引入隐式自主修改 |
| Windsurf | flow、context、checkpoint | 上下文汇总和阶段性检查点 | 不继承供应商运行时 |
| ComfyUI | 节点图、可插拔执行器 | 评估器和权重策略可插拔 | 不引入任意节点代码执行 |

## 设计决策

1. **单一真相源**：前端只消费 `WorkspaceSnapshot`；后端投影只读 durable Agent state、append-only events、relation snapshot 和 runtime evidence。界面不直接写 durable state。
2. **版本化契约**：`config/agent-optimization-assessment-contract.json` 定义稳定字段、阶段、决策、因素和扩展点。未知字段可容忍，缺失 assessment 降级为空，契约语义变化必须提升版本。
3. **三阶段判断**：短期优先可逆试点，中期依赖重复任务和恢复证据校准，长期只提供延后/复核建议；建议不是授权，长期结构变化仍需架构迭代、回滚和人工 gate。
4. **前后端职责**：PowerShell projection 负责从当前证据生成可审计 assessment；React 负责展示和筛选；Node/MCP server 负责 allowlist、payload 校验与 typed action 转发，不重复生成判断。
5. **扩展能力**：通过 weight strategy、horizon provider、evidence provider、decision policy 和 evaluator 等扩展点接入新策略；扩展只能贡献证据/建议，不能扩展 owner、写面、工具 gate 或外部权限。
6. **兼容与验证**：既有 `Ctrl/Cmd+1..6` 视图快捷键保持不变；CDP 同时验证 demo endpoint、桌面/平板/移动视口、三阶段选择器和扩展列表；原生融合端只在这些验证完成后同步。

## 当前迭代范围

- 已完成：演示端 `optimization_assessment` projection 类型、三阶段视图、因素和扩展接口展示。
- 已完成：GEA workspace projection schema v3 与 assessment contract v1。
- 已完成：MCP/Node action bridge 的 `SaveWorkItem`、`RepairError`、`RepairErrorCluster` allowlist 与 payload 对齐。
- 已完成：CDP 对 `http://127.0.0.1:4173/` 的 endpoint 命名、三阶段断言和多视口检查。
- 待后续：将真实历史任务样本接入权重校准；在 CDP 通过后再同步原生融合 overlay；全局结构采纳仍走 terminology admission 与 architecture iteration gate。

## 当前实现状态（2026-10-28）

- 已完成：assessment contract v3、planning contract v3、decision request contract v2、resource evidence contract v1、owner capability contract v1、workspace policy v4。
- 已完成：plan store v2（幂等键、replay、v1→v2 自动升级）与 decision request store（New/Answer/Expire/List，回答不授予执行权）。
- 已完成：UI 决策箱与回答表单、计划图、面包屑、资源证据三态、owner 理由面板、待决策徽标；`npm run test:ui` 72 用例全绿。
- 已完成：`Sync-AgentCollaborationPlatformPlan.ps1` 计划清单→派生看板，`-Verify` 漂移 0。
- 待后续：CDP 字段级断言（contract_version/graph/evidence_kind/decision/digest）、双视口证据包、原生 overlay v1.85 同步。

## English summary

This benchmark compares staged changes to the collaboration workspace under recorded conditions. Keep design decisions, measured results and proposed follow-up work distinct.
