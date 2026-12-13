# Development milestones

Build in dependency order; validate each foundation before expanding scope. Test and extend saves incrementally. Future feature details remain subject to [design approval](WORKFLOW.md).

## M00 Prototype foundation

- [x] `BASE-01` Godot project and greybox village
- [x] `BASE-02` Camera-relative movement, sprint and controller bindings; no jumping
- [x] `BASE-03` Rotatable orthographic camera and pixel-snapped follow
- [x] `BASE-04` Low-resolution 3D rendering with separate full-resolution UI
- [x] `BASE-05` Tiny-globe visual curvature with flat physics
- [x] `BASE-06` Painted tile map, heights, ramps, cliffs, water and collision
- [x] `BASE-07` Seeded lake, shoreline and conifer forest with village exclusions
- [x] `BASE-08` Tree occlusion fade
- [x] `BASE-09` Wading, drowning, fade and respawn
- [x] `BASE-10` Runtime tile editing and terrain rebuild API
- [x] `BASE-11` Playtest foundation in Godot and record defects or acceptance

## Phase I — Animal Crossing Lite

### M01 Character foundation

Exit: satisfying player movement and a reusable character pipeline.

- [ ] `WORLD-01` Define final player appearance and model/animation workflow
- [ ] `CHAR-01` Model and texture one reusable body and the player in Blockbench.
- [ ] `CHAR-02` Standardize rig, body-part names, modular head and attachment points; start with one body type.
- [ ] `CHAR-03` Create idle, walk and run animations; prove reuse with a second character.
- [ ] `CHAR-04` Establish repeatable GLB import, character assembly and animation transitions in Godot.
- [ ] `CHAR-05` Tune movement, turning, collision and camera framing; owner approves movement feel in-game.

### M02 Interaction foundation

- [ ] `INT-01` Reusable interaction targeting, prompts and input lock during interactions.
- [ ] `SLICE-01` Interact with a placeholder villager
- [ ] `SLICE-02` Display dialogue and allow a player response
- [ ] `TEXT-01` Data-driven editable dialogue and item/patron text
- [ ] `TEXT-05` Content validation for missing IDs, conditions and references

### M03 First villager

- [ ] `SOC-01` Stable villager identities and configurable personality data
- [ ] `SOC-03` Persistent relationships, opinions, loyalty and fear
- [ ] `TEXT-02` Context conditions and variations keyed to relationships and events

### M04 Living village

Exit: a small village that functions without a cult.

- [ ] `PATRON-01` Decide how days, quotas, deadlines and prayer resources work
- [ ] `VILL-01` Implement world clock/calendar and expose state for debugging.
- [ ] `SOC-02` Daily schedules and navigation around village obstacles
- [ ] `QUAL-01` Versioned save/load for world, villagers, relationships and debt
- [ ] `VILL-02` Item definitions, basic inventory, give/receive gifts and preference-based reactions.
- [ ] `VILL-03` Equip/change clothing through shared character attachments.
- [ ] `ECON-01` Business owners, income and a basic economic model
- [ ] `VILL-04` Playtest a small village of 3–5 distinct NPCs with routines, relationships and ordinary interactions.

## Phase II — Cult and debt

### M05 Core gameplay loop

Exit: one complete recruit → pray → repay cycle.

- [ ] `SLICE-04` Place the Abyssal One's pond and receive patron dialogue
- [ ] `SLICE-03` Recruit a villager and persist membership for the session
- [ ] `SLICE-05` A recruited villager produces prayers; player can collect or credit them
- [ ] `SLICE-06` Track a prayer quota, submit payment and show the patron's response
- [ ] `PATRON-02` Debt progression and missed-payment consequences
- [ ] `PATRON-03` Define and implement the role of souls in repayment
- [ ] `SLICE-07` Playtest the complete talk → recruit → pray → repay loop

### M06 Cult management

- [ ] `SOC-04` Recruitment and indoctrination through distinct optional approaches
- [ ] `SOC-05` Benevolent and abusive interactions with meaningful consequences
- [ ] `PATRON-06` Follower roles, jobs and cult functions
- [ ] `CULT-01` Reusable scheduled gathering/attendance system; implement a ritual using it.
- [ ] `CULT-02` Design/paint cult uniforms using the clothing customization system.
- [ ] `SOC-08` Cult outfits influence followers and nonmembers differently

## Phase III — Systemic depth

### M07 Society and economy

- [ ] `SOC-06` Villager-to-villager relationships, gossip and reactions to events
- [ ] `SOC-07` Emergent interaction rules and reproducible simulation tests
- [ ] `ECON-02` Recruitment-based business contributions
- [ ] `ECON-03` Racketeering and extortion with economic and social consequences
- [ ] `ECON-04` Economic balance and viable alternatives to coercion
- [ ] `QUAL-02` Repeatable tests for social rules, economy and progression

### M08 World expansion

- [ ] `WORLD-04` Decide forest access, traversal options and death consequences
- [ ] `WORLD-05` Implement agreed building/terrain interactions beyond the pond
- [ ] `WORLD-02` Villager models, animation and cultist clothing assets
- [ ] `WORLD-03` Village props, buildings, environment art and audio

## Phase IV — Content and release

### M09 Content and progression

- [ ] `PATRON-04` Patron-specific demands, personalities, homes and perks
- [ ] `PATRON-05` Additional selectable patrons; woodland and hearth are ideas
- [ ] `PATRON-07` Zombie livestock cultists (mechanics TBD)
- [ ] `PATRON-08` Paths to freedom or deeper entrenchment and their endings
- [ ] `TEXT-03` Author villager identities, voices and flavor text
- [ ] `TEXT-04` Author patron dialogue, lore and narrative progression

### M10 Release readiness

- [ ] `WORLD-06` Final UI, readability and feedback for social and debt systems
- [ ] `QUAL-03` Regression playtest across input, camera, terrain and gameplay
- [ ] `QUAL-04` Balance, performance and accessibility review
- [ ] `QUAL-05` Export and validate a playable distribution build
