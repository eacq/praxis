---
name: codex-requirement-authoring
description: 'Requirement brief: turn an unclear request into goals, assumptions, acceptance criteria, constraints, and a task. Use when the request is vague, scope is contested, or acceptance criteria are missing.'
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-requirement-authoring"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-requirement-authoring/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Requirement Authoring

Use when a request is unclear, scope is contested, acceptance is missing, a material change needs a durable brief, or requirements must be reconstructed from evidence.

## Decide whether to ask

1. Preserve the user's literal goal, constraints and authority. Use the existing conversation and project evidence to settle discoverable questions. Cite the file, result or message. For history, give the artifact and date and label inferences. Only confirmed requirements enter acceptance criteria.
2. **Conversation-to-spec.** When the outcome is clear, hand one execution owner a concise brief directly. Use an established project or template default for reversible choices. When the user delegates a choice, decide within that scope, record the reason and how to reverse it, then continue without asking again. Keep implementation choices with that owner unless constrained by the user. A bounded, locally decidable task needs no interview or design pause.
3. **Intent Clarification Grill-me.** Ask only about an undiscoverable choice that materially changes scope, routing, artifact, measurement, authority or acceptance. Give the purpose, answer format and an example. Ask at most three questions. Stop once the remaining uncertainty is low risk. Clarification does not authorize an action.
4. Only for an explicit interview request, use [deep-interview-lite](subskills/deep-interview-lite/SKILL.md). The Global Experience Agent must not autonomously route to a design mode for an unresolved choice. Open [brainstorming-lite](subskills/brainstorming-lite/SKILL.md) only on explicit user request for brainstorming/design exploration or when this owner is already active and an undiscoverable, consequential design decision blocks the brief.

## Handoff and authority

- State the goal, constraints, authority, reversible assumptions, exclusions and risks. Pair each observable acceptance criterion with a validation step and a stopping condition. Use `codex-task-execution` for execution-ready work or `codex-workflow-design` when decision tickets are needed.
- For material or global-system changes, read the [normalized requirement contract](references/normalized-requirement-contract.md). Before implementation, create and verify a durable normalized requirement brief with this skill's `scripts/New-NormalizedRequirementBrief.ps1 -ProjectRoot <authorized-root> -Apply`. Do not overwrite an unrelated brief.
- For collaboration across the user, model and local Global Experience Agent, use `$ARCHITECTURE_ROOT\docs\SKILL-TERMINOLOGY.md`. Record only repeated domain ambiguities in `Vocabulary` and consequential choices in `Decisions`. Local GEA keeps save points, verification and rollback. Keep raw conversations out of records. Do not create a global `CONTEXT.md`, automatic ADR or issue-tracker publication.
- Stop for a blocking decision or missing durable brief. A brief never grants authority. Keep separate approval gates for publication, external actions, installation, credentials, spending and destructive changes.

## Verification

Check the handoff against the literal request. For changes to this skill, run `skills/codex-requirement-authoring/scripts/Test-BrainstormingLite.ps1`, `scripts/Test-SkillTerminology.ps1` and `python -B scripts/validate_skills.py skills`.

For a career decision or job search brief, use [career planning](subskills/career-planning-agent/SKILL.md). Keep personal evidence and external submission decisions separate. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).
