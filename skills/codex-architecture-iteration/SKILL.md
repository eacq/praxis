---
name: codex-architecture-iteration
description: "Assess ownership, contract, and module changes. Use when boundaries are contested, topology changes, or independent review axes are needed."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-architecture-iteration"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-architecture-iteration/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Architecture Iteration

- Establish the observed problem, affected owner and current contract. Check `module-registry.json`, registered relationships, callers, data and authority boundaries. Record the expected benefit and the evidence needed to verify it. Keep originating requirements and repository standards as independent review axes.
- Prefer revising the existing owner. Add a module only when two independent use cases lack a suitable owner. Merge supported overlaps and deprecate before deleting. Record the decision, affected surfaces, alternatives considered and the exact rollback boundary.
- For wording-only changes, verify skill metadata, links and affected discovery or installation interfaces. For runtime, ownership, authority, topology or terminology changes, use [Architecture Gates](references/architecture-gates.md), including authorization and terminology admission when triggered. Keep registry, runtime, callers, topology, diagrams and tests synchronized with material changes.
- Before changing canonical terms, run the mandatory `TERMINOLOGY-ADMISSION-GATE` in [Architecture Gates](references/architecture-gates.md#terminology-normalization-and-admission).
- Demonstrate equivalent behavior and protection at the affected entry points. If the benefit or no-regression evidence is missing, retain the current contract and record the candidate. Use the [self-evolution controller](../codex-self-evolution/SKILL.md) for save points and iteration closeout.

## Check an iteration

For one edit, use `python skills/codex-architecture-iteration/scripts/review_alignment.py --changed <relative-path>` from the architecture root with the latest accepted index. Start with the listed consumers and validators. Missing or unknown inputs require full review. The index is advisory and cannot attest to current behavior.

The complete owner review checks the current topology, handoffs, critical validations, source versions and skill exposure. Its project-local index preserves distinct decisions for shared paths. Historical or inherited coverage never proves execution. A normal question does not run this review.
