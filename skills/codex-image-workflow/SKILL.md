---
name: codex-image-workflow
description: "Visual plan: generate, convert, host, embed, validate, and retire diagrams, screenshots, and figure assets. Use when a document needs visuals, image assets must be optimized, or a figure needs render verification."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-image-workflow"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-image-workflow/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Image Workflow

Use this owner for visual review, reuse, conversion, rendering, generation,
editing, hosting, and retirement. Keep the authoritative source and its
provenance. Deliver verified assets to the document or task owner.

## Steps

1. Identify the task mode below. On read-only review or reuse, check the item's source, ownership, purpose, and actual appearance at delivery size. Use the format gate for embedding or a changed delivery target. Open only the rules for the selected mode.
2. Select the final format through [visual-format-selection](subskills/visual-format-selection/SKILL.md). Record purpose, class, rationale, format, dimensions, source, and derivatives before generation, conversion, or rendering. Run `New-UnderstandingVisualPlan.ps1` before creating a project-bound visual.
3. For deterministic conversion or rendering, use the approved local renderer, keep the original, record the derivative and provenance, check dimensions and format, and inspect the actual render at delivery size.

4. For every image generation or image-edit request, delegate a bounded task to the registered [visual-design-agent](subskills/visual-design-agent/SKILL.md) through the normal `DelegateSubagent`/`JoinSubagent` boundary. The parent may classify intent, sanitize the source boundary, and pass acceptance criteria, but the parent must not call an image backend or `New-ChatGPTImageRequest.ps1` directly.
5. Use the built-in `image_gen` tool as the default backend for a requested generative image or image edit. Do not replace a callable built-in route with a local drawing script, third-party API, or credentialed CLI unless the built-in capability is unavailable, lacks a required function, or the user explicitly requests another backend. This backend choice never weakens provenance, privacy, licensing, or owner gates.
6. After every generated or edited image returns, visually inspect the actual result against the visual brief before accepting or embedding it: requested content, terminology, legibility, crop, layout, artifacts, and prohibited elements. Reject, edit, or regenerate a failed result.
7. Run the visual QA completion gate `scripts/Complete-ImageGenerationRequest.ps1` to verify the output file, dimensions, format, hash, the visual QA checklist, and completion artifacts. The request must retain `completion.json`, `visual-qa.json`, and `provenance.md`; successful tool completion alone is never image acceptance evidence.

## Mode references

- **Generated or edited raster.** Read [registered visual handoff](references/registered-visual-handoff.md) for DelegateSubagent, CompleteSubagent, JoinSubagent, and parent verification of `completion.json`, `visual-qa.json`, and `provenance.md`. Open [ChatGPT Plus](references/chatgpt-plus-image-generation.md) for login-backed generation and [prompt templates](references/prompt-template-iteration.md) for reuse or follow-up edits.
- **Scientific visuals.** Use [figure optimization](subskills/figure-optimization/SKILL.md) for data-faithful plots, typography, dimensions, and exports. Use [scientific illustrator](subskills/scientific-illustrator/SKILL.md) for editable scientific schematics or reconstructions.
- **Editable diagrams.** Read [Draw.io integration](references/drawio-skill-integration.md) and [Draw.io](subskills/drawio-skill/SKILL.md) for editable architecture, workflow, UML, ERD, network, C4, BPMN, SysML, or swimlane diagrams.
- **Problem explanations.** Use [solution visualization](subskills/solution-visualization/SKILL.md) when a visual reduces reasoning effort.
- **Hosting, link replacement, quarantine, or deletion.** Read the [hosting transaction](references/image-workflow.md#bilibili-hosting). Preview with `scripts/run_bilibili_migration.ps1 -Root <vault>`. Stop on any failure and preserve originals. Authentication failure requires user-assisted refresh through the secure DPAPI prompt.

Use Mermaid for small reviewable structures. Prefer a sanitized generated visual
when it clarifies three or more non-linear relationships. Recheck topology before
editing. If optional concept generation fails, retain the source plan and use an
approved deterministic renderer when it can express the verified topology.
Enter [imported compatibility modes](subskills/imported-codex-home/) through
this owner's format, provenance, and authority gates.

## Source and authority

When an approved image must appear in an Office document, verify its [embedded bytes and target slide](../../docs/DOCUMENT-EVIDENCE.md) with the Office owner. Inspect the rendered page for size, cropping and readability.

Verify source ownership, privacy, licence, and user scope before external
generation, upload, paid calls, or destructive operations. Keep private or
unlicensed source material, local paths, account identifiers, sessions, and
credentials local. Never extract cookies or browser storage. Keep original
assets and rejection evidence on failure.

## Verification

Use route-specific format checks, provenance, and actual visual QA for delivery.
For generated or edited raster, run `scripts/Complete-ImageGenerationRequest.ps1`
and require all three completion artifacts before acceptance or embedding.
For contract changes, run
`skills/codex-image-workflow/scripts/Test-ImageGenerationRouteContract.ps1 -RepositoryRoot <repo>`
and `skills/codex-image-workflow/scripts/Test-ImageGenerationAcceptance.ps1`.

For publication figures, scientific illustration or an explicit drawing tool, choose one matching mode. Keep original data and labels intact. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).
