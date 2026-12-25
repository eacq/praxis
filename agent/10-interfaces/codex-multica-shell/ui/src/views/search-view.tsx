import { ArrowUpRight, Search } from "lucide-react";
import { useMemo, useState } from "react";
import type { WorkspaceSnapshot } from "../core/workspace";
import { workflowStatusLabels } from "../core/workspace";
import { StatusBadge } from "../ui/status";

export function SearchView({ workspace, onOpenWorkItem, onOpenUnit, onOpenOwner, onOpenError }: {
  workspace: WorkspaceSnapshot;
  onOpenWorkItem: (id: string) => void;
  onOpenUnit: (id: string) => void;
  onOpenOwner: (id: string) => void;
  onOpenError: (id: string) => void;
}) {
  const [query, setQuery] = useState("");
  const needle = query.trim().toLocaleLowerCase("zh-CN");
  const results = useMemo(() => {
    if (!needle) return null;
    const match = (value: string) => value.toLocaleLowerCase("zh-CN").includes(needle);
    return {
      workItems: workspace.work_items.filter((item) => match(`${item.id} ${item.title} ${item.agent_id}`)).slice(0, 12),
      units: [...workspace.information_units, ...workspace.functional_units].filter((unit) => match(`${unit.id} ${unit.label || ""} ${unit.owner || ""}`)).slice(0, 12),
      owners: workspace.owners.filter((owner) => match(owner.id)).slice(0, 12),
      errors: workspace.error_reports.filter((report) => match(`${report.id} ${report.component} ${report.symptom || ""}`)).slice(0, 12),
    };
  }, [needle, workspace]);
  return (
    <section className="collection-view">
      <header className="collection-heading"><div><Search size={18} /><span><h2>全局搜索</h2><p>跨工作项、单元、Owner 与错误报告检索</p></span></div></header>
      <label className="global-search-input"><Search size={16} /><input value={query} onChange={(event) => setQuery(event.target.value)} placeholder="搜索任务标题/ID、单元、Owner、错误…" autoFocus /></label>
      {!needle && <div className="large-empty"><Search size={24} /><p>输入关键词开始搜索。</p></div>}
      {needle && results && (
        <div className="global-search-results">
          {results.workItems.length > 0 && <section className="surface-panel"><h3>工作项 <span>{results.workItems.length}</span></h3>{results.workItems.map((item) => <button className="search-result-row" key={item.id} type="button" onClick={() => onOpenWorkItem(item.id)}><span className="search-result-main"><strong>{item.title}</strong><small>{item.id} · {item.agent_id}</small></span><StatusBadge value={item.workflow_status} /><ArrowUpRight size={13} /></button>)}</section>}
          {results.units.length > 0 && <section className="surface-panel"><h3>单元 <span>{results.units.length}</span></h3>{results.units.map((unit) => <button className="search-result-row" key={unit.id} type="button" onClick={() => onOpenUnit(unit.id)}><span className="search-result-main"><strong>{unit.label || unit.id}</strong><small>{unit.id} · {unit.owner || "未声明"}</small></span><StatusBadge value={unit.status || "available"} /><ArrowUpRight size={13} /></button>)}</section>}
          {results.owners.length > 0 && <section className="surface-panel"><h3>Owner <span>{results.owners.length}</span></h3>{results.owners.map((owner) => <button className="search-result-row" key={owner.id} type="button" onClick={() => onOpenOwner(owner.id)}><span className="search-result-main"><strong>{owner.id}</strong><small>{[owner.plane, owner.stage].filter(Boolean).join(" · ") || "specialist owner"}</small></span><StatusBadge value={owner.status || "registered"} /><ArrowUpRight size={13} /></button>)}</section>}
          {results.errors.length > 0 && <section className="surface-panel"><h3>错误报告 <span>{results.errors.length}</span></h3>{results.errors.map((report) => <button className="search-result-row" key={report.id} type="button" onClick={() => onOpenError(report.id)}><span className="search-result-main"><strong>{report.id}</strong><small>{report.component} · {report.module}</small></span><StatusBadge value={report.status} /><ArrowUpRight size={13} /></button>)}</section>}
          {!results.workItems.length && !results.units.length && !results.owners.length && !results.errors.length && <div className="large-empty"><Search size={24} /><p>没有匹配结果。</p></div>}
        </div>
      )}
    </section>
  );
}
