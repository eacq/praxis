# Visual Delivery and Preview

Route generation and conversion through `codex-image-workflow` and apply its format-selection gate. Use PNG, JPG, or WebP for reader-facing Markdown. Keep SVG or Mermaid as editable maintainer sources. Keep essential content as Markdown and never rasterize the whole README.

Use GitHub-safe markup. Exclude scripts, `foreignObject`, remote fonts, and essential SVG animation. Generate or overwrite a GIF only for explicitly requested meaningful motion. Deliver the current static raster asset otherwise.

Treat counters, statistics cards, badge services, profile widgets, embeds, and tracking as optional dependencies. Verify availability, privacy, and reader value. Keep decorative trackers, tokens, and personal identifiers out. Consult the [profile component catalog](profile-resource-catalog.md) when selecting profile components.

Use text-free art for a conceptual hero or atmosphere. Add concise titles, labels, legends, or numbered callouts where they make a workflow, comparison, architecture, or decision legible on its own. Keep commands, dense prose, bilingual explanation, and accessibility detail in Markdown. For in-image text, the design-system manifest defines typography, language, contrast, spacing, and exact-text review. Use approved tokens and geometry. Verify accurate, readable, unclipped labels at delivery size and replace defective text before delivery.

Preview at GitHub content width and narrow width. Check contrast, clipping, alt text where rendered in Markdown, missing assets, links, and file size. For a standalone asset, preview the asset itself and keep the embed outside the target README until authorized.

## Adapted sources

- `oil-oil/beautify-github-readme` (MIT, `e337ceac3d78cc37315296ee2c3d2a18407d052e`)
- `rzashakeri/beautify-github-profile` (CC0-1.0, `34f41124c4b32fa9b4ae9504966a1d0f46080aaf`)
