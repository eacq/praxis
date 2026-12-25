import { AlertTriangle, BookmarkPlus, Check, Circle, CircleDotDashed, Copy, Eye, EyeOff, GripVertical, History, ListRestart, MoreHorizontal, Plus, Save, Settings2 } from "lucide-react";
import { useMemo, useState } from "react";
import {
  workflowStatuses,
  workflowStatusLabels,
  createFallbackTaskRecovery,
  describePhaseProgress,
  type WorkflowStatus,
  type WorkItem,
  type WorkspaceAction,
  type WorkspaceActionPayload,
  type WorkspaceSnapshot,
} from "../core/workspace";
import { deriveBoardState } from "../core/board-state";
import { useViewStore } from "../core/view-store";
import { AgentAvatar } from "../ui/status";
import { copyText, type ContextMenuItem } from "../ui/context-menu";

function StatusMark({ status }: { status: WorkflowStatus }) {
  if (status === "completed") return <Check size={13} />;
  if (status === "review") return <Eye size={13} />;
  if (status === "attention") return <AlertTriangle size={13} />;
  if (status === "in_progress") return <CircleDotDashed size={13} />;
  return <Circle size={13} />;
}

function WorkCard({
  item,
  selected,
  onSelect,
  onContextMenu,
  onDoubleClick,
  onDragStart,
  onDragEnd,
}: {
  item: WorkItem;
  selected: boolean;
  onSelect: () => void;
  onContextMenu: (event: React.MouseEvent) => void;
  onDoubleClick: () => void;
  onDragStart: (event: React.DragEvent) => void;
  onDragEnd: () => void;
}) {
  return (
    <button
      type="button"
      className="work-card"
      title={`${item.id}；双击打开设置`}
      data-work-item-id={item.id}
      data-selected={selected || undefined}
      data-machine-status={item.workflow_status}
      aria-pressed={selected}
      aria-label={`${item.title}，${selected ? "已选中" : "选择"}；当前状态：${item.workflow_status}`}
      draggable
      onClick={onSelect}
      onDoubleClick={onDoubleClick}
      onContextMenu={onContextMenu}
      onDragStart={onDragStart}
      onDragEnd={onDragEnd}
    >
      <div className="card-kicker">
        <span className="card-drag-handle" title="拖动工作项"><GripVertical size={13} /></span>
        <span className="card-id" style={{ display: "none" }} aria-hidden="true">{item.id}</span>
        <span className={`priority-dot priority-${item.settings.priority}`} title={`优先级：${item.settings.priority}`} />
        <span className="card-kind" data-machine-value={item.kind} title={item.kind}>{item.kind === "root-work-item" ? "根工作项" : "子工作项"}</span>
      </div>
      <p className="card-title">{item.title}</p>
      <p className="card-summary" title={item.summary?.current_focus}>{item.summary?.current_focus || "等待任务摘要"}</p>
      {item.summary && <div className="card-stage" data-stage={item.summary.stage.id}><span>{item.summary.round.display}</span><strong>{item.summary.stage.label}</strong><b>{item.summary.progress.percent === null ? "--" : `${item.summary.progress.percent}%`}</b></div>}
      <div className="card-meta">
        <span className="card-agent"><AgentAvatar id={item.agent_id} size="small" /><span className="agent-label" title={item.agent_id}>{item.agent_id}</span></span>
        <span className="attempt-count">{item.attempt_count} 次尝试</span>
      </div>
      {(item.settings.labels.length > 0 || item.settings.human_review_required || item.merge_status !== "none" || (item.pending_decision_count ?? 0) > 0 || item.reevaluation?.required) && (
        <div className="card-chip-row">
          {item.settings.labels.slice(0, 3).map((label) => <span className="soft-chip" key={label}>{label}</span>)}
          {item.settings.human_review_required && <span className="soft-chip">需人工复核</span>}
          {item.merge_status !== "none" && <span className="soft-chip" data-machine-value={item.merge_status} title={item.merge_status}>保存点待处理</span>}
          {(item.pending_decision_count ?? 0) > 0 && <span className="soft-chip soft-chip-attention" data-machine-decision-pending={String(item.pending_decision_count)} title={`待决策 ${item.pending_decision_count} 项`}>待决策 {item.pending_decision_count}</span>}
          {item.reevaluation?.required && <span className="soft-chip soft-chip-attention" data-parent-reevaluation={String(item.reevaluation.trigger ?? "child-completed")} title={`子项已完成，父项需重评：${(item.reevaluation.child_ids ?? []).join(", ")}`}>子项完成 · 待重评</span>}
        </div>
      )}
    </button>
  );
}

export function WorkBoard({
  workspace,
  onAction,
  onOpenSettings,
  onCreate,
  onOpenMenu,
  onSetHiddenStatuses,
  hiddenStatuses = [],
  boardDense = false,
}: {
  workspace: WorkspaceSnapshot;
  onAction: (action: WorkspaceAction, payload?: WorkspaceActionPayload) => Promise<void>;
  onOpenSettings: (item: WorkItem) => void;
  onCreate?: () => void;
  onOpenMenu: (event: React.MouseEvent, items: ContextMenuItem[]) => void;
  onSetHiddenStatuses: (statuses: WorkflowStatus[]) => void;
  hiddenStatuses?: WorkflowStatus[];
  boardDense?: boolean;
}) {
  const selectedId = useViewStore((state) => state.selectedWorkItemId);
  const selectWorkItem = useViewStore((state) => state.selectWorkItem);
  const setInspectorTab = useViewStore((state) => state.setInspectorTab);
  const boardOrder = useViewStore((state) => state.boardOrder);
  const setBoardOrder = useViewStore((state) => state.setBoardOrder);
  const search = useViewStore((state) => state.search).trim().toLocaleLowerCase("zh-CN");
  const [draggedId, setDraggedId] = useState<string | null>(null);
  const recovery = workspace.task_recovery ?? createFallbackTaskRecovery();
  const phaseProgress = workspace.phase_progress;
  const boardItems = workspace.work_items ?? [];
  const boardReport = deriveBoardState(workspace);
  const boardState = boardReport.state;
  const staleMinutes = boardReport.stale_minutes;
  const unknownFields = boardReport.unknown_fields;
  const currentPhase = phaseProgress?.current_phase;
  const phaseLanguage = phaseProgress ? describePhaseProgress(phaseProgress) : null;
  const phase2Active = currentPhase?.number === 2;
  const recoveryItem = workspace.work_items.find((item) => item.id === recovery.session_id)
    ?? workspace.work_items.find((item) => item.kind === "root-work-item")
    ?? null;

  const openTaskRecovery = () => {
    if (!recoveryItem) return;
    selectWorkItem(recoveryItem.id);
    setInspectorTab("overview");
  };

  const visibleItems = useMemo(
    () => workspace.work_items.filter((item) => !search || `${item.id} ${item.title} ${item.agent_id}`.toLocaleLowerCase("zh-CN").includes(search)),
    [search, workspace.work_items],
  );

  const orderedItems = (status: WorkflowStatus) => {
    const items = visibleItems.filter((item) => item.workflow_status === status);
    const itemById = new Map(items.map((item) => [item.id, item]));
    const storedIds = boardOrder[status] ?? [];
    const stored = storedIds.map((id) => itemById.get(id)).filter((item): item is WorkItem => Boolean(item));
    const storedSet = new Set(stored.map((item) => item.id));
    return [...stored, ...items.filter((item) => !storedSet.has(item.id))];
  };

  const dropIndexFor = (element: HTMLElement, clientY: number) => {
    const cards = Array.from(element.querySelectorAll<HTMLElement>(".work-card"));
    for (let index = 0; index < cards.length; index += 1) {
      const rect = cards[index].getBoundingClientRect();
      if (clientY < rect.top + rect.height / 2) return index;
    }
    return cards.length;
  };

  const handleDrop = async (event: React.DragEvent<HTMLDivElement>, targetStatus: WorkflowStatus) => {
    event.preventDefault();
    const target = event.currentTarget;
    target.removeAttribute("data-drag-over");
    const id = event.dataTransfer.getData("text/plain") || draggedId;
    if (!id) return;
    const item = workspace.work_items.find((candidate) => candidate.id === id);
    if (!item) return;
    const position = dropIndexFor(target, event.clientY);
    if (item.workflow_status === targetStatus) {
      const ids = orderedItems(targetStatus).map((candidate) => candidate.id).filter((candidate) => candidate !== id);
      ids.splice(Math.max(0, Math.min(position, ids.length)), 0, id);
      setBoardOrder(targetStatus, ids);
    } else {
      await onAction("MoveWorkItem", { workItemId: item.id, targetStatus, position });
    }
    setDraggedId(null);
  };

  const openCardMenu = (event: React.MouseEvent, item: WorkItem) => {
    event.preventDefault();
    event.stopPropagation();
    const items: ContextMenuItem[] = [
      { id: "open", label: "打开检查器", icon: Settings2, onSelect: () => selectWorkItem(item.id) },
      { id: "settings", label: "修改任务设置", icon: Settings2, onSelect: () => onOpenSettings(item) },
      { id: "continue", label: "继续当前工作项", icon: CircleDotDashed, onSelect: () => { void onAction("Continue"); } },
      { id: "save-point", label: "创建保存点", icon: Save, onSelect: () => { void onAction("SaveWorkItem", { workItemId: item.id }); } },
      ...(item.agent_id.startsWith("codex-") ? [{ id: "route", label: "路由负责人", icon: CircleDotDashed, onSelect: () => { void onAction("RouteOwner", { owner: item.agent_id }); } }] : []),
      { id: "copy-title", label: "复制标题", icon: Copy, onSelect: () => { void copyText(item.title); } },
      { id: "copy-id", label: "复制 ID", icon: Copy, onSelect: () => { void copyText(item.id); } },
    ];
    onOpenMenu(event, items);
  };

  const openColumnMenu = (event: React.MouseEvent, status: WorkflowStatus) => {
    event.preventDefault();
    event.stopPropagation();
    const items: ContextMenuItem[] = [
      { id: "hide", label: "隐藏该列", icon: EyeOff, onSelect: () => onSetHiddenStatuses([...hiddenStatuses, status]) },
      { id: "only", label: "仅显示该列", icon: Eye, onSelect: () => onSetHiddenStatuses(workflowStatuses.filter((candidate) => candidate !== status)) },
      { id: "show-all", label: "显示全部列", icon: ListRestart, onSelect: () => onSetHiddenStatuses([]) },
    ];
    onOpenMenu(event, items);
  };

  return (
    <div className="board-scroll">
      <section className="work-board" data-testid="work-item-board" data-density={boardDense ? "compact" : undefined} data-board-state={boardState} data-board-stale-minutes={staleMinutes === null ? "unknown" : String(Math.round(staleMinutes))} data-board-unknown-fields={unknownFields ? "true" : "false"} aria-label="工作项看板">{boardState === "restart-required" && <div className="board-restart-required-banner" data-testid="board-restart-required-banner" role="status">宿主要求重启：完成当前操作后重启客户端；重启前看板只读取证。</div>}{boardState === "permission-limit" && <div className="board-permission-limit-banner" data-testid="board-permission-limit-banner" role="status">接口策略限制了写操作：看板只读，动作按钮不可用。</div>}{boardState === "degraded" && <div className="board-degraded-banner" data-testid="board-degraded-banner" role="status">部分投影来源降级：只显示已知字段，缺失值不推断。</div>}{unknownFields && <div className="board-unknown-fields-notice" data-testid="board-unknown-fields-notice" role="status">投影 schema 版本 {workspace.schema_version} 高于当前 Shell 支持的版本：按已知字段渲染，未识别字段已忽略。</div>}{boardState === "empty" && <div className="board-empty-state" data-testid="board-empty-state" role="status">投影中没有工作项：刷新投影或在 Codex 中创建工作项后重试。</div>}{boardState === "stale" && <div className="board-stale-banner" data-testid="board-stale-banner" role="status">投影已 {Math.round(staleMinutes ?? 0)} 分钟未更新，请刷新后以此为准。</div>}
        <header className="board-toolbar"><div><strong>任务看板</strong><small>按工作流状态组织任务与关联子任务</small></div><span className="board-toolbar-actions"><button type="button" data-testid="task-recovery-shortcut" className="toolbar-button task-recovery-shortcut" data-status={recovery.status} aria-label={`打开任务恢复状态：${recovery.recommended_operation}`} title="打开右侧概览中的真实任务恢复状态" onClick={openTaskRecovery} disabled={!recoveryItem}><History size={14} /><span>任务恢复</span><strong>{recovery.recommended_operation}</strong></button>{onCreate && <button type="button" data-testid="new-work-item" className="toolbar-button toolbar-button-primary" onClick={onCreate}><Plus size={14} />新建任务</button>}</span></header>
        {phaseProgress && phaseLanguage && <aside className="phase-progress-strip" data-testid="phase-progress-report" data-gap-count={phaseProgress.remaining_gaps.count} data-gap-total={phaseProgress.remaining_gaps.total} data-gap-percent={phaseProgress.remaining_gaps.percent} data-elapsed-minutes={phaseProgress.elapsed_minutes} data-expected-total-minutes={phaseProgress.expected_total_minutes} data-estimated-remaining-minutes={phaseProgress.estimated_remaining_minutes ?? "unknown"} data-estimate-status={phaseProgress.estimate_status} data-owner-gate-wait-minutes={phaseProgress.owner_gate_wait_minutes} data-estimate-confidence={phaseProgress.estimate_confidence} data-current-phase={phaseProgress.current_phase.number} data-current-phase-status={phaseProgress.current_phase.status} data-current-phase-proof-completed={phaseProgress.current_phase.proof.completed} data-current-phase-proof-total={phaseProgress.current_phase.proof.total} data-current-phase-proof-percent={phaseProgress.current_phase.proof.percent} data-current-phase-gate={phaseProgress.current_phase.gate} aria-label="阶段进度与剩余缺口报告"><strong>{phaseLanguage.headline} 剩余缺口</strong><span data-testid="remaining-gap-ratio">{phaseProgress.remaining_gaps.count}/{phaseProgress.remaining_gaps.total}（{phaseProgress.remaining_gaps.percent}%）</span><span>待处理：{phaseProgress.pending_capabilities.join("、") || "无"}</span><span>已用 {phaseProgress.elapsed_minutes} 分钟</span><span>预计总计 {phaseProgress.expected_total_minutes} 分钟</span><span>预计剩余 {phaseProgress.estimated_remaining_minutes === null ? "待 owner 复核" : `${phaseProgress.estimated_remaining_minutes} 分钟`}</span>{phaseProgress.estimate_status === "owner-gate-wait" && <span>owner gate 已等待 {phaseProgress.owner_gate_wait_minutes} 分钟</span>}<span>估算：{phaseProgress.estimate_confidence}</span><span data-phase-gate={phaseLanguage.transition.endsWith("已开放") ? "open" : "gated"}>{phaseLanguage.transition}</span><span data-testid="current-phase-report">{phaseLanguage.current}</span></aside>}
        {phase2Active && currentPhase && <section className="phase2-objective" data-testid="phase2-objective" data-phase2-gate={currentPhase.gate} aria-label="阶段 2 桌面前端与交互设计目标"><div><strong>阶段 2 · 桌面前端与交互设计、重构与优化</strong><span>本阶段主目标：在 1440×900 桌面路径上补齐并重新设计必要交互，优先用直接开关、折叠、聚焦和返回减少无效步骤；验证仅用于证明每次改动真实可用。</span></div><span className="phase2-objective-proof">验收缺口 {currentPhase.proof.remaining}/{currentPhase.proof.total}（剩余 {100 - currentPhase.proof.percent}%）</span></section>}
        {workflowStatuses.filter((status) => !hiddenStatuses.includes(status)).map((status) => {
          const items = orderedItems(status);
          return (
            <section className="board-column" data-status={status} key={status}>
              <header className="column-header" onContextMenu={(event) => openColumnMenu(event, status)}>
                <span className="column-title"><StatusMark status={status} />{workflowStatusLabels[status]}</span>
                <span className="column-actions"><span>{items.length}</span><MoreHorizontal size={15} /></span>
              </header>
              <div
                className="column-content"
                onDragOver={(event) => { event.preventDefault(); event.currentTarget.setAttribute("data-drag-over", "true"); }}
                onDragLeave={(event) => event.currentTarget.removeAttribute("data-drag-over")}
                onDrop={(event) => void handleDrop(event, status)}
              >
                {items.map((item) => (
                  <WorkCard
                    key={item.id}
                    item={item}
                    selected={selectedId === item.id}
                    onSelect={() => selectWorkItem(item.id)}
                    onDoubleClick={() => onOpenSettings(item)}
                    onContextMenu={(event) => openCardMenu(event, item)}
                    onDragStart={(event) => { event.dataTransfer.effectAllowed = "move"; event.dataTransfer.setData("text/plain", item.id); setDraggedId(item.id); }}
                    onDragEnd={() => setDraggedId(null)}
                  />
                ))}
                {items.length === 0 && <div className="column-empty">拖动工作项到这里</div>}
              </div>
            </section>
          );
        })}
      </section>
    </div>
  );
}
