# Iteration Closeout

Loaded by `skills/codex-self-evolution/SKILL.md` when reconciling, publishing, or blocking an iteration.

## Quality gate

1. Search indexes and registry entries before raw history.
2. Register a durable rule only with evidence, scope, verification, and an invalidation path.
3. Keep module lifecycles in `module-registry.json`; prefer revising an existing owner.
4. Re-run the narrowest command that reproduces the claimed behavior; a stale artifact state is not a pass.

## Action notification policy

- Ordinary in-scope edits need no prompt.
- Announce external software or system changes before performing them.
- Preserve higher confirmation boundaries for destructive, public, paid, privileged, credential, and irreversible actions.

## Terminal direction

Iterations should contribute an evidence-observable improvement. When no observable contribution exists, retain the contract, record the candidate, and stop. Do not grow modules without demonstrated value.

## Git milestone reconciliation

- Record the exact repository root, branch, commit, and scoped files from the owning repository.
- Never infer the root from the shell working directory; uncertain roots route to `codex-git-operations`.
- Read the owning repository's `codex.route.*` and `codex.last.*` checkpoint and capture a new commit as the next version.
- Checkpoint metadata stays local to Git; it is not a substitute for the verification record.

## Publication sequence

1. Reconcile the milestone and candidate experience.
2. Run `subskills/global-iteration-gate/SKILL.md`.
3. Run `subskills/iteration-publication-gate/SKILL.md` for closeout, Git, publication, diagnosis, workflow-learning, docs sync, private/public conversion, or release.
4. Verify with the narrowest command and record the save point, verification record, and rollback boundary.
5. End ordinary replies after the answer. When reusable wording is explicitly requested, deliver the wording in the requested format.

## Advisory results

A candidate report from a completed global iteration is advisory. It never promotes itself; promotion requires the experience-capture verification record. Self-deep-check failures route to `codex-error-feedback`; structural findings route to `codex-architecture-iteration`.
