---
id: concept-experience-error-feedback
type: concept
status: active
source: codex-error-feedback
verified: true
learning_audience: codex
codex_learning: Unexpected experience-system behavior should become a structured error report before it becomes verified experience, knowledge, or a skill change.
owner: codex-error-feedback
---

# Experience System Error Feedback

Error feedback sits between failed execution and experience promotion. It links
[[Verified Experience Promotion]], [[Experience and Knowledge Architecture]],
and [[Knowledge System Module]].

## Rule

When a user reports an error or a Codex module, skill, script, prompt workflow,
validation run, or lifecycle step produces an unexpected result, create a
structured report first. Preserve the redacted user wording and extract its
individual error statements separately from any suspected cause. The report
names the module, component, code location, symptom, expected and actual result,
observable features, suspected causes, possible outcomes, solution options, and
verification path.

## Repair loop

Create the report before changing the owner. Attempt only the smallest safe
repair, then append the attempted change, observed result, and verification to
the same report. A repair that was not verified remains a candidate; it is not a
successful experience lesson.

## Automatic recurrence detection

Before creating a new report, error feedback classifies the incident family
and runtime boundary and computes an **Error Feedback Recurrence Fingerprint**.
A high-confidence match reopens the prior report, increments `repeat_count`,
and records the earlier repair as failed evidence. This replaces the fragile
assumption that a caller will supply exactly the same module, component, and
symptom text on every occurrence.

Encoding is a canonical systemic family across four distinct boundaries:
durable data bytes, PowerShell source decoding, console rendering, and
cross-process input. `Test-RepositoryTextEncoding.ps1 -RecordErrorFeedback`
records a byte-gate failure automatically; changed PowerShell paths are checked
before syntax parsing so mojibake or parser errors cannot conceal the encoding
cause. Similar-family workflow counts determine whether prevention should be
promoted from monitoring to a workflow change. The placeholder fingerprint
No `unclassified::*` fingerprint is aggregated across reports; each remains a
monitoring state until concrete family/boundary evidence exists. Automatic
reopening also preserves the caller's causality strength, so local-only
fixtures cannot create global inbox blockers.

## Review scope completeness

Error-feedback review must prove more than the correctness of known reports or
scripts. The `Review Scope Coverage` contract enumerates user/autonomous
ingress, online/post-hoc phases, project/global state, production/fixture
isolation, top-down/bottom-up review, and detection/repair/blocker authority.
Each required scope is accepted only with producer, consumer, and validator
evidence. Negative fixtures remove one scope, one evidence requirement, or one
review direction and require the review to fail. This prevents a complete row
ledger from hiding an incomplete mechanism boundary.

## Promotion boundary

- A single error report is evidence, not a verified rule.
- A repeated or fixed-and-verified report can become project experience.
- A reusable failure pattern can become a knowledge note.
- A module contract changes only after the owning module and validation path are
  clear.

## Storage

Reports live under `.codex/errors/`. They should be concise, redacted, and
machine-readable enough for future agents to query without reading raw sessions.
Write Markdown and JSON as UTF-8 without BOM so a strict parser can consume
the artifacts without environment-specific decoding workarounds.

## Cross-project feedback

When another project or workflow calls a global experience-system skill,
script, workflow, or lifecycle gate and the failure is plausibly caused in part
by that global capability, keep the full report in the source project and
mirror only a redacted routing summary to
`$ARCHITECTURE_ROOT/.codex/project/incoming-error-feedback.jsonl`.

The summary records the source project label and path hash, source workflow,
global functions involved, owning module, severity, status, causality strength,
symptom, actual result, and reusable lesson. A global iteration reads this inbox
before declaring the experience system clean. Unresolved high or critical items
with suspected or stronger global causality block the iteration until the owner
is repaired or the report is closed as fixed or verified.
