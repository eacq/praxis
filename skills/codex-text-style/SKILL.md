---
name: codex-text-style
description: "Academic prose revision in Chinese and English. Use when prose needs polishing (去 AI 味、去过度防御), a translation or caption needs checking, or a reviewer response must stay sourced."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-text-style"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-text-style/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Academic Text Style

Treat style work as expression-level editing, not research generation or factual
review. This owner does not own source gathering, substantive research changes,
document assembly, or locked-document layout repair.

## Route here when

- Chinese, English, or bilingual academic prose needs polishing without a meaning change.
- Text needs a natural voice and removal of formulaic or model-like phrasing while its supported meaning is preserved.
- A translation, caption, abstract, reviewer response, or source-grounded manuscript must be checked.
- The user asks for a manuscript diagnosis or style profile.
- A locked DOCX still needs its text and layout coordination made consistent.

## Inputs and outputs

Inputs: author text, manuscript, or vault; target language, discipline, genre,
and venue or institution; requested operation and intervention level; evidence
sources; and an author-supplied style baseline.

Outputs follow the request. Return edited prose for polishing, findings for a review, or a style profile when requested. Keep any material author query outside the manuscript.

## Steps

1. Establish the target: language, discipline, genre, venue or institution, requested operation, and desired intervention level. Use an author-supplied passage or venue guidance as the style baseline; never infer a named journal style from its reputation. Completion: the target is recorded before editing.
2. Use Diagnose for a requested review, Minimal revision for a requested edit (including a whole manuscript), and Profile for a reusable style brief. An author's request to repair formulaic or defensive prose calls for an edit. Use adjacent paragraphs to find repetition; respect any narrower instruction about wording, order, or scope.
3. Read [references/academic-style-contract.md](references/academic-style-contract.md) before an unfamiliar genre, venue, or delivery mode, [references/academic-workflow-contract.md](references/academic-workflow-contract.md) when the request spans source reading, evidence, writing, code, or figure work, and [references/manuscript-revision-pipeline.md](references/manuscript-revision-pipeline.md) for an existing manuscript, thesis, abstract, or conclusion. Completion: the relevant contract is consulted before revising.
4. For academic source work, start a project-local research manifest: `.\scripts\New-AcademicResearchManifest.ps1 -ProjectRoot <project-root> -Mode PaperRead -Goal '<research question>' -Source <paper-or-repository-path>`. Choose `PaperRead`, `EvidenceSynthesis`, `ManuscriptDraft`, `ResearchCode`, or `FigurePlan`, and record source locators and evidence status before downstream work. The manifest is metadata only: never include source text, private data, credentials, or unsupported claims. Completion: the manifest exists and every pending evidence item is listed.
5. Separate observations, interpretations, and proposed claims. Preserve locators such as page, section, figure, table, equation, file, function, or commit, and mark missing access, extraction uncertainty, unsupported claims, and unverified citations as pending rather than inferring them. Completion: no pending item was silently resolved.
6. Apply the revision and delivery rules below. Completion: protected content is unchanged and the delivery shape is complete.
7. Route adjacent work: paper or PDF source triage and evidence collection to `codex-information-gathering`; citation existence, bibliographic fields, and claim support to the available literature-search or reference-verification workflow; substantive argument, data, methods, or result interpretation to the author for confirmation; locked-template DOCX layout and rendered page flow to `codex-exact-word-layout`; document creation or tracked changes to the document workflow; research-code explanation and changes to `codex-information-gathering` and `codex-task-execution`; evidence-based figures to `codex-image-workflow` or Mermaid. Completion: each adjacent need has exactly one owning route.
8. Imported local compatibility modes under `subskills/imported-codex-home/` retain this owner's protected-claim and source-grounding boundary. Completion: the boundary is retained when a compatibility mode is used.

## Revision and delivery rules

- Preserve meaning: do not silently change factual claims, numerical values, effect directions, causal strength, uncertainty, citations, technical terms, formulas, or LaTeX, Markdown, and Word structural markup. Flag an ambiguity, overclaim, unsupported inference, terminology conflict, or missing evidence instead of filling it in.
- Test each qualifier by removing it and rereading the claim. Restore any condition that changes who or what was measured, the comparison, or the strength of inference. Cut a repeated qualifier or an answer to an objection the text gives readers no reason to raise. Preserve established terminology.
- Revise whole-to-local: argument and section diagnosis first, then paragraph logic, then local expression, then render-driven layout compaction only when a locked DOCX requires it. Keep citation-bearing, field-bearing, and equation-bearing paragraphs structurally intact unless the relevant run-level markup is explicitly preserved and checked.
- Chinese prose: prioritize precise terminology, natural scholarly syntax, and restrained formulaic connectors. English prose: prioritize explicit subjects and relations, controlled sentence length, discipline-appropriate hedging, and a consistent US or UK convention. Translation: preserve epistemic strength and technical meaning before pursuing idiomatic fluency.
- Read once as the target academic audience and remove mechanical transitions, vague actors, inflated novelty, and unsupported generalizations.
- Describe observable template-like wording instead of claiming that text is "AI-generated": generic praise, vague actors, stacked abstract nouns, formulaic transitions, symmetrical lists without a logical relation, inflated novelty, or unsupported broad value claims. Replace only when the source context supports a more concrete subject, relation, mechanism, condition, or evidence pointer.
- Delivery: return the revised passage or edited file. Add a brief note when an editorial decision affects the author's use of it. For text-only requests, return only the text. For diagnosis, give the location, issue, severity, and a specific correction.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- `references/academic-style-contract.md` — scope, style profile, revision gates, output shapes, and evidence basis.
- `references/academic-workflow-contract.md` — intake, mode contracts, headless capability matrix, evidence status, and boundaries.
- `references/manuscript-revision-pipeline.md` — whole-to-local order, protected content, DOCX-safe revision, and delivery.
- `scripts/New-AcademicResearchManifest.ps1` — project-local research manifest for source-grounded work.
- `subskills/imported-codex-home/` — imported compatibility modes under this owner's claim and source boundary.
- Handoff in: `codex-task-execution` passes a text delivery brief.
- Handoff out: `codex-image-workflow` receives a visual handoff brief and `codex-task-execution` receives the constraint-preserving revision.

## Stop conditions and authority

- When an ambiguity would change the science, preserve the affected wording, revise the rest, and raise the specific point with the author if needed. Citation verification applies when it is part of the task.
- Never silently change protected content, invent evidence, or resolve a pending source question by inference.
- Never claim venue compliance without current primary guidance and never label text as "AI-generated" from style alone.
- Substantive argument, data, methods, and result changes remain the author's authority; locked layout and document assembly remain with their owners.

## Verification

Compare the original and edited passages for claim fidelity, then read the revision in context for unnecessary repetition. Check the requested output shape. For source-grounded research, verify the research manifest and pending evidence. Repository-wide validation uses `scripts/validate.ps1`.

For a journal, thesis, review response, proposal or polishing request choose one matching method. Keep author facts and citation evidence in scope. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).
