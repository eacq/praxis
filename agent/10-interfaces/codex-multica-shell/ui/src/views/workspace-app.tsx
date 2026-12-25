import { Columns2, Columns3, History, Maximize2, MessageCircleQuestion, Moon, PanelRightOpen, Play, Plus, RefreshCw, Rows3, Sun, X } from "lucide-react";
import { useQuery, useQueryClient } from "@tanstack/react-query";
import { useEffect, useMemo, useRef, useState } from "react";
import { loadWorkspace, normalizeWorkspace, persistWorkspaceCache, runWorkspaceAction, workflowStatuses, workflowStatusLabels, type WorkItem, type WorkItemPriority, type WorkspaceAction, type WorkspaceActionPayload, type WorkspaceSnapshot } from "../core/workspace";
import { actionConfirmation, type ActionConfirmation } from "../core/action-confirmation";
import { useViewStore, type ThemeMode, type WorkspaceView } from "../core/view-store";
import { AppSidebar } from "./app-sidebar";
import { CommandConsole } from "./command-console";
import { ExecutionInspector } from "./execution-inspector";
import { HubContextSidebar } from "./hub-context-sidebar";
import { HubView, type HubSelection } from "./hub-view";
import { SearchView } from "./search-view";
import { WorkBoard } from "./work-board";
import { ActivityView, ErrorReportsView, InboxView, OptimizationView, TeamView, UnitsView } from "./workspace-secondary-views";
import { ContextMenu, type ContextMenuItem, type ContextMenuState } from "../ui/context-menu";
import { StatusBadge } from "../ui/status";
import { MulticaIcon } from "../ui/multica-icon";

const viewTabs: Array<{ id: WorkspaceView; label: string }> = [{ id: "board", label: "Board" }, { id: "activity", label: "Activity" }, { id: "team", label: "Agents" }, { id: "units", label: "Units" }, { id: "errors", label: "Errors" }, { id: "inbox", label: "Inbox" }, { id: "optimization", label: "Optimization" }, { id: "search", label: "Search" }];

export async function closeAfterSuccessfulAction(run: () => Promise<boolean>, close: () => void): Promise<boolean> {
  const succeeded = await run();
  if (succeeded) close();
  return succeeded;
}

export function normalizeWorkspaceActionProjection(projection: unknown): WorkspaceSnapshot {
  return normalizeWorkspace(projection);
}

export function WorkspaceApp() {
  const queryClient = useQueryClient();
  const query = useQuery({ queryKey: ["global-experience-agent", "workspace"], queryFn: () => loadWorkspace() });
  const [feedback, setFeedback] = useState("");
  const [feedbackTone, setFeedbackTone] = useState<"success" | "error">("success");
  const [busy, setBusy] = useState(false);
  const [newTask, setNewTask] = useState(false);
  const [questionItem, setQuestionItem] = useState<WorkItem | null>(null);
  const [settingsItem, setSettingsItem] = useState<WorkItem | null>(null);
  const [hubSelection, setHubSelection] = useState<HubSelection | null>(null);
  const [taskFocus, setTaskFocus] = useState(false);
  const [inspectorCollapsed, setInspectorCollapsed] = useState(false);
  const [hubSidebarCollapsed, setHubSidebarCollapsed] = useState(true);
  const [maximizedPanel, setMaximizedPanel] = useState<"none" | "board" | "inspector">("none");
  const [centerSplit, setCenterSplit] = useState<number | null>(null);
  const [hiddenStatuses, setHiddenStatuses] = useState<typeof workflowStatuses[number][]>([]);
  const [boardDense, setBoardDense] = useState(false);
  const [menu, setMenu] = useState<ContextMenuState | null>(null);
  const [confirmation, setConfirmation] = useState<{ action: WorkspaceAction; payload: WorkspaceActionPayload; copy: ActionConfirmation } | null>(null);
  const [theme, setTheme] = useState<ThemeMode>("light");
  const [scale, setScale] = useState(100);
  const [autoFit, setAutoFit] = useState(false);
  const sourceRef = useRef<"injected" | "bridge" | "demo">("demo");
  const hubSidebarRailRef = useRef<HTMLButtonElement>(null);
  const hubSidebarCollapseRef = useRef<HTMLButtonElement>(null);
  const restoreHubSidebarFocus = useRef(false);
  const cacheRefreshAttempted = useRef(false);
  const activeView = useViewStore((state) => state.activeView);
  const setActiveView = useViewStore((state) => state.setActiveView);
  const selectedId = useViewStore((state) => state.selectedWorkItemId);
  const selectWorkItem = useViewStore((state) => state.selectWorkItem);
  const storedTheme = useViewStore((state) => state.theme);
  const setStoredTheme = useViewStore((state) => state.setTheme);

  useEffect(() => { setTheme(storedTheme); }, [storedTheme]);
  useEffect(() => { document.documentElement.dataset.theme = theme; }, [theme]);
  useEffect(() => { setTaskFocus(Boolean(selectedId)); }, [selectedId]);
  useEffect(() => {
    if (hubSelection?.kind === "note") selectWorkItem(null);
  }, [hubSelection, selectWorkItem]);
  useEffect(() => {
    if (!restoreHubSidebarFocus.current || hubSelection?.kind !== "note") return;
    restoreHubSidebarFocus.current = false;
    (hubSidebarCollapsed ? hubSidebarRailRef.current : hubSidebarCollapseRef.current)?.focus();
  }, [hubSelection?.kind, hubSidebarCollapsed]);
  useEffect(() => {
    const onFocusWorkItem = (event: Event) => {
      const id = String((event as CustomEvent<string>).detail || "");
      if (!id) return;
      selectWorkItem(id);
      setHubSelection({ kind: "work-item", id });
      setTaskFocus(true);
    };
    window.addEventListener("codex:focus-work-item", onFocusWorkItem);
    return () => window.removeEventListener("codex:focus-work-item", onFocusWorkItem);
  }, [selectWorkItem]);
  useEffect(() => {
    if (activeView !== "optimization") return;
    selectWorkItem(null);
    setHubSelection(null);
    setTaskFocus(false);
    setInspectorCollapsed(false);
    setMaximizedPanel("none");
  }, [activeView, selectWorkItem]);
  const clearContext = () => {
    setHubSelection(null);
    selectWorkItem(null);
    setTaskFocus(false);
    setInspectorCollapsed(false);
    setMaximizedPanel("none");
  };
  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      if (menu) { setMenu(null); return; }
      if (newTask || questionItem || settingsItem) return;
      const target = event.target as HTMLElement | null;
      if (target?.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(target?.tagName || "")) return;
      if (!hubSelection && !selectedId && !taskFocus && !inspectorCollapsed && maximizedPanel === "none") return;
      event.preventDefault();
      clearContext();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [hubSelection, selectedId, taskFocus, inspectorCollapsed, maximizedPanel, menu, newTask, questionItem, settingsItem]);

  const performActionDirect = async (action: WorkspaceAction, payload: WorkspaceActionPayload = {}): Promise<boolean> => {
    setBusy(true); setFeedback("Working through the typed action bridge..."); setFeedbackTone("success");
    try {
      const result = await runWorkspaceAction(action, payload);
      if (result.projection) {
        const projection = normalizeWorkspaceActionProjection(result.projection);
        queryClient.setQueryData(["global-experience-agent", "workspace"], { snapshot: projection, source: sourceRef.current });
        persistWorkspaceCache(projection, sourceRef.current);
      } else if (action === "Refresh") {
        queryClient.setQueryData(["global-experience-agent", "workspace"], await loadWorkspace({ bypassCache: true }));
      } else {
        await queryClient.fetchQuery({ queryKey: ["global-experience-agent", "workspace"], queryFn: () => loadWorkspace({ bypassCache: true }) });
      }
      setFeedback(result.message || `${action} completed.`);
      return true;
    } catch (error) { setFeedbackTone("error"); setFeedback(error instanceof Error ? error.message : String(error)); return false; } finally { setBusy(false); }
  };
  const performActionWithResult = async (action: WorkspaceAction, payload: WorkspaceActionPayload = {}): Promise<boolean> => {
    const copy = actionConfirmation(action);
    if (copy) { setConfirmation({ action, payload, copy }); return false; }
    return performActionDirect(action, payload);
  };
  const performAction = async (action: WorkspaceAction, payload: WorkspaceActionPayload = {}): Promise<void> => {
    await performActionWithResult(action, payload);
  };
  const confirmPendingAction = async () => {
    if (!confirmation) return;
    const { action, payload } = confirmation;
    setConfirmation(null);
    await performActionDirect(action, payload);
  };
  const openMenu = (event: React.MouseEvent, items: ContextMenuItem[]) => { event.preventDefault(); setMenu({ x: event.clientX, y: event.clientY, items }); };
  const selected = query.data?.snapshot.work_items.find((item) => item.id === selectedId) || null;
  useEffect(() => {
    if (query.data?.cache !== "fresh") { cacheRefreshAttempted.current = false; return; }
    if (cacheRefreshAttempted.current) return;
    cacheRefreshAttempted.current = true;
    void queryClient.fetchQuery({ queryKey: ["global-experience-agent", "workspace"], queryFn: () => loadWorkspace({ bypassCache: true }) });
  }, [query.data?.cache, query.refetch]);
  const fitWindow = () => { setAutoFit(true); setScale(Math.max(70, Math.min(100, Math.round((window.innerWidth / 1440) * 100)))); };
  if (!query.data) return <main className="workspace-loader"><MulticaIcon className="loader-icon" /><strong>Loading Agent Collaboration Workspace</strong><span>Reading the stable projection...</span></main>;
  const workspace = query.data.snapshot; sourceRef.current = query.data.source;
  const sourceLabel = query.data.source === "demo" ? "Demo" : query.data.source === "bridge" ? "Bridge" : "Injected";
  const toggleTheme = () => { const next = theme === "light" ? "dark" : "light"; setTheme(next); setStoredTheme(next); };
  const navigateToView = (view: WorkspaceView) => {
    setActiveView(view);
    // A view change is also the explicit return path from a focused object.
    // Clear contextual state so the selected tab cannot keep rendering a stale HubView.
    clearContext();
  };
  const primary = <>{activeView === "board" && <WorkBoard workspace={workspace} onAction={performAction} onOpenSettings={setSettingsItem} onCreate={() => setNewTask(true)} hiddenStatuses={hiddenStatuses} boardDense={boardDense} onOpenMenu={openMenu} onSetHiddenStatuses={setHiddenStatuses} />}{activeView === "activity" && <ActivityView workspace={workspace} onOpenMenu={openMenu} />}{activeView === "team" && <TeamView workspace={workspace} onOpenMenu={openMenu} onRouteOwner={(owner) => void performAction("RouteOwner", { owner })} onSelectOwner={(id) => { setTaskFocus(true); setHubSelection({ kind: "owner", id }); }} />}{activeView === "units" && <UnitsView workspace={workspace} onOpenMenu={openMenu} onInspectRecovery={() => void performAction("InspectRecovery")} actionBusy={busy} onSelectUnit={(id) => { setTaskFocus(true); setHubSelection({ kind: "unit", id }); }} onSelectNode={(id, kind) => { setTaskFocus(true); setHubSelection({ kind, id }); }} onOpenNote={(path) => { setTaskFocus(true); setHubSelection({ kind: "note", id: path }); }} onSelectGraph={() => { setTaskFocus(true); setHubSelection({ kind: "graph", id: "relations" }); }} />}{activeView === "errors" && <ErrorReportsView workspace={workspace} onOpenMenu={openMenu} onSelectError={(id) => { setTaskFocus(true); setHubSelection({ kind: "error", id }); }} />}{activeView === "inbox" && <InboxView workspace={workspace} onOpenMenu={openMenu} />}{activeView === "optimization" && <OptimizationView workspace={workspace} />}{activeView === "search" && <SearchView workspace={workspace} onOpenWorkItem={(id) => { selectWorkItem(id); setTaskFocus(true); }} onOpenUnit={(id) => { setTaskFocus(true); setHubSelection({ kind: "unit", id }); }} onOpenOwner={(id) => { setTaskFocus(true); setHubSelection({ kind: "owner", id }); }} onOpenError={(id) => { setTaskFocus(true); setHubSelection({ kind: "error", id }); }} />}</>;
  const readOnly = query.data.source === "demo";
  const createTask = async (title: string, goal: string) => { const succeeded = await closeAfterSuccessfulAction(() => performActionWithResult("CreateWorkItem", { title, goal }), () => setNewTask(false)); if (!succeeded) return; const next = queryClient.getQueryData<{ snapshot?: { work_items?: WorkItem[] } }>(["global-experience-agent", "workspace"]); const created = next?.snapshot?.work_items?.find((item) => item.title === title); if (created) { selectWorkItem(created.id); setTaskFocus(true); } };
  const askTask = async (question: string) => { if (!questionItem) return; await closeAfterSuccessfulAction(() => performActionWithResult("AskWorkItem", { workItemId: questionItem.id, question }), () => setQuestionItem(null)); };
  const saveSettings = async (settings: { priority: WorkItemPriority; labels: string[]; due_at: string | null; human_review_required: boolean }) => { if (!settingsItem) return; await closeAfterSuccessfulAction(() => performActionWithResult("UpdateWorkItemSettings", { workItemId: settingsItem.id, settings }), () => setSettingsItem(null)); };
  const setNoteSidebarCollapsed = (collapsed: boolean) => { restoreHubSidebarFocus.current = true; setHubSidebarCollapsed(collapsed); };
  return <div className="app-shell" data-theme={theme} data-cache-state={query.data.cache ?? "miss"} data-task-focus={taskFocus || undefined} data-maximized={maximizedPanel === "none" ? undefined : maximizedPanel}>
    <AppSidebar workspace={workspace} />
    <main className="workspace-main">
      <header className="topbar"><CommandConsole workspace={workspace} source={query.data.source} onAction={performAction} onOpenSettings={setSettingsItem} onOpenQuestion={setQuestionItem} setScale={(value) => { setAutoFit(false); setScale(Math.max(70, Math.min(130, value))); }} fitWindow={fitWindow} /><div className="title-group"><h1>智能体协作工作台</h1><span className="source-pill source-demo">{sourceLabel}</span></div><div className="topbar-actions"><span className="status-badge status-active">idle</span><button type="button" className="icon-button" onClick={toggleTheme} aria-label="切换主题" title="切换主题">{theme === "light" ? <Moon size={15} /> : <Sun size={15} />}</button><button type="button" className="icon-button" onClick={() => void performAction("Refresh")} disabled={busy} aria-label="刷新" title="刷新"><RefreshCw size={15} className={busy ? "spin" : undefined} /></button></div></header>
      <nav className="viewbar" aria-label="工作台视图"><div className="view-tabs">{viewTabs.map((tab) => <button type="button" key={tab.id} data-active={activeView === tab.id || undefined} aria-current={activeView === tab.id ? "page" : undefined} title={`切换到${tab.label}视图`} onClick={() => navigateToView(tab.id)}>{tab.label}</button>)}</div><div className="viewbar-metrics"><span>工作项 <strong>{workspace.work_items.length}</strong></span><span>尝试 <strong>{workspace.attempts.length}</strong></span>{activeView === "board" && <button type="button" className="toolbar-button board-density-toggle" data-testid="board-density-toggle" aria-pressed={boardDense} title="切换任务卡密度，不改变任务数据或状态" onClick={() => setBoardDense((value) => !value)}>{boardDense ? "标准布局" : "紧凑布局"}</button>}<button type="button" className="toolbar-button task-focus-toggle" data-testid="task-focus-toggle" aria-pressed={taskFocus} title="切换任务聚焦；不会改变任务数据或执行状态" onClick={() => setTaskFocus((value) => !value)}>{taskFocus ? "退出聚焦" : "任务聚焦"}</button></div></nav>
      {feedback && <div className={`action-feedback action-feedback-${feedbackTone}`} role="status" aria-live={feedbackTone === "error" ? "assertive" : "polite"}><span>{feedback}</span><button type="button" className="action-feedback-dismiss" aria-label="关闭反馈" title="关闭反馈" onClick={() => setFeedback("")}>×</button></div>}
      <div className="content-with-inspector" data-hub={hubSelection ? true : undefined} data-hub-sidebar-collapsed={hubSelection?.kind === "note" && hubSidebarCollapsed ? true : undefined} data-hub-sidebar-expanded={hubSelection?.kind === "note" && !hubSidebarCollapsed ? true : undefined}><section className="primary-content" data-response-area="true">{hubSelection ? <HubView workspace={workspace} selection={hubSelection} onAction={performAction} onOpenSettings={setSettingsItem} onOpenQuestion={setQuestionItem} onExit={() => setHubSelection(null)} onSelectWorkItem={(id) => { selectWorkItem(id); setHubSelection({ kind: "work-item", id }); }} onSelectUnit={(id) => setHubSelection({ kind: "unit", id })} onSelectNote={(path) => setHubSelection({ kind: "note", id: path })} onOpenMenu={openMenu} busy={busy} readOnly={readOnly} /> : primary}</section><div className="pane-resize-handle inspector-resize-handle" aria-hidden="true" />{selected && !inspectorCollapsed && <ExecutionInspector workspace={workspace} item={selected} onAction={performAction} onOpenSettings={setSettingsItem} onOpenQuestion={setQuestionItem} readOnly={readOnly} actionBusy={busy} onCollapse={() => setInspectorCollapsed(true)} onOpenMenu={openMenu} maximized={maximizedPanel === "inspector"} onMaximize={() => setMaximizedPanel((value) => value === "inspector" ? "none" : "inspector")} />}{selected && inspectorCollapsed && <button type="button" className="inspector-rail" onClick={() => setInspectorCollapsed(false)} aria-label="展开任务检查器"><PanelRightOpen size={15} /></button>}{hubSelection?.kind === "note" && (hubSidebarCollapsed ? <button ref={hubSidebarRailRef} type="button" className="inspector-rail hub-context-rail" onClick={() => setNoteSidebarCollapsed(false)} aria-label="展开笔记上下文侧边栏" aria-controls="hub-context-sidebar" aria-expanded="false" data-testid="hub-context-rail"><PanelRightOpen size={15} /></button> : <HubContextSidebar workspace={workspace} selection={hubSelection} collapseButtonRef={hubSidebarCollapseRef} onCollapse={() => setNoteSidebarCollapsed(true)} />)}</div>
    </main>
    <div className={`screen-fit-control${autoFit ? " visible" : ""}`}><span>缩放</span><input type="range" min="70" max="130" value={scale} onChange={(event) => { setAutoFit(false); setScale(Number(event.target.value)); }} aria-label="界面缩放" /><span className="screen-fit-value">{scale}%</span><button type="button" className="screen-fit-auto" data-auto={autoFit || undefined} onClick={fitWindow}>适应窗口</button><button type="button" onClick={() => setMaximizedPanel((value) => value === "board" ? "none" : "board")} aria-label="切换全屏">{maximizedPanel === "board" ? "还原" : "全屏"}</button></div>
    {menu && <ContextMenu state={menu} onClose={() => setMenu(null)} />}{confirmation && <ConfirmActionDialog copy={confirmation.copy} busy={busy} onCancel={() => setConfirmation(null)} onConfirm={() => void confirmPendingAction()} />}{newTask && <NewTaskDialog busy={busy} onClose={() => setNewTask(false)} onCreate={createTask} />}{questionItem && <QuestionDialog item={questionItem} busy={busy} onClose={() => setQuestionItem(null)} onAsk={askTask} />}{settingsItem && <SettingsDialog item={settingsItem} busy={busy} onClose={() => setSettingsItem(null)} onSave={saveSettings} />}
  </div>;
}

function ConfirmActionDialog({ copy, busy, onCancel, onConfirm }: { copy: ActionConfirmation; busy: boolean; onCancel: () => void; onConfirm: () => void }) { return <div className="modal-backdrop" role="presentation" onMouseDown={(event) => event.target === event.currentTarget && onCancel()}><section className="task-settings-dialog destructive-confirm-dialog" data-testid="destructive-confirm-dialog" data-action={copy.action} data-irreversible={copy.irreversible ? "true" : "false"} role="dialog" aria-modal="true"><header className="dialog-header"><h2>{copy.title}</h2><button type="button" onClick={onCancel} aria-label="关闭"><X size={15} /></button></header><p className="dialog-subtitle" data-testid="destructive-confirm-detail">{copy.detail}</p>{copy.irreversible && <p className="dialog-warning" data-testid="destructive-confirm-irreversible">该操作不可撤销，请确认回滚边界后再继续。</p>}<div className="dialog-footer"><button type="button" onClick={onCancel}>取消</button><button type="button" className="toolbar-button-primary destructive-confirm-button" data-testid="confirm-destructive-action" disabled={busy} onClick={onConfirm}>确认执行</button></div></section></div>; }
function NewTaskDialog({ busy, onClose, onCreate }: { busy: boolean; onClose: () => void; onCreate: (title: string, goal: string) => Promise<void> }) { const [title, setTitle] = useState(""); const [goal, setGoal] = useState(""); return <div className="modal-backdrop" role="presentation" onMouseDown={(event) => event.target === event.currentTarget && onClose()}><section className="task-settings-dialog" role="dialog" aria-modal="true"><header className="dialog-header"><h2>新建任务</h2><button type="button" onClick={onClose} aria-label="关闭"><X size={15} /></button></header><label className="field-label">标题<input value={title} onChange={(event) => setTitle(event.target.value)} autoFocus maxLength={200} /></label><label className="field-label">目标<textarea value={goal} onChange={(event) => setGoal(event.target.value)} maxLength={500} /></label><div className="dialog-footer"><button type="button" onClick={onClose}>取消</button><button type="button" className="toolbar-button-primary" disabled={busy || !title.trim()} onClick={() => void onCreate(title.trim(), goal.trim() || title.trim())}>创建</button></div></section></div>; }
function QuestionDialog({ item, busy, onClose, onAsk }: { item: WorkItem; busy: boolean; onClose: () => void; onAsk: (question: string) => Promise<void> }) { const [question, setQuestion] = useState(""); return <div className="modal-backdrop" role="presentation" onMouseDown={(event) => event.target === event.currentTarget && onClose()}><section className="task-settings-dialog" role="dialog" aria-modal="true"><header className="dialog-header"><h2>询问任务</h2><button type="button" onClick={onClose} aria-label="关闭"><X size={15} /></button></header><p className="dialog-subtitle">{item.title}</p><textarea className="field-label" value={question} onChange={(event) => setQuestion(event.target.value)} maxLength={2000} autoFocus placeholder="请输入需要澄清的问题" /><div className="dialog-footer"><button type="button" onClick={onClose}>取消</button><button type="button" className="toolbar-button-primary" disabled={busy || !question.trim()} onClick={() => void onAsk(question.trim())}>提交</button></div></section></div>; }
function SettingsDialog({ item, busy, onClose, onSave }: { item: WorkItem; busy: boolean; onClose: () => void; onSave: (settings: { priority: WorkItemPriority; labels: string[]; due_at: string | null; human_review_required: boolean }) => Promise<void> }) { const [priority, setPriority] = useState<WorkItemPriority>(item.settings.priority); const [labels, setLabels] = useState(item.settings.labels.join(", ")); const [humanReview, setHumanReview] = useState(item.settings.human_review_required); return <div className="modal-backdrop" role="presentation" onMouseDown={(event) => event.target === event.currentTarget && onClose()}><section className="task-settings-dialog" role="dialog" aria-modal="true"><header className="dialog-header"><h2>任务设置</h2><button type="button" onClick={onClose} aria-label="关闭"><X size={15} /></button></header><label className="field-label">优先级<select value={priority} onChange={(event) => setPriority(event.target.value as WorkItemPriority)}><option value="low">低</option><option value="medium">中</option><option value="high">高</option><option value="urgent">紧急</option></select></label><label className="field-label">标签<input value={labels} onChange={(event) => setLabels(event.target.value)} /></label><label className="checkbox-label"><input type="checkbox" checked={humanReview} onChange={(event) => setHumanReview(event.target.checked)} />需要人工审核</label><div className="dialog-footer"><button type="button" onClick={onClose}>取消</button><button type="button" className="toolbar-button-primary" disabled={busy} onClick={() => void onSave({ priority, labels: labels.split(/[,，]/).map((label) => label.trim()).filter(Boolean).slice(0, 8), due_at: item.settings.due_at, human_review_required: humanReview })}>保存</button></div></section></div>; }
