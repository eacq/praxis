---
name: codex-file-organization
description: "Storage layout: plan, preview, and apply privacy-aware folder organization, inventories, and renames. Use when files are scattered, storage grows unbounded, or a layout change must be previewed first."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-file-organization"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-file-organization/SKILL.md"
  verification: "scripts/validate.ps1"
---

# File Organization

This owner plans, previews, backs up, applies, and rolls back storage layout
changes. It does not own Git publication, architecture decisions, or visual
design.

## Route here when

- Files are scattered, duplicated, misnamed, or stored outside any declared zone.
- Storage grows without a retention boundary, or a deletion decision needs evidence.
- A project starts or resumes and needs its organization lifecycle entry.
- A layout, taxonomy, or naming change must be previewed and backed up before apply.

## Inputs and outputs

Inputs: a root path, user-scoped categories or naming goals, privacy boundary,
retention intent, preview-only or apply authority, and any locked project
convention.

Outputs: an inventory, a preview manifest, a backup or rollback snapshot with
SHA-256 evidence, the applied layout, a quarantine record for deletions, and a
lifecycle decision record.

## Steps

1. Inventory before changing anything. Read only names, extensions, sizes, and timestamps by default; never inspect file bodies, credentials, browser data, `.git`, `.codex`, or hidden private-state folders unless the user explicitly scopes them. Completion: the inventory covers the scoped root and records exclusions.
2. Classify by purpose first, then lifecycle: `00-inbox`, `10-active`, `20-reference`, `30-output`, `40-archive`, and `90-private-local`. Keep source, generated output, documentation, assets, and runtime state separate. Completion: every scoped item maps to one zone or is listed as unclassified.
3. Use lowercase kebab-case folder names and descriptive files, prefer `YYYY-MM-DD-topic` for dated records, preserve extensions, and never overwrite: add a collision suffix and produce a preview manifest through `scripts/New-FileOrganizationPlan.ps1`. Completion: the preview manifest is reviewed before any move.
4. Preview with `scripts/Invoke-FileOrganizationLifecycle.ps1 -Phase project-initialization` after initialization or with `-Phase ongoing-work` at material follow-up. Only add `-Apply` if the user authorized the specific moves and the backup is verified. Keep source and runtime paths outside the managed scope. Completion: the preview or authorized apply reports a verified outcome or a named blocker.
5. Use `scripts/New-FileOrganizationBackup.ps1` with an off-root backup directory. For moves, give it the selected relative paths and verify each ZIP member against the original bytes before moving. Only a clean full Git repository with more than 1,000 tracked files and no excluded paths can use the verified HEAD bundle fast path. A bundle does not preserve working changes. Pass `-IncludeInventory` to request a file inventory.
6. For a global architecture iteration, invoke `scripts/Invoke-IsolatedGlobalExperienceIteration.ps1 -Apply -Replace`: validate the organized sandbox, then create an exact off-root pre-iteration snapshot of every replaceable local file and hash before replacement. A failed step must restore the snapshot with the external runner, remove iteration-added files, verify hashes, refresh global interfaces, record the failure, and require owner repair plus a complete rerun. A failed rollback is a blocking critical error. Completion: replacement, double active validation, cleanup, interface validation, and lifecycle writeback all pass.
7. The global default covers the project root. Limit global moves to approved, untracked candidates. Root-wide discovery skips project source, configuration, documentation, knowledge, archive and runtime directories. Select an intended subdirectory explicitly to inventory it. Private and linked paths stay excluded. The version 2 move manifest records each source, destination and digest before the first move. `Restore-GitTrackedWorkspaceLayout.ps1` checks all destinations, ownership and file hashes before reversing moves. It stops on edits or collisions. Keep both locations for older manifests and recover from a verified backup. A move rollback must never reset the Git index or discard local edits.
8. Roll back with `scripts/New-PreIterationRollbackSnapshot.ps1` and `scripts/Restore-PreIterationRollbackSnapshot.ps1`. The snapshot stores replaceable tracked and untracked files outside the project, copies the filtered tree with robocopy (`/MT:32` changes scheduling only), verifies every manifest SHA-256, restores missing or changed files, removes only extra non-protected files, and preserves protected state. The supplemental Git bundle covers the current `HEAD`; pass `-IncludeAllGitRefs` only when every local ref must be recoverable. Never claim rollback from a Git bundle alone. Completion: every restored SHA-256 matches.
9. Deletion requires evidence. `scripts/Remove-UnnecessaryOrganizationArtifacts.ps1` may delete only currently untracked disposable temporary or cache files and empty non-protected directories. Quarantine every file outside the project with its relative path and SHA-256 before deletion, re-run candidate discovery on the active tree after replacement and again after validation, and never propagate deletion from a stale manifest. Never recursively delete an unknown folder or a tracked, runtime, dependency, credential, backup, `.git`, or `.codex` path. Completion: each deletion has quarantine evidence and a fresh candidate scan.
10. Use `scripts/Invoke-ContinuousIterationDiagnosis.ps1 -Target file-organization` when failures are deliberately serving as module diagnostics. Supply an explicit safe repair script; after each failure the controller records owner evidence, applies that repair, and reruns the complete file-organization probe. Stop on a failed repair action or any rollback-critical condition. Completion: the complete probe passes or a blocker is reported.
11. Every task that produces files uses a managed task workspace from `scripts/New-TaskWorkspace.ps1`: `.artifacts/tasks/<task-id>/` for retained traces or `.runtime/tmp/<task-id>/` for disposable work, with fixed lifecycle subdirectories `00-inbox` through `40-archive` and a `manifest.json` recording task id, owner, retention, and cleanup boundary. Before a task ends run `scripts/Test-TaskWorkspaceCleanup.ps1`; it fails on residue outside `30-output`/`40-archive`, unregistered directories, stray root files, or nested `.git`/`.codex` paths unless `-AllowActive` is explicitly passed. Completion: the cleanup test passes.
12. First-party disposable work is architecture-owned by default through `scripts/Resolve-CodexRunRoot.ps1`: `.runtime\tmp`, `.runtime\work`, and `.runtime\cache` are ignored by Git. Use OS temp, user-home caches, or package-manager locations only when an external tool requires it, and record the exception plus its cleanup or retention boundary. Completion: every scratch path resolves under the architecture run root or has a recorded exception.
13. Treat organization rules like workflows: review evidence for a category or naming rule, then choose retain, refine, add, merge, split, deprecate, or remove. Record the decision and its validation in the project lifecycle; do not create overlapping buckets merely because one folder is untidy. Version the storage and naming standard with SemVer, record structural changes as numbered ADRs, admit new terminology through the terminology gate, keep deprecated zones or rules as aliases instead of deleting them, and take an evidence-backed snapshot before each change. Completion: the decision, its validation, and any alias are recorded.
14. For three or more non-linear categories, call `codex-image-workflow`'s visual planner and its format-selection gate. Use a sanitized generated explanatory image only when it materially improves understanding, keep Mermaid for small reviewable text structures, reserve SVG for genuine editable vector structure, and select PNG/JPG or a verified WebP derivative for ordinary raster delivery. Never put names, paths, credentials, personal identifiers, or file contents in image prompts. When structure or image semantics change, refresh the README, manifest, and diagram together. Completion: the visual, README, and manifest agree.
15. Read `references/organization-contract.md` before applying a plan or changing naming, privacy, or apply rules. Completion: the contract's naming, privacy, and apply checks are satisfied.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- `references/organization-contract.md` — naming, privacy, and apply contract; read before any apply.
- `scripts/New-FileOrganizationPlan.ps1`, `scripts/New-FileOrganizationBackup.ps1`, `scripts/Invoke-FileOrganizationLifecycle.ps1` — preview, backup, and lifecycle entry points.
- `scripts/Invoke-IsolatedGlobalExperienceIteration.ps1`, `scripts/New-PreIterationRollbackSnapshot.ps1`, `scripts/Restore-PreIterationRollbackSnapshot.ps1`, `scripts/Restore-GitTrackedWorkspaceLayout.ps1` — isolated iteration, snapshot, restore, and tracked-layout repair.
- `scripts/Remove-UnnecessaryOrganizationArtifacts.ps1` — evidence-gated artifact deletion.
- `scripts/New-TaskWorkspace.ps1`, `scripts/Test-TaskWorkspaceCleanup.ps1`, `scripts/Invoke-ContinuousIterationDiagnosis.ps1` — task workspace, cleanup, and diagnosis.
- Handoff in: `codex-exact-word-layout` passes a render-verified deliverable for delivery state.
- Handoff out: `codex-architecture-iteration` receives replacement and rollback proof, `codex-git-operations` receives rollback-ready file state, and `codex-project-optimization` records the lifecycle decision.

## Stop conditions and authority

- Stop when the scoped root is unknown, the user has not authorized mutation, or a protected, tracked, runtime, dependency, credential, backup, `.git`, or `.codex` path would be touched.
- Preview before apply: a plan without a backup, preview manifest, and collision-safe targets is not apply-ready.
- Deletion without quarantine evidence, a fresh candidate scan, or a stated retention boundary is refused.
- A failed rollback is a blocking critical error: stop, keep the snapshot, and require owner repair plus a complete rerun.
- Never inspect file bodies, credentials, browser data, or hidden private-state folders outside the explicit scope.

## Verification

Narrowest evidence: `scripts/New-FileOrganizationPlan.ps1` output plus `scripts/Test-FileOrganizationCleanup.ps1`, `Test-FileOrganizationNoMoveFastPath.ps1`, `Test-FileOrganizationGlobalIterationScope.ps1`, `Test-FileOrganizationBackupGitFastPath.ps1`, `Test-PreIterationRollback.ps1`, `Test-TaskWorkspace.ps1`, and `Test-TaskWorkspaceCleanup.ps1` from this owner's `scripts/` folder, then `scripts/validate.ps1` for the repository-wide gate.
