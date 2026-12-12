# Development milestones

Proposed scope and order. Verify completion per [workflow](WORKFLOW.md).

## BASE — Playable world foundation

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
- [ ] `BASE-11` Playtest foundation in Godot and record defects or acceptance

## SLICE — First complete gameplay loop

One villager, one patron, one debt cycle; placeholder art is fine.

- [ ] `SLICE-01` Interact with a placeholder villager
- [ ] `SLICE-02` Display dialogue and allow a player response
- [ ] `SLICE-03` Recruit a villager and persist membership for the session
- [ ] `SLICE-04` Place the Abyssal One's pond and receive patron dialogue
- [ ] `SLICE-05` A recruited villager produces prayers; player can collect or credit them
- [ ] `SLICE-06` Track a prayer quota, submit payment and show the patron's response
- [ ] `SLICE-07` Playtest the complete talk → recruit → pray → repay loop

## SOC — Villagers and social simulation

- [ ] `SOC-01` Stable villager identities and configurable personality data
- [ ] `SOC-02` Daily schedules and navigation around village obstacles
- [ ] `SOC-03` Persistent relationships, opinions, loyalty and fear
- [ ] `SOC-04` Recruitment and indoctrination through distinct optional approaches
- [ ] `SOC-05` Benevolent and abusive interactions with meaningful consequences
- [ ] `SOC-06` Villager-to-villager relationships, gossip and reactions to events
- [ ] `SOC-07` Emergent interaction rules and reproducible simulation tests
- [ ] `SOC-08` Cult outfits influence followers and nonmembers differently

## PATRON — Patrons, debt and cult progression

- [ ] `PATRON-01` Decide how days, quotas, deadlines and prayer resources work
- [ ] `PATRON-02` Debt progression and missed-payment consequences
- [ ] `PATRON-03` Define and implement the role of souls in repayment
- [ ] `PATRON-04` Patron-specific demands, personalities, homes and perks
- [ ] `PATRON-05` Additional selectable patrons; woodland and hearth are ideas
- [ ] `PATRON-06` Follower roles, jobs and cult functions
- [ ] `PATRON-07` Zombie livestock cultists (mechanics TBD)
- [ ] `PATRON-08` Paths to freedom or deeper entrenchment and their endings

## ECON — Village economy and businesses

- [ ] `ECON-01` Business owners, income and a basic economic model
- [ ] `ECON-02` Recruitment-based business contributions
- [ ] `ECON-03` Racketeering and extortion with economic and social consequences
- [ ] `ECON-04` Economic balance and viable alternatives to coercion

## TEXT — Dialogue, narrative and content tools

- [ ] `TEXT-01` Data-driven editable dialogue and item/patron text
- [ ] `TEXT-02` Context conditions and variations keyed to relationships and events
- [ ] `TEXT-03` Author villager identities, voices and flavor text
- [ ] `TEXT-04` Author patron dialogue, lore and narrative progression
- [ ] `TEXT-05` Content validation for missing IDs, conditions and references

## WORLD — Art, world and presentation

- [ ] `WORLD-01` Define final player appearance and model/animation workflow
- [ ] `WORLD-02` Villager models, animation and cultist clothing assets
- [ ] `WORLD-03` Village props, buildings, environment art and audio
- [ ] `WORLD-04` Decide forest access, traversal options and death consequences
- [ ] `WORLD-05` Implement agreed building/terrain interactions beyond the pond
- [ ] `WORLD-06` Final UI, readability and feedback for social and debt systems

## QUAL — Persistence, testing and release readiness

- [ ] `QUAL-01` Versioned save/load for world, villagers, relationships and debt
- [ ] `QUAL-02` Repeatable tests for social rules, economy and progression
- [ ] `QUAL-03` Regression playtest across input, camera, terrain and gameplay
- [ ] `QUAL-04` Balance, performance and accessibility review
- [ ] `QUAL-05` Export and validate a playable distribution build
