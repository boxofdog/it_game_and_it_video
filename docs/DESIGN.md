# Game design

## Elevator pitch

<!-- source:pitch -->
<a id="shared-pitch"></a>

> An *Animal Crossing* × *Cult of the Lamb* **debt-em-up**. You owe your soul to a malevolent patron. Build a following in a small village, generate prayers and decide whether to free yourself or become more deeply entangled.

<!-- links -->
[Source · docs/DESIGN.md](DESIGN.md#shared-pitch) · [README.md](../README.md#shared-pitch)
<!-- /shared -->

## Look & feel

- Cozy on the surface, sinister underneath. Pressure is social, spiritual and economic. No combat.
- A Pacific Northwest clearing surrounded by looming conifers and a dark lake. Mossy greens, timber cabins and no deciduous trees.
- Real light, not grading: the sun crosses east to west (long shadows morning and dusk, high and white at noon) as a warm key over cool shade, with neutral grading and little fog; at night, cool moonlight and warm lanterns. Everything casts real shadows, and every soft edge of light dithers in pixels.
- Late night until 10:00, a blue-grey, near-shadowless blanket of cloud (dewy at dawn, lanterns lit) that then breaks up and burns off by early afternoon; dusk goes golden, orange, pink, purple; thin pixelly ground mist at night and early morning parts round whoever walks through it (proposal: looks, mist amount, refill time).
- Isometric framing inspired by *A Short Hike*, *Animal Crossing* and *Lil Gator Game*. The world rolls over a tiny-globe horizon while physics stays flat. As the camera rises overhead, the live world itself becomes the map.
- Faceted, low-resolution 3D with crisp pixels, three bands of light and thin dark outlines. Keep UI text sharp. The same picture on every screen: about 480 rows of game pixels (owner's pick, the crisper look), each an even block of screen pixels (3× at 1440p: 853×480). The UI scales to match.
- A bigger screen shows bigger pixels, never more world; wider ones see further to the sides. Borderless window by default. The frame rate follows the monitor, such as 120 on a 120 Hz screen.
- Proposed shadows follow the ground beneath each character, including stairs and water. The environment retains sun shadows.
- Each press does one thing. Menus consume their inputs. Placement needs a fresh press after preview. Hold to choose an ability or tap to repeat the last successful cast. Abilities only work outdoors.
- No player jump. Ramps and stairs connect elevations. Other crossings remain [open](DEV_IDEAS.md#open-design-questions).

## Characters

The Imp has a faceted black void for a head, cream pill eyes that glow at night, a purple rim, smoke hair and a priest’s collar. His void limbs glow at the edges. The temporary waist-length coat matches his collar and keeps its dark outline. The hooded figure remains a placeholder.

- Smoke forms a soft tuft at rest, streams back at speed and trails head motion. It is pitch-black ink with a ragged, dithered purple outline (owner's pick). No hairline: it runs straight into his black skin, one shape from every side.
- Keep a round, soft belly and seat, short pegs, ball fists and flexible arms that hold their thickness. Hands can touch the head without passing through it.
- Villagers share the Imp’s anatomy and movement. Species vary through heads, ears, tails and antlers. Void effects belong to the Imp alone. See [model conventions](../assets/models/README.md).

### Movement proposals for owner review

- Creep on tiptoe, skip at a walk and scurry forward at a sprint. Carry the step through speed changes. Dip before accelerating and finish a walking step before settling.
- Let eyes lead a gentle head turn. Mouse and right stick control gaze independently of travel. A cursor left still for 4 seconds, or moved off the window, lets go and he looks where he is going. Screen height guides pitch. Ease gaze back toward travel for nearby or rear targets.
- Patter around from rest and bank through curves. Skid after a sustained sprint. Hop through a hairpin or pivot on one peg and scramble out of a full reversal. A late second key (or both briefly held) still counts as a reversal, and the spin runs from the skid straight into the stride.
- Shorten uphill steps, lean back downhill and clamber up stairs on all fours. A fast descent can become a seated slide. Carry momentum onto flat ground as hips rise, spine unrolls and head follows.
- Emphasize weight through springy follow-through. Whatever turns a character where it stands, its feet step round. Repeated turns spread the arms. Frantic reversals provoke a squinting shake and a puff of smoke.
- Idle fidgets lead to five spaced-out tries for your attention: hopeful wave, puzzled head tilt, insistent wave, fed-up stare, then a frantic two-arm wave and a sad slump. Last, he flops on his back like a starfish and looks up until steered, then gets up as from a tumble (after an hour: a glare at the camera, then slowly).
- Keep expressions readable. A blink waits until the expression clears.

### Villager and physics proposals for owner review

- A live villager wanders near home, pauses, notices the Imp and turns toward him. The Imp can nudge them aside.
- After a tumble, spread the arms and roll steadily onto one side, then face down. Brace on both hands, draw the pegs under the body, push up and catch the overshoot with a step.
- A subjugated villager goes floppy. Its spine sways with starts and stops, bending without folding. Its arms hang slack as it trudges its usual paths. Its eyes stay wide apart, white circles ringed in the Imp’s purple. Only villagers can be subjugated. Sway strength and eye size are proposals.
- Being subjugated (proposal) hurls the villager back unless static. Its dark eyes splay as it freezes. It rises slowly, facing the Imp. Its limbs wrench, neck snaps back and body convulses. The head spins nine times. Dark streaks turn white with purple rims and settle into circles. It goes limp and sinks.
- Subjugating (proposal) starts with the Imp planting his feet and twisting into a one-arm shove. He holds, lifts and brings the other arm up. His hair stands up. His gaze follows the lift. He recoils and shakes at the neck snap, pitches forward during the spin and relaxes as it sinks. As it comes down he grins and claps, arms out front, bobbing with each clap, a moment past the landing.
- Cleansing (proposal) frees a subjugated villager: its head snaps back as if shot and it drops into a ragdoll, arms flopping out. On its back it looks up and blinks twice; behind the second blink its own eyes return. Then it gets up as from any tumble. See [Cleanse](DEV_IDEAS.md#demonic-powers).
- A subjugated villager twitches: the head snaps to odd cocks and twists on its ball joint, the torso jerks and an arm flicks, and now and then one eye winces half-shut from the bottom (proposal: rates and reach).
- Repeated tumbles can provoke the Imp’s tantrum. He faces the camera, stomps and shakes until a plume escapes. During the grump he scowls, stomps low with trembling fists and cannot sprint. Increased smoke is provisional. Keep the owner’s prone recovery and grumpy stomp. Review pose and pace using the [ragdoll and animation sources](TECHNICAL.md#characters).

## World continuity

The village follows local real time. Terrain changes and placed objects persist. Measure absence independently of debug clock adjustments. [Offline consequences remain open](DEV_IDEAS.md#open-design-questions).

**Placement proposal.** The Imp channels a translucent purple preview with trembling hands, narrowed eyes and flaring smoke. He shuffles in place to face it. Blocked tiles turn red. On confirmation the object lands with a thunk and a wobble as he recoils and exhales.

**Interior proposal.** The action button at a door dips to black and opens on a cutaway room, its near walls hidden. A wisp splats on the door, soaks through, pours down its inside, and the Imp oozes out of the puddle. Indoors is flat, lit by the room. The doormat leads out. A [seamless way in](DEV_IDEAS.md#open-design-questions) is open.

**Structure placement proposal.** For houses, bridges and the patron's pond, the camera rises to a nearly top-down isometric view. The Imp hides and there is no reach limit.

- Movement controls pan the map. Tilt springs back on release. See [placement controls](TECHNICAL.md#world-and-saves).
- A sunken structure's ghost shows through the ground as a hole.
- On confirmation the hole is cut into the terrain and the water wells up. If it lands where the Imp stood, he steps aside.
- Villagers keep wandering but look up at the camera, like Miis looking up at you. Standing still, they turn to face it.
- If only villagers are in the way, confirming shoos them. They whip round to stare up, jump a little with eyes wide, then look down and scurry clear. Confirm again to place it. A Static villager won't budge.

## Villager continuity and housing

<!-- source:continuity -->
<a id="shared-continuity"></a>

> - One identity per save survives changes of residence, appearance, condition and cult membership.
> - Moving away, returning and reloading preserve relationships and shared memories, including friendships, grudges and reasons for departure.
> - Any resident can attain their ideal home. Allow moving, upgrading, replacing and refurnishing an occupied house regardless of arrival order.

<!-- links -->
[Source · docs/DESIGN.md](DESIGN.md#shared-continuity) · [data/villagers/README.md](../data/villagers/README.md#shared-continuity)
<!-- /shared -->

## Patrons

Choose a starting patron with distinct demands, a home, personality and voice. Placing the Abyssal One’s pond is the first act of devotion. The patron bubbles, grumbles and speaks through text. Villagers fear it unless they belong to the cult.

## Scope

Ordinary village life comes first. Cult mechanics reuse social interactions, clothing, gifts and gatherings. See [open questions](DEV_IDEAS.md#open-design-questions).

<!-- mirror:production-goal -->
<a id="shared-production-goal"></a>

> Build a complete playable game with representative content before full production. By the end of Phase IV, adding compatible assets or writing should require no gameplay code changes.

<!-- links -->
[Source · docs/MILESTONES.md](MILESTONES.md#shared-production-goal) · [docs/DESIGN.md](DESIGN.md#shared-production-goal)
<!-- /shared -->
