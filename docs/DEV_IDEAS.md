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
- A small white prayer wisp bubbles out of the villager's head and flies offscreen. The debt HUD immediately reflects the prayer credit (e.g. 5 prayers).
- Wishes can reference actual item IDs, displaying the item's exact name in distinct blue text (e.g. *Black and White Parquet Flooring* for a birthday). Fulfilling a wish through ordinary village activities yields a larger prayer credit (e.g. 100), potentially affecting devotion and relationships.
- Wishes may also concern relationships, reconciliation or other villagers. Competing wishes can create conflicts. Exact rewards and rules TBD.

## Patron candidates

- Explore woodland and hearth patrons after the Abyssal One.

## Patron interference
- A patron demands a follower’s zombification. If the player refuses, a nighttime cutscene shows the patron dragging a villager into its lair and transforming them.
- Preferentially target the villager the player talks to most. Restoring the victim to normal costs payment or additional debt. Exact conditions and costs TBD.

## Developer tools

- Explore state overrides, live eligibility traces and seeded dialogue logs with entry, state, candidate pool, chosen branch and repeats.

## Open design questions

- Which schedules, deadlines and social events should progress while the player is away? How should travel between time zones affect them?
- The Abyssal One's name, and how he "looks" (just bubbles? tentacles? an eye?)
- What do prayers look like as a resource? A number, physical objects, something stranger?
- How much of the final village and surrounding wilds should be procedural?
- Who is the hooded figure, story-wise? Why do they owe a demon?
- **Crossing water and cliffs:** bridges? ladders? a vaulting pole?
- **Why does deep water kill you?** Something in the lake? The patron? Cold? (Death text is placeholder.)
- **What does dying cost?** Right now you just respawn. Lost prayers? Patron displeasure?
- **Is the forest ever enterable?** Paths into it, clearings, things living in it?
