---
id: concept-deepseek-harness-minimal-mode
title: DeepSeek Harness Minimal Mode
type: concept
status: active
learning_audience: codex
codex_learning: "Extract DeepSeek Harness minimal-preset principles (smallest always-on surface, everything-as-plugin, on-demand composition, tool-schema minimization) and synthesize them with the existing Global Experience Agent mechanisms (minimal-agent-template, four-layer ClassifyIntent funnel, resource-economy, RouteOwner lazy resolution, registry-first on-demand Codebase Memory); do not copy the two-tool preset verbatim."
owner: codex-learning
verified: true
source:
  - ".codex/project/plans/gea-minimal-mode-optimization-20260815.md"
  - "config/gea-minimal-mode-contract.json"
  - "config/minimal-agent-template.json"
  - "config/agent-intent-policy.json"
  - "config/agent-codebase-memory-policy.json"
  - "config/agent-structural-optimization-policy.json"
  - "skills/codex-self-evolution/subskills/resource-economy/SKILL.md"
  - "https://github.com/deepseek-ai/deepseek-harness"
verification:
  - https://github.com/deepseek-ai/deepseek-harness
  - .codex/project/plans/gea-minimal-mode-optimization-20260815.md
---

# DeepSeek Harness Minimal Mode

DeepSeek Harness ships four presets. Its Minimal preset keeps two tools
(persistent `bash` and `str_replace_editor`), a fixed persona, no workspace/skill
context injection, no context compaction, and an output limit. This is a
benchmark-oriented tradeoff, not a universal blueprint to copy.

The transferable principles are:
1. Keep the smallest always-on core that can still complete work.
2. Treat everything else as an on-demand plugin with declared dependencies and
   automatic cleanup (Cordis composition).
3. Minimize the default tool schema surface to reduce tokens and provider
   schema rejection.
4. Defer heavyweight subsystems until intent requires them.

These principles are synthesized onto the existing Global Experience Agent rather
than copied: the GEA already has a minimal-agent template, a four-layer intent
funnel, resource-economy routing, lazy owner resolution via RouteOwner, and
registry-first on-demand Codebase Memory.

## Contract

- Trigger: reduce GEA entry/resource overhead or benchmark under minimal harness
  interference.
- Negative trigger: deep review, global iteration, Git/release, or structural
  change that requires full graph evidence and specialist gates.
- Owner/gate: `codex-learning` for methodology; `codex-architecture-iteration`
  plus the `agent_structure` gate for any structural adaptation.
- Verification: source repository read + the synthesis plan in
  `.codex/project/plans/gea-minimal-mode-optimization-20260815.md`.
- Invalidation: upstream preset semantics change; a synthesized rule proves
  wrong against live GEA evidence.

## Related

Owner: `codex-learning`

[[Minimal Agent Architecture Template]]
[[DeepSeek Schema-Fix Proxy]]
[[Global Experience System]]
[[LoopX Control Plane]]
