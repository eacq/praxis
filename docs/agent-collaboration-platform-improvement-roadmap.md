# 智能体协作平台全域改进路线

[English summary](#english-summary) · 中文说明见下文。

## 目标与范围

本路线面向现有 Agent Collaboration Workspace、Global Experience Agent、
概念 Agent、specialist owner、受控 child Agent，以及演示端、后端
projection、CDP 验证器和原生融合端。目标不是增加一个平行控制器，而是把
已有经验 Agent 能力内化成可读、可规划、可恢复、可验证的工作台。

所有改进都遵守以下不变量：

- Global Experience Agent durable state、append-only events、accepted save
  point、Agent Relation Snapshot、child state 和 resource ledger 仍是真相源。
- 前端和原生端只消费同一份 `WorkspaceSnapshot` projection；Node/MCP 只做
  allowlist 和 typed action bridge，不重新生成业务判断。
- recommendation、next action、规划节点和预计资源都只是 projection；它们
  不授予 owner、写面、工具 gate、provider、安装、Git、发布或生产权限。
- 现有任务状态、Attempt 状态、子 Agent 生命周期和恢复语义保持兼容；新增
  字段先进入 contract，再同步 projection、演示端、CDP 和原生端。
- 每一阶段先在 `http://127.0.0.1:4173/` 验收，再做 CDP 测试端，最后才更新
  原生融合端；原生 overlay 只递增 revision，不覆盖已验证 release。

## 参考项目与可迁移机制

本轮不把外部项目当作待复制产品，而按机制归类：

| 机制组 | 参考项目/方法 | 可迁移到本平台的内容 | 保留边界 |
| --- | --- | --- | --- |
| Agent 对话与角色 | AutoGen、CrewAI、MetaGPT | 角色关系、任务上下文、产物与验收可见 | 消息层不成为权限层，不复制固定角色模板 |
| 状态图与恢复 | LangGraph、Temporal、Prefect、OpenHands | checkpoint、interrupt、Attempt、事件回放、恢复边界 | 不引入第二套 durable state 或外部运行时 |
| 工作流与节点 | ComfyUI、Dify、Flowise、Langflow、n8n | 节点、端口、连线、可复用子图、局部重跑、配置/执行分离 | 节点先是只读规划；任意代码执行和后台 autopilot 暂不开放 |
| DAG 与批处理 | Airflow、Dagster、Ray | 依赖、task instance、资源证据、有限并发、产物目录 | 不增加未测量的 child 并发，不强行资产化所有 Agent 工作项 |
| 长时协作 | Devin、SWE-agent、Cursor、Windsurf | 总纲、阶段摘要、验证和人工复核、上下文恢复 | 不继承封闭运行时或隐式自主修改 |
| 看板与命令入口 | Multica、Linear、GitHub Projects、Jira、Asana、VS Code | Work Item/Attempt 分离、多视图、command palette、状态转换、字段过滤 | 外部账号、项目模型和自动化不成为 GEA 真相 |
| 知识与关系 | Notion、Slack、Teams、LangChain | 信息单元、Attention、关系、tracing、execution log | 即时消息和知识库不取代 durable Agent state |
| 经验与技能演化 | Darwin Skill、SkillOpt、Pi Agent Harness、Oh My Codex/OMX、Matt Pocock Skills | search-before-store、离线沉淀、严格改进、可复用方法、可恢复 harness | 不安装上游运行时，不扩大 owner 或权限 |

## 全域评估

状态含义：`已有` 表示当前有可运行基础；`缺口` 表示应进入本轮路线；
`暂缓` 表示需要更多证据或独立授权。

### A. Optimization Assessment contract

当前已有短期/中期/长期三个 stage、decision、score、confidence、factor、
extension_points，但阶段判断主要由 projection 内的固定规则生成。

缺口与优化：

1. 增加 contract version、contract digest、assessment id、source snapshot、
   generated_at、freshness、provenance 和 evidence references。
2. 明确 `observed`、`estimated`、`inherited`、`derived` 四类证据，避免把
   资源估算、关系推导和真实测量混成同一种事实。
3. 为每个 stage 增加 `basis`、`gates`、`inherited_from`、`overrides`、
   `invalidated_by` 和 `next_review`，支持 root 到 child 的受控继承。
4. 扩展点从字符串列表升级为可发现的 descriptor：id、provider、input、
   output、status、evidence、cost class、authority boundary。
5. 增加 decision aggregation 语义：短期可逆试点不能自动推导长期采纳；
   中长期必须引用重复样本、失败恢复、权限风险和架构 gate。

验收：三端对同一 snapshot 的 contract version、stage id 顺序、decision、
score、confidence、owner、evidence 和 extension descriptor 做逐字段比较。

### B. Projection 与数据来源

当前后端已读取 durable state、events、relation snapshot、runtime source 和
resource evidence，并输出 workspace v3、task summary v2、planning v1、
optimization v1。

缺口与优化：

1. 将 assessment 从 `Get-AgentCollaborationWorkspace.ps1` 内的固定函数抽成
   可测试的 projection provider，保留兼容入口。
2. 为每个 Work Item 生成 scope-aware assessment，root、owner、concept、
   child 使用同一算法和同一字段，不因 shell 不同而重算。
3. 统一 projection envelope：snapshot id、source hashes、contract versions、
   degraded reasons、warnings 和 redaction status。
4. 对 malformed state、缺失 child state、旧 contract 和降级 runtime source
   实施确定性 fallback，并将 fallback 原因暴露给 UI/CDP。
5. 为 projection 增加 schema fixture、golden snapshot 和 cross-surface diff。

验收：同一输入快照经过 demo/native/CDP adapter 后，除 renderer/layout 字段
外，JSON 结构和值完全一致；禁止端内默认 stage 或默认 owner。

### C. Global Experience Agent 根控制面

当前 root 已具备 StartWork、Resume、Continue、StoreMemory、RouteOwner、
DelegateSubagent、CompleteSubagent、JoinSubagent、CompleteIteration 等操作。

缺口与优化：

1. 将当前任务目标、当前 phase、队列、保存点、资源、风险和阶段评估绑定为
   一个只读 task context envelope，减少各调用方自行拼接。
2. 为每次 root iteration 记录“事实、判断、动作、验证、失效条件”的摘要，
   供 Agent Task Summary 和 Optimization Assessment 共用。
3. 将短期/中期/长期判断接入 `ClassifyIntent`、`RetrieveContext`、
   `RouteOwner` 的 evidence-only 输出，不让 capability plan 变成授权。
4. 对长任务增加 checkpoint cadence、暂停/恢复原因和资源预算状态。

验收：Resume 后可恢复同一 assessment context；旧保存点可读取，新字段缺失
时仍安全降级；没有第二个 controller 或第二份状态真相。

### D. Concept Agent 与 specialist owner

当前有 5 个 concept Agent 和 23 个 specialist owner，owner connection 中已
定义 trigger、inputs、outputs、verification 和 handoff。

缺口与优化：

1. 为每个 owner 增加 capability descriptor：适用触发、非适用触发、输入、
   输出、成本级别、资源需求、验证器、回滚方式和下一 authority boundary。
2. 在 assessment 中显示“为什么选这个 owner/skill”，但只显示已注册、已验证
   的 redacted evidence。
3. 让 concept Agent 聚合 owner 证据而不复制 owner 结构；冲突时显示冲突和
   上游证据，不静默覆盖。
4. 把 skill evolution 的 harvest、mine、compose、score、gate、validate、
   adopt/revert 状态投影为可读的优化候选，不把候选显示成 active 能力。
5. 记录 owner 级短期试点、中期样本门槛、长期 architecture gate。

验收：从工作项可追溯到 owner、skill、capability descriptor、验证器和 gate；
缺失 descriptor 时显示 degraded，不凭名称猜测能力。

### E. Child Agent 生命周期

当前已有 DelegateSubagent、CompleteSubagent、JoinSubagent、CancelSubagent、
child state、merge status 和关系快照。

缺口与优化：

1. 子 Agent 从 parent 继承 assessment context 的只读基线，并声明实际覆盖的
   stage、evidence 和理由；没有证据不得覆盖父级判断。
2. 展示 child 的 bounded write surface、acceptance criteria、lease、attempt、
   merge verifier、restart-required 和 join 状态。
3. 将 child return 后的 parent re-evaluation 作为显式节点和事件，而不是只在
   timeline 里显示一行文字。
4. 增加 child 去重、取消、超时、恢复和局部重跑的 projection 语义；先支持
   只读建议，mutation 仍走现有 typed action。
5. 将 child 的资源消耗按 observed/estimated 分开汇总到父 Work Item。

验收：child 完成不自动代表 parent 完成；未 join 的 child 明确显示 pending；
重启后不会重复创建同一 bounded child。

### F. ComfyUI 式任务总纲与拆解

当前已有四阶段 planning、milestones、dependencies、skills、resource estimate、
PlanWorkItem 和 DecomposeWorkItem，但还不是节点图模型。

缺口与优化：

1. planning contract v2 增加 `graph`：nodes、ports、edges、groups、layout、
   graph version、provenance。
2. 节点字段至少包括 id、kind、title、status、owner、inputs、outputs、
   depends_on、acceptance、resource_estimate、attempt_ref、rerun_policy。
3. 支持可复用 subgraph/template：只复用规划结构和 capability descriptor，
   不复制 durable state、credential 或 owner authority。
4. 支持局部重跑边界：从失败节点恢复，标出受影响下游；不默认重跑已完成
   的不可逆或外部副作用节点。
5. 支持节点图、线性阶段、看板三种 renderer，共享同一 graph projection。
6. 增加“规划输入/执行输出”端口语义，避免把自然语言摘要当作可执行数据。

验收：一个已有任务可以重新规划、拆解、查看父子关系、查看节点当前阶段，
并在移动端不产生横向溢出；节点操作未通过 typed action 时不能改变 durable state。

### G. 任务摘要、导航与布局

当前已有 Agent Task Summary v2，包含 round、progress、stage、resources、
focus、blockers、outputs、acceptance；工作台已有 board、hub、optimization、
command console。

缺口与优化：

1. 摘要增加“当前阶段说明”和 graph current node，聚焦任务时置顶显示。
2. 将 summary、planning、assessment、resource evidence 统一放入 Work Item
   inspector 的稳定信息层级。
3. 明确 view navigation、task focus、optimization focus 的优先级和返回路径，
   防止 hub selection 遮住优化视图。
4. 每个视图提供 loading、degraded、empty、stale、permission boundary 状态。
5. 继续保留紧凑密度、键盘导航、command palette、桌面/移动多视口约束。

验收：真实窗口截图检查主要层级、可读性和遮挡；CDP 检查 visibility、rect、
bodyScrollWidth/clientWidth、聚焦切换和键盘路径。

### H. 资源、成本与性能

当前已有 task timing、resource ledger、time/tokens/memory/storage evidence，
并在 summary 里展示资源占用。

缺口与优化：

1. 统一 resource evidence contract，区分 observed、estimate、budget、quota、
   unavailable；记录 source、timestamp、scope 和 freshness。
2. 将 root、owner、child、node、projection、CDP、截图资源分层聚合，避免只
   展示总数而无法定位热点。
3. 为 stage decision 增加资源成本因子和最低质量阈值；资源不足时降级计划，
   不静默降低验证标准。
4. 使用 measured timing 评估 projection、渲染和 CDP 验证器，不凭体感优化。
5. 为 child 并发保留预算和 bounded concurrency；没有真实证据时暂不开放提升。

验收：资源值有来源和类型；估算不会被显示为实际占用；projection 失败时有
降级状态且不丢失 durable save point。

### I. 恢复、错误反馈与安全边界

当前已有 transport recovery、host recovery、error feedback ledger、restart-required、
Resume/Continue 和多个 action gate。

缺口与优化：

1. 将 restart-required、blocked、degraded、stale、inconclusive 标准化为跨端
   status vocabulary。
2. 将错误报告、修复尝试、验证结果和 assessment invalidation 关联起来。
3. 对节点局部重跑、child 取消、外部副作用和长期结构优化增加独立 rollback
   marker；推荐和规划不能触发 mutation。
4. 所有未知字段容忍必须有边界：未知 source field 可保留，未知 event payload
   不复制，未知 action 必须拒绝。

验收：三次重复失败时进入既定 architecture/error feedback 边界；不会无限重试、
不会重复 child、不会在 transport failure 时伪造完成。

### J. 四端一致性与质量门禁

当前已有演示端、Node/MCP bridge、CDP 验证器、原生 overlay 和单测，但 CDP
主要验证 DOM 与布局，尚需字段级 contract 对比。

缺口与优化：

1. 生成同一 fixture snapshot，分别喂给 backend、demo adapter、native adapter、
   CDP assertions，输出 canonical consistency report。
2. CDP 增加 contract version、field presence/value、stage order、owner、evidence、
   extension descriptor、graph nodes/edges 和 source hash 断言。
3. 每个视口保存 screenshot、metrics、DOM assertion、projection hash 和版本。
4. 验收顺序固定为 4173 demo、CDP test surface、native fusion；失败只修当前面，
   不跳过前置面。
5. 原生 overlay manifest、官方 ASAR hash、anchor、IPC allowlist 和 revision
   每次同步都验证，官方包保持不变。

验收：`1440x900`、`390x844` 至少通过；真实窗口截图与 CDP 指标同时存在；三端
一致性报告无稳定字段差异。

## 分阶段执行计划

### P0：基线与全域评估

产物：本路线、字段矩阵、fixture 输入、当前版本/哈希、风险清单。

检查：MCP/F-codex、同一 GEA session、项目 requirements/workflows、现有测试、
官方 overlay 版本和 git dirty boundary。

### P1：Contract 与 projection 基线

先更新 `agent-optimization-assessment-contract.json` 和
`agent-work-item-planning-contract.json`，再修改后端 projection：

- assessment envelope、source/provenance、evidence kind、stage inheritance；
- root/owner/concept/child 的 scope-aware assessment；
- ComfyUI 式 graph projection 的只读字段；
- canonical fixture 与 projection validator。

验收：PowerShell projection 测试和 golden snapshot 通过，未改变已有 action。

### P2：演示端工作台

- Work Item inspector 展示 task charter、summary、current node、graph、资源和
  assessment；
- 节点图/阶段列表/看板互相跳转；
- 节点聚焦、局部重跑建议、子 Agent evidence 和权限提示；
- 所有交互只调用现有或新增的 typed action bridge。

验收：先启动 `4173`，完成新建、计划、拆解、已有任务重规划、归档/恢复和优化
判断切换，保留桌面/移动截图。

### P3：CDP 验证器与一致性报告

- 从 projection 读取 contract version 和 canonical hash；
- 断言三阶段所有稳定字段和 evidence kind；
- 断言 graph node/edge/port、current focus、导航和布局；
- 保存多视口 metrics、screenshots 和 diff report。

验收：`1440x900`、`390x844`，无横向溢出、无聚焦遮挡、无误选页面。

### P4：原生融合端

- 只接入 P1/P2 已验证 projection 和 renderer adapter；
- 递增 overlay revision，保留旧 release；
- 验证内置入口、优化视图、任务聚焦、节点规划和资源展示；
- 做真实窗口截图，不只依赖 HTTP 或静态 DOM。

验收：官方 ASAR hash/anchor/IPC 仍通过，原生端字段与 demo 一致。

### P5：经验 Agent 与子 Agent 内化

- 把实际验证结果、资源成本、失败恢复和复用收益写入经验候选；
- 对 owner/skill 做一次 owner-internal self-iteration review；
- 对 child lifecycle 做 bounded replay、join/cancel/recovery 验证；
- 仅在 terminology admission、architecture iteration、error ledger 和回滚证据
  齐全后采纳可复用规则。

验收：经验候选与 active 能力分离；没有未授权 owner/structure/authority 变化。

### P6：长期演进候选

暂缓自动实施：真正的可视化 DAG 编辑器、节点代码插件、自动 provider 切换、
后台 autopilot、无限 child 并发、跨项目全局权重自动采纳。它们必须以 P1-P5
积累的真实样本、失效条件和独立 gate 为前提。

## 每阶段通用验收模板

- 数据：contract version、projection hash、stable fields、source/provenance。
- 生命周期：root/owner/concept/child、Attempt、save point、join/cancel/recovery。
- 视觉：真实窗口截图、桌面/移动视口、文字适配、无遮挡、无横向溢出。
- 安全：typed action、owner gate、unknown field/action、权限边界、回滚标记。
- 质量：单测、构建、HTTP bridge、CDP、UTF-8、错误反馈、术语准入。
- 交付：阶段报告、残余风险、下一 authority boundary、同一 GEA accepted save point。

## 当前阶段（2026-10-28）

平台进入「契约闭环 + 交互收尾」阶段，按 A–J 缺口复述当前状态：

- A（Optimization Assessment）：已落地 assessment contract v3（stage evidence/gates/inherited_from/overrides/invalidated_by、descriptor、aggregation 语义），投影与 UI 面板可读。
- B（projection/data source）：planning v3、decision request v2、resource evidence v1、owner capability v2、workspace policy v4 均已注册进 policy contract_registry，未注册契约按 `reject-with-explicit-error` 处理。
- C（GEA root control plane）：任务上下文、迭代摘要、证据简报的投影字段已具备。
- D（owner descriptor）：23 个 owner 的能力描述符 v2 与 owner 卡片（`agent-owner-cards.json`）由注册表派生，drift 门禁在跑。
- E（child lifecycle）：子项继承父评估的 `inheritance` 与 `child_return_requires_parent_re_evaluation` 信号已投影。
- F（graph）：planning graph v3（node/port/edge/current_node/rerun_policy）已投影并在检查器中渲染。
- G（summary/nav/layout）：检查器新增计划图、面包屑、资源证据、owner 理由、决策箱面板。
- H（resource evidence）：observed/estimated/unavailable 三态严格分离，不混算、不凭空补值。
- I（recovery/error/safety）：动作标注表（21 动作、危险动作确认）与终端态守护已生效。
- J（four-surface consistency）：一致性夹具 v1 + `Compare-AgentWorkspaceSurfaces.ps1`（11 surfaces / 0 mismatch）；CDP 字段级断言与双视口证据仍待补。

下一 authority boundary：CDP 验证、原生 overlay v1.85、经验内化（CP-6xx/CP-7xx/CP-8xx）。

## English summary

This roadmap groups planned improvements to the collaboration workspace and global agent. A roadmap item needs its own acceptance evidence before it can be counted as delivered.
