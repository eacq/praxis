import { ArrowLeft, ArrowUpRight, BookOpen, Copy, GitBranch, Link2, MessageCircleQuestion, Network, Route, Settings2 } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import type { VaultFileContent, WorkItem, WorkspaceAction, WorkspaceActionPayload, WorkspaceSnapshot } from "../core/workspace";
import { readVaultFile, workflowStatusLabels } from "../core/workspace";
import { AgentAvatar, StatusBadge } from "../ui/status";
import { copyText, type ContextMenuItem } from "../ui/context-menu";
import { renderMarkdown } from "../ui/markdown";
import { RelationGraph } from "./workspace-secondary-views";

export type HubSelectionKind = "work-item" | "unit" | "owner" | "error" | "note" | "graph";
export interface HubSelection { kind: HubSelectionKind; id: string }

function Panel({ title, children }: { title: string; children: React.ReactNode }) {
  return <section className="hub-panel"><h4>{title}</h4><div className="hub-panel-body">{children}</div></section>;
}

export function HubView({ workspace, selection, onAction, onOpenSettings, onOpenQuestion, onExit, onSelectWorkItem, onSelectUnit, onSelectNote, onOpenMenu, busy, readOnly }: {
  workspace: WorkspaceSnapshot;
  selection: HubSelection;
  onAction: (action: WorkspaceAction, payload?: WorkspaceActionPayload) => Promise<void>;
  onOpenSettings: (item: WorkItem) => void;
  onOpenQuestion: (item: WorkItem) => void;
  onExit: () => void;
  onSelectWorkItem: (id: string) => void;
  onSelectUnit: (id: string) => void;
  onSelectNote: (path: string) => void;
  onOpenMenu: (event: React.MouseEvent, items: ContextMenuItem[]) => void;
  busy: boolean;
  readOnly: boolean;
}) {
  const [focusedNote, setFocusedNote] = useState<VaultFileContent | null>(null);
  const [noteLoadState, setNoteLoadState] = useState<"idle" | "loading" | "ready" | "error">("idle");
  const [noteLoadAttempt, setNoteLoadAttempt] = useState(0);
  const noteButtonRefs = useRef(new Map<string, HTMLButtonElement>());
  const retryButtonRef = useRef<HTMLButtonElement>(null);
  const restoreNoteFocusAfterRetry = useRef(false);
  useEffect(() => {
    let active = true;
    if (selection.kind !== "note") {
      setFocusedNote(null);
      setNoteLoadState("idle");
      return () => { active = false; };
    }
    setFocusedNote(null);
    setNoteLoadState("loading");
    void readVaultFile(selection.id).then((result) => {
      if (!active) return;
      setFocusedNote(result);
      setNoteLoadState(result ? "ready" : "error");
    });
    return () => { active = false; };
  }, [selection.kind, selection.id, noteLoadAttempt]);
  useEffect(() => {
    if (noteLoadState === "error") retryButtonRef.current?.focus();
    if (noteLoadState === "ready" && restoreNoteFocusAfterRetry.current && selection.kind === "note") {
      restoreNoteFocusAfterRetry.current = false;
      noteButtonRefs.current.get(selection.id)?.focus();
    }
  }, [noteLoadState, selection.kind, selection.id]);
  const item = selection.kind === "work-item" ? workspace.work_items.find((candidate) => candidate.id === selection.id) : workspace.work_items.find((candidate) => candidate.id === selection.id);
  const owner = selection.kind === "owner" ? workspace.owners.find((candidate) => candidate.id === selection.id) : undefined;
  const unit = selection.kind === "unit" ? [...workspace.information_units, ...workspace.functional_units].find((candidate) => candidate.id === selection.id) : undefined;
  const error = selection.kind === "error" ? workspace.error_reports.find((candidate) => candidate.id === selection.id) : undefined;
  const note = selection.kind === "note" ? workspace.vault_files.find((candidate) => candidate.path === selection.id) : undefined;
  const documentation = owner
    ? (workspace.agent_documentation ?? []).filter((entry) => entry.id === (owner.id === "codex-self-evolution" ? "root-global-experience-agent" : "child-agent-template"))
    : [];
  const title = item?.title || owner?.id || unit?.label || unit?.id || error?.id || note?.name || selection.id;
  const summary = item?.summary?.current_focus || owner?.status || unit?.evidence || error?.symptom || note?.path || "Related workspace projection";
  const relatedItems = owner ? workspace.work_items.filter((candidate) => candidate.agent_id === owner.id) : unit ? workspace.work_items.filter((candidate) => candidate.planning?.skills.some((skill) => skill.owner === unit.owner)) : [];
  const discussion = item ? (workspace.discussions ?? []).filter((entry) => entry.work_item_id === item.id).slice().reverse() : [];
  const openMenu = (event: React.MouseEvent) => onOpenMenu(event, [{ id: "copy-id", label: "Copy identifier", icon: Copy, onSelect: () => { void copyText(selection.id); } }]);
  const retryFocusedNote = () => {
    restoreNoteFocusAfterRetry.current = true;
    setNoteLoadAttempt((attempt) => attempt + 1);
  };
  const navigateNoteByKeyboard = (event: React.KeyboardEvent<HTMLButtonElement>, index: number) => {
    if (selection.kind !== "note" || !["ArrowDown", "ArrowUp", "Home", "End"].includes(event.key)) return;
    event.preventDefault();
    const lastIndex = workspace.vault_files.length - 1;
    const nextIndex = event.key === "Home" ? 0 : event.key === "End" ? lastIndex : event.key === "ArrowDown" ? Math.min(index + 1, lastIndex) : Math.max(index - 1, 0);
    const nextNote = workspace.vault_files[nextIndex];
    if (!nextNote) return;
    noteButtonRefs.current.get(nextNote.path)?.focus();
    if (nextNote.path !== selection.id) onSelectNote(nextNote.path);
  };
  if (selection.kind === "note") {
    return <section className="hub-view hub-note-focus" data-testid="focused-note-view" onContextMenu={(event) => { event.preventDefault(); openMenu(event); }}>
      <aside className="hub-aside"><div className="hub-hero"><div className="hub-hero-head"><button type="button" className="toolbar-button" onClick={onExit} aria-label="返回笔记列表"><ArrowLeft size={14} /></button><span className="hub-hero-mark">Focus</span></div><h2 title={title}>{title}</h2><p className="hub-hero-summary">{selection.id}</p><code className="hub-hero-id">note / {selection.id}</code></div><Panel title="当前对象"><p>独立笔记聚焦</p><code className="focused-note-path" data-testid="focused-note-path">{selection.id}</code></Panel><Panel title="切换笔记"><p className="focused-note-keyboard-hint">使用 ↑↓ 切换笔记，Home/End 跳到首尾。</p><div className="focused-note-switcher" data-testid="focused-note-switcher">{workspace.vault_files.map((candidate, index) => <button ref={(node) => { if (node) noteButtonRefs.current.set(candidate.path, node); else noteButtonRefs.current.delete(candidate.path); }} type="button" className="focused-note-switch" key={candidate.path} aria-current={candidate.path === selection.id ? "page" : undefined} data-selected={candidate.path === selection.id || undefined} onClick={() => onSelectNote(candidate.path)} onKeyDown={(event) => navigateNoteByKeyboard(event, index)}><strong>{candidate.name}</strong><small>{candidate.path}</small></button>)}</div></Panel></aside>
      <main className="hub-main"><Panel title="真实笔记 · 源文与渲染结果">{noteLoadState === "loading" && <p className="empty-copy" role="status">正在读取真实文件...</p>}{noteLoadState === "error" && <div className="focused-note-error" role="alert"><p className="empty-copy">无法读取这篇笔记。文件可能已移动，或者当前投影已经过期。</p><button ref={retryButtonRef} type="button" className="toolbar-button" data-testid="focused-note-retry" onClick={retryFocusedNote} onKeyDown={(event) => { if (event.key === "Enter") { event.preventDefault(); retryFocusedNote(); } }}>重试读取</button></div>}{focusedNote && <div className="focused-note-preview" data-testid="focused-note-preview"><section><h5>Markdown 源文</h5><pre className="markdown-source" data-testid="focused-note-source">{focusedNote.content}</pre></section><section><h5>实际渲染</h5><article className="markdown-rendered" data-testid="focused-note-rendered">{renderMarkdown(focusedNote.content)}</article></section></div>}</Panel><footer className="authority-note"><Network size={14} /><span>正文来自当前投影清单中的真实仓库文件；展示为只读，不扩大写入权限。</span></footer></main>
    </section>;
  }
  return <section className="hub-view" onContextMenu={(event) => { event.preventDefault(); openMenu(event); }}>
    <aside className="hub-aside"><div className="hub-hero"><div className="hub-hero-head"><button type="button" className="toolbar-button" onClick={onExit} aria-label="Back"><ArrowLeft size={14} /></button><span className="hub-hero-mark">Focus</span></div><h2 title={title}>{title}</h2><p className="hub-hero-summary">{summary}</p><code className="hub-hero-id">{selection.kind} / {selection.id}</code>{item && <div className="hub-actions"><StatusBadge value={item.workflow_status} /><button type="button" className="toolbar-button" onClick={() => onOpenQuestion(item)} disabled={busy}><MessageCircleQuestion size={13} />Ask</button><button type="button" className="toolbar-button" onClick={() => onOpenSettings(item)} disabled={readOnly || busy}><Settings2 size={13} />Edit</button></div>}</div>
      <Panel title="Related work items">{relatedItems.length ? relatedItems.map((candidate) => <button type="button" className="hub-link" key={candidate.id} onClick={() => onSelectWorkItem(candidate.id)}><span>{candidate.title}</span><StatusBadge value={candidate.workflow_status} /></button>) : <p className="empty-copy">No directly related work items.</p>}</Panel>
      {owner && <Panel title="Owner capabilities">{owner.produces?.length ? owner.produces.map((capability) => <span className="soft-chip" key={capability}><Link2 size={11} />{capability}</span>) : <p className="empty-copy">No published capabilities.</p>}</Panel>}
      {owner && documentation.length > 0 && <Panel title="Maintenance documentation">{documentation.map((entry) => <article className="hub-documentation" key={entry.id}><div className="hub-documentation-heading"><BookOpen size={14} /><strong>{entry.name}</strong></div><p>{entry.summary}</p><code>{entry.path}</code><article className="markdown-rendered">{renderMarkdown(entry.content)}</article></article>)}</Panel>}
      {unit && <Panel title="Unit relations"><p>{unit.owner || "No owner"}</p><p>{unit.status || "No status"}</p><button type="button" className="hub-link" onClick={() => onSelectUnit(unit.id)}><span>Open unit detail</span><ArrowUpRight size={13} /></button></Panel>}
    </aside>
    <main className="hub-main"><Panel title="Projection detail">{item ? <><p>{item.summary?.goal || item.title}</p><p className="resource-summary">Status: {workflowStatusLabels[item.workflow_status]}</p><div className="criteria-list">{item.acceptance_criteria.map((criterion) => <div key={criterion}><span>•</span>{criterion}</div>)}</div></> : owner ? <><p>Owner plane: {owner.plane || "-"}</p><p>Architecture stage: {owner.stage || "-"}</p><button type="button" className="toolbar-button" onClick={() => void onAction("RouteOwner", { owner: owner.id })} disabled={readOnly || busy}><Route size={13} />Route owner</button></> : unit ? <><p>{unit.evidence || "No evidence in projection."}</p><code>{unit.id}</code></> : error ? <><StatusBadge value={error.status} /><p>{error.symptom}</p><code className="hub-error-path">{error.path}</code></> : note ? <article className="markdown-rendered">{renderMarkdown(workspace.vault_file?.path === note.path ? workspace.vault_file.content : `# ${note.name}\n\n${note.path}`)}</article> : <p>Select a related entity to inspect it.</p>}</Panel>
      {selection.kind === "graph" && <Panel title="Bidirectional relation graph"><div className="hub-graph-wrap"><RelationGraph workspace={workspace} onSelectNode={(id, kind) => kind === "work-item" ? onSelectWorkItem(id) : kind === "unit" ? onSelectUnit(id) : undefined} /></div></Panel>}
      {item?.planning && <Panel title="Planning and resources"><p>{item.planning.plan.summary}</p><div className="planning-stage-list">{item.planning.workflow.stages.map((stage) => <article className={`planning-stage planning-stage-${stage.status}`} key={stage.id}><strong>{stage.label}</strong><small>{stage.exit_criteria}</small></article>)}</div></Panel>}
      {item && <Panel title="Task discussion"><div className="task-discussion-list">{discussion.length ? discussion.map((entry) => <article className={`task-discussion-entry task-discussion-${entry.role}`} key={entry.id}><header><strong>{entry.role}</strong><small>{entry.timestamp}</small></header><p>{entry.content}</p><code>{entry.stage}{entry.resource_summary ? ` · ${entry.resource_summary}` : ""}</code></article>) : <p className="empty-copy">No task discussion yet. Use Ask to add a bounded question.</p>}</div><button type="button" className="toolbar-button toolbar-button-primary" onClick={() => onOpenQuestion(item)} disabled={busy}><MessageCircleQuestion size={13} />Open task discussion</button></Panel>}
      <footer className="authority-note"><Network size={14} /><span>Navigation is projection-only. Changes use the typed action bridge and preserve authority boundaries.</span></footer>
    </main>
  </section>;
}
