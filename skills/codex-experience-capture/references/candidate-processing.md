# Candidate Processing

## Read or generate

- For a previous result read `.codex/project/candidate-reports/latest.md` or the relevant fields in `latest.json`. Show its date. If missing, report that gap. A stale report grants no authority.
- For a current preview run `scripts/New-GlobalIterationCandidateReport.ps1 -ProjectRoot <root> -Summary` from this skill. No write. Omit `-Summary` for the complete source-preserved JSON.
- After a completed global iteration, use `-Apply -Summary` for the written report and counts. Verify the Chinese primary view, English appendix, JSON and expected sources. Render requested content directly in chat. Keep workflow assessment and gaps visible.
- The optional editor helper `scripts/Open-LatestGlobalIterationCandidateReport.ps1 -ProjectRoot <root> -NoRefresh` requires VS Code. Add `-Open` only on request. Omitting `-NoRefresh` regenerates files. The legacy `codex-report://latest` field alone does not establish a working handler.

## Permission inheritance

- A one-shot optimization, deep, or full authorization covers one current-candidate processing pass.
- An explicit optimization request uses `structural-optimization` for that pass. Archive each original before applying the decision. Preserve its wording, scope, unverified status, supporting evidence and invalidation conditions.
- Read [the candidate policy](../../../config/candidate-processing-policy.json) for the current scope and remaining gates, including material top-level owner changes.
- Ordinary local candidate authority uses `guarded`. Retain or process without formal promotion. A later user override replaces the affected decision, never the original evidence.
- Inheritance never becomes periodic or unprompted and never extends to external action, credential use, installation or update, publication or upload, destructive mutation, or Git commit, push, tag, or release.

## Authorized candidate processing

```
powershell -NoProfile -File skills/codex-experience-capture/scripts/Process-AuthorizedCandidateRecords.ps1 -Apply
```

- Consumes only active local authorization.
- Archive originals before changes. Only process current report sources. Verify the disposition, then recheck the report.
- The legacy `promoted-guarded` label means unverified guidance.
- Structural optimization records carry the assessed workflow status, source locators and evidence gaps under `.codex/project/structural-optimization-records/`.

## Formal promotion

Formal promotion requires all of:

1. One exact `verification_records` entry per candidate.
2. The record matches the exact report source and the full source-preserved summary, including capitalization. A display title can be truncated.
3. `status: verified`.
4. A proving check named.
5. Existing project-relative evidence files.

Workflow records can reference an existing project-relative evidence review through the writer's EvidenceReviewPath and EvidenceScope parameters. Match the workflow hash and scope, then check each reviewed source's identity, current hash and the locators that support the claim and applicability. Pages and copies of one source count once. Open the missing or stale locator when the review is incomplete. Formal processing requires two independently verified sources and authorization that names the matching evidence files. A file-only historical record stays pending until reviewed.

Archival is not handling. Never call a candidate handled merely because it was archived, and never bypass a gate with guarded guidance. Guarded guidance keeps its original wording, source, scope, invalidation, and unverified status.

## Suggested next response

When a candidate is retained, report the candidate id, the missing evidence, and the narrowest check that would make promotion possible.
