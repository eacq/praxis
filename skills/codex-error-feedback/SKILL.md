---
name: codex-error-feedback
description: "Error feedback: turn failures, wrong results, and repeats into redacted repair reports and verified lessons. Use when a failure recurs, a result is wrong, or a fix needs a recurrence fingerprint."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-error-feedback"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-error-feedback/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Error Feedback

Use this owner when a reported or unexpected failure needs a durable record, an attempt or recurrence must be recorded, or the current project requires error feedback. A bounded ordinary read-only diagnosis can use the global light entry. Respect the user's write scope and use existing verification for expected negative fixtures.

## Local report and recurrence

1. Preserve each user's redacted error claim, expected and actual result, owning module/component, relevant command and source, and verification path. Treat symptoms as evidence and distinguish them from causal hypotheses. Use `-UserReportFile` for multilingual text crossing an uncertain shell encoding boundary. Keep secrets and raw private sessions out of all records and tool output.
2. <!-- action:register --> Before repair, use `scripts/New-ErrorFeedbackReport.ps1 -ProjectRoot <project> -Module <owner> -UserReport <symptom> -ExpectedResult <expected> -ActualResult <actual>`. It writes UTF-8 without BOM Markdown and JSON under `.codex/errors/`, assigns the Error ID and classifications, and detects recurrence. Route unexpected task execution failures through `scripts/Register-TaskFailure.ps1` or wrap a bounded action in `scripts/Invoke-WithErrorFeedback.ps1`. Use `-ExpectedFailure` for deliberate negative fixtures.
3. For a local recurrence, run the existing registration or reproduction script and inspect its exit code and report receipt. Select the redacted symptom, original/current Error ID, report count, previous verified result and verification, reopened status, attempt outcomes and local causality. Check that the earlier repair is failed evidence on the same report. Auto-reopen is limited to high-confidence `same-incident` via normalized symptom with owner/component identity or strong same-component causal signature. Other similarities stay advisory. Use `scripts/Reopen-RepeatedErrorFeedback.ps1` directly for a known exact report or recurrence diagnosis. Keep `none`/local-only causality on recurrence.
4. <!-- action:repair --> Reproduce where practical, compare a relevant working reference, and test one root-cause hypothesis at a time. For multiple components, locate the failing boundary first. After two failed hypotheses gather evidence again. After a third independent failed repair stop for architecture review. Preserve failed and inconclusive attempts in the same report. Record authorization or evidence blockers before further repair. If a global iteration fails, verify exact rollback before any further mutation.
5. <!-- action:verify --> Close a verified repair with `scripts/Complete-ErrorFeedbackRepair.ps1 -Apply`, which updates the report, runs workflow error review and returns the global-inbox blocking count. When diagnosing a specific stage, use the lower-level update and `scripts/Invoke-WorkflowErrorReview.ps1` for every verified report. Change the workflow only if the observed relation and threshold support it, then rerun the original check and validation. Promote only verified, reusable evidence via `codex-experience-capture` or `codex-knowledge-system`. Share similar-error evidence through the Agent Relation Snapshot using only Error ID, status, severity, classification, incident/root-cause families, remediation strategy, relation basis and score. Consumers must verify their own preconditions. This owner performs canonical classification, merge, reopen and inbox writes.

For a known task, pass `-WorkItemId` and `-AttemptId` together. Use `scripts/Get-ErrorFeedbackEvidence.ps1 -ProjectRoot @($first, $second) -SummaryOnly` to count copies and conflicting versions. Inspect the grouped report before counting a recurrence. Copies and matching wording alone cannot establish a new event.

Run [feedback_history.py](scripts/feedback_history.py) with `--root` to triage automatically. Use [the handling guide](../../docs/HISTORY-AND-REUSE.md) for user changes and safe rechecks. Compare the last attempt, current source and scope. When addressing accumulated local session failures, run [session_evidence.py](scripts/session_evidence.py) with `--root` to check explicit links against the active event chain. Verify the original criterion for each match and count shared events once. Retry only a safe current check. Resolve provable repairs through the original writer. Preserve the trigger and missing evidence for other cases. A late update, similar report or automatic tool failure alone proves no repair. Keep user choices separate from verification and authority.

## References by evidence need

For a reproducible defect, the [systematic debugging guide](subskills/imported-codex-home/systematic-debugging/SKILL.md) can help isolate the cause. Keep the original report, test the repair and use this owner's closeout.

- Use script receipts and the fields needed for the current local finding. Read [report schema](references/report-schema.md) when using custom fields, resolving an uncertain field or taxonomy meaning, or changing schema, taxonomy, promotion or redaction rules. Routine local registration with standard fields needs the script and receipt.
- Read [global inbox](subskills/global-inbox/SKILL.md) when evidence points to a global experience-system cause across projects or a mirror operation is required. Record source workflow, implicated global function and causality strength. Recurrence alone retains its existing causality.
- Use [continuous diagnosis](subskills/continuous-diagnosis-feedback/SKILL.md) for governed file-organization or global-iteration investigation.

## Harness recovery

For `Transport closed` before completion or a silent host stall use the registered [Harness recovery](../codex-self-evolution/references/executable-agent-harness.md#transport-and-host-recovery) and current test receipts. Read a runtime script or configuration only for a specific unresolved assertion, failed receipt, missing field, or implementation diagnosis. Return the relevant excerpt. On `restart-required`, stop automatic retry and preserve pending writes and the durable `blocked-restart-required` state. On `host-stall-suspected`, persist the marker and prompt for host restart. After restart, use Harness Resume for the original session and state root before Continue. Leave host termination to the user.

## Verification and authority

Use the same report, its verification and the current closeout receipt. Mechanism changes require the relevant `Test-ErrorFeedbackUtf8Input.ps1`, `Test-ErrorFeedbackRecurrence.ps1`, `Test-GlobalErrorFeedbackInbox.ps1`, `Test-ErrorFeedbackCloseout.ps1` and `Test-ErrorFeedbackLedgerCoverage.ps1` checks. Use the ledger for retrospective completeness and classification backfill for historical records. A missing or empty ledger provides no coverage evidence. Keep the source locator for unreadable reports. Mechanism-wide acceptance also requires self-deep-check evidence for ingress, lifecycle, state, isolation, direction and authority. Authority for installation, credentials, external writes and destructive operations is separate.
