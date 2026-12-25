---
id: concept-agent-relationship-evolution
title: Agent Relationship Evolution
type: information-unit
status: active
learning_audience: codex
codex_learning: "Use the Agent Relationship Graph and a current Agent Relation Snapshot to share redacted evidence and owner-routed functions across root, specialist, concept, and child Agents without transferring ownership or expanding authority."
owner: codex-architecture-iteration
verified: true
source:
  - "config/agent-relation-evolution-policy.json"
  - "config/global-experience-agent-registry.json"
  - "agent/40-runtime/Get-AgentRelationSnapshot.ps1"
  - "agent/80-maintenance/Sync-AgentRelationEvolution.ps1"
verification:
  - scripts/Test-AgentRelationEvolution.ps1
  - scripts/Test-GlobalExperienceAgentRegistry.ps1
---

# Agent Relationship Evolution

The Agent Relationship Graph is the current typed relation model for the one
root Global Experience Agent, specialist Agents, composed Concept Agents, and
bounded Child Agents. It distinguishes affiliation, composition, delegation,
handoff, evidence subscription, verification, and return. A relationship is
not ownership or authority: canonical owners, tool gates, parent affiliation,
and write surfaces remain governed by their existing registries and interfaces.

`config/agent-relation-evolution-policy.json` defines four Shared Information
Units and four Shared Functional Units. Shared error evidence is exchanged as
Error ID, incident family, root-cause family, remediation strategy, owner, and
runtime-boundary metadata. Raw symptoms, commands, private paths, credentials,
and report bodies remain in the owning report. Every Agent may emit a bounded
observation, but `codex-error-feedback` alone owns canonical classification,
merge, reopen, and inbox writes.

`Get-AgentRelationSnapshot.ps1` recomputes applicable subscriptions, redacted
similar-error references, and the smallest eligible Collaboration Mode from the
current profile and goal. Supported modes are single-owner,
sequential-handoff, parallel-isolated, proposer-executor-verifier,
lead-specialist-reviewer-recorder, and long-trajectory. Mode selection changes
coordination, never authority.

Automatic evolution may refresh derived subscriptions, rank verified repair
references, choose a compatible mode, and drop stale derived links. It may not
change a top-level owner, parent affiliation, authority, write surface, template
minimum, tool gate, credentials, installation, deletion, or publication.
Material canonical changes require `RequestStructureChange`, global-control
and global-structure authority, terminology admission, rollback evidence, and
validation. Delegation persists both the current structural optimization
snapshot and the current Agent Relation Snapshot in child state.

## Links

- [[Global Experience System]]
- [[Minimal Agent Architecture Template]]
- [[Agent Skill Evolution Optimization]]
- [[Experience System Error Feedback]]
