# Design Doc (living document)

## Elevator pitch

An *Animal Crossing* × *Cult of the Lamb* **debt-em-up**. You owe your soul to a malevolent
patron demon who demands loyalty and prayers from his followers. You arrive at a small village
and use whatever means you have to build a cult following and generate prayers for your
patron... while choosing whether to **free yourself from** his will or **entrench yourself in** it.

## Look & feel

- **Camera:** isometric, cozy-game framing (refs: *A Short Hike*, *Animal Crossing*, *Lil Gator Game*). Standing still a few seconds, the view drifts slowly and slightly, like a camera held at rest, gliding only (never turning, so the pixels don't shimmer), and settles back the moment you move (proposal, awaiting owner review: 4 s still, eases in over 4 s, wanders up to about 0.3 m).
- **Render:** low-poly toon 3D, rendered at low resolution and scaled up for a pixelly look. Everything is lit flat per facet in three hard bands, and characters get a dark one-pixel outline round their own shape, closed under the feet, and only that: the world's lines never touch them. The world (props, buildings, cliffs, stairs, banks, trees) gets a dark one-pixel line wherever its surfaces fold or one thing stands in front of another, drawn from the picture as a whole so pieces built from several parts read as one shape (the lines on cliffs, stairs, banks and trees are a proposal, awaiting owner review). Characters (proposal, awaiting owner review) cast no sun shadow; each gets a round contact shadow right under the feet instead (warm shade, dithered pixel rim) that reads as theirs from every camera angle, projected straight down so it drapes over stair edges and risers like a real shadow, and on the water when wading; the world keeps its real shadows.
- **World shape:** a "tiny globe" like *Animal Crossing*: the world rolls away over a horizon
  as you walk up the screen, so heading north feels a little like walking downhill.
- **Setting:** Pacific Northwest. A village in a clearing, hemmed in by a **looming conifer
  forest** and a **large, dark lake**. Overcast skies, mist, mossy greens, timber cabins.
  No deciduous trees.
- **Characters:** stubby anthropomorphic animals; shared body/rig conventions with species-specific heads, tails, ears and antlers. Add body sizes as needed; see [species and body variants](DEV_IDEAS.md#characters-and-village-life).
- **Player (for now):** the Imp, the owner's character model: a big round (faceted) head that is a boundless void (owner's pick: unlit black with a purple "event horizon" rim) with cream pill eyes and hair made of smoke (soft dithered puffs, black, flaring purple, slowly so it never grates: every several seconds a strand slowly lights up purple out along its tips, pops a couple of purple puffs off that drift lazily away and dissipate like smoke, and goes back to black, more often when he's worked up (proposal), like the original wisps, riding unseen strands), rising off the crown, sides and back: a short, soft tuft standing still that streams out longer and sweeps further back the faster he goes, and trails his head's every wobble, overshooting and settling like the rest of him; a priest's collar (a small dark ring with a white tab) tucked up under it, though he has no neck; a soft body (the void too, black with the same purple rim glow lighting the edges of his limbs, and a purple outline round the void bits so his limbs read; his clothes keep the usual dark outline) with a round tummy and bum (both soft: they jiggle as he moves and squash when he sits) flowing into short peg legs, noodle arms with ball fists; untextured. Placeholder coat: the colour of his collar, down to just below the waist with sleeves to the wrist, moving with him (it is his body's surface, skinned the same). The hooded figure remains as a placeholder visual. Gait (proposal, awaiting owner review): hand-made and playful; his short legs skip along (a short contact, then a little float) with swinging noodle arms, waddling hips and a wobbling head; the sprint scurries faster with a forward lean. At a gentle push he creeps instead (a tiptoe, arms tucked up), never a slow-motion walk; creep, walk and sprint hand over to each other mid-stride without a hitch, keeping his step and easing the cadence across. Letting go of a walk, he finishes his step, bringing the back foot up beside the other, and rocks to a settle with his arms swinging on forward and dangling. Asked to turn sharply from a standstill he patters round on the spot in quick little steps (a hop for a half turn) before setting off, and on any turn his head leads, looking into it before his body follows (never pulling his eyes off a cursor they're locked on). His forearms are noodles: each bends along its length on springs, so a swing ripples down to the fist, wobbles and settles. He dips before setting off and stretches as he speeds up; easing off and then speeding back up (sprint let go and pressed again, or the stick eased back and pushed again) gives the same little dip, then he tucks forward, his back curling and his head nodding down, driving back up to speed; his back curls in three parts (lower back, midsection, traps) and his head turns on its own limited gimbal (looking up, down, side to side, tilting) and his eyes roam over the void of his head: he looks at whatever is under the mouse (or along the right stick) wherever he's going, up and down as well as round (proposal: up and down go by the screen, so with the cursor or the stick above his head he looks up and below it down, whichever way he's facing; his eyes do most of it, his head tilting part way): his eyes lock onto it and glide after it (never snapping), sitting over toward it in his face, and his head turns about half way, more when the eyes run out of room; with the cursor over his head, close by or round behind him he eases back to looking where he's going; letting go of a sprint skids him to a stop with a wobbly settle; a hairpin at a sprint (turning about 100–150°) spins him round on his inside peg with an awkward little hop, leaning hard into it with his outside leg kicked out and an arm flung wide, and he pushes off the new way keeping most of his speed; fully reversing a sprint (150° or more) skids, pivots round on one peg (leaning away, free leg kicked out, arms out, head whipping round first) and scrambles off with a few frantic steps. Hard stops only follow a sustained sprint, which builds up over about half a second. He banks into curves, more at a sprint. Uphill he leans in with quicker, shorter steps and slows a little; downhill he leans back and speeds up; the stair steps are big for him, so he bends over and clambers up them on all fours. Sprinting downhill too fast trips him onto his back; he slides down pressed against the slope at its grade and, just past the slope, scrambles back up onto his feet with a few quick gather steps and runs on without losing speed; his hips pop up first and his back unrolls slowly after them, still bent back as his feet gather under him, his head trailing, then whipping over into a big forward nod and rocking back upright as he runs on (proposal). His noodle arms curve like rubber hose and keep their thickness however they bend: limbs, never ribbons; each is a separate round piece on a ball joint at the top corner of his torso (owner-marked), so it swivels there whole like a doll's arm, leaving the torso through the same round socket at any angle instead of folding at the shoulder; his hands can touch his head (a scratch) but never pass through it. He blinks every few seconds (now and then a double blink), as his head whips round, and screws his eyes shut through a sneeze; villagers blink the same way. Squash and stretch stay slow and springy, and his heavy head and noodle arms follow through on every move: they lag, overshoot and settle. Spinning round and round, sustained and deliberate (the stick circled for a couple of seconds, or WASD pressed in turn briskly, about four keys a second; one circle, a lazier round or an ordinary curve isn't enough) he flings his arms out like a little kid, held out stiff with the forearms flopping: they start low and climb as he picks up momentum, drift down a little and back up as he goes round, and drop as he winds down (proposal). Frantic left-right spamming makes them sway harder and harder until he stops to shake it off with an involuntary shiver (no visible meter), flinging a cloud of smoke off his head. Left alone he fidgets on a steady rhythm, each fidget once in a shuffled order, slowly and at length since he's only waiting: scratches his head (void off-gassing from it), sneezes (a long wind-up, a sharp choo and a puff of void), turns his hand over and admires his nails, dusts himself off with both hands, twists about like a little kid with his floppy arms swinging round front and back. Last of all, after every fidget, he turns to the camera and waves his whole arm, then waves harder, then flags you down with both arms like waving at a plane: wiping them side to side overhead with the forearms whipping round after, hopping and squashing at each end, leaning into it with his head lolling after, building to one big excited jump; after that he just stands and waits until you move, which starts it all over. Timings (20 s still before the first fidget, 20 s from the end of each to the next, and to the wave, so the wave comes after about 2½ minutes) are proposals, awaiting owner review.
- **Villagers (template):** the player's body, rig and every clip with a plain orb head (blank clay, dark blinking eyes, no collar, no mouse-look); the owner sculpts animal heads on `villager_skull.blend` and Claude rigs them onto it ([models README](../assets/models/README.md)).
- **Villager behaviour for now (proposal, awaiting owner review):** a live villager potters about within a few metres of home, strolling to a spot, pausing 4–9 s, strolling on; when the Imp comes within 3 m it looks at him, and standing still it turns to face him. The Imp walking into a villager shoves it along. Anyone can go limp as a ragdoll (a floppy heap under physics) and get back up where they landed: for now only from the debug menu, ready for knockdowns later.
- **No combat.** All pressure is social, spiritual and economic.
- **No jumping.** Ramps and stairs are how you get around; future traversal options are in [development ideas](DEV_IDEAS.md#open-design-questions).
- **Tone:** cozy on the surface, sinister underneath. Lots of flavor text.

Technical implementation details live in [TECHNICAL.md](TECHNICAL.md).

## Villager continuity and housing

- **One identity per save.** Once you meet a villager, every future encounter or invitation
  brings back that same individual, however long they've been away. Their identity survives
  changes in residence, appearance, physical condition and cult membership.
- **Shared history lasts.** Moving away, returning or reloading a save never resets a
  villager's memories or relationships with you or other villagers. Friendships and grudges
  can evolve through play. Inviting someone back doesn't erase why they left.
- **Every villager can have their ideal home.** You can move a villager, upgrade or replace
  their house, and change its furnishings while they live in the village. A first arrival
  in a starter cabin can eventually have the same home and interior options they'd have
  had arriving late in the game, without moving away and coming back.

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

Prove the complete game with representative content before scaling up writing and art. [Milestones](MILESTONES.md) describe playable checkpoints and [Features](FEATURES.md) tracks implementation dependencies. See [workflow](WORKFLOW.md) for decision ownership.

## Open questions

See [development ideas](DEV_IDEAS.md#open-design-questions).
