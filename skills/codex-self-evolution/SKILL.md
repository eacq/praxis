---
name: codex-self-evolution
description: "Route lifecycle, specialist handoff, and closeout. Use when starting or resuming work or closing a global iteration."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-self-evolution"
  capability_kind: "skill-invocation-governance"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-self-evolution/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Self Evolution

- Use at the start of work in any project. Apply the global light-entry rule directly when eligible. Use [Executable Agent Harness](references/executable-agent-harness.md) for durable work, recovery or Agent-specific operations.
- Load [MCP Startup Preflight](subskills/mcp-startup-preflight/SKILL.md) when structural evidence or an explicit refresh is needed. Check lifecycle state before substantial work and route missing state to `codex-project-optimization`.
- For work requiring a specialist decision or handoff, route through `RouteOwner` using the registered owner network and record the scope. Select the relevant owner skill. Use the harness reference for the routing contract, delegation safeguards and transport or host recovery. Use the [resource-economy subskill](subskills/resource-economy/SKILL.md) for expensive or recurring work.
- Use the [collaborative operating model](subskills/collaborative-operating-model/SKILL.md) for compound work requiring multiple owner handoffs plus an explicit authority, evidence, or resource decision. It does not authorize parallel agents.
- Verify with the narrowest check that proves the claimed result. For global experience-system work, record results or error feedback, settle the save point, update lifecycle and candidate state, and state residual risk and the next authority boundary. Use [Iteration Closeout](references/iteration-closeout.md) for Git milestones, complete global iterations, candidate reports, and authorized publication.
- Before changing an owner or skill contract, plan and run the mandatory `TERMINOLOGY-ADMISSION-GATE` using [Harness terminology](references/executable-agent-harness.md#terminology) and [Architecture Gates](../codex-architecture-iteration/references/architecture-gates.md#terminology-normalization-and-admission).
- Route structural decisions and runtime contract changes to `codex-architecture-iteration`. For wording-only edits, validate the affected skill or installed interface and the applicable policy. Use the corresponding gate tests when a contract changes.

For an interrupted session, confirm the original state root and ID. Use `-Mode Resume -SessionId <id> -StateRoot <root> -Apply` only within authorized scope. `Continue` and `Resume` are modes. Verify parameter sets on the registered script before retrying.

For an ordinary durable start, use the [short receipt or paired entry](../../docs/WORKFLOW-REUSE.md) when the inputs and functional scope fit. It calls the registered entry. Inspect `local_practice` in `StartWork` or `RetrieveContext`. Check project scripts and `reuse` first. Batch independent searches. For an unresolved gap compare maintained public methods before designing a custom one. Route stable repeated steps through `codex-workflow-design` for scripting and measured replay. Use [discovery and follow-up](../../docs/HISTORY-AND-REUSE.md) to act on regressions and check the outcome at closeout. Skip history, network or writes whenever the user's scope excludes them.

## Optional routes

- Start with the parent. For a named or ambiguous branch use the [read-only lookup](../codex-skill-packaging/references/subskill-contract.md#find-one-mode) and open only the selected contract. A reference cannot enable a disabled action.

- For a requested architecture review, define the [outcome](subskills/outcome-directed-iteration/SKILL.md) and use [self-review](subskills/self-deep-check/SKILL.md) to check evidence in both directions.
- For an existing long task, check its [trajectory](subskills/long-running-trajectory/SKILL.md) and [LoopX state](subskills/loopx-control-plane/SKILL.md) before resuming. A saved state grants no execution authority.
- Use [global iteration](subskills/global-iteration-gate/SKILL.md) and [publication](subskills/iteration-publication-gate/SKILL.md) only within their respective scopes.
- The old [codex-autoresearch](subskills/imported-codex-home/codex-autoresearch/SKILL.md) name points to [outcome-directed iteration](subskills/outcome-directed-iteration/SKILL.md). It cannot start a background run.
