# Asset-only Mode

Create only the authorized named asset, such as a hero, section header, workflow, badge, or diagram. Work within the target project's approved asset directory. Reuse its palette, type, and geometry. Keep provenance beside the generated asset and give the user rendered previews before suggesting an embed snippet.

## Visual route

This is the Asset-only entry into `codex-image-workflow`. Also apply README visual delivery and preview. Resolve links from the absolute path used to read this file.

- For unchanged reuse, verify approval, provenance, compatibility, and the target preview. For a local conversion or deterministic render of approved source material, preserve the source, record the derivative and its format, and inspect the rendered result.
- For the approved-source branch, read the [format gate](../../../../codex-image-workflow/subskills/visual-format-selection/SKILL.md) and the project-plan requirement in [the image owner](../../../../codex-image-workflow/SKILL.md#steps). From the skill root already used for this file, batch those reads with `Get-Content .../codex-image-workflow/subskills/visual-format-selection/SKILL.md` and `Select-String '^2\. Select the final format' .../codex-image-workflow/SKILL.md | ForEach-Object Line`. The latter reads only step 2. Before producing a project-bound visual, invoke [New-UnderstandingVisualPlan.ps1](../../../../codex-image-workflow/scripts/New-UnderstandingVisualPlan.ps1) from the target project with `-Subject` and `-Kind` (knowledge, experience, or workflow), and meaningful `-Relationships` as applicable. Omit `-Apply` when a plan file is outside the authorized scope. Use the existing asset or approved renderer and verify provenance and previews.
- For a new visual design, image generation, or image edit, read the [registered visual handoff](../../../../codex-image-workflow/references/registered-visual-handoff.md) and the applicable [image owner steps](../../../../codex-image-workflow/SKILL.md#steps), including steps 4–7 for image generation or edits. Delegate before selecting an image backend.

Keep changes to the README and existing design manifest behind their own authorization. If the requested asset requires a design-system change, describe the needed update and request the corresponding scope before applying it. Verify the resulting file list and report its boundaries.
