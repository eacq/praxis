---
name: codex-knowledge-system-private-public-conversion
description: Owner-internal subskill for converting private knowledge or experience into sanitized public candidates.
---

# Private To Public Conversion

Use this subskill only through the parent `codex-knowledge-system` owner.

## Trigger

Run when a private skill, knowledge note, or experience lesson may be shared
outside the local environment.

## Contract

Preview with the owner's `scripts/Convert-PrivateKnowledgeToPublic.ps1`.
Keep private inputs and review records local. Stop on private markers and
review a sanitized copy. Apply only with two independent verified cases and a
trusted `-EvidenceReviewPath` [review record](../../../../docs/PRIVATE-TO-PUBLIC-CONVERSION.md).
Check provenance yourself. Hashes bind reviewed files and cannot establish independence.

## Handoffs

After conversion, validate links and builds, then route the candidate through
`codex-experience-capture`, documentation synchronization, and the private
auto-Git gate when applicable. A sanitized candidate is not a public release.

## Verification

Run `skills/codex-knowledge-system/scripts/build_knowledge.py`,
`skills/codex-knowledge-system/scripts/build_mindmaps.py`, and the relevant
publication/privacy checks before any release decision.
