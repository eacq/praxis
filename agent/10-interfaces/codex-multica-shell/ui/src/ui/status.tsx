import { localizeMachineValue } from "../core/workspace";

export function StatusBadge({ value }: { value: string }) {
  return (
    <span className={`status-badge status-${value}`} data-machine-value={value} title={value}>
      {localizeMachineValue(value)}
    </span>
  );
}

export function AgentAvatar({ id, size = "medium" }: { id: string; size?: "small" | "medium" }) {
  const initial = id.replace(/^codex-/, "").charAt(0).toUpperCase() || "A";
  return (
    <span className={`agent-avatar avatar-${size}`} title={id} aria-label={id}>
      {initial}
    </span>
  );
}
