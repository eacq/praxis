# Global Experience Agent Maintenance Guide

This document is the maintenance entry point for the single durable Global Experience Agent used by the Codex operating architecture.

## Runtime entry

- Controller: `agent/40-runtime/Invoke-GlobalExperienceAgent.ps1`
- Canonical state: `.codex/project/agent-sessions/<session-id>/state.json` and `events.jsonl`
- Structural graph: `F-codex` through the Codebase Memory MCP startup path
- Workspace projection: `agent/40-runtime/Get-AgentCollaborationWorkspace.ps1`
- Typed workspace actions: `scripts/Invoke-AgentCollaborationWorkspaceAction.ps1`

Use `Resume` for an existing save point, then `Continue` only after the recovered state is idle and pending writes are zero. Do not create a second root session and do not edit durable state files directly.

## Extension contract

New presentation, evaluator, documentation, or workflow fields must be additive and must preserve the Optimization Assessment v2, Task Summary v2, and Work Item Planning v2 contracts. Unknown projection fields may be ignored by older clients; unknown contract versions must be refused by native clients.

Mutation stays behind the typed action bridge. A recommendation, owner label, skill label, or UI button never grants authority. Structural changes still require the architecture iteration and terminology admission gates.

## Verification order

1. Refresh the projection and validate the contract JSON with a strict parser.
2. Run focused UI tests and build the demo shell.
3. Run CDP checks at `http://127.0.0.1:4173/` in light theme and multiple viewports.
4. Build a new isolated native release without overwriting a running release.
5. Select the exact native target `app://-/index.html`, capture a real screenshot, and check body overflow, task summary, discussion, resources, and fullscreen geometry.
6. Record unexpected failures through Error Feedback and save the same Global Experience Agent session.

## Native host exit and residual-process gate

Treat a Native/CDP workbench as one Electron host tree: the root `ChatGPT.exe`, its renderer and utility children, and its `codex.exe app-server`. When a Codex-level symptom cannot be explained inside the current task, first check for stale test-profile hosts and app-server children before changing the official Codex installation.

Closing a workbench is accepted only when all processes whose executable path and user-data profile belong to that exact Native release have exited. The check must separately prove that the WindowsApps official Codex root and its children remain alive. Never match by process name alone, never terminate another profile or host, and never delete Pet resources. If graceful window close leaves same-host children behind, record Error Feedback and use a bounded exact-path cleanup; future launchers and CDP validators should automate this zero-residual assertion.

## Resource discipline

Short term: prefer bounded probes, cached projection reads, and deterministic tests.

Medium term: batch independent checks and profile repeated scripts before refactoring them.

Long term: only promote cross-project optimizations after repeatable evidence, rollback criteria, and owner/authority review.

## 中文说明

本页说明全局经验 Agent 的运行入口和扩展约束。扩展前先确定能力的唯一归属，再核对调用方、验证方式与本地状态边界。
