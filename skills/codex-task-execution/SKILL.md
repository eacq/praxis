---
name: codex-task-execution
description: 'Tracer-bullet execution: smallest coherent change, proven by the narrowest check. Use when a change is ready to build, a fix needs a red-capable check, or a completion claim needs evidence.'
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-task-execution"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-task-execution/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Task Execution

Use this owner for a bounded change with known acceptance criteria, a fix that needs a check capable of catching the defect, a completion claim that needs current evidence, or an operational task with a defined artifact, command result, or handoff.

## Execute and verify

1. Identify the acceptance criteria, evidence, and authorized write scope. Inspect the target first and preserve unrelated user changes and staged content.
2. Make the smallest coherent change using existing project patterns, tools, and runtimes. When adding script validation, keep resource cleanup adjacent to its `try` block and parse the edited script before testing behavior.
3. Before claiming completion, run the narrowest current check that proves the claimed behavior. Wait for required processes and read the exit code and output. Prior logs, expectations, and delegated reports can guide the check. Report the changed artifacts, command, observed result, and unverified criteria. For detailed acceptance rules, read [verification-before-completion](subskills/imported-codex-home/verification-before-completion/upstream/SKILL.md).

For evidence-backed delivery, recovery or comparison, use [task receipts](references/task-evidence.md). Bind the requested scope and current deliverable to the last attempt. Keep unverified criteria visible. Routine answers need no receipt.

On a substantive start, inspect local solutions and related preventive checks. Follow [the comparison order](../../docs/HISTORY-AND-REUSE.md) before custom work. At handoff, retain failed attempts, user corrections and missing measurements. For an optimization or repeated delivery, run the evidence review even after an apparently successful finish. Fix safe findings and rerun the affected check without asking the user to triage.

## Authority

Handle routine in-scope files directly. Obtain explicit authority before destructive, materially broader, public, paid, privileged, or irreversible actions. Obtain explicit authority for external software installation or upgrades, notify the user, and route through `codex-tool-installation`. Commit, push, release, and history changes use `codex-git-operations` under its own authorization gates.

## Specialized routes

- **Delegation.** Default to one owner. In the Global Experience Agent, create a specialist for one existing owner or a concept Agent for a multi-owner profile through the registered delegate operation. Give children shared acceptance criteria, bounded outputs, and independent read-only or non-overlapping write scopes. Keep the parent authority, name the merge verifier, and accept or reject the join using evidence from the actual work. Settle cancelled children without merging.
- For articles, social series, newsletters, explainers, cover briefs, infographics, comics, or slide narratives, use [content production](subskills/content-production/SKILL.md) for a source-backed package and specialist handoffs.
- For a GitHub profile or repository homepage audit, full README redesign, or bounded visual assets, use [README presentation](subskills/github-readme-presentation/SKILL.md). Treat an audit as read-only and apply the subskill's publication and asset gates.
- For an explicitly requested durable finish loop, use [persistent completion](subskills/persistent-completion-lite/SKILL.md) for checkpoints and verification within the existing authority. Generic continuation follows the ordinary workflow.
- Imported compatibility modes under `subskills/imported-codex-home/` follow this owner's authority and evidence requirements.

Run `python scripts/validate_skills.py skills` after changing this entry.

For a requested experimental training loop, use [ML experiments](subskills/loopx-auto-ml-experiment/SKILL.md). Notebook, transcription, screenshot, security review and concise writing modes require a matching request. Use caveman only on explicit opt-in. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).
