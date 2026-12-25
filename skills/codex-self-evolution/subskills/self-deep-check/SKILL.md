---
name: self-deep-check
description: Run a bidirectional self-review of information units, functional units, and Agent structure under codex-self-evolution.
---

# Self Deep Check

This is an owner-internal review capability of `codex-self-evolution`, not a
new top-level owner. It is the review owner for a request to inspect whether
the current experience-Agent architecture, information units, functional
units, child Agents, and concepts still fit together.

## Boundary

Use this capability to discover, classify, and route problems. Use
`codex-error-feedback` as the peer repair channel when a finding is an actual
error, a user-reported wrong result, or a failed validation. Use
`codex-architecture-iteration` for evidence-backed owner, contract, topology,
or structural changes. Do not merge those responsibilities into this review
owner and do not add a top-level owner for the review itself.

## Two-direction review

Run both passes on every deep review, including when a snapshot reports no
change:

1. Top down: root Global Experience Agent -> active owners -> concept and
   child Agents -> information and functional units. Check current contracts,
   ownership, parent/child relations, information metadata, timing coverage,
   and whether each lower-level unit has a valid current-architecture role.
2. Bottom up: actual functional behavior/effect -> tests and validators ->
   linked information units -> owner boundary -> concept/child topology ->
   root Agent. Check executable or observable evidence, outputs, entrypoints,
   verification, semantic information links, and whether local findings alter
   a higher-level contract.

A filesystem path is an inventory coordinate only. It never proves that a
functional unit performs the claimed function. A missing direct information
link is a review target; it is not automatically a defect when the unit is
indirectly governed by a valid owner contract. Conversely, a changed hash is
not automatically a regression.

## Review scope coverage

Row completeness and review-scope completeness are independent. Before using
unit counts to claim a complete review, run
`scripts/Invoke-SelfDeepCheckScopeCoverage.ps1`. For each governed mechanism it
must cover trigger source, execution phase, state boundary, isolation boundary,
top-down and bottom-up directions, and authority boundary. Every required scope
needs producer, consumer, and validator evidence. A complete terminal ledger
cannot compensate for an omitted scope.

The current `codex-error-feedback` contract includes user and autonomous
ingress, ordinary task-failure capture, online recurrence handling, repair
closeout, post-hoc workflow review, project/global routing,
production/fixture isolation, complete classification-ledger coverage, source
analysis, independent causal/symptom/remediation/context relations, explicit
failed-attempt history, and self-review consumption. Run
`Test-SelfDeepCheckScopeCoverage.ps1`; its omitted-scope, missing-evidence, and
missing-direction fixtures must fail before the canonical contract may pass.
Use `-SummaryOnly` when a parent controller needs only disposition counts; this
preserves validation while reducing repeated file reads, serialization, memory,
and model-context transfer. Provider token use is recorded from available
provider or rollout usage telemetry; unknown values name the missing source
instead of being reported as zero.

## Evidence and decisions

For each unit record the evidence kinds, current fit, related units, repair
direction, and optimization suggestion. Prefer evidence in this order:

- executable or observable behavior;
- current contract and boundary language;
- tests, validators, or save-point evidence;
- semantic links to information units and consumers;
- registry, owner, concept, and child topology;
- path placement and naming as supporting inventory facts only.

Keep correct optimizations. Quarantine unresolved or below-threshold rows so
they cannot become validated learning. Revert a change only when current
behavior, boundary evidence, or validation disproves it. A hard structural
error blocks learning; a review target produces a detailed adjustment proposal
without pretending the architecture is already repaired.

## Required outputs

The review produces:

- a redacted, detailed error report for confirmed failures;
- a bidirectional review record with top-down and bottom-up counts;
- row-level repair direction: local-to-owner, local-to-owner-then-global, or
  global-to-local validation complete;
- quarantine and retention decisions;
- a narrow repair plan routed to the owning skill or to
  `codex-error-feedback`;
- verification evidence and the next authority boundary.

Use `skills/codex-architecture-iteration/scripts/Invoke-UnitTopologyReview.ps1`
for the inventory and review-scope coverage. A targeted
`skills/codex-architecture-iteration/scripts/Invoke-FunctionalUnitDeepEvidenceReview.ps1`
can investigate quarantined rows. For full admission use
`skills/codex-architecture-iteration/scripts/Invoke-AgentTerminologyAdmissionGate.ps1`
on a reviewed scope. It includes aligned rows, rebuilds the timing ledger,
risk decisions and both terminal reports before calling
`skills/codex-architecture-iteration/scripts/Invoke-AgentTerminologyNormalizationReview.ps1`.
It refreshes derived files by default. For read-only inspection use
`-SkipReviewRefresh -SummaryOnly` without `-Apply`.
A missing or empty ledger leaves retrospective coverage unavailable.
At minimum, rerun the owning functional validators,
knowledge builders, Agent topology/harness/filesystem checks, timing checks,
`skills/codex-error-feedback/scripts/Test-ErrorFeedbackLedgerCoverage.ps1`,
and the durable Global Experience Agent save-point operations before reporting
completion.

## Closeout

Do not report “all aligned” when unresolved rows remain quarantined. Close only
after the current report, error feedback or adjustment route, verification
results, lifecycle state, and Agent save point agree. Preserve historical
findings, but mark a later evidence-based correction as superseding an earlier
path-only conclusion.
