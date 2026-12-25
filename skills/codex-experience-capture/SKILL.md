---
name: codex-experience-capture
description: "Experience unit: capture, deduplicate, validate, and promote lessons from sessions, milestones, failures, and handoffs. Use when work yields a reusable lesson, a failure repeats, or a candidate lesson needs promotion."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-experience-capture"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-experience-capture/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Experience Capture

## Choose the result

- For a repeatable, supported lesson, start with the owning project. Record one dated, deduplicated unit in `EXPERIENCE.md` and `RETROSPECTIVES.md` with trigger, observation, action, verification, scope, invalidation, source and status. Redact secrets. Classify once as verified, candidate, stale or no action. A duplicate without new evidence needs no new entry.
- Name the evidence path and proven root. Route uncertain roots to `codex-git-operations`. For Git milestones include branch, commit and scoped paths. For history, use `knowledge/history-catalog.json` before raw history and only relevant Agent Memory snapshots. Route unexpected failures to `codex-error-feedback` first.
- Run `TERMINOLOGY-ADMISSION-GATE` for `experience-capture` with `docs/SKILL-TERMINOLOGY.md`. Preserve user wording and record the canonical mapping, including review versus repair, provider versus model and candidate versus guarded guidance.

For an adoption claim, use the [local lesson check](../codex-task-execution/references/task-evidence.md#trace-a-repair-or-lesson). Match the adopted step and result to the same attempt, tool and requirement version. One passed observation supports only that local criterion.

When delivery or improvement has evidence, [review_progress.py](scripts/review_progress.py) checks the current receipt, lesson actions and comparable runs. Follow [the handling guide](../../docs/HISTORY-AND-REUSE.md). Investigate repeated work, incomplete acceptance and regressions even without an exception. Record a local snapshot within authorized scope. Count reuse only when the relevant step was taken and its check passed. Keep promotion independent.

## Reports and permission inheritance

Read an existing `.codex/project/candidate-reports/latest.md` or selected `latest.json` fields directly. State the snapshot date. A read request never refreshes, opens an editor, processes or promotes. For report generation after a completed iteration, authorization or processing, use [candidate processing](references/candidate-processing.md) and `config/candidate-processing-policy.json`.

Use [the candidate contract](references/candidate-processing.md#permission-inheritance) for one authorized local `structural-optimization` pass. Ordinary candidates stay guarded. Formal promotion requires separate explicit permission and verified evidence. A new result, a different scope or a user correction requires fresh evidence. The report itself grants no permission.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Handoff and checks

- Use [`workflow-learning`](subskills/workflow-learning/SKILL.md) for verified workflow changes. Send durable linked concepts to `codex-knowledge-system`. Public conversion via `Convert-PrivateKnowledgeToPublic.ps1` requires two independent sources and review. Only sanitized, GPT-first visuals with provenance and replaceable outputs go to `codex-image-workflow`.
- Within `subskills/` use [`local-experience-iteration`](subskills/local-experience-iteration/SKILL.md) for a local pass, [`global-experience-system`](subskills/global-experience-system/SKILL.md) for system boundaries and [`experience-agent-access`](subskills/experience-agent-access/SKILL.md) only to forward to the registered root. Keep one controller. `config/agent-autonomous-capability-decision-policy.json` supports selection without granting authority.
- For specialist design see `references/agency-agents-specialist-design.md`. For methodology, timeline replay or evaluated skill changes choose [`methodology-skill-distillation`](subskills/methodology-skill-distillation/SKILL.md), [`reverse-skill-collaboration`](subskills/reverse-skill-collaboration/SKILL.md) or [`skill-evolution-optimization`](subskills/skill-evolution-optimization/SKILL.md) respectively.
- Verify the specific dated entry, no-action reason, or candidate source, mode, disposition and proof. For contract changes run affected tests including `Test-CandidateAuthorizationInheritance.ps1` and the applicable `scripts/validate.ps1` gate.
