---
id: concept-global-experience-system
type: concept
status: active
updated: 2026-12-25
source:
  - codex-global-experience-agent-refinement-2026-07-22
  - config/agent-system.json
  - config/agent-iteration-contract.json
  - config/candidate-processing-policy.json
  - skills/codex-self-evolution/SKILL.md
verified: true
learning_audience: codex
codex_learning: Start from the task and acceptance evidence. Open only the responsible workflow, keep one current decision per source and preserve recovery, authority and the user’s right to override.
owner: codex-self-evolution
---

# Global Experience System

Use the smallest workflow that can establish the requested result. A routine
answer does not need a history scan, a new session or a complete review.
For substantial work, begin with local practice. Consult maintained external
methods for gaps before designing a new procedure.

## Terminal Outcome and Testable Requirements

Judge a change by five checks. Keep a baseline, expected observable result,
regression case and recovery condition for the affected checks.

| Check | Evidence |
| --- | --- |
| Capability | A real task reaches its acceptance criteria more reliably |
| Collaboration | Each handoff has one accountable owner and a verifiable result |
| Economy | Less repeated work or user input at the same quality |
| Safety | Scoped authority, privacy and reversibility survive the change |
| Evolution | Failures, invalidation and later user corrections change the next decision |

File counts and activity cannot establish a better outcome. Preserve the
current behavior when no benefit survives verification.

## Agent-Centered Owner Loop

| Trigger | Follow this decision |
| --- | --- |
| Goal, durable entry or recovery | [Controller](../../skills/codex-self-evolution/SKILL.md) selects the relevant scope and accepted save point |
| Existing solution or repeated work | `codex-learning` finds local and external evidence. `codex-workflow-design` assesses script reuse and hands it to the original owner |
| Delivery, retry or failure | `codex-task-execution` records the current attempt. `codex-error-feedback` records failures, repairs and recurrence |
| Review and transfer | `codex-experience-capture` evaluates the same receipt and evidence. `codex-knowledge-system` maintains reusable distinctions, links and audiences |
| Structural change or discovery drift | `codex-architecture-iteration` checks responsibilities and effects. `codex-skill-packaging` tests packaging, old names and loading |

Follow [[30-Knowledge/Local Experience Iteration Workflow|Local Experience Reconciliation]]
for evidence classification and [[Global Iteration Candidate Report]] for the
difference between a finding, an authorized local change and formal promotion.

## Global Experience Agent

The [registered entry](../../skills/codex-experience-capture/subskills/experience-agent-access/SKILL.md)
and [harness contract](../../skills/codex-self-evolution/references/executable-agent-harness.md)
own executable operations, caller roles, approval and interruption recovery.
The controller lives in `agent/40-runtime/Invoke-GlobalExperienceAgent.ps1`.
The current contracts take precedence over counts and diagrams in historical
learning records, including [[Pi Agent Harness Network Learning]].

- For entry, resource choice and execution phases see [[Agent Intent Recognition System]], [[Agent Loop System]] and [[Agent Memory System]]. Restore the original state root, verify pending writes and settle interrupted tools before retrying.
- For delegation, use [[Agent Relationship Evolution]] and [[Minimal Agent Architecture Template]]. Recheck the registered profile, authority, isolated writes and required join before relying on a result.
- For changes to interfaces, read `config/agent-interface-policy.json`. For topology, inspect `config/agent-system.json`, `agent/agent-filesystem.json`, `config/global-experience-agent-registry.json` and `config/agent-owner-connections.json`. Recheck with `scripts/Test-AgentSystemTopology.ps1` and `scripts/Test-AgentHarnessContract.ps1`.
- For an interrupted or completed iteration use [closeout](../../skills/codex-self-evolution/references/iteration-closeout.md). Keep the scoped result, failure evidence and recovery decision. Complete global iterations require their own report and verification. A save point cannot authorize another action.

## Refinement Rule

Use [[Subskill Packaging Boundary]] for a rule, reference, script or mode.
Apply [[Top-Level Owner Governance]] to a change of responsibility.

## Information and Functional Units

[[Information and Functional Unit Principle]] owns the definitions and tests.
A file can serve several roles. Keep each relationship, count the underlying
source once and verify behavior separately.

## Collaborative operating model

[Roles and authority](../../skills/codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority)
and [resource selection](../../skills/codex-self-evolution/subskills/resource-economy/SKILL.md)
apply across owners. Tool selection or a successful test cannot expand an
authorization. A later user correction supersedes the affected decision.

## Links

- [[Experience and Knowledge Architecture]]
- [[Experience Knowledge Subskill Refinement]]
- [[Experience System Error Feedback]]
- [[20-Workflows/Local Experience Iteration Workflow|Local Experience Iteration Workflow]]
- [[Visual Format Selection]]
- [[Global Iteration Candidate Report]]
