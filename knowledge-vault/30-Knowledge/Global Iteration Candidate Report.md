---
id: workflow-global-iteration-candidate-report
type: workflow
status: active
updated: 2026-12-25
source:
  - local-global-experience-system-refinement-2026-07-18
  - config/candidate-processing-policy.json
  - skills/codex-experience-capture/scripts/Get-WorkflowCandidateEvidence.ps1
verified: true
learning_audience: codex
codex_learning: Use one evidence assessment across candidate views. Apply current local authorization once, preserve originals and require separate authority for formal promotion.
owner: codex-experience-capture
---

# Global Iteration Candidate Report

After a completed global experience iteration, `codex-experience-capture`
generates `.codex/project/candidate-reports/latest.md` and `latest.json`.
They summarize current candidate material from project experience, the global
experience ledger, linked knowledge, workflow-learning, and candidate error
feedback.

A report classifies candidates without authorizing changes. Keep the original
claim, the assessed status, the missing evidence and the action separate.
Two different paths or mirrored summaries do not establish independent
evidence. Recheck changed bytes and scope at the point of use.

| Situation | Decision |
| --- | --- |
| Read or preview | Show the current assessment and its gaps. No mutation |
| Authorized ordinary handling | `guarded` preserves original wording and verification status |
| Explicit optimization of this task | `structural-optimization` covers one local pass. Archive originals, send evidence to the responsible owner, verify and refresh |
| Formal promotion | Require an explicit request and exact current verification records. A local repair alone cannot promote a rule |

Use the [processing policy](../../config/candidate-processing-policy.json)
and [operating procedure](../../skills/codex-experience-capture/references/candidate-processing.md).
User corrections invalidate the affected decision. Independent external,
credential, installation, destructive, publication, Git and owner gates remain.

`latest.md` is a Chinese-primary decision report: its headings, reading guide,
categories, decision suggestions, and authorization boundaries are written for
the user. It then appends an English model-reading section. `latest.json`
contains the same canonical fields plus `user_view` and `model_view`; English
field names remain stable for automated experience-system consumption. Candidate
wording is preserved from its evidence source rather than automatically
translated, so the report remains auditable and does not silently change a
candidate's meaning.

## Links

- [[Global Experience System]]
- [[Experience System Error Feedback]]
- [[Learning Governance]]
