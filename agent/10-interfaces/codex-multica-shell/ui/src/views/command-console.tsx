import {
  AlertTriangle,
  ArrowRight,
  Check,
  Command as CommandIcon,
  History,
  LayoutDashboard,
  List,
  Maximize,
  MessageCircleQuestion,
  Play,
  RefreshCw,
  Route,
  Search,
  Settings2,
  Users,
  X,
} from "lucide-react";
import { useEffect, useMemo, useRef, useState, type ComponentType } from "react";
import {
  workflowStatusLabels,
  workflowStatuses,
  type WorkflowStatus,
  type WorkItem,
  type WorkspaceAction,
  type WorkspaceActionPayload,
  type WorkspaceDataSource,
  type WorkspaceSnapshot,
} from "../core/workspace";
import { useViewStore, type WorkspaceView } from "../core/view-store";

const copy = {
  title: "\u7edf\u4e00\u64cd\u4f5c\u63a7\u5236\u53f0",
  placeholder: "\u641c\u7d22\u4efb\u52a1\uff0c\u6216\u8f93\u5165\u64cd\u4f5c...",
  hint: "\u4ece\u4e00\u4e2a\u5165\u53e3\u627e\u5230\u4efb\u52a1\u5e76\u6267\u884c\u52a8\u4f5c",
  noResults: "\u6ca1\u6709\u5339\u914d\u7684\u4efb\u52a1\u6216\u64cd\u4f5c",
  context: "\u5f53\u524d\u4efb\u52a1",
  navigation: "\u5bfc\u822a",
  taskActions: "\u4efb\u52a1\u64cd\u4f5c",
  workspaceActions: "\u5de5\u4f5c\u53f0\u64cd\u4f5c",
  demoReadOnly: "\u6f14\u793a\u5feb\u7167\u53ea\u652f\u6301\u67e5\u770b\u548c\u5bfc\u822a",
  bridge: "\u901a\u8fc7 GEA \u6865\u63a5\u6267\u884c",
};

type CommandIcon = ComponentType<{ size?: number; strokeWidth?: number; className?: string }>;

export interface ConsoleCommand {
  id: string;
  label: string;
  detail: string;
  group: string;
  keywords: string;
  icon: CommandIcon;
  disabled?: boolean;
  run: () => void | Promise<void>;
}

function normalize(value: string): string {
  return value.trim().toLocaleLowerCase("zh-CN");
}

export function filterConsoleCommands(commands: ConsoleCommand[], query: string): ConsoleCommand[] {
  const needle = normalize(query);
  if (!needle) return commands.slice(0, 12);
  return commands.filter((command) => normalize(`${command.label} ${command.detail} ${command.keywords}`).includes(needle)).slice(0, 12);
}

function viewLabel(view: WorkspaceView): string {
  return ({ board: "\u770b\u677f", activity: "\u6267\u884c\u8bb0\u5f55", team: "\u56e2\u961f", units: "\u5355\u5143", errors: "\u9519\u8bef\u62a5\u544a", inbox: "\u6536\u4ef6\u7bb1", optimization: "\u4f18\u5316\u5224\u65ad", search: "\u641c\u7d22" })[view] ?? view;
}

function itemMatches(item: WorkItem, query: string): boolean {
  const needle = normalize(query);
  return !needle || normalize(`${item.id} ${item.title} ${item.agent_id} ${item.workflow_status}`).includes(needle);
}

export function buildConsoleCommands({
  workspace,
  source,
  selected,
  setActiveView,
  selectWorkItem,
  onAction,
  onOpenSettings,
  onOpenQuestion,
  setScale,
  fitWindow,
}: {
  workspace: WorkspaceSnapshot;
  source: WorkspaceDataSource;
  selected: WorkItem | null;
  setActiveView: (view: WorkspaceView) => void;
  selectWorkItem: (id: string | null) => void;
  onAction: (action: WorkspaceAction, payload?: WorkspaceActionPayload) => Promise<void>;
  onOpenSettings: (item: WorkItem) => void;
  onOpenQuestion: (item: WorkItem) => void;
  setScale?: (value: number) => void;
  fitWindow?: () => void;
}): ConsoleCommand[] {
  const readOnly = source === "demo";
  const commands: ConsoleCommand[] = [
    ...(["board", "activity", "team", "units", "errors", "inbox", "search"] as WorkspaceView[]).map((view) => ({
      id: `view:${view}`,
      label: `\u6253\u5f00${viewLabel(view)}`,
      detail: copy.navigation,
      group: copy.navigation,
      keywords: `${view} ${viewLabel(view)}`,
      icon: view === "board" ? LayoutDashboard : view === "activity" ? List : view === "team" ? Users : view === "units" ? Settings2 : AlertTriangle,
      run: () => setActiveView(view),
    })),
    {
      id: "refresh",
      label: "\u5237\u65b0\u5de5\u4f5c\u53f0",
      detail: copy.workspaceActions,
      group: copy.workspaceActions,
      keywords: "refresh reload",
      icon: RefreshCw,
      run: () => onAction("Refresh"),
    },
    {
      id: "resume",
      label: "\u6062\u590d GEA \u4f1a\u8bdd",
      detail: readOnly ? copy.demoReadOnly : copy.bridge,
      group: copy.workspaceActions,
      keywords: "resume recover session",
      icon: History,
      disabled: readOnly,
      run: () => onAction("Resume"),
    },
    {
      id: "continue",
      label: "\u7ee7\u7eed GEA \u4f1a\u8bdd",
      detail: readOnly ? copy.demoReadOnly : copy.bridge,
      group: copy.workspaceActions,
      keywords: "continue run execute",
      icon: Play,
      disabled: readOnly,
      run: () => onAction("Continue"),
    },
  ];

  if (setScale || fitWindow) {
    commands.push({
      id: "scale:fit",
      label: "\u754c\u9762\u7f29\u653e\uff1a\u9002\u5e94\u7a97\u53e3",
      detail: "\u81ea\u52a8\u9002\u5e94\u5f53\u524d\u7a97\u53e3\u5927\u5c0f",
      group: "\u754c\u9762",
      keywords: "scale fit zoom \u9002\u5e94\u7a97\u53e3 \u7f29\u653e \u6bd4\u4f8b",
      icon: Maximize,
      disabled: !fitWindow,
      run: () => fitWindow?.(),
    });
    commands.push({
      id: "scale:100",
      label: "\u754c\u9762\u7f29\u653e\uff1a100%",
      detail: "\u6062\u590d\u9ed8\u8ba4\u6bd4\u4f8b",
      group: "\u754c\u9762",
      keywords: "scale zoom 100 \u9ed8\u8ba4 \u6bd4\u4f8b \u7f29\u653e",
      icon: Maximize,
      disabled: !setScale,
      run: () => setScale?.(100),
    });
    commands.push({
      id: "scale:90",
      label: "\u754c\u9762\u7f29\u653e\uff1a90%",
      detail: "\u7f29\u5c0f\u754c\u9762",
      group: "\u754c\u9762",
      keywords: "scale zoom 90 \u7f29\u5c0f \u6bd4\u4f8b \u7f29\u653e",
      icon: Maximize,
      disabled: !setScale,
      run: () => setScale?.(90),
    });
    commands.push({
      id: "scale:80",
      label: "\u754c\u9762\u7f29\u653e\uff1a80%",
      detail: "\u7f29\u5c0f\u754c\u9762",
      group: "\u754c\u9762",
      keywords: "scale zoom 80 \u7f29\u5c0f \u6bd4\u4f8b \u7f29\u653e",
      icon: Maximize,
      disabled: !setScale,
      run: () => setScale?.(80),
    });
    commands.push({
      id: "scale:120",
      label: "\u754c\u9762\u7f29\u653e\uff1a120%",
      detail: "\u653e\u5927\u754c\u9762",
      group: "\u754c\u9762",
      keywords: "scale zoom 120 \u653e\u5927 \u6bd4\u4f8b \u7f29\u653e",
      icon: Maximize,
      disabled: !setScale,
      run: () => setScale?.(120),
    });
  }

  if (selected) {
    commands.push({
      id: `open:${selected.id}`,
      label: `\u6253\u5f00\u4efb\u52a1 ${selected.title}`,
      detail: `${selected.id} \u00b7 ${selected.agent_id}`,
      group: copy.context,
      keywords: `${selected.id} ${selected.title} ${selected.agent_id}`,
      icon: Search,
      run: () => selectWorkItem(selected.id),
    });
    commands.push({
      id: `settings:${selected.id}`,
      label: "\u4fee\u6539\u5f53\u524d\u4efb\u52a1\u8bbe\u7f6e",
      detail: readOnly ? copy.demoReadOnly : selected.title,
      group: copy.taskActions,
      keywords: "settings priority labels due review",
      icon: Settings2,
      disabled: readOnly,
      run: () => onOpenSettings(selected),
    });
    commands.push({
      id: `ask:${selected.id}`,
      label: "询问当前任务",
      detail: readOnly ? copy.demoReadOnly : "提交到 GEA 当前任务上下文",
      group: copy.taskActions,
      keywords: "ask question context summary",
      icon: MessageCircleQuestion,
      disabled: readOnly,
      run: () => onOpenQuestion(selected),
    });
    commands.push({
      id: `route:${selected.id}`,
      label: "\u8def\u7531\u5f53\u524d\u8d1f\u8d23\u4eba",
      detail: readOnly ? copy.demoReadOnly : selected.agent_id,
      group: copy.taskActions,
      keywords: "route owner agent",
      icon: Route,
      disabled: readOnly || !selected.agent_id.startsWith("codex-"),
      run: () => onAction("RouteOwner", { owner: selected.agent_id }),
    });
    workflowStatuses.filter((status) => status !== selected.workflow_status).forEach((status) => {
      commands.push({
        id: `move:${selected.id}:${status}`,
        label: `\u79fb\u52a8\u4efb\u52a1\u5230${workflowStatusLabels[status]}`,
        detail: readOnly ? copy.demoReadOnly : selected.title,
        group: copy.taskActions,
        keywords: `move status ${status} ${workflowStatusLabels[status]}`,
        icon: ArrowRight,
        disabled: readOnly,
        run: () => onAction("MoveWorkItem", { workItemId: selected.id, targetStatus: status, position: workspace.work_items.filter((item) => item.workflow_status === status).length }),
      });
    });
  }

  workspace.work_items.filter((item) => itemMatches(item, "")).slice(0, 24).forEach((item) => {
    commands.push({
      id: `select:${item.id}`,
      label: `\u6253\u5f00\u4efb\u52a1 ${item.title}`,
      detail: `${item.id} \u00b7 ${workflowStatusLabels[item.workflow_status]}`,
      group: "\u4efb\u52a1",
      keywords: `${item.id} ${item.title} ${item.agent_id} ${item.workflow_status}`,
      icon: Check,
      run: () => selectWorkItem(item.id),
    });
  });
  return commands;
}

export function CommandConsole({ workspace, source, onAction, onOpenSettings, onOpenQuestion, setScale, fitWindow }: { workspace: WorkspaceSnapshot; source: WorkspaceDataSource; onAction: (action: WorkspaceAction, payload?: WorkspaceActionPayload) => Promise<void>; onOpenSettings: (item: WorkItem) => void; onOpenQuestion: (item: WorkItem) => void; setScale?: (value: number) => void; fitWindow?: () => void }) {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState("");
  const [highlighted, setHighlighted] = useState(0);
  const inputRef = useRef<HTMLInputElement>(null);
  const selectedId = useViewStore((state) => state.selectedWorkItemId);
  const selected = workspace.work_items.find((item) => item.id === selectedId) ?? null;
  const setActiveView = useViewStore((state) => state.setActiveView);
  const selectWorkItem = useViewStore((state) => state.selectWorkItem);
  const commands = useMemo(() => buildConsoleCommands({ workspace, source, selected, setActiveView, selectWorkItem, onAction, onOpenSettings, onOpenQuestion, setScale, fitWindow }), [workspace, source, selected, setActiveView, selectWorkItem, onAction, onOpenSettings, onOpenQuestion, setScale, fitWindow]);
  const filtered = useMemo(() => filterConsoleCommands(commands, query), [commands, query]);

  useEffect(() => {
    const handleKeyDown = (event: KeyboardEvent) => {
      const target = event.target as HTMLElement | null;
      const typing = target?.tagName === "INPUT" || target?.tagName === "TEXTAREA" || target?.isContentEditable;
      if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") { event.preventDefault(); setOpen(true); return; }
      if (!open && event.key === "/" && !typing) { event.preventDefault(); setOpen(true); return; }
      if (!open) return;
      if (event.key === "Escape") { event.preventDefault(); setOpen(false); return; }
      if (event.key === "ArrowDown") { event.preventDefault(); setHighlighted((index) => Math.min(index + 1, Math.max(0, filtered.length - 1))); }
      if (event.key === "ArrowUp") { event.preventDefault(); setHighlighted((index) => Math.max(index - 1, 0)); }
      if (event.key === "Enter" && filtered[highlighted] && !filtered[highlighted].disabled) { event.preventDefault(); void execute(filtered[highlighted]); }
    };
    document.addEventListener("keydown", handleKeyDown);
    return () => document.removeEventListener("keydown", handleKeyDown);
  }, [filtered, highlighted, open]);

  useEffect(() => { if (open) { setHighlighted(0); requestAnimationFrame(() => inputRef.current?.focus()); } else { setQuery(""); } }, [open]);
  useEffect(() => { setHighlighted(0); }, [query]);

  const execute = async (command: ConsoleCommand) => { if (command.disabled) return; setOpen(false); setQuery(""); await command.run(); };

  return <>
    <button className="toolbar-button console-launcher" type="button" onClick={() => setOpen(true)} aria-label={copy.title} title={`${copy.title} (Ctrl/Cmd+K)`}><CommandIcon size={14} />{copy.title}<kbd>{"\u2318K"}</kbd></button>
    {open && <div className="command-console-backdrop" role="presentation" onMouseDown={(event) => { if (event.target === event.currentTarget) setOpen(false); }}>
      <section className="command-console" role="dialog" aria-modal="true" aria-labelledby="command-console-title">
        <header className="command-console-header"><div><CommandIcon size={16} /><strong id="command-console-title">{copy.title}</strong><span>{copy.hint}</span></div><button type="button" className="icon-button" onClick={() => setOpen(false)} aria-label={"\u5173\u95ed"}><X size={15} /></button></header>
        <label className="command-console-input"><Search size={16} /><input ref={inputRef} value={query} onChange={(event) => setQuery(event.target.value)} placeholder={copy.placeholder} aria-label={copy.placeholder} /><kbd>Esc</kbd></label>
        {selected && <div className="command-console-context"><span>{copy.context}</span><strong>{selected.title}</strong><small>{selected.id}</small></div>}
        <div className="command-console-list" role="listbox" aria-label={copy.title}>
          {filtered.map((command, index) => { const Icon = command.icon; return <button key={command.id} type="button" role="option" aria-selected={highlighted === index} disabled={command.disabled} className="command-console-item" data-highlighted={highlighted === index || undefined} onMouseEnter={() => setHighlighted(index)} onClick={() => void execute(command)}><Icon size={15} /><span><strong>{command.label}</strong><small>{command.detail}</small></span><em>{command.group}</em>{command.id.startsWith("move:") && <ArrowRight size={13} />}</button>; })}
          {filtered.length === 0 && <div className="command-console-empty"><Search size={18} /><span>{copy.noResults}</span></div>}
        </div>
        <footer className="command-console-footer"><span><kbd>{"\u2191"}</kbd><kbd>{"\u2193"}</kbd>{" \u9009\u62e9"}</span><span><kbd>Enter</kbd>{" \u6267\u884c"}</span><span><kbd>Esc</kbd>{" \u53d6\u6d88"}</span></footer>
      </section>
    </div>}
  </>;
}
