# Exact Word Layout Rules

These rules generalize verified behavior from exact-format Word manuscript work. They are not a substitute for the target project’s own template or current-main record.

## What Generalizes

- Rendered pages, not DOCX XML alone, determine whether layout quality is acceptable.
- Whole-document high-level library saves can be unsafe for locked-template DOCX packages because they may rewrite section/header relationships.
- Targeted OOXML edits are safer when the required change is local and well understood.
- Stale pagination controls can become harmful after later figure/table/text moves.
- Prose compaction is often safer than content expansion when the goal is to remove a small page-flow spill.

## What Does Not Generalize

- Exact header XML hashes.
- Journal-specific font sizes, caption hierarchy, and reference punctuation.
- Which figure/table should be full-width.
- Page numbers and object locations.
- Any manuscript-specific scientific claim or quantitative result.

## Comparing a manuscript with a submission template

Identify the version being submitted and the template for that venue, article type and submission stage. For an audit, inspect both files in place. For a repair, work on a copy of the manuscript. A published PDF can illustrate caption wording or grouping. Its printed columns and running heads may belong to journal production.

1. Locate each applicable instruction in the template text, anchored comments or submission guide. Where the instructions leave a detail open, inspect the sample paragraph for the same role. If a sample conflicts with an explicit requirement for this stage, apply the written requirement. Keep a locator for any choice that affects formatting. When two explicit instructions conflict, identify the affected element and continue the independent checks.
2. Match by role, such as Chinese abstract, English abstract, level-two heading, table caption or bibliography entry. A matching style name alone proves little. For a discrepancy, trace paragraph and character styles, their base styles, direct paragraph/run properties and the relevant Latin or East Asian font slot. Check the active section for column count and margins. Change the shared style only if all paragraphs that inherit it should change.
3. Compare caption position with the object in the final export. For a bilingual table caption above a table, locate both captions and the first data row on the physical pages. For figures, check both captions against the placed artwork. For an intentional long table, inspect the first rows, continuation header and last row. A text mention in the body can resemble a caption. Use its position or paragraph role to disambiguate.
4. For a review, give the requirement, manuscript location, observed difference and source locator for each finding. Some properties need two checks. For example, inspect an equation in Word for editability and its rendered page for alignment. For an edit, compare the source and result for field instructions, scientific notation, table contents and media, then review the affected pages after export.

The following skills informed this procedure. [template evidence and role-based audit](https://github.com/wksudud/format-thesis-docx/blob/main/SKILL.md), [explicit requirements and sample formatting](https://github.com/jmsgfc/docx-paper-formatter/blob/main/SKILL.md), [Word structures and rendered pagination](https://github.com/ctzlyj/csu-thesis-format-Skill/blob/main/SKILL.md).

## Decision Tree

1. Confirm authority:
   - user-designated latest DOCX;
   - project current-main index;
   - SHA-256 match when there are competing copies.
2. Classify the requested change:
   - page-flow repair;
   - object sizing/full-width conversion;
   - caption-object pairing;
   - conclusion/reference or end-matter transition;
   - orphan-line repair;
   - header/template fidelity repair.
3. Choose the smallest edit:
   - remove stale `pageBreakBefore` or manual break;
   - insert local continuous section breaks;
   - patch drawing extent;
   - compact target paragraph text;
   - move a complete semantic paragraph only when compaction cannot preserve integrity.
4. Render and inspect.
5. Run machine QA.
6. If machine QA passes but render looks wrong, trust the render and redesign.

## Safe Prose Compaction

Use compaction when prose revision is in scope, the content is supported and the page-flow problem is small. A format-only repair preserves the author’s wording.

Preserve:

- all reported data and units;
- claim polarity and scope;
- citations and equation references;
- section heading hierarchy;
- paragraph role.

Remove:

- duplicated subjects;
- decorative transition words;
- redundant “this result shows” scaffolding;
- repeated method names when the paragraph context is clear.

Avoid:

- adding new mechanism claims;
- strengthening the conclusion;
- deleting limitations unless the user asks.

## Full-Width Object Island

For a full-width figure or table in a two-column document:

1. Close the preceding two-column flow with a local continuous section break.
2. Place the object and caption in a one-column island.
3. Return immediately to the original two-column flow.
4. Verify the object page, following page, and caption pairing by render.

Do not keep section breaks that no longer serve a full-width or column-regime purpose.

## Stale Pagination Control Audit

After any table, figure, section-break, manual-break, or prose-flow edit, inspect nearby:

- `w:pageBreakBefore`;
- `w:br type="page"` and `w:br type="column"`;
- empty spacer paragraphs;
- paragraph-level `sectPr`;
- object/caption adjacency.

A control that fixed an orphan in one version can create blank space after later reflow.

## Header-Frame Text-Wrap Diagnostic

This is a conservative diagnostic candidate, validated in one locked-template
manuscript. It does not make any coordinate or header part a global rule.

When the first body lines on a page form a staircase or asymmetric exclusion
shape that persists after paragraph-indent, tab, run, and section-carrier
checks:

1. Measure the rendered or Word line-start coordinates to distinguish a true
   text-exclusion region from an ordinary first-line indent.
2. Inspect all header parts used by the affected page, including empty
   paragraphs carrying `w:framePr`; an invisible frame with wrapping enabled
   can exclude body text even when body paragraph XML and ordinary shape
   inventories appear normal.
3. Map the frame to its section/header role and preserve intentional visible
   header content. Do not delete frames, disable wrapping, or change all
   headers as a blanket fix.
4. If a minimal template-specific repair is proven, record the exact exception
   policy and verify both header appearance and the formerly affected pages.

Template-specific coordinates, selected header XML parts, and any audit
exception remain project-local. A header hash difference is acceptable only
when a canonical comparison explicitly allows the single documented change
and proves all remaining content and attributes match.

## Visual Acceptance Checklist

Inspect:

- first page header;
- affected page;
- previous and next page;
- first reference/end-matter page;
- final page;
- contact sheet.

Reject:

- clipped header/footer;
- object/caption separation;
- unexpected object split;
- unexplained large blank area before the final page;
- accidental column-regime change;
- orphaned one/two-character line;
- formula or numeric condition split from its semantic paragraph.
