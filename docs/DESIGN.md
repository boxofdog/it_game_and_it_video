# Design Doc (living document)

> Owner of the vision: you. This file is the authority for creative decisions; maintain it as decisions get made.
> Anything marked **(proposal)** is Claude's suggestion and isn't decided until you say so.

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
- **Characters:** everyone is stubby. Villagers are animals.
- **Player (for now):** a little hooded figure.
- **No combat.** All pressure is social, spiritual and economic.
- **No jumping.** Ramps (and later, maybe bridges/ladders) are how you get around.
- **Tone:** cozy on the surface, sinister underneath. Lots of flavor text (written by you).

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

## Scope and milestones

The following is a synchronized view of the [milestone registry](MILESTONES.md). Future work is a proposed planning breakdown, not a final feature commitment. The first complete gameplay loop is the proposed next target. See [documentation workflow](WORKFLOW.md) for editing rules.

<!-- milestones:start -->
**Progress: 10/54 tasks implemented.**

Toggle a checkbox here or in another milestone view; sync propagates the change.

### BASE — Playable world foundation (10/11)

Prototype implementation, not final polish or independently verified playtesting.

- [x] `BASE-01` Godot project and greybox village <!-- milestone:BASE-01 -->
- [x] `BASE-02` Camera-relative movement, sprint and controller bindings; no jumping <!-- milestone:BASE-02 -->
- [x] `BASE-03` Rotatable orthographic camera and pixel-snapped follow <!-- milestone:BASE-03 -->
- [x] `BASE-04` Low-resolution 3D rendering with separate full-resolution UI <!-- milestone:BASE-04 -->
- [x] `BASE-05` Tiny-globe visual curvature with flat physics <!-- milestone:BASE-05 -->
- [x] `BASE-06` Painted tile map, heights, ramps, cliffs, water and collision <!-- milestone:BASE-06 -->
- [x] `BASE-07` Seeded lake, shoreline and conifer forest with village exclusions <!-- milestone:BASE-07 -->
- [x] `BASE-08` Tree occlusion fade <!-- milestone:BASE-08 -->
- [x] `BASE-09` Wading, drowning, fade and respawn <!-- milestone:BASE-09 -->
- [x] `BASE-10` Runtime tile editing and terrain rebuild API <!-- milestone:BASE-10 -->
- [ ] `BASE-11` Playtest foundation in Godot and record defects or acceptance <!-- milestone:BASE-11 -->

### SLICE — First complete gameplay loop (0/7)

Proposed next milestone: one villager, one patron, one meaningful debt cycle. Placeholder art is fine.

- [ ] `SLICE-01` Interact with a placeholder villager <!-- milestone:SLICE-01 -->
- [ ] `SLICE-02` Display dialogue and allow a player response <!-- milestone:SLICE-02 -->
- [ ] `SLICE-03` Recruit a villager and persist membership for the session <!-- milestone:SLICE-03 -->
- [ ] `SLICE-04` Place the Abyssal One's pond and receive patron dialogue <!-- milestone:SLICE-04 -->
- [ ] `SLICE-05` A recruited villager produces prayers; player can collect or credit them <!-- milestone:SLICE-05 -->
- [ ] `SLICE-06` Track a prayer quota, submit payment and show the patron's response <!-- milestone:SLICE-06 -->
- [ ] `SLICE-07` Playtest the complete talk → recruit → pray → repay loop <!-- milestone:SLICE-07 -->

### SOC — Villagers and social simulation (0/8)

Expand the slice into reusable social systems; exact rules remain design decisions.

- [ ] `SOC-01` Stable villager identities and configurable personality data <!-- milestone:SOC-01 -->
- [ ] `SOC-02` Daily schedules and navigation around village obstacles <!-- milestone:SOC-02 -->
- [ ] `SOC-03` Persistent relationships, opinions, loyalty and fear <!-- milestone:SOC-03 -->
- [ ] `SOC-04` Recruitment and indoctrination through distinct optional approaches <!-- milestone:SOC-04 -->
- [ ] `SOC-05` Benevolent and abusive interactions with meaningful consequences <!-- milestone:SOC-05 -->
- [ ] `SOC-06` Villager-to-villager relationships, gossip and reactions to events <!-- milestone:SOC-06 -->
- [ ] `SOC-07` Emergent interaction rules and reproducible simulation tests <!-- milestone:SOC-07 -->
- [ ] `SOC-08` Cult outfits influence followers and nonmembers differently <!-- milestone:SOC-08 -->

### PATRON — Patrons, debt and cult progression (0/8)

Extend the prototype debt loop; details such as soul accounting remain open.

- [ ] `PATRON-01` Decide how days, quotas, deadlines and prayer resources work <!-- milestone:PATRON-01 -->
- [ ] `PATRON-02` Debt progression and missed-payment consequences <!-- milestone:PATRON-02 -->
- [ ] `PATRON-03` Define and implement the role of souls in repayment <!-- milestone:PATRON-03 -->
- [ ] `PATRON-04` Patron-specific demands, personalities, homes and perks <!-- milestone:PATRON-04 -->
- [ ] `PATRON-05` Additional selectable patrons; woodland and hearth are ideas <!-- milestone:PATRON-05 -->
- [ ] `PATRON-06` Follower roles, jobs and cult functions <!-- milestone:PATRON-06 -->
- [ ] `PATRON-07` Zombie livestock cultists (mechanics TBD) <!-- milestone:PATRON-07 -->
- [ ] `PATRON-08` Paths to freedom or deeper entrenchment and their endings <!-- milestone:PATRON-08 -->

### ECON — Village economy and businesses (0/4)

Optional economic routes from the pitch; details and balancing TBD.

- [ ] `ECON-01` Business owners, income and a basic economic model <!-- milestone:ECON-01 -->
- [ ] `ECON-02` Recruitment-based business contributions <!-- milestone:ECON-02 -->
- [ ] `ECON-03` Racketeering and extortion with economic and social consequences <!-- milestone:ECON-03 -->
- [ ] `ECON-04` Economic balance and viable alternatives to coercion <!-- milestone:ECON-04 -->

### TEXT — Dialogue, narrative and content tools (0/5)

Creative text remains authored by the owner; reusable code handles selection and delivery.

- [ ] `TEXT-01` Data-driven editable dialogue and item/patron text <!-- milestone:TEXT-01 -->
- [ ] `TEXT-02` Context conditions and variations keyed to relationships and events <!-- milestone:TEXT-02 -->
- [ ] `TEXT-03` Author villager identities, voices and flavor text <!-- milestone:TEXT-03 -->
- [ ] `TEXT-04` Author patron dialogue, lore and narrative progression <!-- milestone:TEXT-04 -->
- [ ] `TEXT-05` Content validation for missing IDs, conditions and references <!-- milestone:TEXT-05 -->

### WORLD — Art, world and presentation (0/6)

Replace placeholders and settle world decisions without expanding scope by default.

- [ ] `WORLD-01` Define final player appearance and model/animation workflow <!-- milestone:WORLD-01 -->
- [ ] `WORLD-02` Villager models, animation and cultist clothing assets <!-- milestone:WORLD-02 -->
- [ ] `WORLD-03` Village props, buildings, environment art and audio <!-- milestone:WORLD-03 -->
- [ ] `WORLD-04` Decide forest access, traversal options and death consequences <!-- milestone:WORLD-04 -->
- [ ] `WORLD-05` Implement agreed building/terrain interactions beyond the pond <!-- milestone:WORLD-05 -->
- [ ] `WORLD-06` Final UI, readability and feedback for social and debt systems <!-- milestone:WORLD-06 -->

### QUAL — Persistence, testing and release readiness (0/5)

Proposed cross-cutting work; begin testing alongside features rather than only at release.

- [ ] `QUAL-01` Versioned save/load for world, villagers, relationships and debt <!-- milestone:QUAL-01 -->
- [ ] `QUAL-02` Repeatable tests for social rules, economy and progression <!-- milestone:QUAL-02 -->
- [ ] `QUAL-03` Regression playtest across input, camera, terrain and gameplay <!-- milestone:QUAL-03 -->
- [ ] `QUAL-04` Balance, performance and accessibility review <!-- milestone:QUAL-04 -->
- [ ] `QUAL-05` Export and validate a playable distribution build <!-- milestone:QUAL-05 -->
<!-- milestones:end -->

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
