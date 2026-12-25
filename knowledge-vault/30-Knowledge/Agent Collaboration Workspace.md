---
id: agent-collaboration-workspace
title: 智能体协作工作台
type: information-unit
owners:
  - codex-self-evolution
  - codex-architecture-iteration
status: active
verified: true
source:
  - "config/agent-collaboration-workspace-policy.json"
  - ".codex/project/plans/multica-agent-collaboration.md"
  - "agent/40-runtime/Get-AgentCollaborationWorkspace.ps1"
  - "config/agent-task-summary-contract.json"
  - "skills/codex-task-execution/scripts/task_outcomes.py"
  - "agent/40-runtime/Get-AgentRuntimeSourceSnapshot.ps1"
  - "agent/40-runtime/Get-AgentRelationSnapshot.ps1"
  - "agent/40-runtime/Invoke-AgentChildAttemptQueue.ps1"
  - "agent/80-maintenance/New-AgentCollaborationWorkspaceView.ps1"
  - "agent/80-maintenance/Sync-AgentRelationEvolution.ps1"
  - "https://github.com/multica-ai/multica"
  - "https://github.com/farion1231/cc-switch"
verification:
  - scripts/Test-AgentRuntimeSourceAdapter.ps1
  - scripts/Test-AgentCollaborationWorkspace.ps1
  - scripts/Test-AgentRelationEvolution.ps1
owner: codex-self-evolution
---

# 智能体协作工作台

The Agent Collaboration Workspace is a read-only projection of the existing Global Experience Agent. It does not create a second controller, database, authority system, or provider router. Durable Agent state, append-only Agent events, accepted save points, child lifecycle state, the Agent Relation Snapshot, and resource evidence remain the sources of truth.

## Learned mechanisms

The design studies the official Multica repository root and separates reusable mechanisms from product-specific implementation. It adopts Work Item versus Attempt separation, append-only Run Events, leader-routed bounded delegation, an Attention Inbox, runtime-source capability descriptors, resource evidence, and a board/timeline view. It reproduces the behavior contract rather than the product backend: a persistent Work Item owns the goal and review state, each Agent turn is a separate Attempt, the leader stops after dispatch, a child return wakes the accountable parent to re-evaluate, and a completed Attempt never implies that the Work Item is done. It does not copy Multica source, branding, hosted control-plane assumptions, automatic approval behavior, or experimental Codex app-server coupling.

The collaboration comparison covers 14 systems across AI-to-AI, human-to-AI, human-to-human, durable workflow, company management, project management, and communication UI. The stable projection combines durable replay and idempotency lessons with board, inbox, team, approval, resource, and timeline views while retaining the current Agent owner and gate system.

## Runtime Source Adapter

The Runtime Source Adapter discovers non-secret capabilities. Native Codex is probed by executable and capability handshake rather than a hard-coded version range. CC Switch is treated as a read-only configuration broker: it may describe app types, schema compatibility, aggregate provider counts, non-secret proxy flags, and enabled Codex skill or MCP counts. It never contributes Agent authority and never exposes credentials, endpoints, provider payloads, prompt content, request logs, session IDs, error bodies, backups, or raw configuration bodies.

CC Switch current-provider state is app-scoped, not child-scoped. A child Agent cannot race another child by changing a global current provider. Any future live switching requires a separate owner-gated lease, idle save point, capability canary, and rollback path. Until such a contract is verified, native Codex is the fallback and all source selection remains plan-only.

## Dynamic evolution

Information units, functional units, adapters, and UI projections evolve through `candidate -> observed -> verified -> admitted -> active -> deprecated -> retired`. An active run keeps its creation-time immutable snapshot. Later verified revisions apply only to later runs. Unknown source fields are tolerated at the boundary; unknown event payloads are not copied. Inconclusive schemas or capabilities degrade the adapter instead of failing the Global Experience Agent.

Automatic evolution may refresh read-only subscriptions, projections, capability evidence, collaboration-mode eligibility, and verified playbook ranking. It may not change owners, affiliation, authority, write surfaces, tool gates, credentials, provider routing, installation state, publication state, or active snapshots.

## Projection-first development order

Workbench iteration starts from the verified functional mechanisms learned during the earlier related-project review, not from visual polish or generic additional learning. For each adopted mechanism, first trace its source-project evidence and the local adoption decision, then implement or complete it as a real Global Experience Agent capability with a durable source, authority owner, state contract, failure boundary, and proving check. Only after that capability exists should it be projected through the workspace schema and action bridge. The first user interface may deliberately use a plain desktop layout and direct interactions, provided it exposes the real state and preserves stable extension points for later panels, renderers, navigation models, action adapters, and validation hooks. Interaction and visual optimization follow only after the learned Agent capability and its projection are genuinely available. Frontend convenience must not become a parallel source of truth or outrank an unimplemented adopted mechanism.

## Functional links

- Policy: `config/agent-collaboration-workspace-policy.json`
- Relation projection: `agent/40-runtime/Get-AgentRelationSnapshot.ps1`
- Runtime source evidence: `agent/40-runtime/Get-AgentRuntimeSourceSnapshot.ps1`
- Workspace projection: `agent/40-runtime/Get-AgentCollaborationWorkspace.ps1`
- Multica-derived React host view: `agent/10-interfaces/codex-multica-shell/ui`
- Static read-only fallback: `agent/80-maintenance/New-AgentCollaborationWorkspaceView.ps1`
- GEA-bound Attempt queue slice: `agent/40-runtime/Invoke-AgentChildAttemptQueue.ps1`
- Synchronization: `agent/80-maintenance/Sync-AgentRelationEvolution.ps1`

The primary UI is a React, TypeScript, Vite, TanStack Query, and Zustand single-file host application derived from Multica's desktop layout and interaction architecture. It provides workspace navigation, the seven-state Work Board (`backlog`, `todo`, `in_progress`, `in_review`, `done`, `blocked`, `cancelled`), Attention Inbox, Team and Relations, Runtime Sources, Resource Evidence, Execution Log, and a right-side Work Item inspector. The Global Experience Agent JSON projection remains authoritative; Zustand persists only client view state. The earlier dependency-free HTML remains a fallback when the React build is unavailable.

## Real note focus

Selecting an Obsidian or documentation note resolves the exact path from the current `vault_files` projection, reads only an allowlisted repository Markdown file under `knowledge-vault/**` or `docs/**`, clears the unrelated Work Item inspector, and opens an independent desktop focus view with side-by-side source and rendered output. The secondary surface is preserved as a collapsed note-context sidebar rather than removed: its rail keeps the reading area wide, while expansion shows the real selected path, source boundary, and read-only authority; collapsing restores keyboard focus to the rail. The note switcher supports Arrow Up/Down plus Home/End, load failure moves focus to the retry action, and successful keyboard retry restores focus to the selected note. A synthetic Markdown fixture is regression evidence only and must never be presented as the selected repository note.

Routine verification should prefer unit tests, builds, static evidence, and an isolated local headless CDP run. The user's daily Chrome session is controlled only after explicit authorization and only when real-browser evidence is indispensable; the check is kept minimal and the tab is released immediately afterward.

## Codex 宿主接入与运行

主入口不是系统浏览器，也不是 `file://` 页面。Multica 的桌面端本质是 Electron 宿主壳、React 路由与本地 daemon 的组合；本实现采用对应分层：Codex 桌面宿主负责左侧全局入口和中央内嵌页面，`agent/10-interfaces/codex-multica-shell` 负责宿主应用资源与启动能力探针，Global Experience Agent 持久状态负责工作项与验收真相。`scripts/Open-AgentCollaborationWorkspace.ps1` 与旧插件只保留为升级失败时的浏览器回退。

Codex 更新后，`scripts/Probe-CodexMulticaShell.ps1` 会重新检查全局应用路由、入口、默认可见性和侧栏持久化锚点。能力缺失时进入降级模式，不修改 Microsoft Store 签名包，也不会伪造宿主路由。侧栏显隐状态在 Codex 完全退出后由一次性安装助手写入，并在 `F:\codex` 下保留回滚副本。

当前宿主页面仍是只读控制面。Start、Continue、Resume、RouteOwner、DelegateSubagent、CompleteSubagent、JoinSubagent、CancelSubagent 和 CompleteIteration 继续通过现有 Global Experience Agent 与 owner gate。真实无人值守子任务要等 durable queue、lease、Codex CLI JSONL worker、幂等终态回调和精确取消全部通过验证后再启用，避免把 UI 接入与后端执行同时冒险上线。

This mapping follows Multica's practical collaboration loop:

- Work Item / StartWork = persistent issue context.
- Attempt / Agent turn = one queued or settled execution record.
- RouteOwner = assignee selection.
- DelegateSubagent = leader dispatch.
- CompleteSubagent = member return.
- JoinSubagent = leader evidence review.
- CompleteIteration = accountable completion, separate from Attempt completion.

The workspace can read [task receipts](../../skills/codex-task-execution/references/task-evidence.md) on request. A completed work item without matching proof has zero verified criteria. At an accepted child merge, `Invoke-GlobalExperienceAgentRuntime.ps1` verifies the returned evidence and its recorded order again. `scripts/Test-GlobalExperienceAgentRegistry.ps1` covers missing, moved and changed files.

## 独立三端：网络端口 / 桌面 EXE / 融合端

协作工作台现在以三个入口呈现，共用同一前端核心、同一 web-service 后端与同一 GEA 投影/动作适配器；Codex 原生 overlay 保留为兼容入口：

- 网络端口端：`agent/10-interfaces/codex-multica-shell/web-service.mjs`（启动器 `scripts/Start-AgentCollaborationWeb.ps1`，默认 `http://127.0.0.1:9765/?token=...`，仅本机、64 位 hex token 鉴权）。浏览器直接打开即用，类似 DeepSeek/DSH 的 Web 端口。
- 桌面 EXE 端：`agent/10-interfaces/codex-collaboration-desktop`（启动器 `scripts/Start-AgentCollaborationDesktop.ps1`；打包器 `scripts/New-AgentCollaborationDesktopPackage.ps1` 产出 `dist/win-unpacked/Agent-Collaboration-Workbench.exe`）。Electron 主进程内嵌同一 web-service，窗口加载同一 URL。
- 融合端：统一启动器 `scripts/Start-AgentCollaborationWorkbench.ps1 -Mode Web|Desktop|Both`。桌面窗口与网络端口共用同一 token 会话、同一 UI、同一后端；不创建第二控制器、不直接写 durable state，所有动作仍经 typed action bridge 与 owner gate。

## 使用

1. 完全退出 Codex，等待至少 5 秒，让一次性侧栏安装助手写入可见性状态。
2. 重新启动 Codex；左侧会出现“智能体协作工作台”。点击后在 Codex 中央区域打开，不会跳到系统浏览器。
3. 页面会读取当前 Global Experience Agent 的工作项、子 Agent、执行尝试、运行来源、资源与复核状态。
4. 需要改变状态时，继续在当前 Codex 任务中说“开始、继续、恢复、委派、复核、接纳或取消”，所有动作仍经过既有权限与验收门禁。
5. 如果 Codex 更新后入口消失，运行 `F:\codex\scripts\Probe-CodexMulticaShell.ps1`；能力探针不通过时使用 `F:\codex\scripts\Open-AgentCollaborationWorkspace.ps1` 回退查看，重新验证后再启用宿主入口。
