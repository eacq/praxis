# Unified Task Control Console

## Decision

Add one interaction design to the Agent Collaboration Workspace: a
context-aware `Unified Task Control Console`. It is the single fast path for
finding a work item and invoking an existing workspace action. The board,
sidebar, inspector, drag-and-drop surface, and context menu become alternate
ways to dispatch the same command descriptors; they do not gain separate
business logic.

The first slice is deliberately local and reversible. It uses the existing
workspace bridge and the existing GEA action allowlist. It does not invent
task progress, estimated completion time, or a real CLI worker state when the
GEA projection does not provide those facts.

## Outcome Contract

- Outcome: a user can reach common task actions from one visible entry point
  without opening several views or menus.
- Capability: `Ctrl/Cmd+K`, `/`, keyboard navigation, task search, view
  navigation, status movement, Continue, Resume, owner routing, and task
  settings all resolve through one command registry.
- Collaboration: React UI dispatches to `runWorkspaceAction`; the existing
  native/MCP/HTTP adapters remain the bridge; GEA remains the authority for
  durable state and cross-column movement.
- Economy: reduce view switching and repeated menu traversal while preserving
  the existing action count, validation, and authority checks.
- Safety: demo data exposes read-only navigation only; mutating commands keep
  the current bridge boundary; errors remain visible through the existing
  action feedback; the change is reversible by the repository diff.
- Visual system: the default theme follows the light Codex workbench language;
  an explicit theme control preserves the Obsidian-style dark token set. The
  Global Experience Agent is the product identity in the workspace chrome;
  Multica remains a documented interaction reference.

## Source Selection

The sources were selected after defining the target, not as a fixed shopping
list. The search target was: `one-entry task control for agent work, with
keyboard discovery, board context, flexible fields, and observable execution
state`.

### Multica

Source: <https://github.com/multica-ai/multica> and its README.

Observed patterns: agents appear as board participants; assigning an issue is
the handoff; execution logs replay tool calls, commands, and errors; inbox
notifications are reserved for decisions; retries/timeouts and CLI/API
surfaces are explicit.

Transferred here: task commands must remain work-item-centered, execution
feedback must be observable, and the UI must not hide the bridge behind a
second controller.

### Visual Studio Code Workbench

Source: <https://code.visualstudio.com/docs/getstarted/userinterface>.

Observed pattern: a workbench exposes a stable command surface and quick
navigation rather than forcing every operation through a dedicated panel.

Transferred here: one command entry, keyboard-first discovery, highlighted
selection, Escape cancellation, and context-sensitive command availability.

### GitHub Projects

Source: <https://docs.github.com/en/issues/planning-and-tracking-with-projects/learning-about-projects/about-projects>.

Observed patterns: the same project can be viewed as a high-density table,
kanban board, or roadmap; users can filter, sort, slice, group, and use custom
fields; changes such as assignee updates can be made directly from grouped
views.

Transferred here: commands operate on the current work-item context instead of
being tied to one visual layout. Future progress or estimate fields must be
first-class projection data, not inferred UI decoration.

## Interaction Contract

1. Open the console from the visible toolbar button, `Ctrl/Cmd+K`, or `/` when
   focus is not already in a text field.
2. Type either an action (`move`, `resume`, `settings`) or a work-item phrase.
3. Use Up/Down and Enter; the selected item stays in context after execution.
4. Commands that mutate state show the existing GEA feedback and are disabled
   for demo snapshots.
5. Escape closes without changing state.

## Deferred Data Model

Progress percentage, time estimates, predicted completion, and confidence are
useful only when the GEA projection owns their source and lifecycle. They are
therefore a follow-up projection contract, not values derived from a status
label in this iteration. The eventual fields should include provenance,
updated-at, confidence, and an explicit `estimated`/`observed` distinction.

## 实现更新（2026-10-28）

命令面板与检查器的「决策」路径已落地：工作项详情内的 `DecisionInbox` 展示
`planning.decision_requests` 的待决策项，提交 `AnswerDecision`；回答与执行授权
严格分离（回答不授予执行权），驳回/拒绝必须带原因。看板卡片通过
`data-machine-decision-pending` 暴露待决策数量。

延后数据模型（进度/预计完成/置信度）仍按 projection-owned + provenance +
estimated/observed 区分处理，尚未在 UI 上展示为确定值。

## 中文说明

本设计把任务目标、来源选择和验收证据集中在一个控制台里。不同上下文决定哪些操作可用，执行范围仍受原任务授权约束。请区分设计方案与实际可用功能。
