import { BookOpen, FileText, LockKeyhole, PanelRightClose } from "lucide-react";
import type { WorkspaceSnapshot } from "../core/workspace";
import type { HubSelection } from "./hub-view";

export function HubContextSidebar({ workspace, selection, collapseButtonRef, onCollapse }: {
  workspace: WorkspaceSnapshot;
  selection: HubSelection;
  collapseButtonRef: React.RefObject<HTMLButtonElement | null>;
  onCollapse: () => void;
}) {
  const note = selection.kind === "note" ? workspace.vault_files.find((candidate) => candidate.path === selection.id) : null;
  const title = note?.name || selection.id.split(/[\\/]/).pop()?.replace(/\.md$/i, "") || "当前对象";

  return <aside className="hub-context-sidebar" id="hub-context-sidebar" aria-label="笔记上下文侧边栏" data-testid="hub-context-sidebar">
    <header className="hub-context-sidebar-header">
      <div><BookOpen size={15} /><span>笔记上下文</span></div>
      <button ref={collapseButtonRef} type="button" onClick={onCollapse} aria-label="收起笔记上下文侧边栏" title="收起侧边栏"><PanelRightClose size={15} /></button>
    </header>
    <div className="hub-context-sidebar-scroll">
      <section className="hub-context-title">
        <span>当前聚焦</span>
        <h2 title={title}>{title}</h2>
        <code data-testid="hub-context-note-path">{selection.id}</code>
      </section>
      <section className="hub-context-section">
        <h3>内容来源</h3>
        <div><FileText size={14} /><span><strong>真实 Markdown</strong><small>来自当前仓库文件投影</small></span></div>
        <div><LockKeyhole size={14} /><span><strong>只读展示</strong><small>聚焦与切换不会扩大写入权限</small></span></div>
      </section>
      <section className="hub-context-section">
        <h3>导航状态</h3>
        <p>当前共有 <strong>{workspace.vault_files.length}</strong> 篇可切换笔记；选中状态与正文路径保持同步。</p>
      </section>
    </div>
  </aside>;
}
