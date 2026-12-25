---
name: codex-exact-word-layout
description: "Layout fidelity: repair exact-format Word content, pagination, sections, headers, captions, references, and pages. Use when a DOCX must match a layout, pagination breaks, or rendered output needs verification."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-exact-word-layout"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-exact-word-layout/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex Exact Word Layout

## Route here when

- A retained DOCX or template must keep exact layout and a broad save cycle could change package parts, headers, sections, or pagination.
- A DOCX must match a specified layout or format: pagination, sections, headers, captions, references, or journal requirements.
- Rendered output must be verified after a fragile edit, or a previous render showed clipped headers, detached captions, or page-flow breakage.
- A PDF, scan, screenshot-derived document, or fixed-layout export is the authoritative visual source and exact fidelity is the acceptance boundary.

Use this skill with the document-editing skill available in the current environment. It owns the cross-project workflow for fragile Word layout edits where the visible PDF/page render is the acceptance authority. Route ordinary document creation, review, comments, and conventional style edits to `documents`. Read [references/locked-template-package-diagnostics.md](references/locked-template-package-diagnostics.md) whenever headers, sections, page flow, references, captions, or package fidelity matter.

## Inputs and outputs

Inputs: the user-authoritative DOCX or template, the target layout or format specification, a rendering path (Word open/export, Word COM PDF export, or an existing authoritative PDF/raster source), and any project QA gate. Outputs: a named output version with an immutable source, package snapshot hashes, a minimal patch, a rerendered PDF/PNG, QA evidence, and for repeatable projects an archived `VERSION_MANIFEST.json`.

## Steps

1. For journal or thesis formatting, identify the current manuscript and the target submission template separately. Use the [template comparison procedure](references/exact-word-layout-rules.md#comparing-a-manuscript-with-a-submission-template) for requirements, sample styles and rendered checks. Prefer a project `current-main` index or an explicit user-designated final file over timestamps. Completion: the authoritative source is named and recorded.
2. Create a named output version and keep the source immutable. Completion: source hashes are unchanged after the edit.
3. Snapshot the source package before editing: document hash, critical-part hashes, media hashes, and the intended edit surface. Treat the snapshot as a regression boundary, not as a substitute for rendering. Completion: the snapshot is stored with the output version.
4. Preserve template-critical package parts. Avoid broad whole-document save cycles through high-level libraries when prior evidence shows they rewrite headers, sections, relationships, or style inheritance. Completion: critical-part hashes are unchanged or the drift is explained in the audit.
5. Patch the smallest viable surface: paragraph text fragments for prose compaction, drawing extents for figure sizing, local section breaks for full-width islands, and specific `pageBreakBefore` or manual break controls for page-flow repair. Completion: only the intended surface changed.
6. Do not change data, equations, citations, references, figure evidence, or table values unless the user explicitly asks for content changes. Completion: the content diff is empty or its authorization is recorded.

## PDF and raster fidelity branch

Use this branch only when an existing PDF, scan, screenshot-derived document, or fixed-layout export is the authoritative visual source and exact fidelity is the acceptance boundary. Ordinary PDF extraction remains with the PDF/document tooling owner.

1. Before editing, record the authoritative source hash and inspect page count, page boxes, embedded image dimensions, effective DPI, font inventory, and whether each page is vector/text, raster, or hybrid. Prefer structured tools such as `pdfinfo`, `pdfimages -list`, and `pdffonts` when available.
2. Never reconstruct a production PDF from a preview, browser screenshot, or low-resolution derivative when the original source is available. If the only source is raster, edit at its native pixel dimensions and preserve or improve its encoding; do not silently downsample.
3. Match typography from source evidence. Use embedded font information when reliable; otherwise compare same-scale glyph boxes, baselines, stroke weight, color, and visual center. Do not choose a font by appearance alone and then compensate with arbitrary image scaling.
4. Keep coordinate-sensitive edits narrow and deterministic. In browser or contenteditable surfaces, prefer stable text/HTML readback and exact-range edits over repeated mouse selection when selection drift can move or restyle unrelated content.
5. Run dependent visual stages serially: generate or save, rerender, crop, magnify, then inspect. Do not run a crop or screenshot from an output whose render has not completed.
6. Treat file size only as a diagnostic clue. It is not proof of quality; dimensions, DPI, encoding, page geometry, font/glyph evidence, and visual comparison are the acceptance evidence.

## Layout decision rules

- If a table or figure should move but is otherwise correct, inspect caption paragraph properties and nearby section/page controls before changing object geometry.
- If a figure or table must be full-width, create a local one-column island and immediately return to the original column regime; verify both the object page and the following page.
- For a small spill, check nearby paragraph controls and object placement. Compact prose only within an authorized editing task.
- If a previous orphan-control or caption-control break becomes harmful after a layout move, remove only that stale control after rendering proves the semantic unit still stays intact.
- Apply the column regime specified for this submission. Prepare alternatives when the source leaves a material layout choice open.
- If page-top body lines form an unexplained staircase that survives paragraph-format repairs, inspect every affected header for empty `w:framePr` paragraphs and text-wrapping behavior before altering body indentation. This is a diagnostic branch, not a license to delete or globally reposition header objects; preserve visible header structure and keep template-specific coordinates in the project record.

## Verification Gate

Machine checks are necessary but not sufficient.

Run the project’s strongest available combined QA gate. It should include, when applicable:

- Word open/export or Word COM PDF export;
- rendered PDF/PNG pages;
- template/header audit;
- citation/reference audit;
- equation/OMML audit;
- table-span and caption-object audit;
- deep format audit;
- short-line/orphan audit.

Then inspect the rendered pages:

- first page header;
- edited page;
- preceding and following pages;
- reference-start page;
- final page;
- contact sheet.

For the PDF/raster branch, also compare the authoritative source and final rerender at the same scale and location. Verify page count and page dimensions, embedded/native image dimensions, effective DPI, local glyph boxes and baselines, and edited-region crops at high magnification. Preserve a serial `source -> saved output -> final rerender` evidence chain.

Reject output with clipped headers, detached captions, unexpected table splits, accidental one-column/two-column regime changes, non-terminal large blank areas, or one/two-character orphans.

## Version and experience capture

For repeatable projects, store each verified output with:

```text
<archive>/<date>_<version>/
  01_DOCX/
  02_PDF/
  03_AUDIT/
  04_RENDER/ or merged QA render folder
  VERSION_MANIFEST.json
```

Record hashes, QA summary paths, patch reports, rendered page count, visual pages inspected, and the next source-of-truth pointer. Promote only generic lessons globally; keep journal-specific templates, table numbers, figure numbers, page numbers, author data, and manuscript-specific claims in the project.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- [references/exact-word-layout-rules.md](references/exact-word-layout-rules.md) — the layout decision tree.
- [references/locked-template-package-diagnostics.md](references/locked-template-package-diagnostics.md) — package snapshots, round-trip risk, diagnostic order, and two-tier QA.
- `documents` — route ordinary document creation, review, comments, and conventional style edits there.
- [subskills/imported-codex-home/](subskills/imported-codex-home/) — imported local compatibility modes; they do not relax the authoritative-template or rendered-QA requirements.

## Stop conditions and authority

- Stop when no user-authoritative DOCX can be identified.
- Stop before content changes the user did not explicitly request.
- A redesign into a different column regime needs authority from the user or the designated template.
- Do not delete or globally reposition header objects, or alter body indentation, on a suspicion alone.
- Never treat a snapshot or file size as a substitute for rendered-page verification.
- Imported compatibility modes never relax the authoritative-template or rendered-QA requirements.

## Verification

Narrowest evidence: the rerendered pages after the edit, inspected at the first page header, edited page, preceding and following pages, reference-start page, final page, and contact sheet, plus the preserved serial `source -> saved output -> final rerender` evidence chain. The task is complete only when the project QA gate passes and the rendered pages show no clipped headers, detached captions, unexpected table splits, accidental column-regime change, non-terminal blank area, or one/two-character orphan.

For a JME manuscript, check the imported JME formatting mode against the supplied template. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).
