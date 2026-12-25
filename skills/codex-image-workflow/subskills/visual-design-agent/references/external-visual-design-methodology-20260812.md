# External Visual Design Methodology Review 2026-08-12

Owner-internal reference for `visual-design-agent` distilled from three external
method systems. Raw upstream names remain source labels; this record is
project-local and guarded until a terminology admission disposition or further
verification is recorded.

## Sources and dispositions

| Source | Commit | License | Disposition |
| --- | --- | --- | --- |
| VoltAgent/awesome-design-md | `8147538b4226ae41e2487a9179e3bcc1f68e8554` | MIT | verified |
| Leonxlnx/taste-skill | `e988add20dab0fa97d7a76781c48961c8184288e` | MIT | guarded |
| pbakaus/impeccable | `ae388ac58fb33aade50fc47e2be07c3192dcaabd` | Apache-2.0 | verified |

Local clone root: `F:\codex\.runtime\work\external-learning\` (read-only review;
no upstream installer was executed).

## Adopted principles

1. **DESIGN.md as the portable visual contract** (awesome-design-md; impeccable).
   Keep one plain-text design-system document next to the CSS token source of
   truth. Colors, typography, spacing, elevation, and component rules live in
   one markdown file that AI agents read directly.
2. **Design read before output** (taste-skill). State one line - page kind,
   audience, vibe language, leaning design system - before generating, and ask
   one clarifying question only when the read genuinely diverges.
3. **Anti-default discipline** (taste-skill; impeccable). Reject AI-purple
   gradients, centered hero over dark mesh, identical icon+heading+text card
   grids, generic glassmorphism, and Inter + slate-900 defaults. Nested cards
   are always wrong; gradient text is refused; a modal is not the reflex for
   every task.
4. **Craft-floor quality gates** (impeccable). Contrast >= 4.5:1; spacing
   rhythm with tight groups and generous separation; elevation declared once
   (border OR shadow); card radii 12-16px with pills reserved for small
   controls; body measure 65-75ch; tracking stops at -0.04em; hover, disabled,
   loading, error, empty, and keyboard-focus states all ship.
5. **Bounded verification** (impeccable). Build fully, inspect once in a
   batched round (desktop and mobile together), fix everything in one batch,
   confirm with at most one more round, and stop polishing. Open-ended self-QA
   is not a delivery loop.

## Boundaries

- Upstream CLI, browser extensions, deterministic detector scripts, and
  `npx skills add` installers were reviewed but not installed or executed.
- Live browser iteration and hook auto-runs remain gated candidates pending
  separate authorization and tests.
- This reference is owner-internal under `codex-image-workflow`; promotion to
  a global skill, installation, publication, Git, or Agent-structure change
  retains independent gates.

## Rollback

Delete this file and the reviewed clone directories to restore the prior
surface. No package, config, credential, provider, or git-tracked runtime state
was changed by this review.
