# Design Doc (living document)

> Owner of the vision: you. Claude keeps this file tidy and up to date as decisions get made.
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

### Tech already in place
- Orthographic iso camera, rotatable in 45° steps (Q / E). Angle, zoom and follow speed are tweakable in the Inspector.
- 3D renders at 1/3 resolution (640×360 at 1080p) with crisp nearest-neighbour upscaling.
  UI renders separately at full resolution so text stays sharp.
- Pixel-snapped camera with sub-pixel image sliding, so camera motion doesn't make the pixels shimmer.
- Tiny-globe curve: a vertex shader bends the whole world (purely visual; physics stays flat).
  Strength is the `World Curve Radius` slider on the IsoCamera. It's applied automatically to
  every normal material at runtime, so the editor stays flat and easy to build in.

### The tile world
- The world is a grid of **1 m tiles**, each with a **height level** (0 to 3) and a
  **ground type** (grass, path, sand, water, ramp). One level is 1.25 m tall.
- **Cliffs** form wherever levels meet and can't be climbed or walked off.
  **Ramps** are the only way up and down.
- **Water sits below ground level**, carved into whatever level it's on. Rivers on high
  ground spill down waterfalls.
- The island is painted as two PNGs in `assets/maps/` (see the README there).
- **The wilds are procedural** (seeded): the lake pushes in from one side with a noise-shaped
  shoreline, and the forest closes in on the rest with a ragged edge and lone stragglers.
  Both avoid the village (paths, ramps, cliffs, buildings).
- **The lake can be waded into**, but it shelves away from a pebbly shore and darkens as it
  deepens. **Go too deep and you die** (why: TBD!). You slow down as the water rises.
- Trees between the camera and the player dither away so you never lose sight of yourself.
- The grid can be edited live from code and rebuilt in well under a tenth of a second,
  ready for terraforming, pond placement, etc.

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

## Systems wishlist (from the pitch)

- [ ] **The debt:** the patron's demands, prayer quotas, consequences of falling behind
- [ ] **Prayer generation:** how followers produce prayers (and how you collect them)
- [ ] **Multiple starting patrons:** each with different demands, personalities and perks
- [ ] **Recruitment:** ways of converting villagers
- [ ] **Benevolence vs. subjugation:** treating followers kindly or cruelly, with lasting effects
- [ ] **Free yourself vs. entrench yourself:** the long arc / endings
- [ ] **Cultist outfits:** inspire loyalty in followers, alienate the "gentiles" (non-members)
- [ ] **Jobs / functions:** assigning followers roles
- [ ] **Zombie livestock cultists:** walking, shambling, useful(?)
- [ ] **Emergent interactions:** villagers reacting to each other, to you, to the cult
- [ ] **Flavor text everywhere:** dialogue, item descriptions, patron missives

## Suggested build order **(proposal)**

Big games get finished by building a *small complete loop* first, then widening it.

1. **Vertical slice loop:** walk around → talk to a villager → convert them → they pray →
   prayers fill the patron's quota → patron reacts. Ugly, but complete.
2. **Dialogue system** driven by text files you can edit yourself, no code needed.
3. **Villager brain:** daily routines, opinions of you and the cult (the start of emergence).
4. **The debt clock:** quotas, deadlines, consequences.
5. Then layer on: jobs, outfits, benevolence/subjugation, patrons, zombies...

## Open questions

- What does a "day" look like? Real-time clock like *AC*, or in-game days like *Stardew*? *(undecided)*
- The Abyssal One's name, and how he "looks" (just bubbles? tentacles? an eye?)
- What do prayers look like as a resource? A number, physical objects, something stranger?
- Is the village a single hand-built map, or partly generated?
- Who is the hooded figure, story-wise? Why do they owe a demon?
- **Crossing water and cliffs:** bridges? ladders? a vaulting pole?
- **Why does deep water kill you?** Something in the lake? The patron? Cold? (Death text is placeholder.)
- **What does dying cost?** Right now you just respawn. Lost prayers? Patron displeasure?
- **Is the forest ever enterable?** Paths into it, clearings, things living in it?
