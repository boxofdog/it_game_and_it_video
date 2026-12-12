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
- **Tone:** cozy on the surface, sinister underneath. Lots of flavor text (written by you).

### Tech already in place
- Orthographic iso camera, rotatable in 45° steps (Q / E). Angle, zoom and follow speed are tweakable in the Inspector.
- 3D renders at 1/3 resolution (640×360 at 1080p) with crisp nearest-neighbour upscaling.
  UI renders separately at full resolution so text stays sharp.
- Pixel-snapped camera with sub-pixel image sliding, so camera motion doesn't make the pixels shimmer.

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

- Who is the player character? Do they have a name or a species? (Animal villagers like *AC*, or something else?)
- What does a "day" look like? Real-time clock like *AC*, or in-game days like *Stardew*?
- Is there combat at all, or is it all social / economic pressure?
- What does the first patron look like, and what's his name?
- Is the village a single hand-built map, or partly generated?
