---
name: codex-office-cli
description: "Office artifacts: create, inspect, render, and edit Word, Excel, and PowerPoint through OfficeCLI and optional MCP. Use when the deliverable is a document, sheet, or deck, or layout needs rendered inspection."
license: Internal repository terms; see README.md.
metadata:
  owner: "codex-office-cli"
  capability_kind: "owner-skill"
  invocation_class: "model-invoked"
  version: "2"
  entry: "skills/codex-office-cli/SKILL.md"
  verification: "scripts/validate.ps1"
---

# Codex OfficeCLI

Use OfficeCLI as the preferred deterministic tool for ordinary Office document creation, inspection, modification, validation, and render-feedback loops across `.docx`, `.xlsx`, and `.pptx`.

## Route here when

- The deliverable is a Word document, Excel workbook, or PowerPoint deck that must be created, inspected, modified, validated, or rendered.
- A task needs cross-format Office automation, structured JSON reads, template merge, batch operations, `view issues`, HTML, SVG, screenshot, or live `watch` previews.
- Agent document intake must turn a file into a unified `Document`/`Chunk` record before Agent memory, knowledge, or downstream work.
- Non-trivial PowerPoint work needs the owner-internal deck factory plus the registered `visual-design-agent`.

Route locked-template Word pagination, section/header fidelity, rendered page-flow repair, or journal format preservation to `codex-exact-word-layout` instead.

## Inputs and outputs

Inputs: target `.docx`/`.xlsx`/`.pptx` files or templates, the requested artifact and acceptance criteria, the resolved OfficeCLI executable, and whether the MCP surface is exposed. Outputs: created or modified artifacts, structured JSON views, validation and `view issues` reports, rendered screenshots/HTML/SVG, and Delivery Gate evidence for any document delivered to the user.

## Steps

1. Resolve the executable with `scripts/Get-OfficeCliPath.ps1`; the local architecture install uses `.\skills\codex-office-cli\scripts\Get-OfficeCliPath.ps1`. For shell calls set `OFFICECLI_SKIP_UPDATE=1` unless the task explicitly asks to update OfficeCLI, and add `--json` whenever the command supports it. Completion: the resolved path and version are recorded.
2. Use the progressive model: L1 read and inspect with `view`, `get`, `query`, `validate`, `view issues`; L2 DOM edits with `set`, `add`, `remove`, `move`, `swap`, `merge`, `batch`; L3 raw fallback with `raw`, `raw-set`, `add-part` only when L2 cannot express the needed OOXML change. Completion: the lowest layer that expresses the change was used.
3. Before guessing properties, run `officecli help <format> <element>` or `officecli help <format> <verb> <element>`. Completion: the installed CLI help output is consulted rather than assumed.
4. For Agent document intake use the owner-internal [doc-parse-pipeline](subskills/doc-parse-pipeline/SKILL.md) when a file must become a unified `Document`/`Chunk` record before Agent memory, knowledge, or downstream work. It adapts the seven-layer document-parse pipeline while keeping OCR, MinerU, VLM, installation, runtime, and credential decisions behind their existing gates. Completion: intake produces the unified record or routes back to its owning gate.
5. Route non-trivial PowerPoint work through the owner-internal [ppt-deck-factory](subskills/ppt-deck-factory/SKILL.md) and the registered `visual-design-agent`, which selects the visual route while this owner retains PPTX assembly and validation. Its primary new-deck route is the managed [codex-ppt adaptation](subskills/imported-codex-home/ningzimu-codex-ppt/SKILL.md) for visually unified image-based decks; preserve outline, style, backend, sample, per-slide state, QA, and assembly gates. When element-level editing is required, reconstruct the approved codex-ppt page into native PowerPoint elements and use PPT Master-derived routes for downstream reconstruction, native template filling, or native enhancement. OfficeCLI remains the final delivery and validation owner for every route. Completion: the route and its retained gates are stated.
6. Use project-local runtime helpers only when a Python library is already the lighter or more verified owner for the requested operation.
7. Do not run OfficeCLI's upstream auto-installer from a global task unless the user explicitly wants it to mutate PATH and agent skill directories. The architecture install keeps the binary under the local software install root and records checksum evidence. Completion: install evidence stays under the architecture install root.

## MCP integration

OfficeCLI's MCP server is started with `officecli mcp`. The MCP tool passes one raw command string through to the CLI; use commands such as `help docx paragraph`, `view report.docx text --json`, or `validate deck.pptx --json`, and do not assume a structured multi-parameter schema.

Codex exposes newly configured MCP servers only after a new task or restart. If the OfficeCLI MCP tool is not exposed in the current task, use the local CLI path directly and record that the MCP surface was unavailable.

When the MCP tool is exposed and the task will create or mutate a document, first run the MCP command `load_skill <format>` for the target family: `word`, `pptx`, or `excel`. The loaded OfficeCLI per-format skill is a version-paired build and delivery guide; the installed CLI `help` output remains the schema authority when the two differ. Keep these per-format guides in the OfficeCLI MCP surface rather than splitting global Codex skills per file type unless repeated evidence shows a separate owner, artifact, and safety boundary.

## Delivery Gate

For any Office document delivered to the user, use a real QA loop rather than a single command success:

1. Run `officecli save <file>` before any non-OfficeCLI reader or handoff.
2. Run `officecli validate <file> --json` and reject schema failures.
3. Run `officecli view <file> issues --json`; resolve real content, overflow, placeholder, or accessibility issues. Format-specific advisory warnings may be documented only when they do not apply to the requested document type.
4. Scan `officecli view <file> text` or outline output for placeholder leaks such as `{{...}}`, angle-bracket placeholder markers, `xxxx`, `lorem`, or literal shell escapes.
5. When layout matters, use the strongest available visual check: `view <file> screenshot` or `view <file> html` for Word, screenshot/SVG for PowerPoint, and issues/text checks for Excel unless a visual dashboard is the deliverable. If screenshots cannot render, state that the document was not visually verified.

For three or more mutations on one file, prefer `batch` or a resident `open`/`save` session so the disk state and follow-up reads are intentional.

[Shared responsibilities and authority](../codex-self-evolution/subskills/collaborative-operating-model/SKILL.md#roles-and-authority).

## Context pointers

- [subskills/doc-parse-pipeline/SKILL.md](subskills/doc-parse-pipeline/SKILL.md) — Agent document intake with the unified `Document`/`Chunk` schema.
- [subskills/ppt-deck-factory/SKILL.md](subskills/ppt-deck-factory/SKILL.md) — PowerPoint deck factory, template catalog, and PPT Master routes.
- [subskills/imported-codex-home/ningzimu-codex-ppt/SKILL.md](subskills/imported-codex-home/ningzimu-codex-ppt/SKILL.md) — the managed codex-ppt new-deck route.
- `codex-exact-word-layout` — locked-template Word pagination, sections, headers, and page-flow repair.
- `subskills/imported-codex-home/` — imported local compatibility modes, chosen only after this owner has selected the document or presentation artifact and its validation path.

## Stop conditions and authority

- Do not run the upstream auto-installer from a global task, or let it mutate PATH and agent skill directories, without explicit user intent.
- Do not deliver a document that has not passed the Delivery Gate.
- State that a document was not visually verified when screenshots cannot render.
- Record the MCP surface as unavailable instead of assuming the MCP tool exists in the current task.
- Keep per-format build guides in the OfficeCLI MCP surface; do not split global Codex skills per file type without repeated evidence of a separate owner, artifact, and safety boundary.
- The `visual-design-agent` selects the visual route; this owner retains PPTX assembly, validation, and final delivery.

## Verification

After installation or upgrade, run `.\skills\codex-office-cli\scripts\Test-OfficeCli.ps1`. Representative verification must cover version/help plus at least one JSON operation for each of `.docx`, `.pptx`, and `.xlsx`, and resident documents must be closed before handing files to non-OfficeCLI tools.

For Agent document intake changes, run `.\scripts\Test-AgentDocParsePipeline.ps1`. It verifies the stdlib-first parse surface, keyword validation, table line number preservation, PDF strategy preflight, and typed robustness failures.

For a delivered artifact, the Delivery Gate output is the evidence: `save`, `validate --json`, `view issues --json`, placeholder scan, and the rendered screenshot/HTML/SVG when layout matters.

For a named PDF, paper-to-slides or deck workflow, resolve the requested provider under this owner. Keep the deck acceptance checks in force. [Find one mode](../codex-skill-packaging/references/subskill-contract.md#find-one-mode).
