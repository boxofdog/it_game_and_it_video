# Development ideas

Unscheduled owner ideas and unresolved design questions. Not a commitment or a second checklist. Once approved for implementation, move the relevant scope into [MILESTONES](MILESTONES.md); settled design belongs in [DESIGN](DESIGN.md).

## Characters and village life
- Short and tall reusable body variants (e.g. cubs versus bears); species-specific heads.
- PNW villagers: elk, beavers, raccoons.
- Anthropomorphic fish with fishbowl heads; horrified if shown a fish the player caught.
- Fishing and showing caught fish to villagers (specifics TBD).
- Character emotes and expressive animations for social interactions.
- Praise as a distinct positive interaction; details TBD under the broader social systems.

## Movement transitions (proposed list; hard stops, turnarounds and start-offs are built, see [DESIGN](DESIGN.md))
Owner's picks:
- **Uphill / downhill** (ramps): lean into the climb with shorter, harder steps; lean back downhill, little skips running away with him.
- **Up / down stairs:** a hop per step. The world has ramps only for now; stairs would be a new tile.

Suggestions:
- **Banking:** lean into curves, more so when sprinting.
- **Wading:** high knees and arms up as the water deepens; flailing near drowning.
- **Bump:** soft bonk and wobble when running into a wall or the forest edge.
- **Cliff edge teeter:** windmilling arms when stopped at a drop.
- **Idle fidgets:** looking around, scratching his head; sitting down after a long idle.

## Open design questions

- **Pixel render style:** the smooth orb head reads too perfect. TEMPORARY in-game trial ([swapper](../scripts/debug/render_style_swapper.gd)): keys 1-5 pick now / chunky pixels / low-poly facets / voxel snap / low-poly toon + outline (player only, except chunky pixels); Z cycles zoom. Remove once chosen.
- What does a "day" look like? Real-time clock like *AC*, or in-game days like *Stardew*? *(undecided)*
- The Abyssal One's name, and how he "looks" (just bubbles? tentacles? an eye?)
- What do prayers look like as a resource? A number, physical objects, something stranger?
- The prototype uses a hand-painted village and generated wilds. How much of the final village should be procedural?
- Who is the hooded figure, story-wise? Why do they owe a demon?
- **Crossing water and cliffs:** bridges? ladders? a vaulting pole?
- **Why does deep water kill you?** Something in the lake? The patron? Cold? (Death text is placeholder.)
- **What does dying cost?** Right now you just respawn. Lost prayers? Patron displeasure?
- **Is the forest ever enterable?** Paths into it, clearings, things living in it?
