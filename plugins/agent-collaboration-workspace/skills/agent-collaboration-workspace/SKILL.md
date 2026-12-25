---
name: agent-collaboration-workspace
description: Open, refresh, inspect, start, continue, resume, route, delegate, review, join, or stop work in the local Agent Collaboration Workspace. Use when the user asks for the Agent board, Agent workspace, Multica-style teamwork, Global Experience Agent work items, child-Agent collaboration, attempts, execution logs, attention items, runtime sources, or a direct Codex launch of the local workspace.
---

# Agent Collaboration Workspace

Treat this skill as a Codex-native entry adapter to the existing Global Experience Agent. Never create a second controller, edit durable Agent state directly, grant authority from UI labels, or switch providers from the workspace.

## Open or refresh

1. Run the bundled `scripts/open-workspace.ps1 -NoOpen` wrapper to refresh the sanitized Global Experience Agent projection. Pass `-SessionId` only when the user selected a specific durable session.
2. Read its JSON result, but do not open `file_url` during the normal workflow. The canonical fully native destination is `/agent-collaboration` in the version-locked local Codex Runtime Overlay.
3. If the current host is the official Codex runtime, do not start a duplicate shared-profile runtime from inside the running process. Tell the user to exit Codex and double-click `F:\codex\启动-Codex原生协作工作台.cmd`; the launcher verifies version, official ASAR hash, overlay hash, and IPC manifest before startup.
4. In the Overlay, the built-in **智能体协作工作台** left-sidebar destination auto-opens the direct host React page. It uses trusted Electron IPC to read one fixed, sanitized GEA projection path and has no mutation endpoint.
5. If the version-locked Overlay refuses an unknown Codex build, use the MCP central route reported by `primary_codex_route` as the degraded fallback. Never open the workspace in the right-side in-app Browser by default.
6. Use `-OpenFallbackBrowser` only when the user explicitly asks for the browser fallback. `file_url` is rollback evidence, not the primary launch target.
7. Report the projected session, workspace status, and any Attention Items. Opening or refreshing is read-only and must not start a new Agent session.

## Operate a Work Item

Read `references/workflow-contract.md` before any lifecycle-changing operation.

- Start durable work with the existing Experience Agent access adapter and explicit acceptance criteria.
- Continue an idle save point with `Continue`; reconstruct interrupted work with `Resume` before continuing.
- Resolve the assignee with `RouteOwner` before delegation when the correct owner is not already explicit.
- Create a bounded child with `New-MinimalAgentPlan.ps1 -Delegate -Apply`. The parent must be idle, and the child must have a narrow goal, write surface, acceptance criteria, and parent merge verifier.
- When Codex native subagent tools are callable, bind the durable child to a real Codex child: choose one safe child ID, persist `DelegateSubagent` with that ID, then spawn the native child with the same task name. If native spawn fails, cancel the durable child and report an Attention Item; never claim it is running.
- After delegation, stop doing the child's implementation in the parent and wait for that exact native child. Re-evaluate only on its return, user steer, or a lifecycle event.
- On native child completion, record its result with `CompleteSubagent`; accept or reject it through `JoinSubagent` only after parent verification. To cancel, interrupt the native child first and then call `CancelSubagent`, preserving both histories.
- If native subagent tools are unavailable, return a typed dispatch boundary. A durable child record alone is not proof that execution started.
- Treat Attempt completion and Work Item completion separately. Final `done` requires acceptance evidence and the accountable verifier.

Refresh the workspace after every accepted lifecycle mutation.

## Runtime sources and evolution

Prefer native Codex and probe current capabilities instead of pinning assumptions to a Codex version. Treat CC Switch as read-only capability evidence unless a separate credential/provider gate explicitly authorizes a change. Never expose credentials, endpoints, provider payloads, prompt logs, or raw private session content.

Allow later policy, schema, skill, and UI fields to degrade gracefully. Unknown event payloads remain excluded from the projection. Active runs retain their immutable creation snapshot; verified changes apply to later runs.

## Safety checks

- Do not duplicate an active root session or queued child for the same bounded goal.
- Do not infer authority from Agent names, squad roles, prompts, badges, or collaboration modes.
- Do not blind-retry transport, authentication, quota, model, or configuration failures.
- Keep all generated artifacts under `F:\codex`.
