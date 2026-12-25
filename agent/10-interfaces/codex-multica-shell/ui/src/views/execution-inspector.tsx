import { Archive, CheckCircle2, Copy, Cpu, FileCheck2, GitBranch, Maximize2, MessageCircleQuestion, Minimize2, Play, Route, Settings2, ShieldCheck, Workflow, X } from "lucide-react";
import { useEffect, useState, type ReactNode } from "react";
import type { OptimizationAssessment, WorkItem, WorkspaceAction, WorkspaceActionPayload, WorkspaceSnapshot } from "../core/workspace";
import { breadcrumbTrail, createFallbackEvidenceTrace, createFallbackResourceOptimization, createFallbackTaskRecovery, createFallbackTaskSummary, describeOwnerRationale, localizeMachineValue, planNodeState, resourceEvidenceBadges, summarizePlanGraph } from "../core/workspace";
import { useViewStore, type InspectorTab } from "../core/view-store";
import { AgentAvatar, StatusBadge } from "../ui/status";
import { copyText, type ContextMenuItem } from "../ui/context-menu";

function Property({ label, children }: { label: string; children: ReactNode }) {
  return <div className="property-row" onContextMenu={(event) => { event.preventDefault(); void copyText(event.currentTarget.textContent || ""); }}><span>{label}</span><div>{children}</div></div>;
}

function Value({ value }: { value: string | null | undefined }) {
  const raw = value || "none";
  return <span data-machine-value={raw} title={raw}>{localizeMachineValue(raw)}</span>;
}

function TaskSummaryPanel({ item }: { item: WorkItem }) {
  const summary = item.summary || createFallbackTaskSummary(item);
  const outline = item.outline_summary;
  const [expanded, setExpanded] = useState(false);
  useEffect(() => setExpanded(false), [item.id]);
  const resource = summary.resources;
  const tokenTotal = resource.tokens?.total_tokens;
  const memory = resource.memory?.working_set_bytes;
  const formatBytes = (value?: number) => value == null ? "内存待测" : `${(value / 1024 / 1024).toFixed(0)} MB`;
  const detailLabels: Record<string, string> = { goal: "目标与验收", progress: "进度与阶段", next_actions: "下一步", evidence: "产出与证据", decisions: "关键决策", risks: "风险与阻塞" };
  const details = item.summary_details?.length ? item.summary_details : [
    { id: "goal", summary: summary.goal, items: item.acceptance_criteria, source_refs: [] },
    { id: "next_actions", summary: summary.stage.label, items: summary.next_actions, source_refs: [] },
    { id: "evidence", summary: summary.latest_activity?.summary || "暂无活动摘要", items: summary.outputs, source_refs: [] },
    { id: "decisions", summary: "当前决策", items: summary.key_decisions, source_refs: [] },
    { id: "risks", summary: "当前风险", items: [...summary.blockers, ...summary.risks], source_refs: [] },
  ];
  return <section className="task-summary-card" data-testid="task-summary-card" data-summary-contract-version={summary.provenance.contract_version} data-outline-schema-version={outline?.schema_version ?? 0}>
    <header className="task-summary-heading"><div><strong>任务摘要</strong><small>契约 v{summary.provenance.contract_version}</small></div><StatusBadge value={summary.status.id} /></header>
    <div className="work-item-outline" data-testid="work-item-outline" data-outline-work-item={outline?.work_item_id || item.id}>
      <div><strong>{outline?.headline || item.title}</strong><p>{outline?.current_focus || summary.current_focus}</p><small>{outline?.status_line || `${summary.round.display} · ${summary.stage.label}`}</small></div>
      <button type="button" className="work-item-outline-toggle" data-testid="work-item-outline-toggle" aria-expanded={expanded} aria-controls={`outline-details-${item.id}`} onClick={() => setExpanded((value) => !value)}>{expanded ? "收起详情" : "展开详情"}</button>
    </div>
    <section className="task-summary-stage" data-testid="task-summary-stage" data-stage={summary.stage.id}><div className="task-summary-stage-top"><span data-summary-round>{summary.round.display}</span><strong>{summary.stage.label}</strong><b data-summary-progress>{summary.progress.percent == null ? "待定" : `${summary.progress.percent}%`}</b></div><p>{summary.stage.detail}</p><small>下一步：{summary.stage.next_transition}</small></section>
    <div className="task-summary-resources" data-testid="task-summary-resources" data-summary-resources><span><Cpu size={13} />资源占用</span><strong>{resource.time?.seconds == null ? "时间待测" : `${resource.time.seconds.toFixed(1)}s`}</strong><strong>{tokenTotal == null ? "令牌待测" : `${tokenTotal.toLocaleString()} 令牌`}</strong><strong>{formatBytes(memory)}</strong></div>
    {expanded && <div className="work-item-outline-details" id={`outline-details-${item.id}`} data-testid="work-item-outline-details">
      <div className="task-summary-progress"><div><span>进度</span><strong>{summary.progress.percent == null ? "待定" : `${summary.progress.percent}%`}</strong></div><div className="task-summary-progress-track"><span style={{ width: `${summary.progress.percent ?? 0}%` }} /></div><small>{summary.progress.phase} / {summary.progress.attempts_completed}/{summary.progress.attempts_total} 次尝试 / {summary.progress.save_point_status}</small></div>
      <div className="work-item-outline-section-list">{details.map((detail) => <section key={detail.id} data-outline-section={detail.id}><h4>{detailLabels[detail.id] || detail.id}</h4><p>{detail.summary}</p>{detail.items.length ? <ul>{detail.items.slice(0, 8).map((entry, index) => <li key={`${detail.id}-${index}`}>{entry}</li>)}</ul> : <small>暂无记录</small>}{detail.source_refs.length ? <small title={detail.source_refs.join("\n")}>来源 {detail.source_refs.length} 项</small> : null}</section>)}</div>
      <section className="work-item-outline-timeline" data-testid="work-item-outline-timeline"><h4>最近流程</h4>{item.summary_timeline?.length ? item.summary_timeline.slice().reverse().map((entry, index) => <div key={`${entry.type}-${entry.timestamp}-${index}`}><strong>{localizeMachineValue(entry.type)}</strong><span>{entry.summary}</span><small>{entry.timestamp}</small></div>) : <p className="task-summary-empty">暂无流程记录</p>}</section>
      <footer className="task-summary-boundary">{outline?.authority_boundary || summary.authority_boundary}</footer>
    </div>}
  </section>;
}

function OptimizationPanel({ assessment }: { assessment: OptimizationAssessment }) {
  return <section className="inspector-section optimization-panel" data-testid="optimization-assessment"><div className="planning-section-title"><span>优化评估</span><small>{assessment.contract?.name || "Optimization Assessment contract"} v{assessment.contract?.version || "?"}</small></div><p className="resource-summary">{assessment.recommendation}</p><div className="optimization-stage-list">{assessment.stages.map((stage) => <article key={stage.id} className={`optimization-stage optimization-stage-${stage.id}`} data-horizon={stage.id}><header><strong>{stage.label}</strong><StatusBadge value={stage.decision} /><b>{stage.score}</b></header><small>{stage.window} / {stage.confidence} 置信度 / 负责：{stage.owner}</small><p>{stage.rationale}</p><span>{stage.reversible ? "可逆试点" : "需要复核"} | 下次复核：{stage.next_review}</span></article>)}</div></section>;
}

function PlanningPanel({ item }: { item: WorkItem }) {
  const planning = item.planning;
  if (!planning) return <section className="inspector-section"><h3>任务规划</h3><p className="empty-copy">暂无规划投影，可生成规划或拆解此任务。</p></section>;
  return <section className="inspector-section planning-panel"><div className="planning-section-title"><span>任务工作流</span><small className={`planning-status planning-status-${planning.status}`}>{planning.status}</small></div><p className="resource-summary">{planning.plan.summary}</p><div className="planning-stage-list">{planning.workflow.stages.map((stage) => <article key={stage.id} className={`planning-stage planning-stage-${stage.status}`}><span className="planning-stage-index">{stage.id}</span><div><strong>{stage.label}</strong><small>{stage.exit_criteria}</small></div><code>{stage.owner}</code></article>)}</div><div className="planning-milestones">{planning.plan.milestones.map((milestone) => <div className="planning-milestone" key={milestone.id}><span className={`milestone-dot milestone-${milestone.status}`} /><div><strong>{milestone.title}</strong><small>{milestone.checkpoint}</small></div><code>{milestone.owner}</code></div>)}</div><h4>Skill 与资源预估</h4>{planning.skills.map((skill) => <div className="skill-row" key={skill.id}><strong>{skill.label}</strong><small>{skill.reason}</small><code>{skill.owner}</code></div>)}<small className="authority-note">{planning.authority_boundary}</small></section>;
}

function TaskDiscussionPanel({ item, workspace, onOpenQuestion, actionBusy }: { item: WorkItem; workspace: WorkspaceSnapshot; onOpenQuestion: (item: WorkItem) => void; actionBusy: boolean }) {
  const entries = (workspace.discussions ?? []).filter((entry) => entry.work_item_id === item.id).slice().reverse();
  return <section className="inspector-section task-discussion-panel" data-testid="task-discussion-panel">
    <div className="planning-section-title"><span>任务讨论</span><small>{entries.length} 条 · 持久化 projection</small></div>
    <div className="task-discussion-list" data-testid="task-discussion-list">
      {entries.length ? entries.slice(0, 8).map((entry) => <article className="task-discussion-entry" key={entry.id}>
        <div className="task-discussion-meta"><strong>{entry.role}</strong><span>{entry.stage || "当前阶段"}</span><small>{entry.timestamp}</small></div>
        <p>{entry.content || "暂无内容"}</p>
        <small className="task-discussion-boundary">{entry.authority_boundary || "typed action bridge"}</small>
      </article>) : <p className="task-summary-empty">当前工作项还没有讨论记录。</p>}
    </div>
    <button type="button" className="toolbar-button toolbar-button-primary task-discussion-ask" data-testid="task-discussion-ask" onClick={() => onOpenQuestion(item)} disabled={actionBusy}><MessageCircleQuestion size={13} />继续提问</button>
  </section>;
}

function EvidenceTracePanel({ workspace }: { workspace: WorkspaceSnapshot }) {
  const snapshot = workspace.evidence_trace ?? createFallbackEvidenceTrace();
  const [selectedTraceId, setSelectedTraceId] = useState(snapshot.traces[0]?.trace_id || "");
  const [expanded, setExpanded] = useState(false);
  const selected = snapshot.traces.find((trace) => trace.trace_id === selectedTraceId) ?? snapshot.traces[0] ?? null;
  useEffect(() => {
    setSelectedTraceId(snapshot.traces[0]?.trace_id || "");
    setExpanded(false);
  }, [snapshot.session_id]);
  const selectTrace = (traceId: string) => {
    setSelectedTraceId(traceId);
    setExpanded(false);
  };
  return <section className="inspector-section evidence-trace-panel" data-testid="evidence-trace" data-schema-version={snapshot.schema_version} data-status={snapshot.status}>
    <div className="planning-section-title"><span>来源—输出—证据</span><StatusBadge value={snapshot.status} /></div>
    <p className="resource-summary">从同一 GEA 会话的持久事件只读重建，证明一次操作如何从任务快照产生结果并落入保存点。</p>
    <div className="evidence-trace-summary" data-testid="evidence-trace-summary"><strong>{snapshot.complete_trace_count}/{snapshot.trace_count} 条完整链</strong><small>负责：{snapshot.owner}</small></div>
    {snapshot.traces.length > 1 && <div className="evidence-trace-selector" role="list" aria-label="证据链选择">{snapshot.traces.map((trace) => <button type="button" role="listitem" key={trace.trace_id} data-active={selected?.trace_id === trace.trace_id || undefined} onClick={() => selectTrace(trace.trace_id)}>第 {trace.turn} 轮</button>)}</div>}
    {selected ? <>
      <div className="evidence-trace-row" data-testid="evidence-trace-row" data-trace-id={selected.trace_id}>
        <article><span>来源</span><strong>{selected.source?.snapshot_id || "缺失"}</strong><small>{selected.source ? `${selected.source.resource_refs.length} 项资源引用` : "等待任务快照"}</small></article>
        <b aria-hidden="true">→</b>
        <article><span>输出</span><strong>{selected.output?.operation || selected.operation || "缺失"}</strong><small>{selected.output?.result_kind || "等待工具结果"}</small></article>
        <b aria-hidden="true">→</b>
        <article><span>证据</span><strong>{selected.evidence?.save_point_id || "缺失"}</strong><small>{selected.evidence?.accepted ? "保存点已接纳" : "等待接纳"}</small></article>
      </div>
      <button type="button" className="resource-optimization-toggle" data-testid="evidence-trace-toggle" aria-expanded={expanded} aria-controls="evidence-trace-details" onClick={() => setExpanded((value) => !value)}>{expanded ? "收起追踪依据" : "查看追踪依据"}</button>
      {expanded && <div id="evidence-trace-details" className="evidence-trace-details" data-testid="evidence-trace-details">
        <Property label="来源资源"><code>{selected.source?.resource_refs.join(" · ") || "暂无"}</code></Property>
        <Property label="结果产物"><code>{selected.output?.artifact_refs.join(" · ") || "暂无"}</code></Property>
        <div className="evidence-trace-links">{selected.links.length ? selected.links.map((link, index) => <span key={`${link.from}-${link.to}-${index}`}><code>{link.from}</code><b>{link.relation}</b><code>{link.to}</code></span>) : <small>当前链路不完整，可切换到其他轮次或等待保存点。</small>}</div>
        <details><summary>状态与失败边界</summary><p>{snapshot.state_contract}</p><p>{snapshot.failure_boundary}</p><small>{snapshot.authority_boundary}</small></details>
      </div>}
    </> : <p className="empty-copy">当前会话还没有可追踪的来源—输出—证据链。</p>}
  </section>;
}

function Attempts({ item, workspace }: { item: WorkItem; workspace: WorkspaceSnapshot }) {
  const attempts = workspace.attempts.filter((attempt) => attempt.work_item_id === item.id || item.kind === "root-work-item").slice().reverse();
  const [expanded, setExpanded] = useState<string | null>(null);
  return <><EvidenceTracePanel workspace={workspace} /><section className="inspector-section"><h3>执行尝试</h3><div className="attempt-list">{attempts.length ? attempts.map((attempt) => <article className={`attempt-row${expanded === attempt.id ? " attempt-row-expanded" : ""}`} key={attempt.id} role="button" tabIndex={0} onClick={() => setExpanded(expanded === attempt.id ? null : attempt.id)} onKeyDown={(event) => { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); setExpanded(expanded === attempt.id ? null : attempt.id); } }}><span className="attempt-turn">{attempt.turn}</span><div><strong>{attempt.operation || "已记录操作"}</strong><small>{attempt.id}</small></div><StatusBadge value={attempt.execution_state} />{expanded === attempt.id && <div className="attempt-replay"><p>{workspace.run_events.filter((event) => event.data.work_item_id === item.id).slice(-3).map((event) => event.type).join(" / ") || "暂无关联事件"}</p><pre className="machine-json">{JSON.stringify(attempt, null, 2)}</pre></div>}</article>) : <p className="empty-copy">暂无执行尝试。</p>}</div></section></>;
}

function TaskRecoveryPanel({ workspace }: { workspace: WorkspaceSnapshot }) {
  const [expanded, setExpanded] = useState(false);
  const snapshot = workspace.task_recovery ?? createFallbackTaskRecovery();
  useEffect(() => setExpanded(false), [snapshot.session_id]);
  return <section className="inspector-section task-recovery-panel" data-testid="task-recovery" data-schema-version={snapshot.schema_version} data-status={snapshot.status}>
    <div className="planning-section-title"><span>任务恢复</span><StatusBadge value={snapshot.status} /></div>
    <p className="resource-summary">从同一 GEA 会话的持久状态、恢复事件和保存点只读推导。</p>
    <div className="task-recovery-summary" data-testid="task-recovery-summary">
      <Property label="下一操作"><strong>{snapshot.recommended_operation}</strong></Property>
      <Property label="保存点"><strong>{snapshot.checkpoint?.accepted ? "已接纳" : "待恢复"}</strong></Property>
      <Property label="待写入"><strong>{snapshot.pending_write_count}</strong></Property>
      <Property label="当前阶段"><strong>{snapshot.phase}</strong></Property>
    </div>
    <button type="button" className="resource-optimization-toggle" data-testid="task-recovery-toggle" aria-expanded={expanded} aria-controls="task-recovery-details" onClick={() => setExpanded((value) => !value)}>{expanded ? "收起恢复依据" : "查看恢复依据"}</button>
    {expanded && <div id="task-recovery-details" className="task-recovery-details" data-testid="task-recovery-details">
      <ul>{snapshot.reasons.map((reason) => <li key={reason}>{reason}</li>)}</ul>
      <div className="task-recovery-queues" data-testid="task-recovery-queues"><span>引导 {snapshot.queue_counts.steer}</span><span>跟进 {snapshot.queue_counts.follow_up}</span><span title="持久化后续记录数，不代表将自动连续执行">后续记录 {snapshot.queue_counts.next_turn}</span></div>
      <Property label="最近恢复"><code>{snapshot.recovery_signal.recent_event?.type || "暂无"}</code></Property>
      <details><summary>状态与失败边界</summary><p>{snapshot.state_contract}</p><p>{snapshot.failure_boundary}</p><small>{snapshot.authority_boundary}</small></details>
    </div>}
  </section>;
}

function Overview({ item, workspace }: { item: WorkItem; workspace: WorkspaceSnapshot }) {
  return <><TaskRecoveryPanel workspace={workspace} /><section className="inspector-section"><h3>概览</h3><Property label="类型"><Value value={item.kind} /></Property><Property label="负责人"><span className="property-agent"><AgentAvatar id={item.agent_id} size="small" />{item.agent_id}</span></Property><Property label="角色"><Value value={item.assignee.role} /></Property><Property label="触发方式"><Value value={item.trigger.type} /></Property><Property label="优先级"><Value value={item.settings.priority} /></Property><Property label="截止时间"><code>{item.settings.due_at || "-"}</code></Property></section><section className="inspector-section"><h3>验收标准</h3>{item.acceptance_criteria.length ? <ul className="criteria-list">{item.acceptance_criteria.map((criterion) => <li key={criterion}><CheckCircle2 size={14} />{criterion}</li>)}</ul> : <p className="empty-copy">当前没有验收标准。</p>}</section><section className="inspector-section"><h3>保存点</h3><div className="save-point-card"><FileCheck2 size={16} /><div><strong>{workspace.save_point?.id || "暂无保存点"}</strong><small>{workspace.save_point?.accepted ? "已接纳" : "等待接纳"}</small></div></div></section></>;
}

function Resources({ workspace }: { workspace: WorkspaceSnapshot }) {
  const [expanded, setExpanded] = useState(false);
  const snapshot = workspace.resource_optimization ?? createFallbackResourceOptimization();
  const metrics = snapshot.metrics;
  const formatNumber = (value: number | null) => value == null ? "待测" : value.toLocaleString();
  const formatBytes = (value: number | null) => value == null ? "待测" : `${(value / 1024 / 1024).toFixed(0)} MB`;
  return <>
    <section className="inspector-section resource-optimization-panel" data-testid="resource-optimization" data-schema-version={snapshot.schema_version} data-status={snapshot.status}>
      <div className="planning-section-title"><span>资源优化快照</span><StatusBadge value={snapshot.status} /></div>
      <p className="resource-summary">只读消费当前 GEA 资源账本；不自动改动执行等级或验证门禁。</p>
      <div className="resource-optimization-metrics" data-testid="resource-optimization-metrics">
        <Property label="缓存命中"><strong>{metrics.cache_hit_percent == null ? "待测" : `${metrics.cache_hit_percent}%`}</strong></Property>
        <Property label="未缓存输入"><strong>{formatNumber(metrics.cache_miss_tokens)} 令牌</strong></Property>
        <Property label="本轮时间"><strong>{metrics.time_seconds == null ? "待测" : `${metrics.time_seconds.toFixed(2)}s`}</strong></Property>
        <Property label="工作集"><strong>{formatBytes(metrics.working_set_bytes)}</strong></Property>
      </div>
      <button type="button" className="resource-optimization-toggle" data-testid="resource-optimization-toggle" aria-expanded={expanded} aria-controls="resource-optimization-details" onClick={() => setExpanded((value) => !value)}>{expanded ? "收起优化依据" : "查看优化依据"}</button>
      {expanded && <div id="resource-optimization-details" data-testid="resource-optimization-details">
        <div className="resource-strategy-list">{snapshot.strategies.map((strategy) => <article key={strategy.id} data-resource-strategy={strategy.id}><header><strong>{strategy.label}</strong><StatusBadge value={strategy.status} /></header><p>{strategy.summary}</p><small>恢复/下一步：{strategy.action} · {strategy.reversible ? "可逆" : "需复核"}</small><small>{strategy.authority_boundary}</small></article>)}</div>
        <details><summary>状态与失败边界</summary><p>{snapshot.state_contract}</p><p>{snapshot.failure_boundary}</p><small>验证器：{snapshot.proving_validator}</small></details>
      </div>}
    </section>
    <section className="inspector-section"><h3>资源证据</h3><Property label="状态"><StatusBadge value={workspace.resource_evidence.status} /></Property><Property label="来源"><code>{workspace.resource_evidence.source || "-"}</code></Property><p className="resource-summary">{workspace.resource_evidence.summary || "当前没有资源摘要。"}</p></section>
    <section className="inspector-section"><h3>运行来源</h3><pre className="machine-json">{JSON.stringify(workspace.runtime_sources, null, 2)}</pre></section>
  </>;
}

function Terminology({ workspace }: { workspace: WorkspaceSnapshot }) {
  const admission = workspace.terminology_admission;
  return <section className="inspector-section"><h3>术语准入</h3><div className="terminology-card"><ShieldCheck size={18} /><div><strong>{admission.canonical_term || "暂无规范术语"}</strong><small><Value value={admission.status} /></small></div></div><Property label="处置"><code>{admission.disposition || "-"}</code></Property><p className="resource-summary">{admission.evidence || "暂无证据摘要。"}</p></section>;
}

function PlanGraphPanel({ item }: { item: WorkItem }) {
  const graph = item.planning?.workflow?.graph;
  const summary = summarizePlanGraph(graph);
  const trail = breadcrumbTrail(item);
  if (!graph || summary.nodes === 0) return null;
  return (
    <section className="inspector-section plan-graph" data-plan-nodes={String(summary.nodes)} data-plan-edges={String(summary.edges)} data-plan-current={summary.current}>
      <h3>计划图 <small>{summary.nodes} 节点 / {summary.edges} 边</small></h3>
      <nav className="plan-breadcrumb" aria-label="计划路径">{trail.map((step, index) => <span key={`${step}-${index}`} className="plan-breadcrumb-step">{step}</span>)}</nav>
      <ol className="plan-nodes">{graph.nodes.map((node) => { const state = planNodeState(node, graph); return <li key={node.id} className={`plan-node plan-node-${state}`} data-plan-node={node.id} data-plan-state={state} title={node.acceptance.join("；")}><strong>{node.title || node.id}</strong><small>{node.kind} · {node.owner}</small>{state === "current" && <b className="plan-current-badge">当前节点</b>}{(node.rerun_policy || "").trim().length > 0 && <span className="soft-chip" data-plan-rerun={node.id}>可局部重跑</span>}</li>; })}</ol>
    </section>
  );
}

function OwnerRationalePanel({ item }: { item: WorkItem }) {
  const rationale = describeOwnerRationale(item.planning);
  if (!rationale) return null;
  return (
    <section className="inspector-section owner-rationale" data-owner-rationale={rationale.owner} data-owner-confidence={rationale.confidence}>
      <h3>为什么是这位 owner</h3>
      <p className="owner-rationale-basis">{rationale.basis}</p>
      <div className="owner-rationale-meta"><span>{rationale.owner}</span><span>{rationale.confidence}</span><span>{rationale.evidenceKind}</span></div>
      {rationale.matched.length > 0 && <div className="card-chip-row">{rationale.matched.map((trigger) => <span className="soft-chip" key={trigger}>{trigger}</span>)}</div>}
      {rationale.nonTriggers.length > 0 && <p className="owner-rationale-nontriggers">非触发边界：{rationale.nonTriggers.join("；")}</p>}
    </section>
  );
}

function ResourceEvidencePanel({ item }: { item: WorkItem }) {
  const badges = resourceEvidenceBadges(item);
  return (
    <section className="inspector-section resource-evidence" data-resource-evidence-count={String(badges.length)}>
      <h3>资源证据</h3>
      <div className="card-chip-row">{badges.map((badge) => <span key={`${badge.state}-${badge.label}`} className={`soft-chip resource-chip resource-chip-${badge.state}`} data-resource-state={badge.state} title={badge.detail}>{badge.label}</span>)}</div>
    </section>
  );
}

function DecisionInbox({ item, onAction, readOnly, actionBusy }: { item: WorkItem; onAction: (action: WorkspaceAction, payload?: WorkspaceActionPayload) => Promise<void>; readOnly: boolean; actionBusy: boolean }) {
  const requests = (item.decision_requests ?? []).filter((request) => request.status === "pending");
  const [answer, setAnswer] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  if (requests.length === 0) return null;
  const first = requests[0];
  const submit = async (responseValue: string) => {
    if (!first.request_id) return;
    if (readOnly || actionBusy || busy) return;
    if ((responseValue === "reject" || responseValue === "decline") && answer.trim().length < 10) {
      setError("拒绝或驳回必须填写至少 10 个字符的原因。");
      return;
    }
    setError(null);
    setBusy(true);
    try {
      await onAction("AnswerDecision", { workItemId: item.id, requestId: first.request_id, responseValue, answerText: answer.trim() || undefined });
      setAnswer("");
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : String(cause));
    } finally {
      setBusy(false);
    }
  };
  return (
    <section className="inspector-section decision-inbox" data-decision-count={requests.length} data-machine-decision-kind={first.kind}>
      <h3>待决策 <span className="decision-count" aria-label={`${requests.length} 项待决策`}>{requests.length}</span></h3>
      <div className="decision-card" data-request-id={first.request_id} data-request-status={first.status} data-request-kind={first.kind}>
        <strong>{first.question || "未命名决策请求"}</strong>
        <small>{first.kind} · {first.status}{first.expires_at ? ` · 到期 ${first.expires_at}` : ""}</small>
        {first.options.length > 0 && <div className="decision-options">{first.options.map((option) => <span className="soft-chip" key={option}>{option}</span>)}</div>}
        <textarea value={answer} onChange={(event) => setAnswer(event.target.value)} placeholder="填写回答或理由（驳回至少 10 个字符）" aria-label="决策回答" rows={2} />
        {error && <p className="decision-error" role="alert">{error}</p>}
        <div className="decision-actions">
          <button type="button" className="toolbar-button toolbar-button-primary" disabled={readOnly || actionBusy || busy} onClick={() => void submit("approve")}>{busy ? "提交中…" : "同意"}</button>
          <button type="button" className="toolbar-button" disabled={readOnly || actionBusy || busy} onClick={() => void submit("reject")}>驳回</button>
        </div>
      </div>
    </section>
  );
}

export function ExecutionInspector({ workspace, item, onAction, onOpenSettings, onOpenQuestion, readOnly, actionBusy, onCollapse, onOpenMenu, maximized, onMaximize }: { workspace: WorkspaceSnapshot; item: WorkItem; onAction: (action: WorkspaceAction, payload?: WorkspaceActionPayload) => Promise<void>; onOpenSettings: (item: WorkItem) => void; onOpenQuestion: (item: WorkItem) => void; readOnly: boolean; actionBusy: boolean; onCollapse?: () => void; onOpenMenu?: (event: React.MouseEvent, items: ContextMenuItem[]) => void; maximized?: boolean; onMaximize?: () => void }) {
  const inspectorTab = useViewStore((state) => state.inspectorTab);
  const setInspectorTab = useViewStore((state) => state.setInspectorTab);
  const selectWorkItem = useViewStore((state) => state.selectWorkItem);
  const tabs: Array<{ id: InspectorTab; label: string }> = [{ id: "overview", label: "概览" }, { id: "attempts", label: "执行记录" }, { id: "resources", label: "资源" }, { id: "terminology", label: "术语" }];
  const openMenu = (event: React.MouseEvent) => onOpenMenu?.(event, [{ id: "copy-id", label: "复制任务 ID", icon: Copy, onSelect: () => { void copyText(item.id); } }, ...(onCollapse ? [{ id: "collapse", label: "折叠检查器", onSelect: onCollapse }] : []), ...(onMaximize ? [{ id: "maximize", label: maximized ? "退出检查器全屏" : "检查器全屏", icon: maximized ? Minimize2 : Maximize2, onSelect: onMaximize }] : [])]);
  return <aside className="execution-inspector" onContextMenu={(event) => { event.preventDefault(); openMenu(event); }}><header className="inspector-header"><div><span>工作项</span><StatusBadge value={item.workflow_status} /></div><div className="inspector-header-actions">{onMaximize && <button type="button" className="inspector-maximize" onClick={onMaximize} aria-label={maximized ? "退出检查器全屏" : "检查器全屏"} title={maximized ? "退出检查器全屏" : "检查器全屏"}>{maximized ? <Minimize2 size={15} /> : <Maximize2 size={15} />}</button>}{onCollapse && <button type="button" className="inspector-collapse" onClick={onCollapse} aria-label="折叠检查器"><X size={15} /></button>}<button type="button" onClick={() => selectWorkItem(null)} aria-label="关闭检查器"><X size={16} /></button></div></header><section className="inspector-title-block"><span className="inspector-id">{item.id}</span><nav className="inspector-breadcrumb" aria-label="工作项路径">{breadcrumbTrail(item).map((step, index) => <span key={`${step}-${index}`} className="inspector-breadcrumb-step" data-breadcrumb-step={step}>{step}</span>)}</nav><h2>{item.title}</h2><div className="inspector-summary"><span>{item.attempt_count} 次尝试</span><span><GitBranch size={13} />{item.parent_id ? "子任务" : "根任务"}</span><span><Cpu size={13} />{workspace.model}</span></div><TaskSummaryPanel item={item} /><PlanningPanel item={item} /><TaskDiscussionPanel item={item} workspace={workspace} onOpenQuestion={onOpenQuestion} actionBusy={actionBusy} /><DecisionInbox item={item} onAction={onAction} readOnly={readOnly} actionBusy={actionBusy} /><PlanGraphPanel item={item} /><OwnerRationalePanel item={item} /><ResourceEvidencePanel item={item} /></section><OptimizationPanel assessment={item.optimization_assessment || workspace.optimization_assessment} /><section className="inspector-action-panel" aria-label="任务操作"><button type="button" className="toolbar-button toolbar-button-primary" onClick={() => void onAction("Continue")} disabled={readOnly || actionBusy}><Play size={14} />在 Codex 中继续</button><button type="button" className="toolbar-button" onClick={() => void onAction("PlanWorkItem", { workItemId: item.id })} disabled={actionBusy}><Workflow size={14} />生成方案</button><button type="button" className="toolbar-button" onClick={() => void onAction("DecomposeWorkItem", { workItemId: item.id })} disabled={actionBusy}><GitBranch size={14} />拆解工作流</button><button type="button" className="toolbar-button" onClick={() => onOpenQuestion(item)} disabled={actionBusy}><MessageCircleQuestion size={14} />询问</button><button type="button" className="toolbar-button" onClick={() => onOpenSettings(item)} disabled={readOnly || actionBusy}><Settings2 size={14} />设置</button>{item.agent_id.startsWith("codex-") && <button type="button" className="toolbar-button" onClick={() => void onAction("RouteOwner", { owner: item.agent_id })} disabled={readOnly || actionBusy}><Route size={14} />路由负责人</button>}<button type="button" className="toolbar-button toolbar-button-danger" onClick={() => { if (window.confirm("确认软归档此任务？")) void onAction("ArchiveWorkItem", { workItemId: item.id, reason: "user-requested archive" }); }} disabled={actionBusy || item.workflow_status === "cancelled"}><Archive size={14} />归档</button></section><nav className="inspector-tabs" aria-label="检查器标签页">{tabs.map((tab) => <button type="button" key={tab.id} data-active={inspectorTab === tab.id || undefined} onClick={() => setInspectorTab(tab.id)}>{tab.label}</button>)}</nav><div className="inspector-scroll">{inspectorTab === "overview" && <Overview item={item} workspace={workspace} />}{inspectorTab === "attempts" && <Attempts item={item} workspace={workspace} />}{inspectorTab === "resources" && <Resources workspace={workspace} />}{inspectorTab === "terminology" && <Terminology workspace={workspace} />}</div></aside>;
}
