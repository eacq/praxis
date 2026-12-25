---
id: concept-deepseek-harness-modes-synthesis
title: DeepSeek Harness Modes Synthesis
type: concept
status: active
learning_audience: codex
codex_learning: "Synthesize the DeepSeek Harness Standard, PTC, and Creator presets with existing Global Experience Agent mechanisms: Standard as an explicit full-specialist-graph escalation, PTC as a bounded typed-operation composition, and Creator as runtime inspection plus in-memory sandbox experiments gated by architecture and terminology admission; do not copy the presets verbatim."
owner: codex-learning
verified: true
source:
  - ".codex/project/plans/gea-minimal-mode-optimization-20260815.md"
  - "config/gea-standard-mode-contract.json"
  - "config/gea-composed-operation-contract.json"
  - "config/gea-runtime-composition-contract.json"
  - "agent/40-runtime/Get-AgentHarnessState.ps1"
  - "agent/40-runtime/Invoke-GlobalExperienceAgent.ps1"
  - "skills/codex-workflow-design/scripts/New-ScriptAutomationCandidate.ps1"
  - "skills/codex-experience-capture/scripts/New-MinimalAgentPlan.ps1"
  - "skills/codex-architecture-iteration/scripts/Invoke-AgentTerminologyAdmissionGate.ps1"
  - "skills/codex-experience-capture/subskills/skill-evolution-optimization/SKILL.md"
  - "https://github.com/deepseek-ai/deepseek-harness"
verification:
  - https://github.com/deepseek-ai/deepseek-harness
  - .codex/project/plans/gea-minimal-mode-optimization-20260815.md
---

# DeepSeek Harness Modes Synthesis

DeepSeek Harness defines four presets. Minimal was captured separately; this entry
covers the other three and maps each to the existing Global Experience Agent.

## Standard

Standard is a full coding-agent tool surface: file editing, shell, sub-agents,
workflows, compaction, approval policy, a session-query index, and a repeat guard.
The GEA already has the specialist graph (23 owners), child delegation, workflows,
gates, and Codebase Memory, so Standard maps to an explicit full-capability
escalation rather than a default load.

## PTC

PTC presents tools through a Code Mode SDK so the model writes one TypeScript
program (`run_code`) that composes multi-step operations with deterministic
submission order. The GEA already has scriptification and typed operations, so PTC
maps to a bounded typed-operation composition that reduces turn overhead without
falling back to arbitrary code.

## Creator

Creator exposes runtime inspection and in-memory Cordis plugin definition,
mounting, and unmounting (`cordis_define`, `cordis_inspect_self`). The GEA already
has Get-AgentHarnessState, DescribeInterfaces, skill evolution, and terminology
admission, so Creator maps to a sandboxed composition path whose experiments stay
gated and never auto-promote.

## Related

Owner: `codex-learning`

[[DeepSeek Harness Minimal Mode]]
[[Minimal Agent Architecture Template]]
[[Global Experience System]]
[[LoopX Control Plane]]
