import type { WorkspaceAction } from "./workspace";

/**
 * Actions whose annotation in config/agent-collaboration-workspace-policy.json
 * declares `confirmation: "explicit"`. The shell must ask the operator before
 * dispatch, and must show the rollback hint for irreversible dispatches.
 */
export const EXPLICIT_CONFIRMATION_ACTIONS: readonly WorkspaceAction[] = [
  "ArchiveWorkItem",
  "Continue",
  "Resume",
] as const;

export interface ActionConfirmation {
  action: WorkspaceAction;
  title: string;
  detail: string;
  irreversible: boolean;
}

const CONFIRMATION_COPY: Record<string, { title: string; detail: string; irreversible: boolean }> = {
  Continue: {
    title: "确认继续执行？",
    detail: "继续执行会启动新的执行轮次且不可撤销；已接受的保存点与追加审计记录界定回滚边界。",
    irreversible: true,
  },
  Resume: {
    title: "确认恢复会话？",
    detail: "恢复会写回持久状态且不可撤销；恢复证据与状态快照固定重启边界。",
    irreversible: true,
  },
  ArchiveWorkItem: {
    title: "确认归档工作项？",
    detail: "归档会从看板移除工作项；可从计划存储的 archived_work_items 恢复，请保留归档 ID。",
    irreversible: false,
  },
};

/** Returns the confirmation copy when the action requires explicit consent, otherwise null. */
export function actionConfirmation(action: WorkspaceAction): ActionConfirmation | null {
  if (!EXPLICIT_CONFIRMATION_ACTIONS.includes(action)) return null;
  const copy = CONFIRMATION_COPY[action];
  if (!copy) return null;
  return { action, ...copy };
}

/** True when the action annotation marks the dispatch irreversible. */
export function isIrreversibleAction(action: WorkspaceAction): boolean {
  return actionConfirmation(action)?.irreversible === true;
}
