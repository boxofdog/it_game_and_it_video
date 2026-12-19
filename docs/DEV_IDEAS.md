# Development ideas

Unscheduled proposals and open questions. See [playable scenarios](MILESTONES.md) for where to try them.

## Characters and village life
- Try short and tall body variants for cubs and bears.
- Develop the [placeholder roster](../data/villagers/villagers.json) into recognizable Pacific Northwest animals.
- Fish villagers with fishbowl heads react with horror to a player’s catch.
- Fishing and showing caught fish to villagers (specifics TBD).
- Try praise as a distinct positive interaction.

## Villager depth and agency
- Extensive authored reactions to player actions, environmental changes, personal preferences and significant events.
- Villagers can become angry, hold grudges, confront the player and voluntarily leave the village.
- Preserve both deliberately authored humor and accidental comedy arising from interacting systems.
- A neighbor dislikes a bridge’s style or distance from home and leads you to a preferred site. They request a specific type. Refusal disappoints them. Breaking a timed promise may anger them.
- Recipients of player-written letters or notes recognize insults and respond according to their feelings. How should they interpret ambiguous messages?

## Navigation and infrastructure
- Villagers recognize when a desired destination (a friend's home, shop or other infrastructure) is unreachable and may complain to the Imp or request a crossing. Derive grievances from actual route availability.
- Bridges and inclines serve mortal residents even after the Imp obtains supernatural traversal abilities.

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

## Pocket inventory
- Default view: two shirt-colored pockets containing item orbs that jingle and tumble under gravity. Click and drag or flick an orb out to equip the item for use or placement.
- Offer interchangeable conventional inventory views, including a sortable list, over the same inventory data.
- Physically overfilled pockets spilling items onto the ground would be funny but potentially frustrating. Treat capacity, overflow and physics as unresolved presentation decisions.

## Shared and answered prayers
- Villagers can initiate shared prayer and lead it themselves: elaborate, ominous patron invocations followed by mundane personal wishes (e.g. a bike for Christmas).
- A small white prayer wisp bubbles out of the villager's head and flies offscreen. The debt HUD immediately reflects the prayer credit (e.g. 5 prayers).
- Wishes can reference actual item IDs, displaying the item's exact name in distinct blue text (e.g. *Black and White Parquet Flooring* for a birthday). Fulfilling a wish through ordinary village activities yields a larger prayer credit (e.g. 100), potentially affecting devotion and relationships.
- Wishes may also concern relationships, reconciliation or other villagers. Competing wishes can create conflicts. Exact rewards and rules TBD.

## Imp origin and introduction
- A primordial imp, a creature of evil and the patron's exceptionally devoted servant, longs to live among mortals. The patron grants that wish on its own terms: replace the lost devotion with the enduring prayers and loyalty of roughly a dozen mortal creatures.
- A New Leaf-inspired introductory conversation establishes the Imp's name and the demonic bargain before ordinary village life begins. The patron is genuinely malevolent, willing to punish disobedience, impose debt for insufficient prayer and turn mortals into husks.
- The bargain is the price of living among mortals, not a requirement that the Imp be secretly good. Exact terms and narrative presentation TBD.

## Patron candidates

- Explore woodland and hearth patrons after the Abyssal One.

## Patron interference
- A patron demands a follower’s zombification. If the player refuses, a nighttime cutscene shows the patron dragging a villager into its lair and transforming them.
- Preferentially target the villager the player talks to most. Restoration uses the proposed [Cleanse](#demonic-powers) service. Exact conditions and costs TBD.

## Demonic powers
- Acquire supernatural capabilities from the patron by spending prayers or incurring additional debt; exact pricing and unlock rules TBD.
- **Wisp form (working name):** dissolve into an amorphous wisp to cross rivers and ascend cliffs before bridges or inclines exist. Functions like a traversal tool without occupying an inventory slot. Limits and visual presentation TBD.
- **Subjugate:** turn a villager into a mindless puppet, usable once per week (proposed cooldown).
- **Cleanse:** purchase restoration of a subjugated villager from the patron whenever needed, with a cost per use rather than a weekly limit.
  - Iceboxed staging: the patron does it from a distance. The camera pans over, an effect hits the villager in the head and knocks it over, and it gets up itself again (the built cleanse animation).

## Sacrifice and haunting
- Sacrificed villagers become legless ghosts that float around the clearing at night, frightening nonbelievers. Explore retained personality, memory and reactions from other villagers.
- The player can pay an additional cost to permanently erase a ghost. Recruit a new villager to occupy the vacated home. Decide how sacrifice affects housing, debt, relationships and historical records.

## Icebox — found footage
- Explore a horror found-footage parody layered over the idle camera: handheld camcorder framing, drift and shake.
- After a cult forms, an optional Gulliver-like visitor emerges from the forest after attempting to film it. Defer until the broader narrative and the camera's in-world implications are settled.

## Developer tools

- Explore state overrides, live eligibility traces and seeded dialogue logs with entry, state, candidate pool, chosen branch and repeats.

## Open design questions

- Which schedules, deadlines and social events should progress while the player is away? How should travel between time zones affect them?
- The Abyssal One's name, and how he "looks" (just bubbles? tentacles? an eye?)
- What do prayers look like as a resource? A number, physical objects, something stranger?
- How much of the final village and surrounding wilds should be procedural?
- What are the exact terms and origin of the [Imp's bargain](#imp-origin-and-introduction)?
- **Crossing water and cliffs:** settle infrastructure types and the limits of [supernatural traversal](#demonic-powers).
- **Why does deep water kill you?** Something in the lake? The patron? Cold? (Death text is placeholder.)
- **What does dying cost?** Right now you just respawn. Lost prayers? Patron displeasure?
- **Is the forest ever enterable?** Paths into it, clearings, things living in it?
- **Lighting baseline:** five proposals to pick from or mix (World tab of the debug menu): soft overcast (today's), storybook sun, painterly haze, moody gothic, pastel diorama. The times of day build on the pick.
- **Seamless interiors?** Today a door fades to a room built off the map. Lifting the roof and front walls in place would skip the fade but needs every interior to fit its house's footprint.
