---
name: codex-workflow-design
description: 'Design repeatable workflows and turn stable steps into tested scripts. Use when sequencing is unclear, a handoff needs recovery, or recurring model and tool calls need a measured speedup.'
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-workflow-design"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-workflow-design/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Workflow Design

Use this owner for unresolved dependencies across sessions, owners or checkpoints, a repeatable procedure, a slow or failed loop, or a decision that must be clarified before execution. A bounded change with settled acceptance can go directly to `codex-task-execution` within the user's scope.

## Choose the requested deliverable

- For an accepted design or normalized requirement needing an implementation plan, use [writing-plan-lite](subskills/writing-plan-lite/SKILL.md). Confirm paths and checks locally. Planning does not authorize execution.
- For explicit reviewed planning use [consensus-plan-lite](subskills/consensus-plan-lite/SKILL.md). Ground the plan in evidence and critique it once before handoff.
- For changes to project procedure, read `.codex/project/WORKFLOWS.md` as the current authority. After an error, consult `workflow-error-review.json`. Guard preventable high-impact faults. Reorder only for demonstrated input or evidence order failures. Require independent evidence of redundancy before removal.

## Define the handoff

Use the stated goal, constraints and verified evidence. Keep each ticket to one decision, one output and one checkable completion condition. Make repeatable steps idempotent when practical and keep secrets out of workflow files.
For each slice state owner, input, output, blockers, success evidence, recovery or rollback and checkpoints. Protect unrelated work. Resolve missing owners or acceptance and set a checkpoint before irreversible or external actions. Hand off only when acceptance, verification and authority are explicit.
For non-linear handoffs or three or more decision relationships, route a sanitized GPT-first explanation through `codex-image-workflow`. Choose format before generation and reassess on change. Use Mermaid for small reviewable structures, SVG for editable vectors, otherwise PNG/JPG or verified WebP as needed.

## Change a verified workflow

Update project procedure after verification. Route the evidence through `codex-knowledge-system/scripts/New-WorkflowLearningRecord.ps1` for related owners and candidates. `codex-experience-capture` handles promotion. A workflow note alone is insufficient. Before revising, merging, splitting, adding, deprecating or deleting an owner, `codex-architecture-iteration` compares triggers, artifacts, ownership and safety.

- For recurring deterministic work, record owner, trigger, stable inputs, language, validation and risk via `scripts/New-ScriptAutomationCandidate.ps1`. Require two observed occurrences before a read-only or locally reversible trial.
- Complete global iterations run `scripts/Invoke-ScriptAssetOptimization.ps1` and `codex-architecture-iteration/scripts/Invoke-OwnerSelfIterationReview.ps1`. Require measured net gain, baseline, equivalent behavior, preserved caller/owner contracts and an available or authorized runtime. Limit automatic changes to owner-scoped, read-only or locally reversible improvements.
- Neither a record nor a controller grants permission. Structural owner changes, external, destructive or irreversible operations, credentials, installation and publication require separate explicit authorization. Controllers that write or act externally also require `-Apply`.

## Reuse or script recurring work

1. Look for a tested project script and check `local_practice.reuse` before issuing individual calls. Use the current implementation when its inputs, scope and expected output match. [Workflow reuse](../../docs/WORKFLOW-REUSE.md) lists the short startup receipt, paired operations and batch search. Keep interpretation and decisions with the caller.
2. Check `workflow_reuse.py` for repeated accepted operations and independent task checks. The script distinguishes older declarations from observed repeats. Count a retry once. Missing evidence stays unverified. Do not copy or run historical commands.
3. When a stable local step recurs and no implementation fits, check public alternatives within scope. Implement a small parameterized script with the existing owner, test normal, invalid and interrupted inputs, and compare equivalent outcomes in both orders. Keep the original entry for recovery. Update the owner's tests, usage and the matching rule in `scripts/workflow_reuse.py`. Respect later user exclusions.
4. On a script or check change rerun its validator. Keep separate counts for elapsed time, bytes returned, calls and provider tokens. A shorter failed run is a failure. Keep stable behavior when gains do not reproduce.

## Verify changes

Run `Test-WritingPlanLite.ps1`, `Test-ScriptAutomationCandidate.ps1` and `Test-ScriptAssetOptimization.ps1` under this skill's `scripts/`. For entry edits run `python scripts/validate_skills.py skills` from the repository root. Require exit 0.
Run `python -I -B -X utf8 skills/codex-workflow-design/scripts/test_workflow_reuse.py` to check repeat detection and preferences.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).
