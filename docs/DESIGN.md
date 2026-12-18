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
- A Pacific Northwest clearing surrounded by looming conifers and a dark lake. Overcast light, mist, mossy greens, timber cabins and no deciduous trees.
- Isometric framing inspired by *A Short Hike*, *Animal Crossing* and *Lil Gator Game*. The world rolls over a tiny-globe horizon while physics stays flat.
- Faceted, low-resolution 3D with crisp pixels, three bands of light and thin dark outlines. Keep UI text sharp.
- The same picture on every screen: about 480 rows of game pixels (owner's pick, the crisper look), each an even block of screen pixels (3× at 1440p: 853×480). The UI scales to match.
- A bigger screen shows bigger pixels, never more world; wider ones see further to the sides.
- Borderless window by default. The frame rate follows the monitor, such as 120 on a 120 Hz screen.
- Proposed shadows follow the ground beneath each character, including stairs and water. The environment retains sun shadows.
- No player jump. Ramps and stairs connect elevations. Other crossings remain [open](DEV_IDEAS.md#open-design-questions).

## Characters

The Imp has a faceted black void for a head, cream pill eyes, a purple rim, smoke hair and a priest’s collar. His void limbs glow at the edges. The temporary waist-length coat matches his collar and keeps its dark outline. The hooded figure remains a placeholder.

- Smoke forms a soft tuft at rest, streams back at speed and trails head motion. Purple flares swell into hollow rings and dissolve gently.
- Keep a round, soft belly and seat, short pegs, ball fists and flexible arms that hold their thickness. Hands can touch the head without passing through it.
- Villagers share the Imp’s anatomy and movement. Species vary through heads, ears, tails and antlers. Void effects belong to the Imp alone. See [model conventions](../assets/models/README.md).

### Movement proposals for owner review

- Creep on tiptoe, skip at a walk and scurry forward at a sprint. Carry the step through speed changes. Dip before accelerating and finish a walking step before settling.
- Let eyes lead a gentle head turn. Mouse and right stick control gaze independently of travel. A cursor left still for 4 seconds, or moved off the window, lets go and he looks where he is going. Screen height guides pitch. Ease gaze back toward travel for nearby or rear targets.
- Patter around from rest and bank through curves. Skid after a sustained sprint. Hop through a hairpin or pivot on one peg and scramble out of a full reversal. A late second key (or both briefly held) still counts as a reversal, and the spin runs from the skid straight into the stride.
- Shorten uphill steps, lean back downhill and clamber up stairs on all fours. A fast descent can become a seated slide. Carry momentum onto flat ground as hips rise, spine unrolls and head follows.
- Emphasize weight through springy follow-through. Repeated turns spread the arms. Frantic reversals provoke a squinting shake and a puff of smoke.
- Idle scratches, sneezes, nail checks, dusting and twists culminate in an increasingly desperate two-arm wave and a jump. Wait quietly afterward until the player moves.
- Keep expressions readable. A blink waits until the expression clears.

### Villager and physics proposals for owner review

- A live villager wanders near home, pauses, notices the Imp and turns toward him. The Imp can nudge them aside.
- After a tumble, roll face down, gather the pegs, push up and catch the overshoot with a step. Review timing and poses in play.
- A subjugated villager (villagers only, never the Imp) goes floppy: a loose, gooey spine sways wherever it goes and flops with each start and stop, bending but never folding. Its arms hang totally slack and it trudges a softer stomp on the same paths. Its eyes become blank circles, stark white ringed in the Imp's purple, set far apart, while being subjugated and after. Sway strength and eye size are proposals.
- Now and then one of a subjugated villager's eyes winces half-shut from the bottom, a few seconds apart at random (proposal: rate).
- Being subjugated (proposal): the villager is hurled back from the Imp and held there a moment, then slowly hoisted to face him. Its limbs wrench out of line, its neck snaps back and its body convulses. The head spins six times in a blur. It goes limp in the air and sinks down subjugated. A static villager isn't shoved.
- Subjugating (proposal): the Imp holds still and shoves it off with one arm, twisting and leaning into the shove. He holds it there a set while, arm out, then lifts it with that arm before the other joins. Steady until it's pinned up, then shaking. His hair stands on end and his head is thrown back when its neck snaps. As it sinks, all of it eases off with the descent, so he's neutral before it lands.
- A subjugated villager twitches: the head snaps to odd cocks and twists on its ball joint, the torso jerks and an arm flicks (proposal: rate and reach).
- Repeated tumbles can provoke the Imp’s tantrum. He faces the camera, stomps and shakes until a plume escapes. During the grump he scowls, stomps low with trembling fists and cannot sprint. Increased smoke is provisional.

Keep the owner’s prone recovery and grumpy stomp. Review pose and pace using the [ragdoll and animation sources](TECHNICAL.md#characters).

## World continuity

The village follows local real time. Terrain changes and placed objects persist. Measure absence independently of debug clock adjustments. [Offline consequences remain open](DEV_IDEAS.md#open-design-questions).

**Placement proposal.** The Imp channels a translucent purple preview with trembling hands, narrowed eyes and flaring smoke. He shuffles in place to face it. Blocked tiles turn red. On confirmation the object lands with a thunk and a wobble as he recoils and exhales.

**Structure placement proposal.** Houses, bridges and opening structures such as the patron's pond are placed from a map overlook.

- The view flies up, higher and nearly top-down but still slightly isometric. The Imp is hidden.
- Movement controls pan the map. Holding R/F, the right stick or a middle-mouse drag tilts the view, which springs back on release.
- There is no reach limit. A sunken structure's ghost shows through the ground as a hole.
- On confirmation the hole is cut into the terrain and the water wells up. If it lands where the Imp stood, he steps aside.
- Villagers keep wandering but look up at the camera, like Miis looking up at you. Standing still, they turn to face it.
- If only villagers are in the way, clicking shoos them. They whip round to stare up, jump a little with eyes wide, then look down and scurry clear. The next click places it. A Static villager won't budge.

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
