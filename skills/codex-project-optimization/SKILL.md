---
name: codex-project-optimization
description: "Project lifecycle: initialize and reconcile requirements, workflows, experience, retrospectives, and pending events. Use when a project starts, drifts from its recorded state, or needs a lifecycle checkpoint."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-project-optimization"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-project-optimization/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Project Lifecycle

## Scope

Establish or reconcile `.codex/project/` when first use, state drift, a Git event or a completed iteration requires it. Ordinary diagnosis and implementation stay with their owners. Respect project opt-outs. Accept entry state from `codex-self-evolution` and the first-use profile from `codex-skill-portability`.

## Act on the current trigger

- Check current local authority and the project root. For first use, Git events or completion, follow the matching part of [project lifecycle](references/project-lifecycle.md). Preserve existing conventions, files, hooks and unrelated changes. Limit edits to lifecycle state. Replace an unknown only with evidence. Record unresolved gaps and the check needed.
- For missing state, run `scripts/init-project.ps1 -ProjectRoot <project-root>` from the Codex root. Its initializer is `scripts/initialize_project.py`. Add `-InstallGitHook` only with explicit hook authorization. Inspect the metadata-only `file-organization-review.json`. For material follow-up preview `codex-file-organization/scripts/Invoke-FileOrganizationLifecycle.ps1` first. Moves or renames need the owning skill, a separately approved plan and off-root backup.
- At a Git milestone or completed iteration reconcile the relevant authority documents and pending events before global promotion. Retain unresolved events until durable updates succeed. Each open event needs an owner and a next step. Never claim completion while an event lacks either.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Verify and hand off

Check the affected lifecycle files, initializer and organization receipts when run, pending-event state and the scoped diff. For full repository validation use `scripts/validate.ps1`. Keep project facts local. Hand only verified reusable findings to `codex-experience-capture`, requirement refreshes to `codex-requirement-authoring` and session setup to `codex-conversation-continuity`. Architecture, workflow design and global promotion remain with their respective owners.
