# Image Workflow

## Visual selection

Use a visual when it reduces reasoning or navigation effort. Select the visual
class and file format before choosing a generator: a simple, frequently revised
text diagram can remain Mermaid; an editable vector diagram can use SVG; a
generated visual, photo-like cover, screenshot, or rich explanatory image is
normally raster. Avoid decorative images and low-information screenshots.

Do not default to SVG merely because a visual is conceptual. Use PNG when
transparency, sharp text/lines, lossless edits, or broad document embedding
matter. Use JPG for opaque, photo-like or painterly images when a smaller file
is useful and lossy compression is acceptable. A web-optimized derivative such
as WebP is optional only when target compatibility is verified; preserve the
authoritative source or user-provided original. Validate the final rendered
asset at its delivery size, not only the source prompt or file extension.

## ChatGPT Plus web generation

The delegated `visual-design-agent` uses `scripts/New-ChatGPTImageRequest.ps1` when the user's local OpenAI/ChatGPT login should drive image generation through a visible web session, a host-native image tool, or an already authenticated Codex CLI handoff. The parent must not call the script or image backend directly. The script records prompt, purpose, destination, handoff instructions, and credential boundary under the target project's `.codex/images/chatgpt-plus/` folder, then can optionally open ChatGPT, copy the prompt, or attempt the CLI handoff. It does not access cookies, tokens, passwords, browser profile files, or account internals. Read [chatgpt-plus-image-generation.md](chatgpt-plus-image-generation.md) and [prompt-template-iteration.md](prompt-template-iteration.md) before changing this workflow.

For knowledge-vault summaries, keep the note authoritative. Generated images
are derived views: record the prompt, save the selected output, capture later
edit requirements, and only then host and clean up local embeds when it saves
meaningful space.

## Bilibili hosting

The adapter uses `https://api.bilibili.com/x/article/creative/article/upcover`, authenticated by the user's Bilibili session Cookie and `bili_jct` CSRF value. This is not an official general-purpose storage contract. Keep provider logic isolated and retain migration manifests.

Chrome login verification does not authorize or technically permit Cookie extraction by Codex. Use Chrome for visible session-bound actions only. Configure API access through the local DPAPI secure prompt. If a value was pasted into chat, treat it as exposed and require a refreshed value.

## Transaction

1. Limit discovery to the document root. An optional `-AllowedImageRoot` must select a directory within it. Discover local `![[image.png]]` and `![alt](image.png)` references.
2. Upload all unique images before editing any document.
3. Require an HTTPS URL on a Bilibili CDN host and a successful remote GET.
4. Copy originals to `$IMAGE_QUARANTINE_ROOT\<timestamp>`.
5. Rewrite every reference and write a manifest with SHA-256, source path, documents, URL, and quarantine path.
6. Verify no document still references the local file.
7. Keep originals by default. Only `-Apply -DeleteLocal` may remove them after the rewrite and matching backup digests. If writing fails, the migration attempts to restore its own edits and records any conflicts.
8. Run `cleanup_quarantine.ps1` separately to preview expired, verified batches. Use `-Apply` only for an approved cleanup. Old unmarked folders are retained.

## Obsidian

Run the migration against `$ARCHITECTURE_ROOT\knowledge-vault`. Remote Markdown image links remain portable. Mermaid blocks should remain local text and are never uploaded.

Obsidian attachments default to `assets/hostable`. Run the migration explicitly when images are ready. Do not use a scheduled or periodic scan. Run without `-Apply` to preview without credentials or uploads. Use `-Apply` after upload and link replacement are approved. Local deletion needs separate approval. If authentication or upload fails, stop without rewriting or deleting files. For authentication failure, ask the user to refresh authorization through the approved local secure setup; never read or request session secrets in chat.
