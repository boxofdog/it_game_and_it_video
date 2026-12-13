# Design Doc (living document)

## Elevator pitch

An *Animal Crossing* × *Cult of the Lamb* **debt-em-up**. You owe your soul to a malevolent
patron demon who demands loyalty and prayers from his followers. You arrive at a small village
and use whatever means you have to build a cult following and generate prayers for your
patron... while choosing whether to **free yourself from** his will or **entrench yourself in** it.

## Look & feel

- **Camera:** isometric, cozy-game framing (refs: *A Short Hike*, *Animal Crossing*, *Lil Gator Game*).
- **Render:** medium-poly 3D, rendered at low resolution and scaled up for a pixelly look.
- **World shape:** a "tiny globe" like *Animal Crossing*: the world rolls away over a horizon
  as you walk up the screen, so heading north feels a little like walking downhill.
- **Setting:** Pacific Northwest. A village in a clearing, hemmed in by a **looming conifer
  forest** and a **large, dark lake**. Overcast skies, mist, mossy greens, timber cabins.
  No deciduous trees.
- **Characters:** stubby anthropomorphic animals; shared body/rig conventions with species-specific heads, tails, ears and antlers. Add body sizes as needed. PNW species ideas: elk, beavers, raccoons; fishbowl-headed fish villagers (idea).
- **Player (for now):** a little hooded figure.
- **No combat.** All pressure is social, spiritual and economic.
- **No jumping.** Ramps (and later, maybe bridges/ladders) are how you get around.
- **Tone:** cozy on the surface, sinister underneath. Lots of flavor text.

Technical implementation details live in [TECHNICAL.md](TECHNICAL.md).

## Patrons

You choose a starting patron. Each one has its own demands, home, personality and voice.

### The Abyssal One (first patron, name TBD)
- Lives in a **pond you must place on the map**. Placing it is your first act of devotion.
- Bubbles and grumbles from the water; speaks to you through text.
- **Villagers are afraid of it** unless they're cultists.

### Future patron ideas
- A **woodland** patron
- A **hearth** patron
- ...more to come

## Scope

Build a small cozy village first; cult mechanics extend its ordinary social, clothing, gifting and gathering systems. Uniform painting and rituals are planned; exact rules remain open.

[Milestones](MILESTONES.md) contains the full proposed implementation roadmap. See [workflow](WORKFLOW.md) for decision ownership.

## Open questions

- What does a "day" look like? Real-time clock like *AC*, or in-game days like *Stardew*? *(undecided)*
- The Abyssal One's name, and how he "looks" (just bubbles? tentacles? an eye?)
- What do prayers look like as a resource? A number, physical objects, something stranger?
- The prototype uses a hand-painted village and generated wilds. How much of the final village should be procedural?
- Who is the hooded figure, story-wise? Why do they owe a demon?
- **Crossing water and cliffs:** bridges? ladders? a vaulting pole?
- **Why does deep water kill you?** Something in the lake? The patron? Cold? (Death text is placeholder.)
- **What does dying cost?** Right now you just respawn. Lost prayers? Patron displeasure?
- **Is the forest ever enterable?** Paths into it, clearings, things living in it?
