# Verify a deliverable against the requested outcome

Use a receipt when delivery, recovery or an explicit comparison needs a durable check. Ordinary answers need no receipt. A completed workflow can still have failed, partial or unverified acceptance.

## Read a receipt

Run from the repository root. Point `--root` at the approved evidence directory. It defaults to the directory containing the receipt. This command reads files locally and emits a projection without paths.

```powershell
python -I -B -X utf8 skills/codex-task-execution/scripts/task_outcomes.py .\receipts.json --root .\evidence
```

This minimal example records an offline check alongside an outstanding readback. Save the exact ASCII bytes `offline-ok` with no line break as `evidence/offline.txt` to reproduce the partial result. The example is synthetic.

```json
{
  "schema_version": 1,
  "work_items": [{
    "project_id": "sample", "work_item_id": "batch-7", "requirement_version": 1,
    "criteria": [
      {"id": "offline", "environment": "test"},
      {"id": "readback", "environment": "runtime"}
    ],
    "attempts": [{
      "attempt_id": "try-1", "sequence": 1, "deliverable_version": "build-4", "tool_version": "reader-2",
      "checks": [{
        "criterion_id": "offline", "environment": "test", "status": "passed",
        "evidence": {"id": "local-result", "path": "offline.txt", "sha256": "7a4308e49b09d9790fc877d1466c3ca1dfa0f838d028b43680f9f5d5eb7081d8"}
      }]
    }]
  }]
}
```

The responsible verifier determines what the artifact demonstrates. The reader checks scope and byte identity. An exit code or file digest alone cannot establish a domain result. Keep only opaque IDs, relative paths inside the approved root and lowercase SHA-256 digests. Never include private prompts or credentials.

## Interpret the result

- Match `project_id`, `work_item_id` and a positive `requirement_version` across sessions. Raise the version for changed criteria or environments. Older revisions remain visible. Duplicate copies of a single attempt count once. Conflicting copies or ambiguous sequence numbers stop the projection.
- A criterion is required by default. Set `required` to `false` for an optional check. The latest attempt for each revision supplies the result. Carry an earlier check forward only after the owner verifies it still applies and explicitly references its proof in the new attempt.
- Any verified failure of a required criterion yields `failed`. All required checks must pass for `passed`. Incomplete coverage with some verified progress yields `partial`. Missing, changed, inaccessible or wrong-environment evidence remains `unverified`. An offline-only request can pass on offline evidence.
- For an existing workspace projection, supply `-TaskEvidencePath` and `-TaskEvidenceProject` together to `agent/40-runtime/Get-AgentCollaborationWorkspace.ps1`. Optionally set `-TaskEvidenceRoot`. Each required ID must be the exact criterion label or the lowercase SHA-256 of its UTF-8 bytes. Explicit project, requirement, build and scope fields in the work item must agree with the projection. With legacy records, check the missing bindings at the source before relying on a receipt.

## Trace a repair or lesson

Use `-WorkItemId` and `-AttemptId` on the error report when known. For cross-project evidence, run `skills/codex-error-feedback/scripts/Get-ErrorFeedbackEvidence.ps1 -ProjectRoot @($first, $second) -SummaryOnly`. Compare distinct attempts before counting a recurrence. Preserve conflicting statuses and independent versions.

For a local lesson, add `lessons` to the same input. Each rule carries `project_id`, `lesson_id`, `step_id`, `criterion_id`, `requirement_version`, `tool_version`, `scope_sha256` from the projected task, its rule-file `evidence`, and `observations`. Optional `expires_on` is the first invalid UTC date in YYYY-MM-DD. Each observation identifies the project, work item, requirement version and attempt, with booleans `triggered` and `adopted`, the observed `step_id`, the `rule_sha256` used, and distinct action `evidence`. The action record may also prove a result when it actually records both.

```powershell
python -I -B -X utf8 skills/codex-experience-capture/scripts/evaluate_lesson.py .\receipts.json --root .\evidence
```

Check the per-attempt outcome. `applied-passed` establishes the recorded criterion in that scope. It cannot establish causation or authorize promotion. A failed adoption requires review. Changed rule bytes or expiration invalidate use. For matched comparisons see [task costs](../../codex-self-evolution/subskills/resource-economy/references/task-costs.md).

Regression checks live in `test_task_outcomes.py`, `test_evaluate_lesson.py` and `scripts/Test-AgentCollaborationWorkspace.ps1`. They use local fixtures.
