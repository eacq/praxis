---
id: concept-agent-intent-recognition-system
title: Agent Intent Recognition System
type: knowledge
owner: codex-self-evolution
status: active
verified: false
source: https://github.com/LesterYu0/feynman-build-workshop/tree/main/episodes/02-intent-recognition
---

# Agent Intent Recognition System

The Global Experience Agent uses a local intent-recognition funnel before an
`Auto` request becomes a runtime operation. The design adapts the four-layer
intent router from `LesterYu0/feynman-build-workshop/episodes/02-intent-recognition`
without copying its business demo or adding its optional embedding dependencies.

## Contract

- policy: `config/agent-intent-policy.json`;
- runtime integration: `agent/40-runtime/Invoke-GlobalExperienceAgentRuntime.ps1`;
- operation: `ClassifyIntent`;
- event: `intent_classified`;
- terminology source: `docs/SKILL-TERMINOLOGY.md`;
- clarification contract: `config/agent-intent-policy.json` `grill_me` object,
  emitted with no more than three questions;
- final-response guidance: `config/agent-intent-policy.json`
  `final_response_guidance` object. The classifier emits `recommended_expression`
  when its rules recognize an explicit request for reusable wording;
- tests: `scripts/Test-AgentIntentRecognition.ps1` and
  `scripts/Test-GlobalExperienceAgent.ps1`;
- authority: intent labels never grant authority. The resolved operation still
  passes through `config/agent-interface-policy.json` before durable mutation.

## Four Layers

1. `L0` handles explicit operations, explicit owners, slash commands, and
   high-frequency fixed phrases.
2. `L1` uses deterministic local utterance and keyword scoring for common Agent
   operations.
3. `L2` is reserved for a future strict enum host adapter with temperature `0`;
   it is disabled by default and never called by the local runtime.
4. `L3` falls back to `StartWork` so unknown or ambiguous requests become a
   bounded work contract instead of an unsafe guessed side effect.

## Safety Boundary

The classifier is evidence-only unless its result is later executed as the
selected runtime operation. Gated or structural operations such as
`CompleteIteration` and `RequestStructureChange` still require the registered
interface permission, authority scope, owner gate, save point, rollback, and
verification path.

## Terminology and Grill-me

Every classification preserves the surface wording and reports deterministic
canonical-term mappings. `provider`/`provide` maps to Model Provider,
`model` maps to Model, and `LLM` remains context-dependent unless the request
separates the two. If an implementation-like request falls through to bounded
work, or if the distinction can change routing or accounting, the runtime emits
an evidence-only Intent Clarification Grill-me: purpose, short question,
answer format, example answer, and whether the field is required. It never
requests authority and it must not repeat facts already established by local
evidence.

When the user explicitly requests a reusable prompt, standardized wording, or
handoff language, the host delivers that text in the requested response shape.
The classifier preserves the surface wording and canonical-term evidence for
recognized requests. Ordinary replies end after the answer. Raw JSON, fixed
templates, and verbatim replies follow their specified shapes.

Terminology evidence may also come from official standards, official
provider/model documentation, peer-reviewed papers, academic databases, or
professional dictionaries. The classifier does not fetch them itself; it emits
`terminology_external_evidence.status=not-queried` and routes source verification
to the owning information-gathering capability when the distinction can change
routing, accounting, or acceptance. Each accepted source needs a locator,
publication/update date, scope, canonical term, evidence status, and
invalidation condition.
