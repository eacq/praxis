# Agent Collaboration Workspace DESIGN.md

Portable visual contract for the Codex Agent Collaboration Workspace React host.
This file mirrors the live tokens in `src/styles.css`; if a token changes there,
update this file (and vice versa). No Figma export, JSON schema, or special
tooling is required - AI coding agents and Codex read this markdown directly.

## Product lane

- **Surface type:** Operate-mode app shell (work board, inbox, team, units, execution log).
- **Audience:** the local user and the Global Experience Agent reviewing durable work state.
- **Themes:** Codex light theme by default; Obsidian dark theme via `data-theme="dark"`.

## Colors (light)

| Token | Value |
| --- | --- |
| `--app-shell` | `#f7f7f8` |
| `--page-canvas` | `rgb(255 255 255)` |
| `--surface` | `rgb(255 255 255)` |
| `--surface-hover` | `rgb(26 28 31 / 4%)` |
| `--surface-selected` | `rgb(26 28 31 / 6%)` |
| `--surface-border` | `rgb(26 28 31 / 8%)` |
| `--foreground` | `rgb(26 28 31)` |
| `--muted-foreground` | `rgb(26 28 31 / 49.4%)` |
| `--faint-foreground` | `rgb(26 28 31 / 36%)` |
| `--sidebar` | `#f7f7f8` |
| `--brand` | `rgb(51 156 255)` |
| `--success` | `rgb(0 162 64)` |
| `--warning` | `rgb(226 85 7)` |
| `--destructive` | `rgb(224 46 42)` |
| `--info` | `rgb(51 156 255)` |

Light tokens are aligned to the Codex app light theme (`--background` white,
`--foreground rgb(26 28 31)`, `--border rgb(26 28 31 / 8%)`,
`--muted-foreground rgb(26 28 31 / 49.4%)`, accent `rgb(51 156 255)`).

## Colors (dark)

| Token | Value |
| --- | --- |
| `--app-shell` | `#1e1e1e` |
| `--page-canvas` | `#1e1e1e` |
| `--surface` | `#262626` |
| `--surface-raised` | `#2a2a2a` |
| `--surface-hover` | `#363636` |
| `--surface-selected` | `#3f3f3f` |
| `--surface-border` | `#363636` |
| `--foreground` | `#dadada` |
| `--muted-foreground` | `#b3b3b3` |
| `--faint-foreground` | `#666666` |
| `--sidebar` | `#1e1e1e` |
| `--brand` | `hsl(258 88% 66%)` |
| `--success` | `#44cf6e` |
| `--warning` | `#e0de71` |
| `--destructive` | `#fb464c` |
| `--info` | `#027aff` |

Dark tokens follow the Obsidian default dark theme (`--color-base-00` #1e1e1e,
`--color-base-20` #262626, `--color-base-30` #363636, `--text-normal` #dadada,
`--text-muted` #b3b3b3, `--text-faint` #666666, accent `hsl(258 88% 66%)`).

## Typography

| Token | Value |
| --- | --- |
| `--font-sans` | `-apple-system, system-ui, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif` |
| `--font-mono` | `ui-monospace, SFMono-Regular, "SF Mono", Menlo, Consolas, "Liberation Mono", monospace` |
| `--text-meta` | `10px` |
| `--text-secondary` | `11px` |
| `--text-body` | `13px` |
| `--text-heading` | `15px` |

## Spacing and elevation

- Sidebar: 236px (58px when collapsed); workspace main margin `8px 8px 8px 0`.
- Default radius: `12.5px` light (Codex `--radius`), `12px` dark (Obsidian `--radius-l`); small controls use `7-8px` pills/radius only where they are controls, not surfaces.
- Elevation is declared once per surface: `--surface-shadow` (soft, offset) for raised surfaces, `--floating-shadow` for overlays; a 1px border is used on `--surface-border` surfaces. Do not stack a wide soft shadow with a 1px border on the same card without intent.
- Dark theme uses the same spacing; shadows become deeper/black-based.

## Quality gates (craft floor)

- Contrast: body and placeholder text >= 4.5:1; large text >= 3:1. Tint secondary text from its hue or foreground, never plain gray.
- Spacing: tight groups, generous separation, more space above a heading than below it.
- States: hover, disabled, loading, error, empty, keyboard focus are all present.
- Coverage: every work item, attention item, save point, runtime source, and team relation is findable within seconds.

## Interaction hygiene (UUPM pre-delivery checklist)

- No emojis as icons - Lucide SVG set in one consistent stroke and weight.
- `cursor: pointer` on all enabled buttons and `[role="button"]` elements.
- Hover transitions 160ms ease on interactive surfaces (sidebar items, tabs,
  cards, buttons, console items).
- Visible `:focus-visible` outline (2px brand, offset 2px) for keyboard nav.
- `prefers-reduced-motion` global override disables animation/transition
  duration; motion stays a single authored moment otherwise.
- Responsive checks at 1120px, 720px, and 375px; the board collapses to a
  single column and the inspector becomes an overlay at narrow widths.
- Status colors stay scannable: green/amber/red semantic mapping retained from
  each host palette.

## Anti-defaults

- No AI-purple gradients, no identical card grids as the page structure, no nested cards.
- No gradient text; emphasis comes from weight or size.
- No glass/blur decoration without a specific effect; no hard offset shadows outside a deliberately chosen world.
- No emoji/unicode glyphs standing in for the icon system - use the Lucide icon set in one consistent stroke.

## Theme switching

- Without a stored preference, the workspace follows the host
  `prefers-color-scheme` so it matches Codex light or Obsidian dark without a
  visible seam.
- Clicking the moon/sun toggle stores an explicit `codex_workspace_theme`
  preference that wins over host changes until cleared.

## Spacing scale

| Token | Value | Usage |
| --- | --- | --- |
| `--space-xs` | `4px` | Tight gaps |
| `--space-sm` | `8px` | Icon gaps, inline spacing |
| `--space-md` | `16px` | Standard padding |
| `--space-lg` | `24px` | Section padding |
| `--space-xl` | `32px` | Large gaps |
| `--space-2xl` | `48px` | Section margins |

This scale follows the UI UX Pro Max dashboard recommendation (density 6/10);
one-off values in components should be normalized toward these stops when a
component is next touched.

## Rollback

This file is documentation-only and reversible: delete it to restore the prior
state. It does not alter runtime rendering, credentials, provider routing, or
Agent authority.

## Deployment note (native overlay)

The live Codex collaboration workspace is rendered by the native overlay page
in `agent/10-interfaces/codex-native-collaboration-shell/native-page-source.js`,
not by this React build. Theme token changes must be mirrored there and the
overlay rebuilt (`Build-CodexNativeCollaborationOverlay.ps1` -> new revision)
and Codex restarted before they appear in the host UI.
