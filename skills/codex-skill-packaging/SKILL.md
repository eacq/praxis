---
name: codex-skill-packaging
description: "Skill packaging: create, update, consolidate, validate, install, and document reusable skills and owner-routed collections. Use when a skill is added or revised, skills overlap, or packaging must pass validation."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-skill-packaging"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-skill-packaging/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Skill Packaging

## Route here when

- A skill is created, revised, consolidated, split, renamed, or deprecated.
- Two skills overlap in trigger, workflow, maintained knowledge, artifacts, or safety boundary.
- An external skill or methodology package must be classified, adapted, installed, or refused.
- Packaging must pass validation, global-interface validation, or documentation sync.

## Inputs and outputs

Inputs: `$ARCHITECTURE_ROOT\skills`, `module-registry.json`, `config/skill-name-migrations.json`, the system `skill-creator` guidance, `docs/SKILL-TERMINOLOGY.md`, any upstream package with its manifest and license, and the parent skill when a subskill is proposed.

Outputs: one validated owner or owner-internal skill with aligned `agents/openai.yaml`, triggers, context pointers, and tests; a naming record and one-release compatibility alias when names changed; an install, adapt, or learn-only decision; and passing skill plus global-interface validation, or an explicit refusal naming the failing gate.

## Steps

1. Check the existing surface first: search `module-registry.json`, the parent owner, and neighboring skills; revise an existing owner or subskill before adding a top-level skill. A new top-level skill needs a trigger, workflow, maintained knowledge, artifacts, and safety boundary that fit no existing owner. Completion: the chosen owner and the rejected alternatives are recorded.
2. Plan terminology before writing, and after writing run the mandatory `TERMINOLOGY-ADMISSION-GATE` with ingress class `skill-generation` or `script-generation`; upstream names remain governed source names or compatibility aliases. Safe pending refinements may update a canonical term, definition, or synonym map while retaining the prior alias, but callable skill IDs, owner placement, authority, and structural migration stay independent. Completion: the gate record exists and no canonical term is silently redefined.
3. Build the skill as a small, predictable functional unit: one leading word, triggers in the YAML description, short body with a checkable completion condition per step, and branch-only detail in directly linked references. Use the system `skill-creator` guidance and keep `agents/openai.yaml` aligned with the skill surface. Completion: the frontmatter validates and every step has a checkable condition.
4. Choose the structural form: an owner-internal `subskills/<name>/` or a direct reference plus scripts under the owning skill, not a separately registered global skill; the subskill must not duplicate the parent YAML trigger surface. A broad parent keeps discovery metadata, routing, acceptance gates, and non-negotiable safety boundaries, while detailed modes, recovery paths, and release commands move into owner-internal subskills. Completion: the form is recorded with its trigger and no trigger is duplicated.
5. Govern names and renames through `references/skill-naming-governance.md`: agreement between the real contract, user-recognizable language, verified experience evidence, and the owning parent; top-level names are reserved for independent owners; parent-owned skills use a parent-prefixed callable name; record the rename in `config/skill-name-migrations.json` with a one-release compatibility alias and synchronized references. Top-owner renames may use stored naming-only authority when the contract and safety boundary are unchanged. Completion: the migration map and references are updated and the migration test passes.
6. Classify every external skill before touching it: learn-only, owner-reference, owner-internal subskill, project-local skill, or global top-level skill. Never copy upstream content raw; install only with necessity, reusable value, compatibility including privacy and verification rules, and a validation path; adapt names, triggers, profiles, safety boundaries, and docs to the local owner model. High-risk full runtimes, such as CLI launch, hooks, config, state directories, worktrees, team sessions, MCP or plugin wiring, and implicit keyword routing, default to learn-only or owner-reference unless explicit need, rollback, and a real execution smoke test exist. Lite methodology packages are extraction candidates. Imported workflows default to explicit invocation until repeated local evidence. Completion: the classification and install decision are recorded with their gate evidence.
7. Edit only `$ARCHITECTURE_ROOT\skills`; verify the existing user root or per-owner junctions with `validate-global-install.ps1`. Use `install-global.ps1` only for an authorized refresh. A copy exception needs a separate record. Read `references/subskill-contract.md` before adding, splitting, or promoting a subskill, and `references/parent-skill-refinement.md` before trimming a broad parent. Completion: every edited path is inside the architecture root and every new subskill has a contract record.
8. Validate and document: run `quick_validate.py`, the relevant subskill script tests, full validation, and global-interface validation; update the parent skill, references, and registry documentation in the same change. Completion: each validator exits 0 and the documentation matches the shipped surface.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- `references/skill-naming-governance.md` — naming and rename rules, aliases, and migration records.
- `references/subskill-contract.md` — when to add, split, or promote an owner-internal subskill.
- `references/parent-skill-refinement.md` — how to trim a broad parent into subskills without losing gates.
- `subskills/local-codex-home-consolidation/SKILL.md` — inventory and consolidate pre-existing direct Codex Home skills.
- `$env:CODEX_HOME\skills\.system\skill-creator\scripts\quick_validate.py` — fast frontmatter and description check; resolve `$env:CODEX_HOME` to the active Codex Home.
- `install-global.ps1 -Mode Junction -WhatIf` — previews the authorized installation path without duplicating an existing user root.
- `module-registry.json` — owner registration and lifecycle.
- `config/skill-name-migrations.json` — rename migration map with one-release compatibility.
- `codex-architecture-iteration` — evidence-backed add, merge, split, deprecate, or delete of owners.
- `codex-self-evolution` — resource and lifecycle gates before expensive packaging work.

## Stop conditions and authority

- Stop when a proposed new top-level skill duplicates an existing owner or lacks an independent trigger, workflow, artifacts, or safety boundary.
- Stop when a rename lacks real-contract, user-language, experience, and parent evidence, or when its migration and global-interface validation fail.
- Stop before installing an external package that has no rollback, no verification path, or a high-risk runtime without explicit need and a real execution smoke test.
- Never copy upstream content raw, edit a global junction target as if it were the source of truth, or let a subskill duplicate its parent's trigger surface.
- `TERMINOLOGY-ADMISSION-GATE` is mandatory before packaging a terminology change; upstream names stay governed source names or aliases.

## Verification

- `python "$env:CODEX_HOME\skills\.system\skill-creator\scripts\quick_validate.py" <skill-path>` must exit 0.
- `powershell -NoProfile -File scripts/validate.ps1` must exit 0, including the relevant subskill tests and global-interface validation.
- Narrowest evidence: the validated skill files, the naming migration record, and the install or learn-only decision with its gate output.
