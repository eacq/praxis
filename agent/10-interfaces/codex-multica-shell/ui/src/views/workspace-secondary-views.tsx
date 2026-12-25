import { Activity, AlertTriangle, ArrowUpRight, BookOpen, Boxes, Copy, FileCode2, GitBranch, Inbox, Info, Layers, Link2, Maximize2, Network, Route, ScanSearch, Server, UsersRound, Wrench, Wrench as AutoFix } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import type { ErrorReport, McpServer, SharedUnit, WorkspaceSnapshot } from "../core/workspace";
import { readVaultAsset } from "../core/workspace";
import { AgentAvatar, StatusBadge } from "../ui/status";
import { copyText, type ContextMenuItem } from "../ui/context-menu";
import { renderMarkdown } from "../ui/markdown";

function formatSummaryBytes(value?: number) {
  if (value == null || !Number.isFinite(value)) return "待测";
  if (value >= 1024 * 1024 * 1024) return `${(value / 1024 / 1024 / 1024).toFixed(1)} GB`;
  return `${(value / 1024 / 1024).toFixed(0)} MB`;
}

function formatSummaryTokens(value?: number) {
  if (value == null || !Number.isFinite(value)) return "待测";
  return `${value.toLocaleString()} 令牌`;
}

export function ActivityView({ workspace, onOpenMenu, onSelectWorkItem }: { workspace: WorkspaceSnapshot; onOpenMenu: (event: React.MouseEvent, items: ContextMenuItem[]) => void; onSelectWorkItem?: (id: string) => void }) {
  const events = workspace.run_events.slice().reverse();
  const summaries = workspace.task_summaries.slice().sort((a, b) => (b.latest_activity?.timestamp || "").localeCompare(a.latest_activity?.timestamp || "")).slice(0, 6);
  const [expanded, setExpanded] = useState<string | null>(null);
  return (
    <section className="collection-view">
      <header className="collection-heading"><div><Activity size={18} /><span><h2>运行记录</h2><p>追加式事件与执行尝试</p></span></div></header>
      <div className="activity-grid">
        <section className="surface-panel activity-summary-panel">
          <h3>任务摘要</h3>
          <div className="activity-summary-list">{summaries.length ? summaries.map((summary) => <article className="activity-summary-row" key={summary.work_item_id} data-testid="activity-summary-row" data-summary-contract-version={summary.provenance.contract_version} role="button" tabIndex={0} onClick={() => { onSelectWorkItem?.(summary.work_item_id); window.dispatchEvent(new CustomEvent("codex:focus-work-item", { detail: summary.work_item_id })); }} onKeyDown={(event) => { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); onSelectWorkItem?.(summary.work_item_id); window.dispatchEvent(new CustomEvent("codex:focus-work-item", { detail: summary.work_item_id })); } }} onContextMenu={(event) => onOpenMenu(event, [
            { id: "open-task", label: "打开任务", icon: ArrowUpRight, onSelect: () => onSelectWorkItem?.(summary.work_item_id) },
            { id: "copy-summary", label: "复制任务摘要", icon: Copy, onSelect: () => { void copyText([summary.title, summary.round.display, `当前阶段：${summary.stage.label}`, `进度：${summary.progress.percent == null ? "待定" : `${summary.progress.percent}%`}`, `执行：${summary.progress.attempts_completed}/${summary.progress.attempts_total} 次尝试`, `保存点：${summary.progress.save_point_status}`, `资源：${summary.resources.status}`, `时间：${summary.resources.time?.seconds == null ? "待测" : `${summary.resources.time.seconds.toFixed(1)}s`}`, `令牌：${formatSummaryTokens(summary.resources.tokens?.total_tokens)}`, `内存：${formatSummaryBytes(summary.resources.memory?.working_set_bytes)}`, `存储：${formatSummaryBytes(summary.resources.storage?.aggregate_bytes)}`, `当前焦点：${summary.current_focus}`].join("\n")); } },
          ])}>
            <div className="activity-summary-heading"><div><strong title={summary.title}>{summary.title}</strong><small data-summary-round>{summary.round.display} · 当前阶段：{summary.stage.label}</small></div><span className="activity-summary-progress" data-summary-progress>{summary.progress.percent === null ? "待评估" : `${summary.progress.percent}%`}</span></div>
            <div className="activity-summary-stage" data-summary-stage><strong>{summary.stage.label}</strong><span>{summary.stage.detail}</span></div>
            <div className="activity-summary-progress-track" aria-label="任务进度"><span style={{ width: `${summary.progress.percent ?? 0}%` }} /></div>
            <p title={summary.current_focus}>{summary.current_focus}</p>
            <div className="activity-summary-resource-grid" data-testid="activity-summary-resources" data-summary-resources><span><small>时间</small><strong>{summary.resources.time?.seconds == null ? "待测" : `${summary.resources.time.seconds.toFixed(1)}s`}</strong></span><span><small>令牌</small><strong>{formatSummaryTokens(summary.resources.tokens?.total_tokens)}</strong></span><span><small>内存</small><strong>{formatSummaryBytes(summary.resources.memory?.working_set_bytes)}</strong></span><span><small>存储</small><strong>{formatSummaryBytes(summary.resources.storage?.aggregate_bytes)}</strong></span></div>
            <small>{summary.progress.attempts_completed}/{summary.progress.attempts_total} 次尝试 · 保存点 {summary.progress.save_point_status} · {summary.next_actions[0] || "等待下一步"}</small>
          </article>) : <p className="empty-copy">当前没有可读取的任务摘要。</p>}</div>
        </section>
        <section className="surface-panel">
          <h3>需要关注</h3>
          {workspace.attention_items.length ? workspace.attention_items.map((item, index) => (
            <article className="attention-row" data-expanded={expanded === `attention:${index}` || undefined} key={`${item.kind}-${index}`} onClick={() => setExpanded(expanded === `attention:${index}` ? null : `attention:${index}`)} onContextMenu={(event) => onOpenMenu(event, [
              { id: "toggle-expand", label: "\u5c55\u5f00/\u6536\u8d77", icon: ArrowUpRight, onSelect: () => setExpanded(expanded === `attention:${index}` ? null : `attention:${index}`) },
              { id: "copy-summary", label: "复制摘要", icon: Copy, onSelect: () => { void copyText(item.summary); } },
              { id: "copy-kind", label: "复制类型", icon: Copy, onSelect: () => { void copyText(item.kind); } },
            ])}>
              <span className={`severity-dot severity-${item.severity}`} />
              <div><strong data-machine-value={item.kind} title={item.kind}>{item.summary}</strong><small>{item.kind}</small></div>
              <StatusBadge value={item.severity} />
            </article>
          )) : <p className="empty-copy">没有待处理提醒。</p>}
        </section>
        <section className="surface-panel">
          <h3>事件时间线</h3>
          <div className="event-list">
            {events.map((event, index) => (
            <article className="event-row" data-expanded={expanded === `event:${index}` || undefined} key={`${event.timestamp}-${event.type}-${index}`} onClick={() => setExpanded(expanded === `event:${index}` ? null : `event:${index}`)} onContextMenu={(menuEvent) => onOpenMenu(menuEvent, [
                { id: "toggle-expand", label: "\u5c55\u5f00/\u6536\u8d77", icon: ArrowUpRight, onSelect: () => setExpanded(expanded === `event:${index}` ? null : `event:${index}`) },
                { id: "copy-data", label: "\u590d\u5236\u5b8c\u6574\u6570\u636e", icon: Copy, onSelect: () => { void copyText(JSON.stringify(event.data, null, 2)); } },
                { id: "copy-type", label: "复制事件类型", icon: Copy, onSelect: () => { void copyText(event.type); } },
                { id: "copy-time", label: "复制时间", icon: Copy, onSelect: () => { void copyText(event.timestamp); } },
              ])}>
                <span className="event-dot" />
                <div><strong data-machine-value={event.type} title={event.type}>{event.type}</strong><small>{formatTimestamp(event.timestamp)}</small></div>
                <div className="event-summary"><strong>{summarizeEvent(event.data)}</strong><small>{event.data.work_item_id ? `工作项：${String(event.data.work_item_id)}` : "投影事件"}</small></div>
                {expanded === `event:${index}` && <pre className="machine-json event-replay">{JSON.stringify(event.data, null, 2)}</pre>}
              </article>
            ))}
          </div>
        </section>
      </div>
    </section>
  );
}

export function InboxView({ workspace, onOpenMenu }: { workspace: WorkspaceSnapshot; onOpenMenu: (event: React.MouseEvent, items: ContextMenuItem[]) => void }) {
  const items = workspace.attention_items;
  const [expanded, setExpanded] = useState<string | null>(null);
  return (
    <section className="collection-view">
      <header className="collection-heading"><div><Inbox size={18} /><span><h2>关注收件箱</h2><p>{items.length} 项需关注 · 来自 GEA 稳定投影</p></span></div></header>
      <section className="surface-panel inbox-panel">
        {items.length ? items.map((item, index) => (
          <article className="attention-row" data-expanded={expanded === `attention:${index}` || undefined} key={`${item.kind}-${index}`} onClick={() => setExpanded(expanded === `attention:${index}` ? null : `attention:${index}`)} onContextMenu={(event) => onOpenMenu(event, [
            { id: "toggle-expand", label: "\u5c55\u5f00/\u6536\u8d77", icon: ArrowUpRight, onSelect: () => setExpanded(expanded === `attention:${index}` ? null : `attention:${index}`) },
            { id: "copy-summary", label: "复制摘要", icon: Copy, onSelect: () => { void copyText(item.summary); } },
            { id: "copy-kind", label: "复制类型", icon: Copy, onSelect: () => { void copyText(item.kind); } },
          ])}>
            <span className={`severity-dot severity-${item.severity}`} />
            <div><strong data-machine-value={item.kind} title={item.kind}>{item.summary}</strong><small>{item.kind}</small></div>
            <StatusBadge value={item.severity} />
          </article>
        )) : <div className="large-empty"><Inbox size={24} /><p>收件箱为空，没有待处理的关注项。</p></div>}
      </section>
      <p className="inbox-note">收件箱只读展示 GEA 投影的 Attention Items；处理仍通过顶部「继续 / 恢复」或工作项操作桥接完成，界面不直接变更 Agent 状态。</p>
    </section>
  );
}

export function OptimizationView({ workspace }: { workspace: WorkspaceSnapshot }) {
  const assessment = workspace.optimization_assessment;
  const decisionLabels: Record<string, string> = { trial: "试点", adopt: "采纳", defer: "延后", reject: "拒绝", review: "人工复核" };
  const impactLabels: Record<string, string> = { positive: "有利", neutral: "待验证", negative: "风险" };
  return (
    <section className="collection-view optimization-view" data-testid="optimization-view" data-contract-version={assessment.contract?.version || "unknown"} data-contract-digest={assessment.provenance?.contract_digest || assessment.contract?.digest || ""}>
      <header className="collection-heading"><div><Layers size={18} /><span><h2>优化判断</h2><p>同一项改进同时评估短期、中期与长期影响，避免只看眼前收益。</p></span></div><StatusBadge value={assessment.status} /></header>
      <section className="optimization-summary surface-panel"><div><span className="eyebrow">综合建议</span><strong>{assessment.recommendation}</strong></div><div className="optimization-score"><span>综合评分</span><strong>{assessment.overall_score ?? "-"}</strong><small>置信度：{assessment.confidence}</small></div></section>
      <div className="optimization-stage-grid">{assessment.stages.map((stage) => <article className={`optimization-stage optimization-stage-${stage.id}`} key={stage.id} data-stage={stage.id} data-decision={stage.decision} data-confidence={stage.confidence} data-owner={stage.owner} data-evidence-kind={stage.evidence_kind || "unknown"}><header><div><span className="stage-kicker">{stage.window}</span><h3>{stage.label}</h3></div><span className={`decision-badge decision-${stage.decision}`}>{decisionLabels[stage.decision] ?? stage.decision}</span></header><div className="stage-score"><span>评估分</span><strong>{stage.score}</strong><span className={`confidence-${stage.confidence}`}>{stage.confidence} confidence</span></div><p>{stage.rationale}</p><ul>{stage.evidence.map((evidence) => <li key={evidence}>{evidence}</li>)}</ul><footer><span>{stage.reversible ? "可逆试点" : "不可直接回滚"}</span><span>复核：{stage.next_review}</span><code>{stage.owner}</code></footer></article>)}</div>
      <div className="optimization-detail-grid"><section className="surface-panel"><h3>判断因素</h3><div className="optimization-factor-list">{assessment.factors.map((factor) => <article key={factor.id}><div><strong>{factor.label}</strong><small>{factor.evidence}</small></div><span className={`factor-impact factor-${factor.impact}`}>{impactLabels[factor.impact]}</span><b>{factor.value}</b>{factor.evidence_kind && <code className="factor-evidence-kind">{factor.evidence_kind}</code>}</article>)}</div></section><section className="surface-panel"><h3>扩展接口</h3><p className="optimization-extension-note">评估器只返回证据和建议，不扩大权限；新增策略可通过后端 projection 的扩展点接入。</p><ul className="extension-list">{assessment.extension_points.map((point) => <li key={point}>{point}</li>)}</ul>{assessment.extension_descriptors?.length ? <div className="extension-descriptor-list">{assessment.extension_descriptors.map((descriptor) => <article className="extension-descriptor" key={descriptor.id} data-extension-id={descriptor.id}><strong>{descriptor.id}</strong><small>{descriptor.provider} · {descriptor.status} · {descriptor.cost_class}</small></article>)}</div> : null}</section></div>
    </section>
  );
}

export function TeamView({ workspace, onOpenMenu, onRouteOwner, onSelectOwner }: { workspace: WorkspaceSnapshot; onOpenMenu: (event: React.MouseEvent, items: ContextMenuItem[]) => void; onRouteOwner?: (owner: string) => void; onSelectOwner?: (id: string) => void }) {
  const [selectedOwnerId, setSelectedOwnerId] = useState<string | null>(null);
  const selectedOwner = workspace.owners.find((owner) => owner.id === selectedOwnerId) ?? null;
  return (
    <section className="collection-view">
      <header className="collection-heading"><div><UsersRound size={18} /><span><h2>Agent 与团队</h2><p>{workspace.owners.length} 个 Owner · {workspace.team.child_count} 个子 Agent · 点击查看接入能力</p></span></div><StatusBadge value={workspace.status} /></header>
      <div className="owner-grid">
        {workspace.owners.map((owner) => (
          <button className="owner-card" type="button" key={owner.id} data-selected={selectedOwnerId === owner.id || undefined} onClick={() => { setSelectedOwnerId(owner.id); onSelectOwner?.(owner.id); }} onKeyDown={(event) => { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); setSelectedOwnerId(owner.id); onSelectOwner?.(owner.id); } }} onContextMenu={(event) => onOpenMenu(event, [
            { id: "detail", label: "查看详情", icon: ArrowUpRight, onSelect: () => setSelectedOwnerId(owner.id) },
            { id: "route", label: "路由负责人", icon: Route, onSelect: () => { if (onRouteOwner) onRouteOwner(owner.id); } },
            { id: "copy-id", label: "复制 ID", icon: Copy, onSelect: () => { void copyText(owner.id); } },
          ])}>
            <AgentAvatar id={owner.id} />
            <div><strong title={owner.id}>{owner.id}</strong><small>{[owner.plane, owner.stage].filter(Boolean).join(" · ") || "specialist owner"}</small></div>
            <StatusBadge value={owner.status || "registered"} />
            <ArrowUpRight size={14} className="owner-card-arrow" />
          </button>
        ))}
        {workspace.owners.length === 0 && <div className="large-empty"><UsersRound size={24} /><p>稳定投影尚未提供 Owner Registry。</p></div>}
      </div>
      {selectedOwner && <OwnerDetail owner={selectedOwner} workspace={workspace} />}
    </section>
  );
}

function OwnerDetail({ owner, workspace }: { owner: NonNullable<WorkspaceSnapshot["owners"]>[number]; workspace: WorkspaceSnapshot }) {
  const relatedItems = workspace.work_items.filter((item) => item.agent_id === owner.id);
  const relatedRelations = workspace.team.relations.filter((relation) => Object.values(relation).some((value) => String(value) === owner.id));
  if (owner.skill_path || owner.agent_path) {
    const openDescription = (path: string | null | undefined) => { if (path) window.dispatchEvent(new CustomEvent("codex:markdown-target", { detail: path })); };
    return <section className="entity-detail"><header><div><UsersRound size={16} /><h3>{owner.id}</h3></div><StatusBadge value={owner.status || "registered"} /></header><div className="entity-detail-grid"><div><span>Work items</span><strong>{relatedItems.length}</strong></div><div><span>Relations</span><strong>{relatedRelations.length}</strong></div><div><span>Level</span><strong>{[owner.plane, owner.stage].filter(Boolean).join(" · ") || "Undeclared"}</strong></div></div><div className="entity-detail-actions">{owner.skill_path && <button type="button" className="toolbar-button" onClick={() => openDescription(owner.skill_path)}><BookOpen size={13} />Open Skill guide</button>}{owner.agent_path && <button type="button" className="toolbar-button" onClick={() => openDescription(owner.agent_path)}><FileCode2 size={13} />Open Agent guide</button>}</div><h4>Capabilities</h4><div className="capability-list">{owner.produces?.map((capability) => <span className="soft-chip" key={capability}><Link2 size={11} />{capability}</span>)}</div>{owner.triggers?.length ? <><h4>Interface contract</h4><p className="entity-detail-copy">Triggers: {owner.triggers.join(", ")}</p><p className="entity-detail-copy">Inputs: {owner.consumes?.join(", ") || "Undeclared"}</p><p className="entity-detail-copy">Verification: {owner.verification || "Undeclared"}</p></> : null}<div className="entity-detail-meta"><code>{owner.description_path || "No local guide found"}</code>{owner.tool_gate && <span>Gate: {owner.tool_gate}</span>}</div></section>;
  }
  return <section className="entity-detail"><header><div><UsersRound size={16} /><h3>{owner.id}</h3></div><StatusBadge value={owner.status || "registered"} /></header><div className="entity-detail-grid"><div><span>负责工作项</span><strong>{relatedItems.length}</strong></div><div><span>关系边</span><strong>{relatedRelations.length}</strong></div><div><span>层级</span><strong>{[owner.plane, owner.stage].filter(Boolean).join(" · ") || "未声明"}</strong></div></div><h4>接入能力</h4><div className="capability-list">{owner.produces?.length ? owner.produces.map((capability) => <span className="soft-chip" key={capability}><Link2 size={11} />{capability}</span>) : <p className="empty-copy">当前 Owner Registry 只提供路由元数据，尚未声明 produces 能力。</p>}</div></section>;
}

function UnitCard({ unit, kind, selected, onSelect, onContextMenu }: { unit: SharedUnit; kind: "information" | "functional"; selected: boolean; onSelect: () => void; onContextMenu: (event: React.MouseEvent) => void }) {
  const Icon = kind === "information" ? FileCode2 : Wrench;
  return (
    <button className="unit-card" type="button" data-selected={selected || undefined} onClick={onSelect} onContextMenu={onContextMenu}>
      <span className="unit-icon"><Icon size={16} /></span>
      <div><strong title={unit.label || unit.id}>{unit.label || unit.id}</strong><code title={unit.id}>{unit.id}</code><small>{unit.owner || "由稳定投影声明所有者"}</small></div>
      <StatusBadge value={unit.status || "available"} />
      <ArrowUpRight size={14} className="unit-card-arrow" />
    </button>
  );
}

export function UnitsView({ workspace, onOpenMenu, onSelectUnit, onSelectNode, onOpenNote, onSelectGraph, onInspectRecovery, actionBusy = false }: { workspace: WorkspaceSnapshot; onOpenMenu: (event: React.MouseEvent, items: ContextMenuItem[]) => void; onSelectUnit?: (id: string) => void; onSelectNode?: (id: string, kind: "work-item" | "owner" | "unit") => void; onOpenNote?: (path: string) => void; onSelectGraph?: () => void; onInspectRecovery?: () => void; actionBusy?: boolean }) {
  const [selectedUnitKey, setSelectedUnitKey] = useState<string | null>(null);
  const [interactiveOnly, setInteractiveOnly] = useState(false);
  const [capabilityLens, setCapabilityLens] = useState<"routing" | "recovery" | "resources" | "errors">("routing");
  const providerQuota = workspace.provider_quota;
  const fusion = workspace.fusion_projection;
  const continuationMismatch = fusion?.continuation_alignment.mismatch_diagnostics;
  const continuationSourceLabels: Record<string, string> = { gea_next_turn: "GEA", phase_continuation: "phase", loopx_claimed_advancement: "LoopX" };
  const continuationMismatchLabel = continuationMismatch?.disagreeing_sources.map((sourceName) => continuationSourceLabels[sourceName] || sourceName).join("/") || "三源";
  const recoveryStatus = providerQuota?.status === "blocked" ? "blocked" : fusion?.status ?? workspace.task_recovery?.status ?? providerQuota?.status ?? "unavailable";
  const recoveryDetail = providerQuota?.status === "blocked"
    ? `官方额度 ${providerQuota.provider_state} · ${providerQuota.blocker?.type || "typed_blocker"} · 等待 ${providerQuota.reentry_condition?.event || "明确恢复信号"}`
    : fusion
      ? `三层恢复 ${fusion.status} · GEA ${fusion.gea_runtime.queue_and_savepoint_stable ? "稳定" : "待恢复"} · LLM ${fusion.llm_integration.status} · todo ${fusion.continuation_alignment.aligned ? "一致" : `${continuationMismatchLabel} 不一致 · 等待 ${continuationMismatch?.reentry_condition.event || "continuation_sources_changed"}`}`
      : `任务恢复 ${workspace.task_recovery?.recommended_operation || "不可用"} · 官方额度 ${providerQuota?.provider_state || "unknown"} · LoopX 槽位独立`;
  const capabilityLenses = useMemo(() => [
    { id: "routing" as const, label: "能力路由", status: workspace.capability_routing?.status ?? "unavailable", detail: workspace.capability_routing?.terminal_goal || "当前投影未提供能力路由目标。", source: workspace.capability_routing?.provenance?.source || "GEA capability-routing projection" },
    { id: "recovery" as const, label: "任务恢复", status: recoveryStatus, detail: recoveryDetail, source: fusion?.provenance.source || providerQuota?.provenance?.source || workspace.task_recovery?.provenance?.source || "GEA recovery projection" },
    { id: "resources" as const, label: "资源优化", status: workspace.resource_optimization?.status ?? "unavailable", detail: workspace.resource_optimization?.strategies?.[0]?.summary || "当前投影未提供资源策略。", source: workspace.resource_optimization?.provenance?.source || "GEA resource-optimization projection" },
    { id: "errors" as const, label: "错误反馈", status: workspace.error_reports.length ? "attention" : "clear", detail: workspace.error_reports[0]?.symptom || "当前没有待处理错误报告。", source: workspace.error_reports[0]?.path || "GEA error-feedback projection" },
  ], [providerQuota, recoveryDetail, recoveryStatus, workspace]);
  const activeCapability = capabilityLenses.find((lens) => lens.id === capabilityLens) ?? capabilityLenses[0];
  const allUnits = useMemo(() => [...workspace.information_units.map((unit) => ({ unit, kind: "information" as const })), ...workspace.functional_units.map((unit) => ({ unit, kind: "functional" as const }))], [workspace]);
  const units = useMemo(() => interactiveOnly
    ? allUnits.filter(({ unit }) => Boolean(unit.owner || unit.evidence || unit.status))
    : allUnits, [allUnits, interactiveOnly]);
  const selectedEntry = units.find(({ unit, kind }) => `${kind}:${unit.id}` === selectedUnitKey) ?? null;
  const [asset, setAsset] = useState<{ path: string; dataUrl: string } | null>(null);
  useEffect(() => {
    const onWikilink = (event: Event) => {
      const target = String((event as CustomEvent<string>).detail ?? "");
      if (!target) return;
      const entry = units.find(({ unit }) => String(unit.id) === target || String(unit.label || "") === target);
      if (entry) setSelectedUnitKey(`${entry.kind}:${entry.unit.id}`);
    };
    const onMarkdownTarget = (event: Event) => {
      const target = String((event as CustomEvent<string>).detail ?? "");
      const entry = units.find(({ unit }) => String(unit.id) === target || String(unit.label || "") === target);
      if (entry) setSelectedUnitKey(`${entry.kind}:${entry.unit.id}`);
    };
    const onVaultAsset = (event: Event) => {
      const target = String((event as CustomEvent<string>).detail ?? "");
      if (!target) return;
      void readVaultAsset(target).then((value) => setAsset(value));
    };
    window.addEventListener("codex:wikilink", onWikilink);
    window.addEventListener("codex:markdown-target", onMarkdownTarget);
    window.addEventListener("codex:vault-asset", onVaultAsset);
    return () => { window.removeEventListener("codex:wikilink", onWikilink); window.removeEventListener("codex:markdown-target", onMarkdownTarget); window.removeEventListener("codex:vault-asset", onVaultAsset); };
  }, [units]);
  return (
    <section className="collection-view">
      <header className="collection-heading"><div><Boxes size={18} /><span><h2>信息与功能单元</h2><p>可动态演化，但不改变 GEA 的唯一控制权</p></span></div><button type="button" className="toolbar-button" data-testid="interactive-capabilities-toggle" aria-pressed={interactiveOnly} title="只显示拥有 Owner、状态或证据的真实能力单元" onClick={() => setInteractiveOnly((value) => !value)}>{interactiveOnly ? "显示全部单元" : "只看可交互能力"}</button></header>
      <section className="surface-panel capability-projection-panel" data-testid="capability-projection-panel" aria-label="GEA 能力投射">
        <header className="capability-projection-header"><div><strong>GEA 能力投射</strong><small>直接查看真实投影状态，不创建前端事实源</small></div><StatusBadge value={activeCapability?.status || "unavailable"} /></header>
        <div className="capability-lens-tabs" role="tablist" aria-label="能力投射筛选">
          {capabilityLenses.map((lens) => <button type="button" role="tab" key={lens.id} data-testid={`capability-lens-${lens.id}`} aria-selected={capabilityLens === lens.id} className="toolbar-button" data-active={capabilityLens === lens.id || undefined} onClick={() => setCapabilityLens(lens.id)}>{lens.label}</button>)}
        </div>
        {activeCapability && <article className="capability-projection-detail" data-testid="capability-projection-detail" data-capability-id={activeCapability.id} data-capability-source={activeCapability.source} data-capability-provider-state={activeCapability.id === "recovery" ? providerQuota?.provider_state || "unknown" : undefined}><header className="capability-projection-detail-header"><strong>{activeCapability.label}</strong>{activeCapability.id === "recovery" && onInspectRecovery && <button type="button" className="icon-button" onClick={onInspectRecovery} disabled={actionBusy} aria-label="检查恢复状态" title="检查恢复状态"><ScanSearch size={15} /></button>}</header><span>{activeCapability.detail}</span><small>真实来源：{activeCapability.source}</small></article>}
      </section>
      <div className="units-extras">
        <section className="surface-panel">
          <h3><Server size={15} />MCP 服务接入 <span>{workspace.mcp_servers.length}</span></h3>
          <div className="mcp-server-list">{workspace.mcp_servers.length ? workspace.mcp_servers.map((server) => (
            <article className="mcp-server-row" key={server.name}>
              <strong className="mcp-server-name" title={server.name}>{server.name}</strong>
              <code title={`${server.command}${server.args ? ` ${server.args}` : ""}`}>{server.command}{server.args ? ` ${server.args}` : ""}</code>
              <StatusBadge value={server.status} />
            </article>
          )) : <p className="empty-copy">当前投影未提供 MCP 服务清单。</p>}</div>
          <McpArchitectureDiagram servers={workspace.mcp_servers} />
        </section>
        <section className="surface-panel">
          <h3><GitBranch size={15} />知识图谱关系边 <span>{workspace.team.relations.length}</span>{onSelectGraph && <button type="button" className="toolbar-button graph-focus-button" onClick={() => onSelectGraph()}><Maximize2 size={13} />专注打开</button>}</h3>
          <RelationGraph workspace={workspace} onSelectNode={onSelectNode} />
        </section>
      </div>
      <div className="units-columns">
        <section className="surface-panel"><h3><FileCode2 size={15} />共享信息单元 <span>{units.filter(({ kind }) => kind === "information").length}{interactiveOnly ? `/${workspace.information_units.length}` : ""}</span></h3>{units.filter(({ kind }) => kind === "information").map(({ unit }) => <UnitCard key={unit.id} unit={unit} kind="information" selected={selectedUnitKey === `information:${unit.id}`} onSelect={() => { setSelectedUnitKey(`information:${unit.id}`); onSelectUnit?.(unit.id); }} onContextMenu={(event) => onOpenMenu(event, [
          { id: "detail", label: "查看详情", icon: ArrowUpRight, onSelect: () => setSelectedUnitKey(`information:${unit.id}`) },
          { id: "copy-id", label: "复制 ID", icon: Copy, onSelect: () => { void copyText(unit.id); } },
          ...(unit.owner ? [{ id: "copy-owner", label: "复制 Owner", icon: Copy, onSelect: () => { void copyText(unit.owner || ""); } }] : []),
        ])} />)}</section>
        <section className="surface-panel"><h3><Wrench size={15} />共享功能单元 <span>{units.filter(({ kind }) => kind === "functional").length}{interactiveOnly ? `/${workspace.functional_units.length}` : ""}</span></h3>{units.filter(({ kind }) => kind === "functional").map(({ unit }) => <UnitCard key={unit.id} unit={unit} kind="functional" selected={selectedUnitKey === `functional:${unit.id}`} onSelect={() => { setSelectedUnitKey(`functional:${unit.id}`); onSelectUnit?.(unit.id); }} onContextMenu={(event) => onOpenMenu(event, [
          { id: "detail", label: "查看详情", icon: ArrowUpRight, onSelect: () => setSelectedUnitKey(`functional:${unit.id}`) },
          { id: "copy-id", label: "复制 ID", icon: Copy, onSelect: () => { void copyText(unit.id); } },
          ...(unit.owner ? [{ id: "copy-owner", label: "复制 Owner", icon: Copy, onSelect: () => { void copyText(unit.owner || ""); } }] : []),
        ])} />)}</section>
      </div>
      {workspace.vault_files.length > 0 && <section className="surface-panel vault-browser">
        <h3><BookOpen size={15} />Obsidian 笔记库 <span>{workspace.vault_files.length}</span></h3>
        <div className="vault-browser-body">
          <div className="vault-note-list">{workspace.vault_files.map((note) => <button type="button" key={note.path} className="vault-note-item" data-selected={workspace.vault_file?.path === note.path || undefined} onClick={() => onOpenNote?.(note.path)} onContextMenu={(event) => onOpenMenu(event, [
            { id: "focus-note", label: "专注打开", icon: ArrowUpRight, onSelect: () => onOpenNote?.(note.path) },
            { id: "copy-path", label: "复制路径", icon: Copy, onSelect: () => { void copyText(note.path); } },
            { id: "copy-title", label: "复制标题", icon: Copy, onSelect: () => { void copyText(note.name); } },
          ])}><span><strong>{note.name || note.path}</strong><small>{note.folder || ""}{note.source === "docs" ? " · 文档" : " · 笔记"}</small></span><code>{note.path}</code></button>)}</div>
          <div className="vault-preview">
            <div className="vault-preview-head"><strong>{workspace.vault_file ? workspace.vault_file.path.split("/").pop() : "未选择笔记"}</strong>{workspace.vault_file && <small className="vault-source">{workspace.vault_file.path}</small>}</div>
            <div className="vault-preview-body">
              <div className="markdown-preview">{workspace.vault_file ? <article className="markdown-rendered">{renderMarkdown(workspace.vault_file.content)}</article> : <p className="empty-copy">从左侧选择一篇笔记查看渲染内容。</p>}</div>
            </div>
          </div>
        </div>
      </section>}
      {asset && <section className="surface-panel vault-asset-preview"><header><strong>{asset.path}</strong><button type="button" className="toolbar-button" onClick={() => setAsset(null)}>Close</button></header><img className="md-image" src={asset.dataUrl} alt={asset.path} /></section>}
      {selectedEntry && <UnitDetail unit={selectedEntry.unit} kind={selectedEntry.kind} workspace={workspace} />}
      <div className="authority-note"><Info size={15} /><p>单位可以按证据演化；身份、权限、Owner、安装、凭据、发布与破坏性操作门禁保持独立。</p></div>
    </section>
  );
}

function UnitDetail({ unit, kind, workspace }: { unit: SharedUnit; kind: "information" | "functional"; workspace: WorkspaceSnapshot }) {
  const relatedEdges = workspace.team.relations.filter((relation) => Object.values(relation).some((value) => String(value) === unit.id)).slice(0, 8);
  const markdown = [`# ${unit.label || unit.id}`, ``, `- 类型：${kind === "information" ? "信息单元" : "功能单元"}`, `- 状态：${unit.status || "未声明"}`, `- Owner：${unit.owner || "未声明"}`, `- 证据：${unit.evidence || "当前投影未提供"}`].join("\n");
  const preview = workspace.vault_file?.content || markdown;
  return <section className="unit-detail"><header><div><BookOpen size={16} /><h3>{unit.label || unit.id}</h3></div><span className="unit-detail-id">{unit.id}</span></header><div className="unit-detail-grid"><section><h4><Network size={14} />关系图</h4><div className="mind-map"><strong>{unit.label || unit.id}</strong>{relatedEdges.length ? relatedEdges.map((edge, index) => <span key={`${String(edge.type)}-${index}`}><Link2 size={11} />{Object.values(edge).map(String).filter((value) => value !== unit.id).slice(0, 2).join(" · ") || "关系边"}</span>) : <small>当前 projection 未提供与此单元相连的关系边。</small>}</div></section><section><h4><BookOpen size={14} />Obsidian 风格实时预览{workspace.vault_file ? <small className="vault-source"> {workspace.vault_file.path}</small> : null}</h4><div className="markdown-preview"><pre className="markdown-source">{preview}</pre><article className="markdown-rendered">{renderMarkdown(preview)}</article></div></section></div></section>;
}

export function RelationGraph({ workspace, onSelectNode }: { workspace: WorkspaceSnapshot; onSelectNode?: (id: string, kind: "work-item" | "owner" | "unit") => void }) {
  const nodes: Array<{ id: string; label: string; column: number; row: number; kind: "work-item" | "owner" | "unit" }> = [];
  const byId = new Map<string, { id: string; label: string; column: number; row: number; kind: "work-item" | "owner" | "unit" }>();
  workspace.work_items.slice(0, 6).forEach((item, row) => { const node = { id: String(item.id), label: String(item.title || item.id).slice(0, 18), column: 0, row, kind: "work-item" as const }; nodes.push(node); byId.set(node.id, node); });
  workspace.owners.slice(0, 6).forEach((owner, row) => { const node = { id: String(owner.id), label: String(owner.id).replace(/^codex-/, ""), column: 1, row, kind: "owner" as const }; nodes.push(node); byId.set(node.id, node); });
  workspace.information_units.concat(workspace.functional_units).slice(0, 6).forEach((unit, row) => { const node = { id: String(unit.id), label: String(unit.label || unit.id).slice(0, 18), column: 2, row, kind: "unit" as const }; nodes.push(node); byId.set(node.id, node); });
  const edges: Array<[string, string]> = [];
  const seen = new Set<string>();
  for (const relation of workspace.team.relations) {
    const values = Object.values(relation).map(String);
    for (let i = 0; i < values.length; i += 1) {
      for (let j = i + 1; j < values.length; j += 1) {
        if (byId.has(values[i]) && byId.has(values[j])) {
          const key = [values[i], values[j]].sort().join("|");
          if (!seen.has(key)) { seen.add(key); edges.push([values[i], values[j]]); }
        }
      }
    }
  }
  const nodeX = (column: number) => 96 + column * 220;
  const nodeY = (row: number) => 44 + row * 48;
  return (
    <svg className="relation-graph" viewBox="0 0 640 340" role="img" aria-label="知识图谱关系边">
      {edges.map(([a, b], index) => {
        const na = byId.get(a); const nb = byId.get(b);
        if (!na || !nb) return null;
        return <line key={`e${index}`} x1={nodeX(na.column)} y1={nodeY(na.row)} x2={nodeX(nb.column)} y2={nodeY(nb.row)} className="graph-edge" />;
      })}
      {nodes.map((node) => (
        <g key={node.id} transform={`translate(${nodeX(node.column)},${nodeY(node.row)})`} role="button" tabIndex={0} onClick={() => onSelectNode?.(node.id, node.kind)} onKeyDown={(event) => { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); onSelectNode?.(node.id, node.kind); } }}>
          <circle r="6" className="graph-node" />
          <text x="10" y="4" className="graph-label">{node.label}</text>
        </g>
      ))}
    </svg>
  );
}

function McpArchitectureDiagram({ servers }: { servers: McpServer[] }) {
  return (
    <svg className="mcp-arch-diagram" viewBox="0 0 660 190" role="img" aria-label="MCP 架构图">
      <rect x="20" y="66" width="150" height="54" rx="10" className="arch-box" />
      <text x="95" y="88" textAnchor="middle" className="arch-text">工作台渲染层</text>
      <text x="95" y="106" textAnchor="middle" className="arch-text-sub">electronBridge</text>
      <line x1="170" y1="93" x2="240" y2="93" className="arch-line" />
      <rect x="240" y="66" width="150" height="54" rx="10" className="arch-box arch-box-main" />
      <text x="315" y="88" textAnchor="middle" className="arch-text">主进程 IPC</text>
      <text x="315" y="106" textAnchor="middle" className="arch-text-sub">xnc:extras</text>
      {servers.slice(0, 3).map((server, index) => {
        const x = 470 + (index % 2) * 95;
        const y = 20 + Math.floor(index / 2) * 78;
        return (
          <g key={server.name}>
            <title>{server.name}</title>
            {index === 0 ? <line x1="390" y1="93" x2={x} y2={y + 24} className="arch-line" /> : null}
            <rect x={x} y={y} width="88" height="48" rx="9" className="arch-box arch-box-server" />
            <text x={x + 44} y={y + 20} textAnchor="middle" className="arch-text">{server.name.slice(0, 14)}</text>
            <text x={x + 44} y={y + 36} textAnchor="middle" className="arch-text-sub">{server.status}</text>
          </g>
        );
      })}
    </svg>
  );
}

export function ErrorReportsView({ workspace, onOpenMenu, onSelectError, onAction }: { workspace: WorkspaceSnapshot; onOpenMenu: (event: React.MouseEvent, items: ContextMenuItem[]) => void; onSelectError?: (id: string) => void; onAction?: (action: "RepairError" | "RepairErrorCluster" | "SaveWorkItem", payload?: { errorId?: string; clusterKey?: string; workItemId?: string }) => void | Promise<void> }) {
  const [clusterBy, setClusterBy] = useState<"incident_family" | "module" | "component">("incident_family");
  const clusters = new Map<string, ErrorReport[]>();
  for (const report of workspace.error_reports) {
    const key = String(report[clusterBy] || "unknown");
    const list = clusters.get(key) ?? [];
    list.push(report);
    clusters.set(key, list);
  }
  return (
    <section className="collection-view">
      <header className="collection-heading"><div><AlertTriangle size={18} /><span><h2>错误报告</h2><p>编译器式索引与聚类 · 共 {workspace.error_reports.length} 条</p></span></div><div className="error-cluster-actions" role="group" aria-label="聚类维度">
        {(["incident_family", "module", "component"] as const).map((dimension) => (
          <button type="button" key={dimension} className="toolbar-button" data-active={clusterBy === dimension || undefined} onClick={() => setClusterBy(dimension)}><Layers size={13} />{dimension === "incident_family" ? "按事件族" : dimension === "module" ? "按模块" : "按组件"}</button>
        ))}
      </div></header>
      <div className="error-report-clusters">
        {[...clusters.entries()].map(([family, list]) => (
          <section className="surface-panel" key={family}>
            <h3 className="error-cluster-heading" onContextMenu={(event) => onOpenMenu(event, [
              { id: "copy-cluster-key", label: "复制簇键", icon: Copy, onSelect: () => { void copyText(family); } },
              ...(onAction ? [{ id: "repair-cluster", label: "自动修复整簇", icon: AutoFix, onSelect: () => { void onAction("RepairErrorCluster", { clusterKey: family }); } }] : []),
            ])}><span className="error-dot" />{family} <span>{list.length}</span></h3>
            {list.map((report) => (
              <article className="error-report-row" key={report.id} onClick={() => onSelectError?.(String(report.id))} onContextMenu={(event) => onOpenMenu(event, [
                { id: "open-detail", label: "\u6253\u5f00\u9519\u8bef\u8be6\u60c5", icon: ArrowUpRight, onSelect: () => onSelectError?.(String(report.id)) },
                ...(onAction && report.status !== "verified" && report.status !== "fixed" ? [{ id: "repair-error", label: "自动修复错误", icon: AutoFix, onSelect: () => { void onAction("RepairError", { errorId: report.id }); } }] : []),
                { id: "copy-id", label: "复制错误 ID", icon: Copy, onSelect: () => { void copyText(report.id); } },
                { id: "copy-path", label: "复制路径", icon: Copy, onSelect: () => { void copyText(report.path); } },
              ])}>
                <span className="error-mark" aria-hidden="true">✕</span>
                <div><strong>{report.id}</strong><small>{report.component} · {report.module}</small><p>{report.symptom || "无摘要"}</p></div>
                <StatusBadge value={report.status} />
                <code title={report.path}>{report.path}</code>
              </article>
            ))}
          </section>
        ))}
        {workspace.error_reports.length === 0 && <div className="large-empty"><AlertTriangle size={24} /><p>暂无错误报告，工作台运行正常。</p></div>}
      </div>
    </section>
  );
}

function formatTimestamp(value: string): string {
  if (!value) return "未记录时间";
  const date = new Date(value);
  return Number.isNaN(date.valueOf()) ? value : date.toLocaleString("zh-CN", { hour12: false });
}

function summarizeEvent(data: Record<string, unknown>): string {
  return Object.entries(data).slice(0, 3).map(([key, value]) => `${key}=${String(value)}`).join(" · ") || "—";
}
