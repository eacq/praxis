---
name: codex-learning
description: "Study loop: learn tools, repositories, workflows, docs, and failures, then convert verified findings into practice. Use when adopting an unfamiliar system, docs disagree with behavior, or a lesson must become a change."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-learning"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-learning/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Learning

## Route here when

- Adopting an unfamiliar tool, repository, workflow, or documentation set.
- Documentation disagrees with observed behavior and the difference must become a verified practice change.
- A repeated gap has no existing owner and the method must be studied from an external source.
- A full historical relearning pass is requested for an existing project.

## Inputs and outputs

Inputs: the named project or external source, current local contracts and owners, requirements, workflows, experience, retrospectives, module registry and indexes, the authoritative upstream source with date and URL, and `$ARCHITECTURE_ROOT\docs\SKILL-TERMINOLOGY.md`.

Outputs: one dated learning record with trigger, hypothesis, sources, comparison, decision, validation, scope, and invalidation, plus a reversible change proposal with an acceptance test, or an explicit no-action decision. The owner also owns two subworkflows, project learning and network learning; neither is a new top-level skill.

For substantive new tasks, use [solution_search.py](scripts/solution_search.py) or the shared entry's `local_practice.discovery`. Verify the current project and local alternatives first. If a gap remains, use the available research tools to check authoritative public projects, methods and implementations such as maintained GitHub repositories. Search by capability, keeping private details local. Compare evidence and test the smallest compatible method before custom work. Record why skips or trials were necessary. See [comparison and acceptance](../../docs/HISTORY-AND-REUSE.md).

## Steps

1. Decide whether learning is warranted. Project learning needs a named project with an experience or knowledge system, a reusable local skill, or at least two completed artifacts. Network learning needs a maintained external source likely to change practice, or a repeated gap with no internal owner. A user-recognized capability needs explicit acceptance plus a second evidence source; praise, a single success, or an inferred preference is not enough. Completion: the warrant condition and its evidence are recorded, or the run stops with no learning action.
2. Plan terminology before adapting, and after writing run the mandatory `TERMINOLOGY-ADMISSION-GATE` via `Invoke-AgentTerminologyAdmissionGate.ps1 -IngressClass learning-result`; raw upstream names remain source labels, not canonical local terms. Completion: the gate record exists and canonical local terms are used in the change.
3. Project learning: read requirements, workflows, experience, retrospectives, registry, and indexes before raw history; map each practice to trigger, inputs, outputs, owner, evidence, safety boundary, and validation; compare against the global registry; extract general rules only; prove with a reversible fixture test; then hand verified lessons to `codex-experience-capture` and concepts to `codex-knowledge-system`. Completion: every adopted rule has a fixture test and a named receiving owner.
4. Network learning: name the gap and demand a current authoritative source; judge the method system, not only the skills; extract information units and functional units with links; read core philosophy before tactics and record the evidence basis with adopted, rejected, or guarded status; compare at least one authoritative source against the local contract and record date, URL, adopted, rejected, deferred, and why; cross-link sources; reject vendor lock-in, unsafe autonomy, and untestable claims; decide installation necessity, reusable value, compatibility, privacy and verification rules, and validation path, preferring adaptation into an existing owner, subskill, reference, or profile; clone under the configured work root via `scripts/Resolve-CodexRunRoot.ps1 -Kind work`, never OS Temp, Downloads, or home caches; apply a small reversible change with an acceptance test; treat the source alone as a candidate. Completion: the learning record names the comparison, decision, and verification, or the change is refused.
5. Re-learning authorization: a new version, release, commit, or capability change is a candidate, not standing authorization; do not monitor periodically; a read-only version check is allowed inside the task; before download, install, upgrade, reconfiguration, or substantive re-learning, report the change, scope, and rollback and obtain explicit authorization; earlier authorization never carries forward. Completion: authorization and scope are recorded before any state-changing action.
6. Full historical relearning, when requested, follows `subskills/historical-learning-reconciliation/SKILL.md` in stages: inventory, source and method reread, local adaptation comparison, functional tests, information and functional-unit reconciliation, then knowledge and Agent-memory writeback; report stale, guarded, missing, and verified items separately and promote or install nothing from history alone. Completion: each stage output exists and `scripts/Test-HistoricalLearningReconciliation.ps1` passes.
7. Handoff: `codex-architecture-iteration` reviews owner relationships, revising an existing owner before adding one and requiring two use cases before any add; `codex-experience-capture` classifies the verified lesson, candidate, stale item, or no action; durable source-bearing concepts go to `codex-knowledge-system`. Completion: each finding has exactly one receiving owner and the learning record lists its handoff.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

For an explicit review of research engineering methods, use the [imported research suite](subskills/imported-codex-home/research-engineering-suite/SKILL.md) through this owner. Its examples confer no setup or execution permission.

- `subskills/historical-learning-reconciliation/SKILL.md` — staged full historical relearning and reconciliation report.
- `scripts/Invoke-HistoricalLearningReconciliation.ps1` — produces the historical reconciliation record.
- `scripts/Test-HistoricalLearningReconciliation.ps1` — proves the reconciliation stages.
- `scripts/Resolve-CodexRunRoot.ps1 -Kind work` — approved clone target under the configured work root.
- `$ARCHITECTURE_ROOT\docs\SKILL-TERMINOLOGY.md` — canonical terms and near-synonym distinctions.
- `module-registry.json` and the knowledge indexes — search before raw history or new owners.
- `codex-architecture-iteration` — owner relationship review, revise-first and add-only-with-two-use-cases rules.
- `codex-experience-capture` — verified lesson, candidate, stale, or no-action classification.
- `codex-knowledge-system` — durable linked concepts and derived knowledge views.

## Stop conditions and authority

- Stop when no warrant condition holds, the source is stale or untrustworthy, or the claim cannot be tested locally.
- Stop before download, install, upgrade, reconfiguration, publication, or any substantive re-learning without explicit authorization for that specific change.
- Never promote a raw conversation, credential, one-off preference, vendor lock-in, unsafe autonomy, or untestable claim into practice.
- Never copy an upstream skill verbatim; adapt into an existing owner, subskill, reference, or profile, or record a learn-only decision.
- `TERMINOLOGY-ADMISSION-GATE` is mandatory for the learning result; upstream names stay source labels.

## Verification

- `powershell -NoProfile -File scripts/validate.ps1` must exit 0; it runs the learning reconciliation test.
- Narrowest evidence: the dated learning record with its comparison and decision, the acceptance test result, and the named receiving owner.
