# Architecture Gates

Loaded by `skills/codex-architecture-iteration/SKILL.md` when a gate outcome or authorization record is needed.

## Gate recipes

### Information and functional unit topology

```
powershell -NoProfile -File skills/codex-architecture-iteration/scripts/Invoke-UnitTopologyReview.ps1 -ProjectRoot <project> -Apply
```

Inventory coverage and review-scope coverage are separate gates. Naming-only migrations go through `config/skill-name-migrations.json` with one-release compatibility.

A current summary requires the source snapshot, validators and matching upstream evidence. Historical counts stay under `historical`. Rebuild after a changed dependency. A linked validator records a possible check. Only its actual result establishes tested behavior. A functional unit with only owner-level coverage or no independent reference stays with its owner. A targeted reference can support a candidate for owner review. It grants no permission to promote or run it. Unresolved repair and safety blocks prevent admission.

### Deep architecture audit

```
powershell -NoProfile -File skills/codex-architecture-iteration/scripts/Invoke-DeepArchitectureAudit.ps1 -ProjectRoot <project> -Apply
```

Evidence only; it does not authorize a structural change.

### Terminology normalization and admission

For a read-only inspection use `-SkipReviewRefresh -SummaryOnly` without `-Apply`. Default review refresh writes derived reports. Check `review_status` along with drift. Rebuild evidence when an approved policy term changes. An updated refinement registry triggers one more review against the original inventory. If it changes again, the baseline stays untouched. Apply only to a reviewed scope.

For a shared transition prepare an explicit review in an isolated copy. Without `-SkipReviewRefresh`, preparation regenerates the derived reports and can refine the registry. It leaves the admission baseline unchanged. Use the same relative paths, tool versions and source operation for the final check. A reviewed path may have more than one logical identity.

```powershell
$controller = 'skills/codex-architecture-iteration/scripts/Invoke-AgentTerminologyAdmissionGate.ps1'
$args1 = @{ProjectRoot=$PWD.Path; IngressClass='mixed'; SourceOperation='local-source-review'}
$prepared = & $controller @args1 -PrepareReview | ConvertFrom-Json
$prepared.review_plan | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $draft -Encoding UTF8
```

Set `$draft` and `$reviewed` to separate local paths outside the governed files. For every change, inspect the old and new source, declared authority and applicable tests. Record a nonempty evidence locator in `evidence` and set `reviewed` to the boolean `true` only for checked rows. Include added, changed, removed and metadata-only decisions. Reclassification may remove an identity while keeping the file. Keep raw private evidence and credentials out of the record. A manifest documents the review and confers no additional authority.

```powershell
$check = @{SkipReviewRefresh=$true; ReviewManifestPath=$reviewed; SummaryOnly=$true}
& $controller @args1 @check
# Apply only after verifying the reviewed scope and predecessor.
& $controller @args1 @check -Apply
& ./scripts/Test-AgentTerminologyAdmission.ps1 -RepositoryRoot $PWD.Path
```

The first check is read-only. Its drift remains pending until admission. Rebuild the review on missing rows, a new source snapshot or a changed baseline. The last check must report zero drift. Automatic full iterations pass an explicit `-EvidencePath` for changed sources and for changes to the responsible reviewer, even on otherwise unchanged files. Derived evidence counts remain visible in the receipt. Only first-time initialization uses `-Bootstrap -IngressClass bootstrap`. An unchanged run leaves the baseline and its timestamp alone.

The admission gate records actual-function evidence, the canonical term and expression, compatibility disposition, reason, and the next authority boundary. `TERMINOLOGY-ADMISSION-GATE` is mandatory before changing canonical terms; the shared source is `docs/SKILL-TERMINOLOGY.md`.

### Functional-unit reviews

`verified-owner-route` checks a skill against an active parent, a declared child or an owner-routed wrapper. This structural check cannot independently qualify a unit for promotion. A call from `scripts/validate.ps1` is a targeted reference to an invoked test. Only a separate validator can satisfy the independent check requirement. Test execution and user acceptance need their own receipts.

The topology and deep review share the same policy-to-validator mapping. A `verified-policy-validator` reference requires a named test, a parseable command reading or resolving the specified policy path, and a failure branch. The reference is included in the source snapshot. It cannot qualify the policy for promotion by itself. Check execution results separately. An implementation consumer and a mention in a comment are insufficient.

```
scripts/Invoke-FunctionalUnitDeepEvidenceReview.ps1 -IncludeAligned
scripts/Invoke-FunctionalUnitTimingLedger.ps1
scripts/Invoke-RiskMarkedFunctionalUnitResolution.ps1
scripts/Invoke-FunctionalUnitTerminalDispositionReview.ps1
scripts/Invoke-InformationFunctionalUnitTerminalDispositionReview.ps1
```

Each has a matching `Test-*.ps1` proving its output contract.

## Owner and skill self-iteration

Run `scripts/Invoke-OwnerSelfIterationReview.ps1` on every complete global iteration. Each candidate needs baseline evidence, expected benefit, equivalent validation, and a rollback boundary. Automatic naming-only renames follow `config/owner-self-iteration-policy.json` plus `config/skill-name-migrations.json` and require tri-source naming evidence, a canonical path, a migration record, one-release compatibility, synchronized references, and passing migration and global-interface validation.

## Relation evolution

`config/agent-relation-evolution-policy.json` is the typed relationship authority. Only read-only subscriptions and mode eligibility adapt automatically. After a relation change run `Sync-AgentRelationEvolution.ps1 -Apply`, refresh the structural baseline and Agent filesystem projections, then prove with `Test-AgentRelationEvolution.ps1` and the registry runtime test.

## Authorization record

Top-level owner add, merge, split, deprecate, delete, and material contract revision need explicit per-iteration user authorization. Record authority, candidates, comparison, chosen action, rollback, and verification in the retrospective and `module-registry.json`. Absent authorization retains the owner. Naming-only migration is the sole exception and must preserve the contract and safety boundary.

## Release record

Semantic versioning is patch/minor/major. Validate skills, review the diff, and scan for secrets before publishing a release.

## Review scope and verification

For a deep review, prove both terminal-row coverage and Review Scope Coverage. For each governed mechanism, require trigger, phase, state, isolation, top-down/bottom-up, consumer and authority coverage with producer, consumer and validator evidence. A negative fixture omitting one scope must fail. Use the error-feedback ledger coverage check before closing a self-deep-check or retrospective.

For Global Experience Agent additions or material capability changes, the admission gate also applies when a new term is unnecessary. Record the verified compatibility disposition from the actual function. Refine canonical mappings from evidence, retain aliases and version changed mappings. A terminology pass leaves identifier, authority, owner, structure, installation, credential, destructive, Git, publication, release and production gates independent.

For a material architecture change, prove runtime, registry, consumers and topology agree, then run the applicable gate tests and repository validation from the project workflow. For wording changes, verify the affected metadata and references and, where applicable, the installed interface.
