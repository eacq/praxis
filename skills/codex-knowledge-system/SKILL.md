---
name: codex-knowledge-system
description: "Linked knowledge: maintain knowledge records, indexes, graphs, review cards, and derived views. Use when a fact must be stored once and linked, when derived views drift, or when knowledge needs a review pass."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-knowledge-system"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-knowledge-system/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Knowledge System

## Route here when

- A durable concept, decision, failure pattern, or workflow must be stored once and linked.
- Derived views such as indexes, graphs, mindmaps, or review cards drifted from their sources.
- A knowledge review pass or private-to-public conversion is needed.
- A note covers multiple interacting concepts and needs one explaining visual.

## Inputs and outputs

Inputs: `$ARCHITECTURE_ROOT\knowledge-vault`, raw project history and session evidence, source paths, the module registry, `references/knowledge-workflow.md`, `config/agent-capability-routing-policy.json`, and the consuming skills, workflows, scripts, tests, and validators.

Outputs: one canonical Markdown note per durable unit with typed frontmatter, source, verification state, learning audience, and meaningful semantic links; regenerated derived views; link, index, provenance, duplicate, and audience errors resolved before promotion; and an explicit review result or no-change decision.

## Steps

1. Classify the unit: one durable concept, decision, failure pattern, or workflow per note; mark whether it is an information unit or a functional-unit description and add bidirectional links. Completion: the unit type and its canonical note path are recorded.
2. Write the canonical note in the linked vault with stable typed frontmatter, source evidence, verification state, and semantic links to the skills, workflows, scripts, tests, and validators that consume it; keep raw history outside the vault and carry only concise evidence and source pointers. Completion: every claim has a source pointer and every note has at least one meaningful link.
3. Choose the learning audience: `codex_learning`, Anki fields, or both. Both requires independent value and wording per audience; export user cards only when active recall benefits the user. Completion: the audience choice and its justification are recorded.
4. Keep Markdown authoritative and every Mermaid, MindMaster, graph, or hosted image a reproducible derived view; when a visual materially improves understanding, use `codex-image-workflow` for a sanitized GPT-first image, prefer Mermaid for structure, record prompt provenance, host it, verify it remotely, then clean up and update the manifest. Completion: each derived view can be regenerated from its source and its provenance is recorded.
5. Build and validate: run `skills/codex-knowledge-system/scripts/build_knowledge.py`, then `build_mindmaps.py`, and `build_architecture_overview.py` when the architecture map changed; resolve link, ID, audience, provenance, and duplicate errors before promoting. Completion: both builds succeed and the review reports no unresolved errors.
6. Handoff and review: verified workflow changes go through `subskills/workflow-learning-record`; private-to-public conversion goes through `subskills/private-public-conversion`; compatibility modes under `subskills/imported-codex-home` preserve the same source, privacy, and promotion rules. Completion: each workflow or conversion has a named owner and its check.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- `references/knowledge-workflow.md` — schemas, routing, tools, learning outputs, maps, and image provenance.
- `subskills/workflow-learning-record/SKILL.md` — verified workflow changes and `workflow-learning.json`.
- `subskills/private-public-conversion/SKILL.md` — private-to-public conversion with two independent evidence sources.
- `subskills/imported-codex-home/<package>/SKILL.md` — compatibility modes and upstream reference rules.
- `scripts/build_knowledge.py` — rebuilds indexes and review cards.
- `scripts/build_mindmaps.py` — rebuilds mindmap views.
- `scripts/build_architecture_overview.py` — rebuilds the architecture overview.
- `scripts/Convert-PrivateKnowledgeToPublic.ps1` — boundary-checked public conversion.
- `scripts/New-WorkflowLearningRecord.ps1` — creates a workflow-learning record.
- `scripts/quick_capture.ps1` — fast capture before a durable note exists.
- `scripts/install_obsidian_plugins.ps1` — local editor plugin setup.
- `scripts/Test-HighRiskSafetyBoundaries.ps1` — high-risk boundary checks.
- `config/agent-capability-routing-policy.json` — capability routing and the Cherry Studio cross-check: durable business state stays separate from execution progress, with a persisted work item and save point, restart, retry, or abandon paths, compensation when downstream scheduling fails, and workflow contracts under existing owners rather than a new scheduler or runtime.
- `codex-image-workflow` — sanitized explanatory visuals with provenance and a replaceable derived artifact.

## Stop conditions and authority

- Stop when a note would duplicate an existing unit, mix several durable units, or lack a source or verification state.
- Stop when a derived view cannot be regenerated from its canonical source or a hosted image lacks provenance.
- Stop before publishing a private note publicly without two independent evidence sources and the conversion subskill's checks.
- Never treat a graph, card, mindmap, or exported card as authoritative over the Markdown note.
- Keep raw history outside the vault; do not store secrets, credentials, or third-party personal data.

## Verification

- `python skills/codex-knowledge-system/scripts/build_knowledge.py` and `python skills/codex-knowledge-system/scripts/build_mindmaps.py` must exit 0.
- `powershell -NoProfile -File scripts/validate.ps1` must exit 0.
- Narrowest evidence: the canonical note with its source pointers, the regenerated derived view, and the review result.

For experiment logs, Zotero or a Notion knowledge handoff, select one matching mode. A destination alone cannot authorize a remote write. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).
