import {
  Activity,
  AlertTriangle,
  Boxes,
  Bot,
  ChevronsLeft,
  ChevronsRight,
  CircleDot,
  Inbox,
  Layers3,
  Search,
  UsersRound,
} from "lucide-react";
import type { LucideIcon } from "lucide-react";
import { useEffect, useRef } from "react";
import type { WorkspaceSnapshot } from "../core/workspace";
import { useViewStore, type WorkspaceView } from "../core/view-store";
import { MulticaIcon } from "../ui/multica-icon";

interface NavItem {
  id: WorkspaceView;
  label: string;
  icon: LucideIcon;
  count?: number;
}

export function AppSidebar({ workspace }: { workspace: WorkspaceSnapshot }) {
  const activeView = useViewStore((state) => state.activeView);
  const setActiveView = useViewStore((state) => state.setActiveView);
  const collapsed = useViewStore((state) => state.sidebarCollapsed);
  const setCollapsed = useViewStore((state) => state.setSidebarCollapsed);
  const search = useViewStore((state) => state.search);
  const setSearch = useViewStore((state) => state.setSearch);
  const searchInputRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === "f") {
        event.preventDefault();
        searchInputRef.current?.focus();
        searchInputRef.current?.select();
      }
    };
    document.addEventListener("keydown", onKeyDown);
    return () => document.removeEventListener("keydown", onKeyDown);
  }, []);

  const workspaceItems: NavItem[] = [
    { id: "board", label: "工作项", icon: CircleDot, count: workspace.work_items.length },
    { id: "inbox", label: "收件箱", icon: Inbox, count: workspace.attention_items.length },
    { id: "team", label: "Agent 与团队", icon: UsersRound, count: workspace.owners.length },
    {
      id: "units",
      label: "信息与功能单元",
      icon: Boxes,
      count: workspace.information_units.length + workspace.functional_units.length,
    },
    { id: "activity", label: "执行记录", icon: Activity, count: workspace.attempts.length },
    { id: "errors", label: "错误报告", icon: AlertTriangle, count: workspace.error_reports.length },
    { id: "optimization", label: "优化判断", icon: Layers3, count: workspace.optimization_assessment.stages.length },
  ];

  const renderItem = (item: NavItem) => {
    const Icon = item.icon;
    const active = item.id === activeView;
    return (
      <button
        key={`${item.id}-${item.label}`}
        type="button"
        className="sidebar-menu-button"
        data-active={active || undefined}
        title={collapsed ? item.label : undefined}
        onClick={() => setActiveView(item.id)}
      >
        <Icon size={16} strokeWidth={1.8} />
        {!collapsed && <span className="sidebar-menu-label">{item.label}</span>}
        {!collapsed && item.count !== undefined && <span className="sidebar-count">{item.count}</span>}
      </button>
    );
  };

  return (
    <aside className="app-sidebar" data-collapsed={collapsed || undefined}>
      <div className="workspace-switcher">
        <span className="workspace-avatar"><Bot size={16} /></span>
        {!collapsed && (
          <span className="workspace-copy">
            <strong>Codex 智能体团队</strong>
            <small>Global Experience Agent</small>
          </span>
        )}
      </div>

      {!collapsed && (
        <label className="sidebar-search">
          <Search size={15} />
          <input
            ref={searchInputRef}
            value={search}
            onChange={(event) => setSearch(event.target.value)}
            placeholder="搜索工作项..."
            aria-label="搜索工作项"
          />
          <kbd>Ctrl+F</kbd>
        </label>
      )}

      <nav className="sidebar-scroll" aria-label="协作工作台导航">
        {!collapsed && <p className="sidebar-group-label">工作区</p>}
        {workspaceItems.map(renderItem)}
      </nav>

      <div className="sidebar-footer">
        <div className="multica-attribution" title="Global Experience Agent">
          <MulticaIcon />
          {!collapsed && (
            <span>
              <strong>Global Experience Agent</strong>
              <small>统一任务操作控制台</small>
            </span>
          )}
        </div>
        <button
          className="collapse-button"
          type="button"
          onClick={() => setCollapsed(!collapsed)}
          aria-label={collapsed ? "展开侧边栏" : "收起侧边栏"}
        >
          {collapsed ? <ChevronsRight size={16} /> : <ChevronsLeft size={16} />}
        </button>
      </div>
    </aside>
  );
}
