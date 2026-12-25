# 人机协作平台下一阶段实施方案（P0–P6）

[English summary](#english-summary) · 中文说明见下文。

- 状态：待批准
- 生成时间：2026-10-28
- 基线：`F:\codex`，HEAD `353ce58`，`VERSION` 2.1.1.0，未提交改动 2,209 个文件
- 机器可读清单：`.codex/project/collaboration-platform/plan.json`（88 项任务）
- 相关既有文档：[路线图](agent-collaboration-platform-improvement-roadmap.md)、[优化基准](agent-collaboration-workspace-optimization-benchmark.md)、[控制台设计](agent-collaboration-control-console-design.md)、[使用说明](agent-collaboration-workspace-usage.zh-CN.md)

---

## 0. 摘要

平台已经越过「看板」阶段：它有一套只读投影引擎（`agent\40-runtime\Get-AgentCollaborationWorkspace.ps1`，2,075 行、26 个快照函数）、5 份版本化契约、四个消费端（Web 9765 / Demo 4173 / Desktop / 原生 overlay）与 32 个门禁测试。

这一轮只读检查暴露的是三处结构性问题，而不是界面问题：

1. **真相不唯一**。canonical 运行时（`agent\40-runtime`）与旧副本（`projects\global-experience-agent-runtime-next\runtime`）同时存在，且两份各有更新；全仓仍有 **124 处**指向旧路径（config 69、agent 55）；仓库有 **2,209 个未提交改动**。任何「已验证」结论都带噪声。
2. **契约只落了一半**。assessment v2 与 planning v2 已经把 `inherited_from`、`overrides`、`evidence_kind`、`gates`、`graph` 等字段定义好，但投影里 4 个里程碑与 4 个阶段是**硬编码**、`dependencies` 恒为空、`resource_estimate` 全为 null、assessment 没有父子继承；CDP 断言里 `contract=18 / graph=0 / evidence_kind=0`。
3. **人机交接没有闭环**。`AskWorkItem` 只是拼一个字符串返回，决策没有 durable 记录；`attention_items` 由投影规则派生；人能「看」，不能「接」。

因此方案主线是：**先收口（P0），再契约（P1）→ 投影与动作（P2）→ Web 壳（P3）→ CDP（P4）→ 原生（P5）→ 内化（P6）**，并把方案本身落成平台里的 root + 9 个 workstream + 88 个叶子任务。

在定稿前，又按「整体不照搬、局部可借鉴」的原则核对了 6 个 GitHub 来源（A2A、LangGraph、OpenAI Agents SDK、MCP、SLSA、Stripe）：采纳的是**数据形状、状态机、幂等与溯源规则**，不引入它们的协议栈、运行时或存储（见 §4.1 与附录 C）。据此新增 14 项任务（原 74 项保持不变，现共 88 项）。

---

## 1. 现状诊断（证据）

### 1.1 能力矩阵

| 层 | 已有 | 证据 | 缺口 |
|---|---|---|---|
| 真相层 | GEA durable session + append-only events 是唯一执行真相 | `.codex/project/agent-sessions/global-experience-20261026T014119Z-fb4a706d/state.json`（7,528 B）+ `events.jsonl`（25,805 B） | 计划层与执行层的层级关系未写进任何契约 |
| 计划层 | `task-plans.json` 懒创建（当前不存在） | `Invoke-AgentCollaborationWorkspaceAction.ps1` 的 `Read-TaskPlanStore`/`Write-TaskPlanStore` | 无 schema 版本、无验收/依赖字段、无 layer 标注 |
| 契约层 | workspace policy v3（17,959 B）、assessment v2、planning v2、overlay v1.84、接口策略 | `config/agent-*.json` | 决策请求、资源证据无独立契约；评估/计划契约版本与投影行为不一致 |
| 投影层 | 26 个快照函数；warnings/fallback/malformed 降级齐全 | `Get-AgentCollaborationWorkspace.ps1` L63–1678 函数表 | 计划投影是合成数据（见 1.3） |
| 动作层 | 16 个 typed action、`commands.jsonl` 审计、写前读校验 | `scripts/Invoke-AgentCollaborationWorkspaceAction.ps1`（22,340 B / 400 行） | `AskWorkItem` 不持久化；无 `AnswerDecision`；`CreateWorkItem` 不接验收/依赖 |
| 界面层 | 25 个 UI 源文件；优化视图、检查器、关系图、命令台 | `agent\10-interfaces\codex-multica-shell\ui\src`（`workspace.ts` 2,523 行） | `node_modules` 缺失；dist 停留在 2026-08-15；决策箱/计划图/证据分层/状态词缺失 |
| 四端 | Web(9765，token 保护)、Demo(4173，vite)、Desktop、原生 overlay(v1.84，15 actions，投影只读) | `scripts/Start-AgentCollaborationWeb.ps1`、`Start-AgentCollaborationDemo.ps1`、`Start-CodexNativeCollaborationOverlay.ps1`、overlay manifest | 无跨端一致性夹具；CDP 未断言 graph/decision/evidence |
| 验收层 | 32 个 `Test-Agent*.ps1`；`Test-AgentCollaborationWorkspace.ps1` 55.2 KB / 393 行；CDP 1,566 行 | `scripts\`、`agent\10-interfaces\codex-multica-shell\cdp-verify.mjs` | 7 项预存在红项（见 1.6） |

### 1.2 运行时双副本

- 启动器 `scripts\Open-AgentCollaborationWorkspace.ps1` L15 与前置门 `agent\40-runtime\Invoke-GlobalExperienceAgent.ps1` L67 都指向 **canonical**。
- 旧副本 `projects\global-experience-agent-runtime-next\runtime\` 中 3 个文件与 canonical 同哈希，2 个文件**更新**：
  - `Invoke-GlobalExperienceAgentRuntime.ps1`：canonical 1,973 行（09-01 15:35），旧副本 1,997 行（09-01 15:41），旧副本多 24 行，涉及 `task_started_at` 解析与 `GEA_EXPERIENCE_CONTEXT` 处理；
  - `Get-AgentHarnessState.ps1`：canonical 08-17 04:08，旧副本 08-20 02:16。
- `runtime-next` 引用：config **69**（`agent-system.json` 29、`global-experience-agent-registry.json` 8、interface/loop/relation 各 4 等 15 个文件）、agent 树 **55**、scripts 0、docs 0。

### 1.3 计划投影是合成数据

`Get-AgentCollaborationWorkspace.ps1` 的 `New-WorkItemPlanning` 目前：

- 固定生成 4 个里程碑（scope→plan→execute→review）与 4 个阶段；
- `dependencies.blocked_by` 恒为 `@()`，`blocks` 恒空；
- `resource_estimate` 四个数值全为 null，`status='estimate'`；
- skills 由 owner 名映射推出；
- assessment 按 work item 逐个计算，没有 root/child 关系。

也就是说：契约允许的「人写的方案、依赖、验收、估算」在界面上并不存在。这是「看板不像任务管理」的直接原因。

### 1.4 人机交接缺口

- `Invoke-AgentCollaborationWorkspaceAction.ps1` 的 `AskWorkItem` 分支只校验问题长度并返回字符串（约 L268–272），没有写入任何 store。
- 没有「回答」动作，没有决策状态机，没有审计关联。
- 投影的 `attention_items` 是规则派生（过期、失败、待审等），无法承载「人已回答/已确认」的事实。
- 结果：平台能告诉人「这里需要关注」，但不能记录「人已经决定了什么、依据是什么、边界是什么」。

### 1.5 验收覆盖缺口

| 坐标 | 现状 |
|---|---|
| `cdp-verify.mjs` | 1,566 行；`contract=18`、`stage=56`、`viewport=25`、`screenshot=18`、`evidence_kind=0`、`graph=0` |
| 一致性 | 无 fixture、无跨端 diff 报告 |
| Web 单元测试 | `workspace.test.ts` 624 行，覆盖归一层；新组件无测试 |
| 原生 | `test-overlay-builder.mjs`（24,107 B）覆盖清单；无真实窗口断言 |
| 长跑 | `validate.ps1` 239 行、单次 30–50 分钟；无法在提交前快速全量跑 |

### 1.6 预存在红项（P0 清零，合并用户此前「单独清理」的诉求）

| 红项 | 根因 | 处置任务 |
|---|---|---|
| `scan_repository.py` | 未跟踪的运行时缓存目录被当成仓库文本扫描 | CP-114 |
| `Test-CodebaseMemoryProjectScope` | 全局缓存含 5 个未注册派生项目（worktree / rg-* 缓存） | CP-113 |
| `Test-AgentRelationEvolution` | 策略 source 仍指向旧 runtime 路径 | CP-106 |
| `Test-AgentLoopPolicy` | classifier / state reader 路径不一致 | CP-107 |
| 前置门资源清单 | `Invoke-GlobalExperienceAgent.ps1` 资源段仍列旧路径 | CP-108 |
| `Test-RepositoryTextEncoding` | 2 个超长路径目录 + 1 份非 UTF-8 文本 | CP-109 / CP-110 |
| `Test-SelfDeepCheckScopeCoverage` | error-feedback 账本 1,323 条中 5 条不完整（缺 related error 链接） | CP-111 / CP-112 |

---

## 2. 当初设想与现状的落差（对照路线图 A–J）

| 维度 | 设想 | 现状 | 任务 |
|---|---|---|---|
| A 证据分级 | 结论带 observed/estimated/inherited/derived/unavailable | 字段有定义，CDP 无断言 | CP-303/305/601 |
| B 范围化评估 | root/owner/concept/child 分层，child 继承父级 | 每项独立计算，无继承 | CP-203/304 |
| C 任务上下文 | 迭代摘要 + 仅证据简报进入分类/路由 | 无 envelope | CP-208/803 |
| D 负责人能力 | 能力描述符解释「为什么选它」 | owner connections 13 字段，无 non-trigger/cost/rollback | CP-205/307/506 |
| E 子 Agent 内化 | 子完成 ≠ 父完成，父必须显式重评 | 只有布尔声明 `child_return_requires_parent_re_evaluation` | CP-801 |
| F 计划图 | 节点/端口/边/布局/版本/本地重跑 | 4 个固定节点，无端口边语义 | CP-204/303/503 |
| G 呈现 | 当前节点置顶、稳定层级、空/降级/陈旧态 | `current_node` 有类型无渲染 | CP-504/507/508 |
| H 资源 | observed/budget/estimate/quota/unavailable + 来源时间戳 | 估算全 null，无契约 | CP-202/305/505 |
| I 状态与回滚 | restart-required/blocked/degraded/stale/inconclusive | 词只存在于测试数据 | CP-507 |
| J 四端一致 | 一份夹具 → 三端 → CDP 字段级断言 | 无夹具无报告 | CP-209/601–605 |

---

## 3. 目标模型

```
人类（唯一授权者）
  └─ Decision Request（提问/选项/截止/证据） ──► 人回答 ──► 记录（answer + evidence + 边界）
Truth    GEA durable state + events + save point + resource ledger        （唯一执行真相）
Plan     task-plans.json（显式 layer=planning，只由 typed action 写）      （唯一计划真相）
Contract assessment v3 · planning v3 · decision-request v1 · resource-evidence v1 · owner-capability v2
Project  26 个只读快照（缺字段降级、digest 稳定、图由里程碑派生）
Surface  Web 9765 · Demo 4173 · Desktop · Native overlay v1.85
Verify   32 个 Test-Agent* + CDP 字段断言 + 跨端一致性报告 + validate.ps1 ×2
```

### 六条不变式

1. GEA durable state 是唯一执行真相；计划层只能标注自身为 planning，不能冒充执行状态。
2. 决策回答永远不等于授权；任何副作用仍需 typed action、审计与回滚边界。
3. 图是投影而非工作流引擎；未知动作拒绝，未知字段降级，不静默接受。
4. 估计不是测量；observed 必须有 source + timestamp，否则降级为 estimated 或 unavailable。
5. 三端字段语义一致；新增字段必须同时进入夹具、投影、CDP。
6. 官方 Codex ASAR 不修改；overlay 仅在 CDP 通过后重建，旧 release 目录保留可回滚。

---

## 4. 设计决策（D1–D12）

| # | 决策 | 理由 | 被否替代 | 回滚 |
|---|---|---|---|---|
| D1 | canonical = `agent\40-runtime`；把旧副本多出的 24 行逻辑并入 canonical；旧目录改名 `projects\global-experience-agent-runtime-archive\` 并写 `ARCHIVE-MANIFEST.json`（SHA-256/日期/原因） | 启动器与前置门已在用 canonical；删除会丢历史证据 | 反向以旧副本为准（与 55 处 agent 引用冲突） | 改回目录名即可，无删除 |
| D2 | 新增 `Test-AgentRuntimePathCanonical.ps1`：config/agent/scripts 内 `runtime-next` 计数必须为 0（白名单：docs 历史、archive manifest、迁移记录） | 让「双副本复活」在门禁层不可能通过 | 人工 review | 删除测试即回退 |
| D3 | 计划层 schema v2：work item 增加 `planning` 块（charter/milestones/depends_on/acceptance/estimate），经新动作 `SetWorkItemPlan` 写入；投影优先用真实方案，缺失时回退现有 4 阶段合成 | 契约已定义字段，缺写入通道；回退保证旧数据不炸 | 另开独立计划库（双源） | 回退逻辑独立，可单独关 |
| D4 | 新增 `config/agent-decision-request-contract.json` + store `decision-requests.json`；`AskWorkItem` 改为持久化；新增 `AnswerDecision` | 人机交接核心缺口 | 复用 attention_items（只读派生，无法承载回答） | store 可删、动作可移除 |
| D5 | assessment 契约升 v3：`inheritance`（child 继承父阶段/因子）+ `aggregation`（root 汇总子项）；覆盖必须 `evidence_kind≠unavailable` | 契约已有字段名但无规则；内化需要 | 每层独立评估（无法回答根目标整体如何） | v2 仍被接受 |
| D6 | planning 契约升 v3：`graph.node_kinds`（scope/plan/milestone/execute/review/child）、`derivation`（milestones→nodes）、`rerun_policy` 枚举（bounded-local / gate-required）、端口/边语义 | 让计划图可验收而非装饰 | 手写图（与 milestone 双源） | 投影仍输出 v2 形状 |
| D7 | 新增 `config/agent-resource-evidence-contract.json`：observed/estimated/budget/quota/unavailable + source/timestamp/scope/freshness/aggregation | 资源面板现在全是 null，决策需要成本证据 | 直接读 ledger（无契约、无法跨端） | 契约停用，投影降级 |
| D8 | owner capability descriptor v2：`non_triggers[]`/`cost_class`/`resource_needs`/`verifier`/`rollback`/`next_authority_boundary` | 「为什么选这个 owner」目前不可解释 | 写进 README（不可验证） | 字段可选，缺省即旧行为 |
| D9 | 一致性夹具 `config/agent-workspace-consistency-fixture.json`（root+child+owner+error+decision+degraded）+ `scripts/Compare-AgentWorkspaceSurfaces.ps1` 输出 `consistency-report.json` | 三端口径无人验证 | 只测 Web（原生裸奔） | 报告只读，可停用 |
| D10 | CDP 增加字段级断言（contract_version/graph/evidence_kind/decision/consistency/source hash），断言数 ≥45 | 现有 `graph=0` 无法证明新契约 | 手工截图 | 断言可分文件开关 |
| D11 | overlay 仅在 CDP 全绿后升 v1.85；官方 ASAR 不动；旧 release 保留 | 路线图硬约束 | 先做 overlay（会把坏投影装进宿主） | 切回上一 release |
| D12 | 收口分 4 个白名单本地提交（skills / runtime / platform / docs），不 push、不打 tag | 2,209 个改动是最大噪声源；提交可逆 | 一次性全量提交（无法 review） | `git revert` / `reset --soft` |

### 4.1 借鉴来源与决策映射

> 原则：只借局部机制，不借协议栈。每条都写明「采用什么 / 明确不采用什么」。

| 决策或任务 | 主要借鉴 | 采用 | 明确不采用 |
|---|---|---|---|
| D3 计划层 v2、CP-120 | SLSA v1.0 provenance | 输入分 `externalParameters`（人给）与 `internalParameters`（系统派生）；依赖以 `uri + sha256` 记入 `resolvedDependencies` | 不建签名或 attestation 基础设施 |
| D4 决策请求、CP-211/212/213 | A2A 的 `INPUT_REQUIRED`/`AUTH_REQUIRED` 与终止态不可再写；OpenAI Agents SDK 的 approve/reject interruption、RunState 序列化 | 决策状态机 + 稳定 ID + 回答不扩权 + 服务端为真相 | 不实现 A2A wire protocol，不用 JSON-RPC 传输 |
| CP-401/402、CP-213 | LangGraph `interrupt()` / `Command(resume=...)` | 决策点即「暂停-恢复」；恢复会重放所在步骤 ⇒ 决策前的副作用必须幂等；按稳定 ID 配对而不是按调用下标 | 不引入 checkpointer 存储层 |
| CP-213/218 | Stripe idempotency | 客户端生成 ≤255 字符幂等键；同键异参报错；首次结果回放；过期窗口后失效 | 不做自动 prune 基建，过期只标 `expired`，不删证据 |
| D8 owner descriptor、CP-216/217 | A2A AgentCard | `skills[{id,name,tags}]` + `capabilities` + `version` + 权限边界；按信任级别展示细节 | 不发布 `.well-known/agent-card.json`，不做远端发现 |
| D7 资源证据、CP-312 | SLSA ResourceDescriptor + OTel GenAI span 语义 | 每个 attempt 一条溯源块（输入/环境/依赖 digest/起止时间）；资源证据带 `uri` 或 `digest` | 不导出 OTLP，不建遥测后端 |
| CP-214/215、CP-607 | MCP `ToolAnnotations` | 19 个 typed action 标注 `readOnly/destructive/idempotent/openWorld`；destructive 必须给回滚线索；标注只是 hints，仍以门禁为准 | 不把标注当授权依据 |
| CP-310/311 | A2A Task/Artifact/Part | 工作项=Task、尝试=run、产物=Artifact（parts + digest）；终止态不可再编辑 | 不做跨 Agent 任务转发 |

---

## 5. 阶段、批次与退出条件

| 阶段 | 目标 | 批次 | 退出条件 |
|---|---|---|---|
| P0 收口 | 单一真相 + 门禁转绿 + 4 个提交 | A（串行单写者） | `validate.ps1` 连续两次 0 红；旧路径引用 0；7 项红项清零；`git status` 干净 |
| P1 契约 | 5 份契约 + 计划清单 schema | B（契约 ∥ 清单 ∥ `npm ci` 预备） | 术语准入 drift 0；v3 兼容矩阵有测试；88 任务可校验 |
| P2 投影与动作 | 计划层 v2、图派生、继承、资源、决策、5 个新动作 | C（投影 ∥ 动作 ∥ UI） | golden 快照 + `Test-AgentCollaborationWorkspace` 新断言全过 |
| P3 Web 壳 | 决策箱、计划图、证据分层、状态词、响应式 | C（与 P2 并行） | `npm run check/test:ui/build:ui` 全绿 |
| P4 CDP | 字段断言 + 双视口截图 + 一致性报告 | D（串行于 P2/P3） | 断言 ≥45 全过；报告 0 差异 |
| P5 原生 | overlay v1.85 | D（CDP 绿后） | 真实窗口截图 + IPC/只读/未知动作拒绝 |
| P6 内化 | 父子重评、经验回灌、迭代契约、双绿复跑 | E | 迭代契约含新证据项；validate ×2 全绿 |

---

## 6. 任务拆解（88 项）

> 验收命令统一在 `F:\codex` 下运行：`pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\<name>.ps1`。
> 「写作用域」用于并行时防冲突。

### CP-100 收口与单一真相（P0，20 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-101 | 冻结基线快照 | `.codex/project/collaboration-platform/baseline-<ts>.json`（HEAD/VERSION/改动数/各测试 last-result） | — | 含 `head=353ce58`、`change_count=2209` |
| CP-102 | 合并旧副本 24 行逻辑进 canonical | 两文件 diff + 变更说明 | CP-101 | canonical 含 `task_started_at_input_source`、`GEA_EXPERIENCE_CONTEXT`；前置门 smoke `status=passed` |
| CP-103 | 旧副本归档 | `global-experience-agent-runtime-archive\` + `ARCHIVE-MANIFEST.json` | CP-102 | 目录存在、哈希匹配、原路径不存在 |
| CP-104 | 路径收敛 124 处 | config 69 / agent 55 改为 `agent\40-runtime` | CP-103 | `Select-String runtime-next` = 0（白名单外） |
| CP-105 | 新增路径门禁 | `scripts/Test-AgentRuntimePathCanonical.ps1` | CP-104 | `stale_refs=0`；坏样本会抛错 |
| CP-106 | 修 relation evolution | policy source 指向 canonical | CP-104 | `Test-AgentRelationEvolution` passed |
| CP-107 | 修 loop policy | classifier/state reader 路径一致 | CP-104 | `Test-AgentLoopPolicy` passed |
| CP-108 | 修前置门资源清单 | 资源段改 canonical 路径 | CP-104 | 前置门 smoke passed |
| CP-109 | 长路径目录处置 | 2 个目录移入归档 + manifest | CP-101 | 编码测试不再报路径超限 |
| CP-110 | 非 UTF-8 文本归一 | 1 份文档转 UTF-8 无 BOM | CP-101 | 编码测试 passed |
| CP-111 | 错误账本 5 条溯源 | 溯源报告 | CP-101 | 列出 5 个 id 与生成时间 |
| CP-112 | 错误账本处置 | 只补证据字段，不改正文 | CP-111 | `Test-SelfDeepCheckScopeCoverage` passed |
| CP-113 | codebase-memory 缓存清理 | 导出清单后删除 5 个派生缓存 | CP-101 | `Test-CodebaseMemoryProjectScope` passed |
| CP-114 | 扫描排除项 | `.codex/project/repository-scan-excludes.json` + 接入 | — | scan 0 命中；秘密扫描仍生效 |
| CP-115 | 提交批次 1：skills | 1,078 文件 | CP-101 | `git show --stat` 仅 skills 路径 |
| CP-116 | 提交批次 2：runtime 收口 | agent/config/scripts 相关 | CP-104 | 仅相关路径 |
| CP-117 | 提交批次 3：平台契约/投影/UI | 平台改动 | CP-116 | 仅 config/scripts/agent/10-interfaces |
| CP-118 | 提交批次 4：文档与知识 | docs/knowledge-vault | CP-117 | 仅这两处 |
| CP-119 | 双绿复跑 | 两次后台 validate 日志 | CP-115–118 | 两次 `[exit 0]`、0 失败项 |
| CP-120 | 变更溯源记录 | `scripts/New-AgentChangeProvenance.ps1`：输入分人给/系统派生，依赖记 `uri + sha256`，运行段记起止与生成者 | CP-101 | 基线/归档/合并三类动作各产出一份；schema 校验 passed |

### CP-200 契约闭环（P1，19 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-201 | 决策请求契约 v1 | `config/agent-decision-request-contract.json` | CP-104 | 新 `Test-AgentDecisionRequest.ps1` passed |
| CP-202 | 资源证据契约 v1 | `config/agent-resource-evidence-contract.json` | CP-104 | 五类 evidence_kind 与聚合规则有测试 |
| CP-203 | assessment 契约 v3 | inheritance + aggregation + 兼容声明 | CP-201 | v2 样本仍通过；摘要记录 digest |
| CP-204 | planning 契约 v3 | node_kinds / derivation / rerun_policy / 端口边 | CP-201 | 图校验器通过（无环、可达） |
| CP-205 | owner capability v2 | 扩展 `config/agent-owner-connections.json` | — | `Test-AgentOwnerConnections` 断言新字段 |
| CP-206 | workspace policy v4 | surfaces/decisions/consistency/19 actions | CP-201–205 | 策略 schema 校验 passed |
| CP-207 | 计划清单 schema 提升 | `config/agent-collaboration-platform-plan.json` | CP-204 | 88 任务、依赖无环 |
| CP-208 | 术语与消费契约 | 6 个新术语 + consumer marker | CP-206 | `Test-SkillTerminology` passed |
| CP-209 | 一致性夹具 v1 | `config/agent-workspace-consistency-fixture.json` | CP-203–205 | `Compare-AgentWorkspaceSurfaces.ps1` 可跑 |
| CP-210 | 术语准入刷新 | controller `-SkipReviewRefresh -Apply` | CP-208 | drift 0，admission record 落盘 |
| CP-211 | 决策状态机 | `requested → input-required → answered / rejected / expired / superseded`；终止态不可再回答 | CP-201 | 非法迁移被拒；终止态拒收（A2A 语义） |
| CP-212 | 决策负载形状 | 请求含 `kind/payload/related_action/related_attempt`；回答含 `approve\|reject\|edit + reason` | CP-211 | schema 测试；reject 必带 reason |
| CP-213 | 幂等键 | 非幂等动作（Create/Plan/Decompose/AnswerDecision）要求 `idempotency_key` | CP-212 | 同键同参回放首次结果；同键异参报错（Stripe 语义） |
| CP-214 | 动作标注表 | 19 个 typed action 的四类标注写入 policy v4；destructive 必带 `rollback_hint` | CP-206 | 19×4 齐全；缺回滚线索即失败（MCP hints） |
| CP-215 | 破坏性动作确认 | Web/native 对 destructive 动作二次确认并显示标注徽标 | CP-214、CP-502 | UI 测试；CDP 断言徽标可见 |
| CP-216 | owner 卡片 v2 | AgentCard 形：`name/description/version/skills[{id,name,tags}]/capabilities/authority_boundary` | CP-205 | schema 测试；与 module-registry 一致 |
| CP-217 | 卡片派生与漂移 | 由 registry + subskills 派生，配 `Test-AgentOwnerCardDrift.ps1` | CP-216 | drift=0；手改被门禁抓住 |
| CP-218 | 决策留存与过期 | 保留策略 + `expired` 迁移（窗口可配，只标不删） | CP-211 | 过期测试；证据仍可读 |
| CP-219 | 崩溃恢复测试 | 进程被杀后待决策可恢复，回答仍可用 | CP-218 | kill→重启→pending 仍在；回答成功 |

### CP-300 投影（P2，12 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-301 | 计划层存储 v2 | store schema + `SetWorkItemPlan` + 旧记录兼容 | CP-204 | 旧 store 不炸；新记录含 `planning.layer` |
| CP-302 | 投影用真实方案 | 优先 store 的 milestones/deps/acceptance，缺失回退 | CP-301 | 夹具 root 显示 6 个自定义里程碑 |
| CP-303 | 计划图 v3 派生 | nodes/ports/edges/groups/layout/current_node/rerun_policy | CP-302 | 节点数与里程碑一致；边可追溯 depends_on |
| CP-304 | assessment 继承 | child 继承父阶段，overrides 需证据 | CP-203 | 夹具 child 有 `inherited_from` |
| CP-305 | 资源证据聚合 | scope→owner→item→root + freshness | CP-202 | root 含 observed/estimated/unavailable |
| CP-306 | 决策请求投影 | 合并 store + attention 联动 | CP-201 | 待决策项带 `decision_id` |
| CP-307 | owner 理由投影 | `planning.owner_rationale` | CP-205 | 含 triggers/cost_class/verifier |
| CP-308 | 确定性 | 两次运行除 `generated_at` 外 digest 一致 | CP-303–307 | 测试比较 `state_digest` |
| CP-309 | 投影测试扩展 | `Test-AgentCollaborationWorkspace.ps1` +120 行断言 | CP-306 | 新断言全过；旧断言语义不变 |
| CP-310 | 产物模型 | 工作项/尝试增 `artifacts[{artifact_id,uri,digest,parts}]`；完成态需产物或显式 `none` | CP-301 | 完成态校验；digest 可被 CDP 读取 |
| CP-311 | 终止态规则 | `completed/failed/canceled/rejected` 后拒绝计划编辑；重开要 reason + 新 attempt | CP-310 | 非法迁移拒绝；重开留痕 |
| CP-312 | 尝试溯源块 | 每次 attempt 记 `provenance`（输入/环境/依赖 digest/起止），缺失降级 `unavailable` | CP-202 | 每条 attempt 有 provenance；缺省不伪造 |

### CP-400 动作桥（P2，5 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-401 | `AskWorkItem` 持久化 | 写 `decision-requests.json` + 审计 | CP-201 | 调用后 store 有 requested 记录 |
| CP-402 | `AnswerDecision` | 记录 answer/evidence/by/at，声明非授权 | CP-401 | 状态 answered；动作未扩权 |
| CP-403 | `CreateWorkItem` 扩参 | `-AcceptanceCriteria`/`-DependsOn`/`-Milestones` | CP-301 | 创建后投影有依赖与验收 |
| CP-404 | 三端动作白名单同步 | overlay / web-service / native-service / server zod | CP-402 | 未知动作仍拒绝（负测） |
| CP-405 | 动作桥测试 | `Test-AgentWorkspaceActions.ps1`（幂等/CAS/审计） | CP-404 | 重复调用不产生重复记录 |

### CP-500 Web 壳（P3，10 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-501 | 恢复依赖 | `npm ci`（约 300 MB） | 假设 A4 | `node_modules` 就绪 |
| CP-502 | 决策箱 | 展示决策请求 + 回答表单 + 非授权提示 | CP-306 | vitest ≥4 例 |
| CP-503 | 计划图渲染 | nodes/edges/current_node/rerun 徽标 | CP-303 | 快照测试 + 截图 |
| CP-504 | 当前节点置顶 | 检查器头部 stage/node 面包屑 | CP-303 | 组件测试 |
| CP-505 | 资源证据分层 | 四态徽标 + 来源提示 | CP-305 | 组件测试 |
| CP-506 | owner 理由面板 | 「为什么是它」 | CP-307 | 组件测试 |
| CP-507 | 状态词渲染 | 五种状态 + 空/陈旧态 | CP-306 | 六态视觉测试 |
| CP-508 | 响应式与快捷 | 1440×900 / 390×844 + 命令面板 | CP-507 | 两视口无横向溢出 |
| CP-509 | UI 测试 | 新增 ≥20 例 | CP-502–508 | `npm run test:ui` 全绿 |
| CP-510 | 构建与清单 | dist 单文件 + 哈希入 manifest | CP-509 | `build:ui` 成功 |

### CP-600 CDP（P4，7 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-601 | 字段断言 | contract_version/graph/evidence_kind/decision/digest | CP-309 | 断言数 ≥45 |
| CP-602 | 交互断言 | 决策回答、节点聚焦、rerun 徽标 | CP-502–503 | 每项截图 + 事件 |
| CP-603 | 双视口证据 | 两视口截图 + metrics + hash | CP-508 | 每视图 2 张 |
| CP-604 | 一致性断言 | 读 consistency-report，差异 0 | CP-209 | `mismatch=0` |
| CP-605 | 负测 | 缺字段降级、未知动作拒绝、陈旧时间戳 | CP-601 | 3 个负例 passed |
| CP-606 | 证据包 | `cdp-<ts>/` + manifest | CP-603–605 | 可独立复核 |
| CP-607 | 新语义断言 | 标注徽标、产物 digest、终止态错误、决策过期态 | CP-606 | 4 类新增断言；3 个负例过 |

### CP-700 原生 overlay（P5，5 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-701 | 页面源重生成 | native-page-source 更新 | CP-606 | 构建无警告 |
| CP-702 | manifest v1.85 | revision/hash/channels/19 actions | CP-701 | `test-overlay-builder.mjs` passed |
| CP-703 | release 构建 | 新 release 目录 | CP-702 | 哈希匹配；旧目录保留 |
| CP-704 | 真机验证 | 启动 + 窗口截图 + IPC + 只读 + 未知动作拒绝 | CP-703 | 截图可判读；IPC 4 通道 |
| CP-705 | 回滚记录 | 回滚步骤与旧 release 指针 | CP-704 | 含一条可执行回滚命令 |

### CP-800 内化与经验（P6，6 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-801 | 子→父重评信号 | 投影事件 + UI 提示 | CP-304 | 子项完成后父项状态变更可见 |
| CP-802 | owner 自评试用 | 候选经验记录 | CP-307 | 候选经验含证据与回滚点 |
| CP-803 | 迭代契约更新 | decision 证据 / 一致性报告 / CDP 证据 | CP-606 | 契约测试 passed |
| CP-804 | 文档与知识 | 路线图/基准/控制台/使用说明更新 | CP-803 | 四份文档更新且术语合规 |
| CP-805 | 双绿复跑 | 两次 validate + 术语 drift 0 | CP-804 | 全绿 |
| CP-806 | DSH 同步（如需） | 触及 skills 时同步 | CP-805 | 26 个技能哈希一致 |

### CP-900 方案自身的任务管理落地（P1–P2，4 项）

| ID | 任务 | 交付 | 依赖 | 验收 |
|---|---|---|---|---|
| CP-901 | 清单落盘 | 88 任务写入 manifest（验收命令/写作用域/批次） | CP-207 | 校验器 passed |
| CP-902 | 同步脚本 | `scripts/Sync-AgentCollaborationPlatformPlan.ps1`（dry-run / `-Apply` / `-Verify`） | CP-901 | 二次 `-Apply` 不产生重复项 |
| CP-903 | 看板派生 | `docs/agent-collaboration-platform-plan.md` 由清单生成 | CP-902 | `-Verify` drift=0 |
| CP-904 | 门禁登记 | 加入 `validate.ps1` 与 policy verification | CP-903 | validate 调用到新测试 |

---

## 7. 方案如何进入平台任务管理（不造假）

- **清单即真相**：88 项任务的唯一来源是清单文件；本文档与看板由它派生，`-Verify` 可校验 drift。
- **树形工作项**：root `CP-000` → 9 个 workstream（CP-100…900）→ 88 个叶子；叶子的验收命令进 `acceptance_criteria`，依赖进 `planning.dependencies`，层级用 `parent_id`。
- **只走 typed action**：同步脚本调用 `SetWorkItemPlan`/`CreateWorkItem` 的同一实现写 `task-plans.json`，并写 `commands.jsonl` 审计；不直接改 GEA durable state。
- **幂等**：任务 ID 作为 `settings.labels` 中的 `plan_task_id`，重复运行只更新不新增。
- **验收**：`Sync-... -Verify` → `drift=0`；投影里 `CP-000` 可见 9 个后代，叶子带依赖与验收命令；`Test-AgentCollaborationPlatformPlan.ps1` passed。
- **首次真实用例**：CP-000 的第一个决策请求用新机制发起（「全量 P0–P6」vs「先做 P0–P2」），回答落入 decision store，作为该机制的首个证据。

---

## 8. 验收矩阵

| 命令 | 期望 |
|---|---|
| `scripts\validate.ps1`（×2，后台，单次 30–50 min） | exit 0，0 失败项 |
| `scripts\Test-AgentCollaborationWorkspace.ps1` | passed（含 CP-309 新断言） |
| `Test-AgentChildAttemptQueue.ps1` / `Test-AgentRuntimeSourceAdapter.ps1` / `Test-AgentCollaborationCentralEntry.ps1` | passed |
| `scripts\Test-AgentRuntimePathCanonical.ps1` | `stale_refs=0` |
| `scripts\Compare-AgentWorkspaceSurfaces.ps1` | `mismatch=0` |
| `cdp-verify.mjs` | 断言 ≥45、双视口截图、证据包生成 |
| `npm run check && npm run test:ui && npm run build:ui` | 全绿，dist 哈希记录 |
| `test-overlay-builder.mjs` + overlay 启动 | passed；窗口截图 + IPC 验证 |
| `Sync-AgentCollaborationPlatformPlan.ps1 -Verify` | `drift=0` |
| `git status --porcelain` | 仅预期改动；4 个本地提交存在 |

---

## 9. 风险与回滚

| # | 风险 | 处置 |
|---|---|---|
| R1 | `npm ci` 无网络 | P3 标记 `blocked:network`；P0–P2/P4 继续；UI 用现有 dist 对照 |
| R2 | 提交混入秘密/缓存 | 提交前只扫已跟踪文件；逐批 `git show --stat` 复核 |
| R3 | 运行时合并回归 | 合并前备份两文件；前置门 smoke + 会话恢复测试；失败即改回归档名 |
| R4 | 契约 v3 破坏旧样本 | 兼容声明 + 旧 fixture 回归；失败即回退版本号 |
| R5 | validate 长跑 | 后台 job + 分段日志；不并发 |
| R6 | 端口冲突（4173/9765/9764） | 启动器已有健康检查；换端口并记录 |
| R7 | overlay 重建失败 | 旧 release 保留；manifest 指回旧版 |
| R8 | 改错历史证据 | 只补证据字段不改正文；改动前备份 `.codex/errors` |

---

## 10. 假设（批准即视为接受）

- **A1 提交授权**：允许 4 个本地提交（不 push、不打 tag、可 revert）。若拒绝，P0 降级为「快照 + manifest，不提交」。
- **A2 缓存清理**：允许导出清单后删除 5 个未注册的 codebase-memory 派生缓存（可重建）。
- **A3 归档而非删除**：旧 runtime 副本与长路径目录只改名归档，不删除。
- **A4 联网**：允许 `npm ci`（约 300 MB）与一次 CDP Chrome 启动。
- **A5 端口/进程**：允许占用 4173/9765/9764，启停本地服务。
- **A6 边界**：不改官方 Codex ASAR，不引入第二控制器，不改 GEA durable state 结构。

---

## 11. 非目标（本轮不做）

DAG 可视化编辑、子图编写 UI、自动执行 next_actions、自动 provider 切换、无限子 Agent 并发、操作系统级窗口控制、把历史证据改写成「已解决」、跨仓库合并。

---

## 12. 执行编排

- **Batch A（P0，串行单写者）**：config/agent 是热点，一次一人写。
- **Batch B（P1，3 人并行）**：契约（CP-201–206）∥ 清单（CP-207/901–904）∥ `npm ci`（CP-501）。
- **Batch C（P2+P3，3 人并行、写作用域不相交）**：投影（CP-301–309）∥ 动作（CP-401–405）∥ UI（CP-502–510）。
- **Batch D（P4→P5 串行）**：CDP → overlay。
- **Batch E（P6 + 终验）**：内化 + 两次全量门禁 + 术语刷新。
- 每批结束：`-Verify` 清单状态 + 提交/证据 + 红绿汇报。

---

## 13. 交付物与完成定义

交付物：

1. 契约 5 份 + 夹具 2 份；
2. 投影升级（计划层 v2、图 v3、继承、资源、决策）+ 5 个动作；
3. Web 壳（决策箱/计划图/证据分层/状态词）+ dist 哈希；
4. CDP 断言 ≥45 + 证据包 + 一致性报告；
5. overlay v1.85 + 回滚说明；
6. 计划清单 + 同步脚本 + 看板 + root/9 workstream/88 叶子工作项；
7. 两次 `validate.ps1` 绿证 + 4 个本地提交。

完成定义（DoD）：

- 单一真相：`stale_refs=0`、旧副本归档、4 个提交、`git status` 干净；
- 契约落地：v3 契约有测试、术语 drift 0、清单 88 项校验通过；
- 人机交接：决策请求 durable 生命周期、回答不扩权、UI 可回答、CDP 覆盖；
- 四端一致：一致性报告 0 差异、CDP 断言 ≥45、双视口截图；
- 门禁：`validate.ps1` 连续两次 0 红；
- 任务管理：`Sync-... -Verify` drift 0，看板可见 root+9+88 及依赖与验收。

---

## 附录 A：证据来源

本轮只读检查执行过（全部在 `F:\codex`）：

- `git log/status/tag`、`VERSION`、`module-registry.json`；
- 逐文件对比 `agent\40-runtime` 与 `projects\global-experience-agent-runtime-next\runtime`（SHA-256、行数、mtime）；
- `Select-String runtime-next` 统计（config 69 / agent 55 / scripts 0 / docs 0）；
- 读取 5 份契约、`agent-owner-connections.json`、overlay manifest；
- 读取投影 26 个函数签名与 `New-WorkItemPlanning`、`New-PlanningGraph`、`New-OptimizationAssessment` 实现；
- 读取动作桥 16 个分支（含 `AskWorkItem` 字符串返回、`CreateWorkItem` 字段集）；
- 读取四个启动器与 `cdp-verify.mjs` 断言计数；
- 统计 UI 源文件行数、dist 快照时间、`node_modules` 缺失；
- 32 个 `Test-Agent*.ps1` 清单与 7 项预存在红项的错误文本。

## 附录 B：与既有文档的关系

- 本文是[路线图](agent-collaboration-platform-improvement-roadmap.md)的**执行层细化**：路线图给 A–J 维度与 P0–P6 方向，本文给决策、任务、验收与风险。
- [优化基准](agent-collaboration-workspace-optimization-benchmark.md)记录的「已完成项」不重复实施，只补它列出的 pending（真实历史权重校准、overlay 同步）。
- [控制台设计](agent-collaboration-control-console-design.md)里 deferred 的进度/时间估计，由 CP-202/305 变成投影字段。

## English summary

This document records a proposed sequence of collaboration features and acceptance criteria. Check current ownership, dependencies and approval before starting a phase.
