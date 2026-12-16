# Development ideas

Unscheduled owner ideas and unresolved design questions. Not a commitment or a second checklist. Once approved for implementation, move the relevant scope into [MILESTONES](MILESTONES.md); settled design belongs in [DESIGN](DESIGN.md).

## Characters and village life
- Short and tall reusable body variants (e.g. cubs versus bears); species-specific heads.
- PNW villagers: elk, beavers, raccoons.
- Anthropomorphic fish with fishbowl heads; horrified if shown a fish the player caught.
- Fishing and showing caught fish to villagers (specifics TBD).
- Praise as a distinct positive interaction; details TBD under the broader social systems.

## Villager depth and agency
- Extensive authored reactions to player actions, environmental changes, personal preferences and significant events.
- Villagers can become angry, hold grudges, confront the player and voluntarily leave the village.
- Preserve both deliberately authored humor and accidental comedy arising from interacting systems.
- Villager-initiated grievances and requests: a villager dislikes a newly placed bridge's appearance or distance from home, leads the player to a preferred site, and specifies a bridge type. Refuse and disappoint them, or agree to a remembered commitment with a possible deadline and anger if broken.
- Player-written letters/notes: recipients recognize insults (e.g. "fuck you") as insults rather than thanking the sender; reactions reflect the message and villager state. Detection method TBD.

## Interpersonal conflict and mediation
- Authored character compatibility alongside dynamically evolving relationships.
- Disputes arise from incompatible personalities, personal preferences, religious devotion and village conditions.
- Players can intervene in disputes through mediation, favoritism, coercion, separation or deliberate inaction.
- Resolutions have consequences for both participants and other villagers who care about them.
- Example: a zealous elk resents an insufficiently devoted otter. Zombifying the otter satisfies the elk, who thanks the player for resolving the dispute.

## Villager collectibility
- Multiple distinct villagers per species, with individual appearances, personalities, preferences, schedules and dialogue.
- Players can pursue specific villagers or curate their village around species, personalities, aesthetics or social compatibility.
- Finding and attracting desired villagers should be meaningful.
- Sufficient individual specificity to encourage community-made character guides, compatibility charts and preference databases.

## Character expressiveness
- Character emotes and expressive animations for social interactions.
- Discoverable, nonessential character behaviors that reward experimentation.
- Reusable animations with personality-dependent variations.
- Prioritize small authored interactions and reactions that make characters feel alive, even when they serve no progression-related purpose.

## Shared and answered prayers
- Villagers can initiate shared prayer and lead it themselves: elaborate, ominous patron invocations followed by mundane personal wishes (e.g. a bike for Christmas).
- A small white prayer wisp bubbles out of the villager's head and flies offscreen; the debt HUD immediately reflects the prayer credit (e.g. 5 prayers).
- Wishes can reference actual item IDs, displaying the item's exact name in distinct blue text (e.g. *Black and White Parquet Flooring* for a birthday). Fulfilling a wish through ordinary village activities yields a larger prayer credit (e.g. 100), potentially affecting devotion and relationships.
- Wishes may also concern relationships, reconciliation or other villagers; competing wishes can create conflicts. Exact rewards and rules TBD.

## Patron interference
- Patrons actively obstruct benevolent play: demand that a follower be zombified; if the player refuses, the patron may drag a villager into its lair at night in a cutscene and forcibly zombify them.
- Preferentially target the villager the player talks to most. Restoring the victim to normal costs payment or additional debt; exact conditions and costs TBD.

## Movement transitions (proposed list; hard stops, turnarounds, start-offs, banking, slopes, stairs and idle fidgets are built, see [DESIGN](DESIGN.md))
Suggestions:
- **Wading:** high knees and arms up as the water deepens; flailing near drowning.
- **Bump:** soft bonk and wobble when running into a wall or the forest edge.
- **Cliff edge teeter:** windmilling arms when stopped at a drop.

## Open design questions

- What does a "day" look like? Real-time clock like *AC*, or in-game days like *Stardew*? *(undecided)*
- The Abyssal One's name, and how he "looks" (just bubbles? tentacles? an eye?)
- What do prayers look like as a resource? A number, physical objects, something stranger?
- The prototype uses a hand-painted village and generated wilds. How much of the final village should be procedural?
- Who is the hooded figure, story-wise? Why do they owe a demon?
- **Crossing water and cliffs:** bridges? ladders? a vaulting pole?
- **Why does deep water kill you?** Something in the lake? The patron? Cold? (Death text is placeholder.)
- **What does dying cost?** Right now you just respawn. Lost prayers? Patron displeasure?
- **Is the forest ever enterable?** Paths into it, clearings, things living in it?
