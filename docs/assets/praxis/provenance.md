# Praxis 1.0 README diagrams

These original diagrams use the project palette, native vector paths and localized text. The visual source and PNG export share a basename. Each English image ends in `-en` and each Simplified Chinese image ends in `-zh`. The PNGs have an opaque background and measure 1600 by 800 pixels except for the 2400 by 2770 skill maps.

| Figure | Check against | When to revisit |
| --- | --- | --- |
| network | Registered handoffs, active owners and discovery catalog | Registered owner, route, branch or artifact changes |
| workflow | Project guidance, local search and learning policy | Search order, permission or acceptance changes |
| skills | Discovery inventory and current skill catalog | Owner, branch or redirect counts change |
| reuse | The batch example in the Praxis 1.0 notes | Ordering or deduplication semantics change |
| dependencies | Imports in measure_batch.py and test_solution_search.py | A caller or a file moves |
| recovery | Complete global iteration and rollback contracts | Validation order or pass count changes |
| history | History and reuse policy | Evidence or sharing rules change |

The dependency example uses two source-verified edges. It is a schematic, not a live graph export. The skill chart counts directory records rather than runtime calls.

Maintain both language sources together. Render each SVG at its native size with Qt SVG 6.11 and a white RGB canvas. Font families are Microsoft YaHei UI, Segoe UI and Consolas. Use a local installation with these faces available. No external resources are loaded. Check text, paths, contrast and clipping in both READMEs at 892 and 390 pixels before updating the reviewed hashes in `docs/readme-design-system.json`. Source digests use UTF-8 with LF line endings. Image digests use the delivered PNG bytes. Keep previous release artwork and graph exports available to their original documents.

## Regenerating the skill map

Run `python -I -B scripts/build_skill_map.py --check` from the repository root with PyYAML available. This compares the two vector sources, both README disclosure blocks, the offline map data and the bilingual index with the registered owners, actual skill files and handoff records. The display coordinates are independent of registry order. An edge names its source and recipient by number. Reciprocal records share a single line with two arrowheads.

Use `--write` in a rendering environment with PySide6 and the listed fonts. Check for line occlusion and arrow collisions, especially after topology changes. Verify the counts and event translations. Inspect the new exports, then update the normalized registry digest and both source and export digests in the inventory. Changes to a registry file alone do not authorize a new handoff. The network and the index describe available routes, not execution traces.
