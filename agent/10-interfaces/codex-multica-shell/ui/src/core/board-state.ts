import type { WorkspaceSnapshot } from "./workspace";

/** Highest projection schema version this shell knows how to render. */
export const SUPPORTED_PROJECTION_SCHEMA_VERSION = 3;

/** Projection freshness boundary after which the board shows the stale state. */
export const STALE_AFTER_MINUTES = 30;

export type BoardState =
  | "ready"
  | "empty"
  | "stale"
  | "degraded"
  | "permission-limit"
  | "restart-required";

export interface BoardStateReport {
  state: BoardState;
  stale_minutes: number | null;
  unknown_fields: boolean;
  reason: string;
}

const NON_READY_STATUSES = new Set(["degraded", "unavailable", "restricted", "read-only", "attention"]);

function statusOf(value: unknown): string {
  return typeof value === "string" ? value.trim().toLowerCase() : "";
}

/**
 * Derive the six board states from the projection itself.
 *
 * Precedence: restart-required > permission-limit > degraded > empty > stale > ready.
 * `unknown_fields` is reported independently so the board can render known fields
 * while telling the operator the projection is newer than this shell.
 */
export function deriveBoardState(
  workspace: WorkspaceSnapshot,
  now: number = Date.now(),
): BoardStateReport {
  const items = Array.isArray(workspace.work_items) ? workspace.work_items : [];
  const generatedAt = typeof workspace.generated_at === "string" ? workspace.generated_at : null;
  const generatedTime = generatedAt ? new Date(generatedAt).getTime() : Number.NaN;
  const staleMinutes = Number.isFinite(generatedTime)
    ? Math.max(0, (now - generatedTime) / 60000)
    : null;

  const schemaVersion = typeof workspace.schema_version === "number" ? workspace.schema_version : 0;
  const unknownFields = schemaVersion > SUPPORTED_PROJECTION_SCHEMA_VERSION;

  const taskRecovery = workspace.task_recovery;
  const transportRecovery = workspace.transport_recovery;
  const restartRequired =
    statusOf(taskRecovery?.status) === "restart-required" ||
    Boolean(taskRecovery?.recovery_signal?.restart_required) ||
    statusOf(transportRecovery?.status) === "restart-required";

  if (restartRequired) {
    return {
      state: "restart-required",
      stale_minutes: staleMinutes,
      unknown_fields: unknownFields,
      reason: "任务恢复或传输恢复快照要求重启宿主后再继续操作。",
    };
  }

  const interfaceStatus = statusOf(workspace.interface_policy?.status);
  if (NON_READY_STATUSES.has(interfaceStatus)) {
    return {
      state: "permission-limit",
      stale_minutes: staleMinutes,
      unknown_fields: unknownFields,
      reason: `接口策略状态为 ${interfaceStatus}：看板只读，写操作不可用。`,
    };
  }

  const workspaceStatus = statusOf(workspace.status);
  const resourceStatus = statusOf(workspace.resource_evidence?.status);
  const taskRecoveryStatus = statusOf(taskRecovery?.status);
  const transportStatus = statusOf(transportRecovery?.status);
  if (
    workspaceStatus === "degraded" ||
    resourceStatus === "degraded" ||
    taskRecoveryStatus === "unavailable" ||
    transportStatus === "degraded" ||
    transportStatus === "unavailable"
  ) {
    return {
      state: "degraded",
      stale_minutes: staleMinutes,
      unknown_fields: unknownFields,
      reason: "部分投影来源降级或不可用：只显示已知字段，缺失值不推断。",
    };
  }

  if (items.length === 0) {
    return {
      state: "empty",
      stale_minutes: staleMinutes,
      unknown_fields: unknownFields,
      reason: "投影中没有工作项。",
    };
  }

  if (staleMinutes !== null && staleMinutes > STALE_AFTER_MINUTES) {
    return {
      state: "stale",
      stale_minutes: staleMinutes,
      unknown_fields: unknownFields,
      reason: `投影已 ${Math.round(staleMinutes)} 分钟未更新。`,
    };
  }

  return {
    state: "ready",
    stale_minutes: staleMinutes,
    unknown_fields: unknownFields,
    reason: "投影可用。",
  };
}
