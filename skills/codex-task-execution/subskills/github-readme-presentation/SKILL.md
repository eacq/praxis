---
name: github-readme-presentation
description: Owner-internal README presentation workflow for evidence-grounded audits, redesigns, and bounded asset updates before publication.
---

# GitHub README Presentation

Owned by `codex-task-execution`. Apply to GitHub homepages and reader-facing explanations such as setup guides, changelogs, release notes, and collaboration or safety guides. Exclude machine manifests, generated plans, and raw provenance.

- **Audit** for read-only review or a short explanation. Inspect clarity, hierarchy, proof, maintenance cost, and asset risk. Keep the existing structure unless evidence supports a change. Use this entry alone for ordinary Audit.
- **README** for an authorized homepage redesign or a complex reader journey. A whole README, six or more headings, changes to at least three top-level sections, or changes to more than one visual require the design-system manifest and checks. Read [README mode](references/readme-mode.md).
- **Asset-only** for an authorized named visual. Limit writes to the approved asset scope. README edits and embedding require separate authorization. Read [Asset-only mode](references/asset-only-mode.md).

For visual work in either editing mode, read [visual delivery and preview](references/visual-delivery.md). If the mode is unclear, ask before editing.

Read the target, project metadata, examples, and real outputs. Identify the audience, value, proof, and first successful action. Run the smallest applicable example for claims you can test. Ground claims in current evidence. Report the mode, findings, validation, applicable previews, and file scope. Project audit records include the evidence, design-system relationship, and validation.

Keep user files and staging intact outside authorized edits. A URL or a request to beautify grants no write authority. Commits, pushes, PRs, profile-repository creation, showcase submissions, and publication need explicit authorization through `codex-git-operations`. For F-codex publication, its gate requires both `oil-oil/beautify-github-readme` for hierarchy, evidence, and first use and `rzashakeri/beautify-github-profile` for reader value and component dependencies.
