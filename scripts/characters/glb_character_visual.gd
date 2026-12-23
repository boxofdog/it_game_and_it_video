class_name GlbCharacterVisual
extends CharacterVisual
## Wraps a character exported from Blender as .glb so the motor can drive it.
## Assign the .glb straight to a CharacterMotor's `visual_scene` (it is wrapped
## automatically) or make a scene with this script and the .glb as a child.
##
## What it expects (see assets/models/README.md):
## - Model facing you in Blender's Front view; that arrives facing +Z, so it is
##   turned around to face the motor's -Z.
## - Animations named idle / walk / run (any prefix like "Armature|" is fine).
##   They are looped and cross-faded at matching phase. If the rig has foot
##   bones (foot.L), each cycle's planted stride is measured on load and the
##   playback rate set so a planted foot moves exactly with the ground: cadence
##   follows speed and feet don't slide. Without feet, walk/run_anim_speed apply.
## - Attachment points: empties named attach_head etc. parented to bones, or
##   else they are made from bones named head (neck end) / hand.L / hand.R /
##   chest. Without an attach_head empty, hats go on top of the mesh.
## - Optional `shake_off` (stopping to shake himself out, ending at rest).
## - Optional `clamber` (looped, climbing stairs on all fours), `sit_slide`
##   (looped, sliding on his bottom after tripping) and `get_up`.
## - Optional transition clips: `stop` (a hard stop from a run, ending at rest),
##   `skid` (looped while braking into a turnaround) and `pivot_l` / `pivot_r`
##   (turning round on one peg after the skid; then the run plays fast for a
##   moment as he scrambles off).
## The whole body also leans and squashes/stretches on springs: a dip before
## setting off, stretching as it speeds up, squashing as it brakes, with a slow
## wobble back to rest. Speeding back up after easing off, it dips and then
## tucks forward (chest and head curled down) until it's back up to speed. It banks into curves, more so at a sprint. On top of
## every animation the head and arms follow through (see FollowThrough): they
## lag behind the body's moves, overshoot and settle. On slopes it
## leans into the climb with quicker, shorter steps and leans back going down;
## on stairs the model hops up (or drops down) onto each step.
## Eyes with a "blink" shape blink every few seconds (see Blinker), and as the
## head whips round (pivots, hairpins, a trip).

const Balance := preload("res://scripts/characters/balance.gd")
const BONE_ATTACHMENTS := {
	"head": ATTACH_NECK,
	"handl": ATTACH_HAND_L,
	"handr": ATTACH_HAND_R,
	"chest": ATTACH_BODY,
}
## Gaits in order of pace; switching between them keeps the step phase.
const GAITS := [&"creep", &"walk", &"run"]
const GAIT_FLOOR_RATE := {&"creep": 0.45, &"walk": 0.2, &"run": 0.4}
const CYCLE_CLIPS := [&"idle", &"walk", &"run", &"clamber", &"sit"]
## Walks a mood swaps in for the gaits (same pace, different look).
const MOODY_GAITS := [&"stomp_walk", &"subjugated_walk"]
## Transitions locomotion can't interrupt but steering again can.
const SOFT_TRANSITIONS := [&"stop", &"settle_l", &"settle_r"]
## One-shot transitions that hand control back to locomotion when finished.
const AUTO_END_TRANSITIONS := [&"stop", &"get_up", &"shake_off", &"settle_l", &"settle_r"]
## Motion events he blinks at.
const BLINK_ON := [&"ledge_pivot", &"pivot_left", &"pivot_right", &"hairpin_left", &"hairpin_right", &"trip"]
## Faces that go with a clip: [from, to, face] in seconds into it, in step with
## the rig's clips (tools/blender/rig_character_template.py). A face is a face
## key, or &"shut". Any mood he's in, or a face being pulled, wins over them.
const CLIP_FACES := {
	&"fidget_scratch": [[0.5, 3.5, &"squint_r"]],  # while the fist is on the cheek
	&"wave": [[0.2, 3.1, &"cheery"]],
	&"wave_hello": [[0.75, 0.85, &"shut"]],  # a puzzled blink
	&"wave_big": [[0.1, 3.1, &"wide"]],
	&"wave_fed_up": [[0.05, 2.75, &"annoyed"]],
	# Frantic, eyes screwed shut for the big jump, then let down: a slow blink
	# up at you before he looks away.
	&"wave_both": [[0.15, 3.2, &"wide"], [3.2, 4.0, &"shut"], [4.0, 4.4, &"wide"], [6.95, 7.1, &"shut"], [4.4, 8.7, &"sad"]],
	&"flop": [[0.35, 1.6, &"wide"], [1.6, 2.0, &"shut"]],  # shut as he hits the ground
	&"get_up_prone": [[0.9, 1.15, &"shut"], [2.15, 2.6, &"wide"]],  # flat on his belly; about to topple back
}
const LOOPED := [&"idle", &"creep", &"walk", &"run", &"stomp_walk", &"subjugated_walk", &"subjugated_idle", &"skid", &"clamber", &"sit_slide", &"sit", &"flop_lie"]

## Yaw added so Blender's Front view becomes the character's front.
@export var facing_offset_degrees: float = 180.0
@export var blend_time: float = 0.2
## Fallback ground speed (m/s) at which walk/run look right at 1x, used only
## when the rig has no foot bones to measure.
@export var walk_anim_speed: float = 4.0
## Fallback creep pace (m/s at 1x) without foot bones to measure.
@export var creep_anim_speed: float = 1.0
## Around each change of gait (creep/walk, walk/run) the step rate blends from
## one gait's to the other's over this much speed either side (m/s), so the
## cadence never jumps; the clips cross-fade over `gait_blend` seconds at the
## same step phase.
@export var gait_band: float = 0.45
@export var gait_blend: float = 0.3
@export var run_anim_speed: float = 7.0
## Lean forward when speeding up and back when stopping (degrees at most).
@export var max_accel_lean: float = 5.0
@export var accel_lean_per_ms2: float = 0.35
@export_group("Squash and stretch")
## Height change per m/s² of acceleration (+ stretches, braking squashes).
@export var stretch_per_ms2: float = 0.0012
@export var max_stretch: float = 0.045
## Spring for lean and squash: wobble frequency (Hz) and damping (1 = none).
@export var spring_hz: float = 2.5
@export_range(0.1, 1.0) var spring_damping: float = 0.45
## Dip before setting off (squash speed, per second), bigger into a sprint.
@export var start_dip: float = 0.5
@export var sprint_start_dip: float = 0.8
## Stretch when pushing off out of a turnaround (per second).
@export var pivot_push: float = 0.7
## After a pivot the run cycle plays this much faster, easing back to normal
## over `scramble_time` seconds: a frantic first few steps.
@export var scramble_rate: float = 1.8
@export var scramble_time: float = 0.4
## The pivot clips end on the run's pose with the free foot touching down
## (see the rig script): the run picks up at that phase, cross-fading over
## `scramble_blend` seconds, so the spin carries straight into the stride.
const SCRAMBLE_PHASE := {&"pivot_l": 0.5, &"pivot_r": 0.0}
@export var scramble_blend: float = 0.08
## Speeding back up after easing off (a "surge"): a little dip, then he tucks
## forward into it: leaning in, his back curling (degrees, shared down the
## spine) and his head nodding down on its gimbal (degrees), held while he
## drives back up to speed (at most `surge_hold` seconds), then unfurling.
@export var surge_dip: float = 0.6
@export var surge_lean: float = 6.0
@export var surge_tuck: float = 16.0
@export var surge_nod: float = 30.0
@export var surge_hold: float = 0.6
@export_group("Slopes and stairs")
## Degrees of lean per degree of slope (forward uphill, back downhill), and the most.
@export var slope_lean: float = 0.35
@export var max_slope_lean: float = 10.0
## Uphill steps quicken by this much per unit of incline (shorter, harder steps).
@export var uphill_cadence: float = 0.5
## Climbing pace (m/s) the clamber cycle is made for (about a step per stair).
## Its steps are tiny, so it isn't synced to the ground like walk and run.
@export var clamber_speed: float = 1.0
## Squash on landing each step, per metre of step.
@export var step_squash: float = 0.8
@export_group("Follow-through")
## Head and arms on springs (see FollowThrough). Hz = how quickly they catch
## up; damping = how much they wobble (lower = more); push = how far braking or
## setting off throws them (radians per m/s²).
@export var follow_through := true
## Keep hands and arms out of the head (see HeadGuard), after every other layer.
@export var head_guard := true
@export var head_hz: float = 2.6
@export_range(0.05, 1.0) var head_damping: float = 0.3
@export var head_push: float = 0.02
@export var arm_hz: float = 2.2
@export_range(0.05, 1.0) var arm_damping: float = 0.25
@export var arm_push: float = 0.035
## Noodle arms: each forearm joint lags the one above on its own spring (see
## FollowThrough): catch-up (Hz), wobble (lower = more), how much of a turn
## it lags (0..1) and the most each joint bends (degrees).
## Spinning round and round he flings his arms out this far (degrees),
## picking them up as he picks up momentum: they start low and climb over
## about `spin_arms_rise` seconds, and while he spins they drift down a
## little (`spin_arms_drift` degrees) and back up every `spin_arms_period`
## seconds, each arm a touch out of step with the other (proposal).
@export var spin_arms_degrees: float = 90.0
@export var spin_arms_rise: float = 1.6
@export var spin_arms_drift: float = 14.0
@export var spin_arms_period: float = 1.8
var _spin_lift := 0.0
var _spin_phase := 0.0
@export var noodle_hz: float = 5.0
@export_range(0.05, 1.0) var noodle_damping: float = 0.18
@export_range(0.0, 1.0) var noodle_lag: float = 0.35
@export var noodle_max_degrees: float = 20.0
## How much the chest's own motion in looping cycles (walk, run, idle, clamber)
## drives it; transitions use all of theirs. The get-up has it baked in.
@export_range(0.0, 1.0) var cycle_follow: float = 0.3
## Reversing direction jolts the head and arms the way he was going: this hard
## (rad/s), growing by `jostle_growth` for each recent reversal.
@export var jostle_kick: float = 3.0
@export var jostle_growth: float = 0.35
## How far short of the lip the last little step of a teeter lands
## (metres), whatever the body's size (see lip_distance).
@export_range(0.0, 0.4, 0.005) var teeter_gap := 0.235
## How far short of the lip he stands once perched on the support peg.
@export_range(0.0, 0.4, 0.005) var perch_gap := 0.125
@export_group("Banking")
## Degrees of lean per m/s² of sideways (turning) acceleration.
@export var bank_per_ms2: float = 1.2
## Most he leans into a curve at walking pace and at a full sprint (degrees).
@export var max_bank_walk: float = 5.0
@export var max_bank_sprint: float = 12.0
@export var bank_hz: float = 3.5
@export_range(0.1, 1.0) var bank_damping: float = 0.6
@export_group("Powers")
## Moving something with his powers (channel_target set, by EntityPlacer):
## frozen in place, arms held out toward it (FollowThrough.reach) trembling
## `channel_tremble` degrees, leaning into it `channel_lean` degrees and
## sinking `channel_crouch` into his stance, squinting with the effort, his
## whole body shaking `channel_shake` metres. Eases in over `channel_in`
## seconds and out over `channel_out` (proposal, awaiting owner review).
@export var channel_in := 0.3
@export var channel_out := 0.4
@export var channel_tremble := 2.5
@export var channel_lean := 5.0
@export var channel_crouch := 0.03
@export var channel_squint := 0.45
@export var channel_shake := 0.009
## Letting go once it's placed: the reach lets go over `release_time` seconds
## and his arms kick up at `release_kick` degrees a second, then fall back past
## their hang and wobble to rest (FollowThrough.recoil); he rocks back
## `release_lean` (degrees a second) with the effort spent (proposal).
@export var release_time := 0.3
@export var release_kick := 520.0
@export var release_lean := 70.0
## Startled (shooed off a building site): how hard the arms flap up.
@export var startle_flap := 420.0
## Subjugating a villager (SubjugationChannel sets the channel_* values): the
## one-armed shove twists his shoulder `push_twist` degrees into the arm and
## leans him `push_lean` toward it and `push_tilt` to that side, the other arm
## swung back. Then the arms aim at it (the shoving arm first, the other
## joining), raised from `lift_raise.x` degrees above it (on the ground) to
## `lift_raise.y` (at its height). When its
## head snaps back his is thrown back `recoil_throw` degrees on a spring
## (`recoil_hz`), trembling `recoil_tremble` degrees, his body shaking
## `recoil_shake` times harder. His arms hold steady through the shove and the
## lift; the shaking (`channel_strain`) eases in over `strain_in` seconds once
## the villager is pinned up (proposal, awaiting owner review).
@export var push_twist := 30.0
@export var push_lean := 14.0
@export var push_tilt := 9.0
@export var lift_raise := Vector2(0.0, 26.0)
@export var recoil_throw := 34.0
@export var recoil_hz := 6.0
@export var recoil_damping := 0.35
@export var recoil_tremble := 3.5
@export var recoil_shake := 2.0
@export var strain_in := 0.35
## Celebrating a subjugation (SubjugationChannel sets `celebrate` as the
## villager settles, and `celebrate_left` to carry on after it lands): smiling
## eyes and clapping, arms out front, his fists going bap-bap-bap together
## `clap_hz` times a second, straight in and out with no easing, opening
## `clap_reach` of the way. He nods `clap_nod` degrees and bobs down
## `clap_bob` (a squash) every `clap_bounce` claps. Eased in over `clap_in`
## seconds and out over `clap_out`; walking off stops it (proposal, awaiting
## owner review).
@export var clap_hz := 6.0
@export var clap_reach := 1.0
@export var clap_bounce := 2
@export var clap_after := 1.4
@export var clap_in := 0.2
@export var clap_out := 0.3
@export var clap_nod := 7.0
@export var clap_bob := 0.05
@export_group("Items")
## Poking with a held stick (poke): the right arm thrusts straight at the spot
## over `poke_thrust` seconds, holds `poke_hold` and draws back over
## `poke_back`, the shoulder lunging in by `poke_lunge` of the shove's twist,
## lean and tilt (push_*), the other arm swinging back (proposal).
@export var poke_thrust := 0.08
@export var poke_hold := 0.06
@export var poke_back := 0.25
@export_range(0.0, 1.0) var poke_lunge := 0.6
## Swatting a poke away (swat): the arm on the side it sweeps toward snaps
## out to the item over `swat_out` seconds, sweeping from a little inside it
## to `swat_sweep` metres out past it through that and `swat_hold`, then
## drops back over `swat_back`, the shoulder lunging in by `swat_lunge`
## (proposal).
@export var swat_out := 0.07
@export var swat_hold := 0.05
@export var swat_back := 0.22
@export var swat_sweep := 0.18
@export_range(0.0, 1.0) var swat_lunge := 0.8
@export_group("")

var animation_player: AnimationPlayer
var _spin_midpoint := INF
## Maps our names (idle, walk, run, or any action) to the clip's real name.
var clips: Dictionary = {}
var current: StringName = &""
## Measured ground speed (m/s) of each locomotion clip at 1x playback.
var natural_speed: Dictionary = {}
## Seconds left of a grump after a tantrum (Ragdoll sets it): he scowls, and
## stomps (the stomp_walk clip) in place of creeping, walking or running.
var grumpy := 0.0
## Subjugated: sagging, its spine floppy (`subjugated_goo`), trudging (the
## subjugated_walk clip in place of creeping, walking or running, at the same
## speed, so pathing is unchanged) and standing (subjugated_idle), eyes drifted
## far apart under sloping lids (the "subjugated" key, also while being
## subjugated), arms hanging loose and floppy (`subjugated_arm_hz`).
## Wins over a grump. Villagers only: the Imp is never subjugated (on the
## player it stays off).
var subjugated := false:
	set(on):
		subjugated = on and not _is_player()
## While subjugated the arm springs loosen to this (and `subjugated_arm_damping`),
## so the dangling arms swing further, lag more and settle slower: dead weight.
## The elbows and wrists go as slack (`subjugated_noodle_hz`, `_damping`).
@export var subjugated_noodle_hz := 2.6
@export var subjugated_noodle_damping := 0.1
@export var subjugated_arm_hz := 0.85
@export var subjugated_arm_damping := 0.07
## While subjugated the villager twitches (see Twitch): this much (0..1),
## eased in and out over `twitch_fade` seconds.
@export var subjugated_twitch := 1.0
@export var twitch_fade := 0.6
## While subjugated its spine goes floppy (FollowThrough.goo: this much, 0..1,
## eased over `goo_fade` seconds) and its head hangs looser (`subjugated_head_hz`).
@export var subjugated_goo := 1.0
@export var goo_fade := 1.0
@export var subjugated_head_hz := 1.3
## Holds a full scowl whatever else (the debug menu's villager Scowl toggle).
var scowl_hold := false
## Smiling eyes (the "cheery" key), easing in and out; a scowl wins over it.
var cheery_hold := false
## A furrowed brow (the "annoyed" key), easing in and out; a scowl wins over it.
var annoyed_hold := false
## Eyes popped wide (the "wide" key), easing in and out; a scowl wins over it.
var wide_hold := false
## Drooping lids (the "sad" key), easing in and out; a scowl wins over it.
var sad_hold := false
## A face pulled for a moment (pull_face): which key, seconds in, and for how long.
var _face := &""
var _face_t := 0.0
var _face_len := 0.0
var _shut := 0.0  # how shut a clip has his eyes, eased
var _action_playing := false
var _then := &""  # the clip to play once this one ends
var _last_speed := 0.0
var _accel := 0.0
## A transition clip in control of the body (&"stop", &"skid", &"pivot_l"...) or &"".
var transition: StringName = &""
## Pulled out of shape on top of all that: how much taller (+) or squatter (-),
## his bulk kept (VoidBlanket: gathering himself up, popping back).
var pull := 0.0
var _stretch := 0.0
var _stretch_vel := 0.0
var _lean := 0.0
var _lean_vel := 0.0
var _scramble := 0.0
var _surge_left := 0.0
## Where gameplay points his head (pitch, yaw, roll in degrees; see set_head_look).
var head_look := Vector3.ZERO
## The point he's looking at (his eyes stay on it), or null.
var _look_point = null
var _surge_amount := 0.0
## How far into the surge tuck he is (0..1, sprung so it eases in and out).
var tuck := 0.0
var _tuck_vel := 0.0
var _bank := 0.0
var _bank_vel := 0.0
var _turn_rate := 0.0
var _last_yaw := NAN
var _incline := 0.0
var _step_y := 0.0
var _ledge_step := Vector3.ZERO
var _perch_direction := Vector3.ZERO
var _balance: Balance
var _immersion := 0.0
var _contacts: StairContacts
var _step_target := 0.0
var _model: Node3D
var _on_stairs := false
var _follow: FollowThrough
var guard: HeadGuard
var twitch: Twitch
var turn_steps: TurnSteps
var _jostles := 0.0
## How far into channelling his powers he is (0..1, eased; VoidHead reads it).
var channel := 0.0
var _channel_point := Vector3.ZERO
## Set while subjugating (SubjugationChannel): the one-armed shove (0..1), how
## high the villager is (0..1; below 0, the placement's held-up reach), its head
## snapped back (0 or 1) and his hair standing on end (VoidHead reads it).
var channel_push := 0.0
var channel_lift := -1.0
var channel_recoil := 0.0
var hair_on_end := 0.0
## How hard he strains (0..1): the arm tremble, head tremble and body shake.
## Subjugating holds it at 0 (arms steady) until the villager is pinned up;
## eased over `strain_in` seconds.
var channel_strain := 1.0
## How much of the channel pose he holds (0..1): subjugating eases it out as
## the villager sinks, so he's back to neutral when it lands.
var channel_hold := 1.0
## Cleansed (CleanseSequence): the head snapped back `snap_throw` degrees,
## `snap_back` of the way (0..1), as if shot.
@export var snap_throw := 70.0
var snap_back := 0.0
## Celebrating now (see clap_hz), and seconds left of it after the villager lands.
var celebrate := 0.0
var celebrate_left := 0.0
var _clap := 0.0
var _clap_beat := 0.5  # claps so far (the fists meet on whole numbers)
var _strain := 1.0
var _recoil := 0.0
## Seconds into a poke (-1: not poking), and the spot it thrusts at.
var _poke_t := -1.0
var _poke_target := Vector3.ZERO
## Seconds into a swat (-1: not swatting), the spot and the way it sweeps.
var _swat_t := -1.0
var _swat_at := Vector3.ZERO
var _swat_across := Vector3.ZERO
var _recoil_vel := 0.0
var _held_raise := NAN
var _held_straight := NAN
var _releasing := false
var _shake_time := 0.0


## Wrap an instantiated .glb scene.
static func wrap(model: Node) -> GlbCharacterVisual:
	var v := GlbCharacterVisual.new()
	v.name = "GlbVisual"
	v.add_child(model)
	return v


func _ready() -> void:
	# The shadow pass picks a coarser LOD than the camera. Keep the thin pegs
	# and hands in the silhouette, even in the low sun's shadow map.
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mesh.skin:
			mesh.lod_bias = maxf(mesh.lod_bias, 16.0)
	for child in get_children():
		if child is Node3D:
			child.rotation.y += deg_to_rad(facing_offset_degrees)
			if _model == null:
				_model = child
	var players := find_children("*", "AnimationPlayer", true, false)
	rotation_order = EULER_ORDER_YXZ  # lean is applied after facing
	animation_player = players.front() if not players.is_empty() else null
	if animation_player:
		# Animate every rendered frame: with physics interpolation the body is
		# also drawn moving every frame, so planted feet stay planted.
		animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_index_clips()
		animation_player.animation_finished.connect(_on_animation_finished)
	var skeletons := find_children("*", "Skeleton3D", true, false)
	_skeleton = skeletons.front() if not skeletons.is_empty() else null
	_skeleton_searched = true
	_skull_bone = _skeleton.find_bone("skull") if _skeleton else -1
	_add_bone_attachments(skeletons)
	if animation_player:
		_measure_strides(_skeleton)
	blinker = Blinker.new()
	blinker.name = "Blinker"
	add_child(blinker)
	if _skeleton:
		turn_steps = TurnSteps.new()  # first: the rest treat its steps as part of the clip
		turn_steps.name = "TurnSteps"
		_skeleton.add_child(turn_steps)
		if has_clip(&"turn_step"):
			turn_steps.setup(animation_player.get_animation(clips[&"turn_step"]))
		twitch = Twitch.new()  # before FollowThrough, which then lags its jerks
		twitch.name = "Twitch"
		_skeleton.add_child(twitch)
		if follow_through:
			_follow = FollowThrough.new()
			_follow.name = "FollowThrough"
			_skeleton.add_child(_follow)
			twitch.follow = _follow
		_balance = Balance.new()
		_skeleton.add_child(_balance)
		_contacts = StairContacts.new()
		_skeleton.add_child(_contacts)
		if head_guard:
			guard = HeadGuard.new()  # added last, so it runs after FollowThrough
			guard.name = "HeadGuard"
			_skeleton.add_child(guard)


var _skull_bone := -1


func _index_clips() -> void:
	for full in animation_player.get_animation_list():
		var key := StringName(String(full).get_slice("|", String(full).get_slice_count("|") - 1).to_lower())
		clips[key] = full
		if key == &"be_subjugated":
			_spin_midpoint = _spin_center(animation_player.get_animation(full))
		if key in LOOPED:
			animation_player.get_animation(full).loop_mode = Animation.LOOP_LINEAR


## Halfway through the odd number of turns the face points away.
## Find that instant from the authored compression, including after a seek.
static func _spin_center(anim: Animation) -> float:
	for i in anim.get_track_count():
		if anim.track_get_type(i) != Animation.TYPE_SCALE_3D or anim.track_get_path(i).get_concatenated_subnames() != &"skull":
			continue
		var first := INF
		var last := 0.0
		for k in anim.track_get_key_count(i):
			var scale_key: Vector3 = anim.track_get_key_value(i, k)
			if scale_key.y < 0.99:
				last = anim.track_get_key_time(i, k)
				first = minf(first, last)
		return (first + last) * 0.5
	return INF


func _add_bone_attachments(skeletons: Array) -> void:
	for skeleton: Skeleton3D in skeletons:
		var skull := skeleton.find_bone("skull")
		var by_bone := {}  # skinned vertices by bone, read once if a hand needs them
		for i in skeleton.get_bone_count():
			var key := FollowThrough._key(skeleton.get_bone_name(i))
			if not BONE_ATTACHMENTS.has(key) or get_attachment(BONE_ATTACHMENTS[key]):
				continue
			var bone_attach := BoneAttachment3D.new()
			bone_attach.bone_name = skeleton.get_bone_name(i)
			var point := Marker3D.new()
			if key == "head" and skull >= 0:
				# A mounted head rides the ball joint (the skull), still sat
				# at the neck.
				bone_attach.bone_name = skeleton.get_bone_name(skull)
				point.position.y = -_rise(skeleton, i, skull)
			elif BONE_ATTACHMENTS[key] in [ATTACH_HAND_L, ATTACH_HAND_R]:
				# Held things sit in the middle of the fist, not at the wrist
				# the bone starts from.
				if by_bone.is_empty():
					by_bone = SkinFit.points_by_bone(skeleton)
				if by_bone.has(i):
					point.position = skeleton.get_bone_global_rest(i).affine_inverse() * SkinFit.middle(by_bone[i])
			skeleton.add_child(bone_attach)
			point.name = String(BONE_ATTACHMENTS[key])
			bone_attach.add_child(point)
			_attachments[BONE_ATTACHMENTS[key]] = point
		# No hat empty: sit hats on the top of the head mesh, above the head bone.
		var head := skull if skull >= 0 else skeleton.find_bone("head")  # hats ride the ball joint
		if head >= 0 and get_attachment(ATTACH_HEAD) == null:
			var top := -INF
			for mesh: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
				top = maxf(top, (mesh.transform * mesh.get_aabb()).end.y)
			var bone_attach := BoneAttachment3D.new()
			bone_attach.bone_name = skeleton.get_bone_name(head)
			skeleton.add_child(bone_attach)
			var point := Marker3D.new()
			point.name = String(ATTACH_HEAD)
			point.position.y = top - skeleton.get_bone_global_rest(head).origin.y
			bone_attach.add_child(point)
			_attachments[ATTACH_HEAD] = point


## How far bone `top` starts up from bone `base` at rest.
static func _rise(skeleton: Skeleton3D, base: int, top: int) -> float:
	return (skeleton.get_bone_global_rest(top).origin - skeleton.get_bone_global_rest(base).origin).length()


## For each walk/run clip, sample the left foot through one cycle. The foot is
## planted while it is at its lowest; the distance it travels then, over the
## time it stays planted, is the ground speed that clip matches at 1x.
func _measure_strides(skeleton: Skeleton3D) -> void:
	var foot := -1
	if skeleton:
		for i in skeleton.get_bone_count():
			if FollowThrough._key(skeleton.get_bone_name(i)) in ["footl", "leftfoot"]:
				foot = i
	if foot < 0:
		return
	var to_world := skeleton.global_transform.basis
	for clip in GAITS + MOODY_GAITS:
		if not has_clip(clip):
			continue
		var length := animation_player.get_animation(clips[clip]).length
		animation_player.play(clips[clip])
		var samples := []
		for i in 64:
			animation_player.seek(length * i / 64.0, true)
			var pos := to_world * skeleton.get_bone_global_pose(foot).origin
			samples.append(pos)
		# Planted = near the lowest point; take the median foot speed there so a
		# few landing/lift-off samples (or import jitter) don't skew it.
		var lowest: float = samples.map(func(v): return v.y).min()
		var highest: float = samples.map(func(v): return v.y).max()
		var limit := lowest + maxf(0.01, (highest - lowest) * 0.15)
		var speeds := []
		for i in 64:
			var a: Vector3 = samples[i]
			var b: Vector3 = samples[(i + 1) % 64]
			if a.y < limit and b.y < limit:
				speeds.append(absf(b.z - a.z) / (length / 64.0))
		if speeds.size() >= 4:
			speeds.sort()
			natural_speed[clip] = speeds[speeds.size() / 2]
	animation_player.stop()
	animation_player.seek(0.0, true)


## Whether this is the player's body (anywhere under the player).
func _is_player() -> bool:
	var at := get_parent()
	while at:
		if at.is_in_group(&"player"):
			return true
		at = at.get_parent()
	return false


func has_clip(clip: StringName) -> bool:
	return clips.has(clip)


## A clip's length in seconds at normal speed (0 if there's no such clip).
func clip_length(clip: StringName) -> float:
	return animation_player.get_animation(clips[clip]).length if animation_player and has_clip(clip) else 0.0


func set_side_contact(side: int, wall: Plane, delta: float) -> void:
	if _balance:
		_balance.contact(side, wall, delta)


func set_immersion(depth: float) -> void:
	_immersion = depth


func update_locomotion(speed: float, walk_speed: float, sprint_speed: float, delta: float) -> void:
	_accel = lerpf(_accel, (speed - _last_speed) / maxf(delta, 0.001), clampf(10.0 * delta, 0.0, 1.0))
	_last_speed = speed
	var channelling: bool = channel_target != null
	if channelling:
		_channel_point = channel_target
		_releasing = false
	var fade := channel_in if channelling else release_time if _releasing else channel_out
	if channel_push > 0.0:
		fade = 0.06  # the shove snaps out
	channel = move_toward(channel, channel_hold if channelling else 0.0, delta / fade)
	if channel <= 0.0:
		_releasing = false
	_update_clap(speed, delta)
	if _balance:
		var holding := ledge_direction != Vector3.ZERO
		if holding:
			if _balance.teeter <= 0.0:
				_ledge_step = ledge_direction * _step_to(teeter_gap)
			_perch_direction = ledge_direction
		if transition == &"pivot_l" and not holding:
			# Fade the balance pose through the first half of the turn.
			_balance.teeter = maxf(0.0, _balance.teeter - 1.5 * delta)
		_balance.update(_immersion, speed, delta, holding)
		# Keep the last step aimed at the lip even if he turns away mid-catch.
		var reach := _ledge_step.lerp(_perch_direction * _step_to(perch_gap), smoothstep(0.0, 1.0, _balance.perch))
		var step := reach * _balance.balance_weight()
		position.x = step.x
		position.z = step.z
	# Hold a narrow slit through the swings, then relax with the clip.
	if blinker:
		blinker.squint = 0.0
		# The baked ball compression drives the eye trails at any playback speed.
		blinker.spin_smear = 0.0
		if current == &"be_subjugated" and _action_playing and _skeleton and _skull_bone >= 0:
			blinker.spin_smear = smoothstep(0.0, 0.2, 1.0 - _skeleton.get_bone_pose_scale(_skull_bone).y)
		blinker.scowl = 0.0
		if transition == &"shake_off" and animation_player:
			var elapsed := animation_player.current_animation_position
			var remaining := animation_player.current_animation_length - elapsed
			blinker.squint = 0.82 * smoothstep(0.0, 0.08, elapsed) * smoothstep(0.0, 0.18, remaining)
		elif current == &"tantrum" and _action_playing and animation_player:
			# Glaring all through his tantrum, easing off as he calms down.
			var elapsed := animation_player.current_animation_position
			var remaining := animation_player.current_animation_length - elapsed
			blinker.scowl = smoothstep(0.0, 0.15, elapsed) * smoothstep(0.0, 0.6, remaining)
			blinker.squint = 0.12 * blinker.scowl
		_face_t += delta
		var pulled := _face if _face_t < _face_len else _clip_face()
		_shut = move_toward(_shut, 1.0 if pulled == &"shut" else 0.0, delta / 0.07)
		blinker.squint = maxf(blinker.squint, _shut)
		if scowl_hold:
			blinker.scowl = 1.0
			blinker.squint = 0.12
		elif pulled == &"scowl":
			blinker.scowl = smoothstep(0.0, 0.15, _face_t) * smoothstep(0.0, 0.3, _face_len - _face_t)
			blinker.squint = 0.12 * blinker.scowl
		elif grumpy > 0.0:
			# Still glaring for a while after, easing off at the very end.
			blinker.scowl = maxf(blinker.scowl, smoothstep(0.0, 0.8, grumpy))
			blinker.squint = 0.12 * blinker.scowl
		if channel > 0.0:
			# Concentrating: eyes narrowed, brow knit.
			var effort := smoothstep(0.0, 1.0, channel)
			blinker.squint = maxf(blinker.squint, channel_squint * effort)
			blinker.scowl = maxf(blinker.scowl, 0.35 * effort)
		if _clap > 0.0:
			# The effort melts into a grin.
			blinker.scowl *= 1.0 - _clap
			blinker.squint *= 1.0 - _clap
		var smile := 1.0 if (cheery_hold or _clap > 0.0 or pulled == &"cheery") and blinker.scowl < 0.05 else 0.0
		blinker.cheery = move_toward(blinker.cheery, smile, delta / 0.25)
		var furrow := 1.0 if (annoyed_hold or pulled == &"annoyed") and blinker.scowl == 0.0 else 0.0
		blinker.annoyed = move_toward(blinker.annoyed, furrow, delta / 0.25)
		var popped := 1.0 if (wide_hold or pulled == &"wide") and blinker.scowl == 0.0 else 0.0
		blinker.wide = move_toward(blinker.wide, popped, delta / 0.1)
		var glum := 1.0 if (sad_hold or pulled == &"sad") and blinker.scowl == 0.0 else 0.0
		blinker.sad = move_toward(blinker.sad, glum, delta / 0.25)
		if current == &"be_subjugated" and _action_playing:
			# One face at a time. Blending halfway between the recessed pills
			# and the hidden rings would bury both inside the head.
			var t := animation_player.current_animation_position
			blinker.subjugated = 1.0 if t >= _spin_midpoint else 0.0
			blinker.splay = smoothstep(0.0, 0.08, t) * (1.0 - blinker.subjugated)
			blinker.scowl = 0.0
			blinker.cheery = 0.0
			blinker.annoyed = 0.0
			blinker.wide = 0.0
			blinker.sad = 0.0
		else:
			blinker.splay = 0.0
			var beaten := 1.0 if subjugated and blinker.scowl == 0.0 else 0.0
			blinker.subjugated = move_toward(blinker.subjugated, beaten, delta / 0.4)
		blinker.squint_r = move_toward(blinker.squint_r, 1.0 if pulled == &"squint_r" else 0.0, delta / 0.12)
	if twitch:
		twitch.amount = move_toward(twitch.amount, subjugated_twitch if subjugated else 0.0, delta / twitch_fade)
	_update_follow(delta)
	var turned := 0.0 if is_nan(_last_yaw) else angle_difference(_last_yaw, rotation.y)
	_last_yaw = rotation.y
	var still := standing and speed < 0.3 and (transition == &"" or transition in SOFT_TRANSITIONS)
	if turn_steps and turn_steps.update(turned, still, _action_playing or channel > 0.0, delta):
		_stretch_vel -= 0.25  # dips into each pair of steps
	_update_bank(turned, speed, walk_speed, sprint_speed, delta)
	_update_springs(delta)
	_scramble = maxf(_scramble - delta, 0.0)
	_jostles = maxf(_jostles - 1.2 * delta, 0.0)
	if animation_player != null and transition == &"get_up":
		# Gather steps: played at his speed so the planted feet keep to the ground.
		animation_player.speed_scale = clampf(speed / natural_speed.get(&"run", run_anim_speed), 0.6, 1.8)
	if animation_player == null or _action_playing or transition != &"":
		return  # a transition clip is in charge until it ends or is cut short
	var want: StringName = &"idle"
	var jog_at := (walk_speed + sprint_speed) * 0.5
	var creep_at := _creep_at(walk_speed)
	var hysteresis := 0.15 if current == &"run" else -0.15
	var asked := intended_speed if intended_speed >= 0.0 else speed
	var creep_hysteresis := 0.1 if current == &"creep" else -0.1
	if _on_stairs and _incline > 0.2 and speed > 0.3 and has_clip(&"clamber"):
		want = &"clamber"
	elif (speed > jog_at - hysteresis or (_scramble > 0.0 and speed > 0.3)) and has_clip(&"run"):
		want = &"run"
	elif speed > 0.3 and has_clip(&"creep") and asked < creep_at + creep_hysteresis and speed < creep_at + gait_band:
		want = &"creep"  # only when a slow pace is asked for, not passing through one
	elif speed > 0.3 and has_clip(&"walk"):
		want = &"walk"
	if subjugated and want in GAITS and has_clip(&"subjugated_walk"):
		want = &"subjugated_walk"
	elif subjugated and want == &"idle" and has_clip(&"subjugated_idle"):
		want = &"subjugated_idle"
	elif grumpy > 0.0 and want in GAITS and has_clip(&"stomp_walk"):
		want = &"stomp_walk"
	if want != current and has_clip(want):
		# Keep the step phase when switching gaits.
		var phase := 0.0
		var both := (current in GAITS or current in MOODY_GAITS) and (want in GAITS or want in MOODY_GAITS)
		if both:
			phase = animation_player.current_animation_position / maxf(animation_player.current_animation_length, 0.001)
		animation_player.play(clips[want], gait_blend if both else blend_time)
		if phase > 0.0:
			animation_player.seek(phase * animation_player.current_animation_length)
		current = want
	match current:
		&"creep", &"walk":
			animation_player.speed_scale = _gait_rate(current, speed, creep_at, jog_at) * _climb_cadence()
		&"clamber": animation_player.speed_scale = clampf(speed / clamber_speed, 0.5, 1.3)
		&"stomp_walk": animation_player.speed_scale = clampf(speed / natural_speed.get(&"stomp_walk", 1.0), 0.3, 1.6)
		&"subjugated_walk": animation_player.speed_scale = clampf(speed / natural_speed.get(&"subjugated_walk", 1.0), 0.3, 2.0)
		&"run":
			var rate := _gait_rate(&"run", speed, creep_at, jog_at)
			animation_player.speed_scale = maxf(rate * _climb_cadence(), lerpf(1.0, scramble_rate, _scramble / scramble_time))
		_: animation_player.speed_scale = 1.0


## The pace between the creep's and the walk's, where one gives way to the other.
func _creep_at(walk_speed: float) -> float:
	var creep: float = natural_speed.get(&"creep", creep_anim_speed)
	var walk: float = natural_speed.get(&"walk", walk_anim_speed)
	return minf((creep + walk) * 0.5, walk_speed * 0.7)


func _gait_cadence(g: StringName, speed: float) -> float:
	if not has_clip(g):
		return 0.0
	var fallback := creep_anim_speed if g == &"creep" else (walk_anim_speed if g == &"walk" else run_anim_speed)
	var r := maxf(speed / natural_speed.get(g, fallback), GAIT_FLOOR_RATE[g])
	return r / maxf(animation_player.get_animation(clips[g]).length, 0.001)


## Playback rate for a gait at this speed: its feet keep pace with the ground,
## except near a change of gait, where the step rate (cycles a second) blends
## toward the neighbouring gait's so it carries straight across the switch.
func _gait_rate(clip: StringName, speed: float, creep_at: float, jog_at: float) -> float:
	var own := _gait_cadence(clip, speed)
	var lower := &""
	var upper := &""
	var at := 0.0
	if absf(speed - creep_at) < gait_band and (clip == &"creep" or clip == &"walk"):
		lower = &"creep"; upper = &"walk"; at = creep_at
	elif absf(speed - jog_at) < gait_band and (clip == &"walk" or clip == &"run"):
		lower = &"walk"; upper = &"run"; at = jog_at
	if lower != &"" and has_clip(lower) and has_clip(upper):
		var w := smoothstep(at - gait_band, at + gait_band, speed)
		own = lerpf(_gait_cadence(lower, speed), _gait_cadence(upper, speed), w)
	return own * animation_player.get_animation(clips[clip]).length


func update_ground(incline: float, on_stairs: bool, run: WorldGrid.StairRun, delta: float) -> void:
	_incline = lerpf(_incline, incline, clampf(8.0 * delta, 0.0, 1.0))
	_on_stairs = on_stairs
	var step_offset := run.offset(global_position) if run else 0.0
	if absf(step_offset - _step_target) > 0.05:
		_stretch_vel -= absf(step_offset - _step_target) * step_squash
	_step_target = step_offset
	var lift := 0.0
	if run:
		var sliding := transition == &"sit_slide"
		# The seated body spans two edges. Ride higher and spread each
		# bump over more of the tread, keeping the same downhill speed.
		var width := run.depth * (0.83 if sliding else 0.70)
		var lead := width * 0.5 + (0.245 if sliding else 0.065)
		lift = run.height(global_position, lead, width) - global_position.y
		lift = clampf(lift, 0.0, run.rise * 1.45)
	if _contacts:
		_contacts.run = run
		_contacts.climbing = current == &"clamber"
	_step_y = move_toward(_step_y, lift, 3.0 * delta)
	if _model:
		_model.position = global_basis.inverse() * (Vector3.UP * _step_y) + _channel_shake(delta)


var _follow_easing := false


## The whole body shaking with the strain of his powers (sideways and back
## and forth, never up through the floor), in the model's own space.
func _channel_shake(delta: float) -> Vector3:
	if channel <= 0.0:
		_shake_time = 0.0
		return Vector3.ZERO
	_shake_time += delta
	var t := _shake_time * TAU
	var amount := channel_shake * smoothstep(0.5, 1.0, channel) * (1.0 + recoil_shake * clampf(_recoil, 0.0, 1.0)) * _strain
	return Vector3(sin(t * 17.0) + 0.5 * sin(t * 29.0 + 1.3), 0.0, sin(t * 13.0 + 0.7) + 0.5 * sin(t * 23.0)) * amount / 1.5


func _update_follow(delta: float) -> void:
	if _follow == null:
		return
	_follow.head_hz = subjugated_head_hz if subjugated else head_hz
	_follow.goo = move_toward(_follow.goo, subjugated_goo if subjugated else 0.0, delta / goo_fade)
	_follow.head_damping = head_damping
	_follow.head_push = head_push
	_follow.arm_hz = subjugated_arm_hz if subjugated else arm_hz
	_follow.arm_damping = subjugated_arm_damping if subjugated else arm_damping
	_follow.arm_push = arm_push
	_follow.noodle_hz = subjugated_noodle_hz if subjugated else noodle_hz
	_follow.noodle_damping = subjugated_noodle_damping if subjugated else noodle_damping
	_follow.noodle_lag = noodle_lag
	_follow.noodle_max = deg_to_rad(noodle_max_degrees)
	# Momentum: the lift creeps up after the spin, and drops a little faster.
	_spin_lift = move_toward(_spin_lift, spin, delta / (spin_arms_rise if spin > _spin_lift else 0.8))
	_spin_phase = fposmod(_spin_phase + delta * TAU / spin_arms_period, TAU) if _spin_lift > 0.0 else 0.0
	_follow.arms_out = deg_to_rad(spin_arms_degrees) * _spin_lift
	if _follow.arm_droop.size() != 2:
		_follow.arm_droop.resize(2)
	var droop_scale := deg_to_rad(spin_arms_drift) * smoothstep(0.3, 0.8, _spin_lift)
	for k in 2:
		var dip := 0.5 - 0.5 * cos(_spin_phase + k * 0.9)  # down and back up
		_follow.arm_droop[k] = droop_scale * dip
	_follow.arm_turn_share = lerpf(1.0, 0.3, smoothstep(0.0, 1.0, _spin_lift))
	_follow.reach = smoothstep(0.0, 1.0, channel)
	_follow.reach_target = _channel_point
	_follow.reach_lead = Vector3.ZERO
	# Steadied at once, strain eased in.
	_strain = channel_strain if channel_strain < _strain else move_toward(_strain, channel_strain, delta / strain_in)
	_update_subjugating(delta)
	_update_poke(delta)
	_update_swat(delta)
	var smack := clap_smack()
	_follow.clap = smoothstep(0.0, 1.0, _clap)
	_follow.clap_open = (1.0 - smack) * clap_reach
	_follow.clap_nod = deg_to_rad(clap_nod) * clap_bounce_now()
	_follow.tremble = deg_to_rad(channel_tremble) * smoothstep(0.5, 1.0, channel) * (1.0 + clampf(_recoil, 0.0, 1.0)) * _strain
	# The roll and push are grounded in the clip. Springs (including the
	# lingering subjugated spine) would drag the head and hands off the floor.
	var prone := current == &"get_up_prone"
	_follow.influence = 0.0 if prone else 1.0
	var weight := 1.0
	if prone or current in [&"get_up", &"flop", &"flop_lie"]:
		weight = 0.0  # these have their own follow-through
		_follow_easing = true
	elif current in CYCLE_CLIPS:
		weight = cycle_follow
	if _follow_easing and weight > _follow.clip_weight:
		_follow.clip_weight = move_toward(_follow.clip_weight, weight, 2.5 * delta)
	else:
		_follow_easing = false
		_follow.clip_weight = weight


## Clapping (see clap_hz): on while `celebrate` or `celebrate_left` is, off
## once he walks.
func _update_clap(speed: float, delta: float) -> void:
	celebrate_left = 0.0 if speed > 0.5 else maxf(celebrate_left - delta, 0.0)
	var want := 1.0 if celebrate > 0.0 or celebrate_left > 0.0 else 0.0
	_clap = move_toward(_clap, want, delta / (clap_in if want > _clap else clap_out))
	_clap_beat = fposmod(_clap_beat + delta * clap_hz, 60.0) if _clap > 0.0 else 0.5  # starting open


## How far into a clap his fists are: 0 wide apart .. 1 smacked together.
func clap_smack() -> float:
	if _clap <= 0.0:
		return 0.0
	return absf(1.0 - 2.0 * fposmod(_clap_beat, 1.0))  # straight in, straight out


## The nod and bob: down on every `clap_bounce`th clap and back up between.
func clap_bounce_now() -> float:
	if _clap <= 0.0:
		return 0.0
	return 0.5 + 0.5 * cos(TAU * _clap_beat / maxf(clap_bounce, 1))


## Subjugating: one arm shoving, then both rising with the villager, and the
## head thrown back on a spring when its head snaps back, trembling.
func _update_subjugating(delta: float) -> void:
	var w := TAU * recoil_hz
	_recoil_vel += (w * w * (channel_recoil - _recoil) - 2.0 * recoil_damping * w * _recoil_vel) * delta
	_recoil += _recoil_vel * delta
	if channel_recoil == 0.0 and absf(_recoil) < 1e-3 and absf(_recoil_vel) < 1e-2:
		_recoil = 0.0
		_recoil_vel = 0.0
	var push := smoothstep(0.0, 1.0, channel_push)
	_follow.reach_one = push
	_follow.lunge = push * smoothstep(0.0, 1.0, channel)
	_follow.lunge_angles = Vector3(deg_to_rad(push_twist), deg_to_rad(push_lean), deg_to_rad(push_tilt))
	if is_nan(_held_raise):
		_held_raise = _follow.reach_raise  # the placement's own held-up reach
	if channel_lift >= 0.0:
		var raise := lerpf(lift_raise.x, lift_raise.y, smoothstep(0.0, 1.0, channel_lift))
		_follow.reach_raise = deg_to_rad(lerpf(raise, 0.0, push))  # the shove goes straight at it
	else:
		_follow.reach_raise = _held_raise
	_follow.head_throw = deg_to_rad(recoil_throw) * _recoil + deg_to_rad(snap_throw) * snap_back
	_follow.head_tremble = deg_to_rad(recoil_tremble) * clampf(_recoil, 0.0, 1.0) * _strain
	# Steady arms are held dead straight; straining, the forearms give a little.
	if is_nan(_held_straight):
		_held_straight = _follow.reach_straight
	_follow.reach_straight = lerpf(1.0, _held_straight, _strain)


## How far a ledge step reaches on from the body's middle to land `gap`
## short of the lip.
func _step_to(gap: float) -> float:
	return maxf(0.0, lip_distance - gap)


func poke(target: Vector3) -> void:
	_poke_t = 0.0
	_poke_target = target


## How far into a poke the arm is: 0 at rest .. 1 at full stretch.
func poke_amount() -> float:
	return _jab(_poke_t, poke_thrust, poke_hold, poke_back)


## A jab `t` seconds in (-1: none): snapping out over `out` seconds, easing
## into the stretch, held for `hold`, back over `back`; 0 at rest .. 1 out.
static func _jab(t: float, out: float, hold: float, back: float) -> float:
	if t < 0.0:
		return 0.0
	if t < out:
		var u := t / out
		return 1.0 - (1.0 - u) * (1.0 - u)
	return 1.0 - smoothstep(0.0, 1.0, (t - out - hold) / back)


## The poke takes the one-armed reach (FollowThrough.reach_one) unless his
## powers have his arms.
func _update_poke(delta: float) -> void:
	if _poke_t < 0.0:
		return
	_poke_t += delta
	if _poke_t >= poke_thrust + poke_hold + poke_back:
		_poke_t = -1.0
		return
	if channel > 0.0 or channel_push > 0.0:
		return
	_jab_arm(poke_amount(), _poke_target, poke_lunge)


## One arm jabbed `e` of the way (0..1) straight at `target`, the shoulder
## lunging in by `lunge` of that; `lead` picks the arm (see
## FollowThrough.reach_lead).
func _jab_arm(e: float, target: Vector3, lunge: float, lead := Vector3.ZERO) -> void:
	_follow.reach = e
	_follow.reach_target = target
	_follow.reach_lead = lead
	_follow.reach_one = 1.0
	_follow.reach_raise = 0.0
	_follow.reach_straight = 1.0
	_follow.lunge = e * lunge
	_follow.lunge_angles = Vector3(deg_to_rad(push_twist), deg_to_rad(push_lean), deg_to_rad(push_tilt))


## The face the playing clip has him make now, if no mood has his face.
func _clip_face() -> StringName:
	if not _action_playing or subjugated or scowl_hold or cheery_hold or annoyed_hold \
			or wide_hold or sad_hold or grumpy > 0.0:
		return &""
	var at := animation_player.current_animation_position
	for beat: Array in CLIP_FACES.get(current, []):
		if at >= beat[0] and at < beat[1]:
			return beat[2]
	return &""


func pull_face(key: StringName, seconds: float) -> bool:
	if blinker == null or not key in [&"cheery", &"annoyed", &"scowl"]:
		return false
	_face = key
	_face_t = 0.0
	_face_len = seconds
	return true


func swat(at: Vector3, across: Vector3) -> float:
	_swat_t = 0.0
	_swat_at = at
	_swat_across = across
	return swat_out


## How far into a swat the arm is: 0 at rest .. 1 out at the item.
func swat_amount() -> float:
	return _jab(_swat_t, swat_out, swat_hold, swat_back)


func _update_swat(delta: float) -> void:
	if _swat_t < 0.0:
		return
	_swat_t += delta
	if _swat_t >= swat_out + swat_hold + swat_back:
		_swat_t = -1.0
		return
	var sweep := lerpf(-0.3 * swat_sweep, swat_sweep, smoothstep(0.0, swat_out + swat_hold, _swat_t))
	_jab_arm(swat_amount(), _swat_at + _swat_across * sweep, swat_lunge, _swat_across)


## Bank into curves: sideways acceleration is speed x turning rate. Not while
## a transition clip (skid, pivot...) has the body, or he'd bank mid-spin.
func _update_bank(turned: float, speed: float, walk_speed: float, sprint_speed: float, delta: float) -> void:
	_turn_rate = lerpf(_turn_rate, turned / maxf(delta, 0.001), clampf(15.0 * delta, 0.0, 1.0))
	var sprint := clampf((speed - walk_speed) / maxf(sprint_speed - walk_speed, 0.01), 0.0, 1.0)
	var limit := lerpf(max_bank_walk, max_bank_sprint, sprint) * clampf(speed / maxf(walk_speed, 0.01), 0.0, 1.0)
	var target := 0.0 if transition != &"" else clampf(speed * _turn_rate * bank_per_ms2, -limit, limit)
	target *= 1.0 - 0.8 * _spin_lift  # spinning round like a kid, he stays upright
	if _balance:
		target += _balance.balance_weight() * (sin(_balance.rock) * 7.0 + 7.0 * _balance.perch)
		target += smoothstep(0.55, 1.0, _balance.depth) * sin(_balance.phase) * 5.0
	var w := TAU * bank_hz
	_bank_vel += (w * w * (target - _bank) - 2.0 * bank_damping * w * _bank_vel) * delta
	_bank += _bank_vel * delta
	rotation.z = deg_to_rad(_bank)  # +Z tips him to his left, into a left turn


## Lean into acceleration (pivoting at the feet) and stretch with it, both on
## springs so they ease in and wobble back. Volume is kept: taller is thinner.
func _update_springs(delta: float) -> void:
	var w := TAU * spring_hz
	var slope := 0.0 if transition != &"" else clampf(rad_to_deg(atan(_incline)) * slope_lean, -max_slope_lean, max_slope_lean)
	if transition == &"sit_slide":
		# Sliding: pressed against the slope, tilted to its full grade (the
		# clip lies back along its own ground, which becomes the slope).
		slope = -rad_to_deg(atan(_incline))
	# The surge tuck: held while he's still driving up to speed.
	_surge_left = maxf(_surge_left - delta, 0.0)
	if _surge_left < surge_hold - 0.25 and _accel < 0.5:
		_surge_left = 0.0
	var tuck_goal := _surge_amount if _surge_left > 0.0 and transition == &"" else 0.0
	var tw := TAU * 3.0
	_tuck_vel += (tw * tw * (tuck_goal - tuck) - 2.0 * 0.8 * tw * _tuck_vel) * delta
	tuck += _tuck_vel * delta
	if _follow:
		_follow.tuck = deg_to_rad(surge_tuck) * tuck
		_follow.look = head_look * (PI / 180.0)
		_follow.look_target = _look_point
		_follow.nod = deg_to_rad(surge_nod) * tuck
	var effort := smoothstep(0.0, 1.0, channel)
	var lean_target := clampf(_accel * accel_lean_per_ms2, -max_accel_lean, max_accel_lean) + slope + surge_lean * tuck + channel_lean * effort
	if _balance:
		lean_target += _balance.balance_weight() * lerpf(9.0, 4.0 + 5.0 * sin(_balance.rock), _balance.perch)
		lean_target -= 6.0 * _balance.depth
	_lean_vel += (w * w * (lean_target - _lean) - 2.0 * spring_damping * w * _lean_vel) * delta
	_lean += _lean_vel * delta
	var stretch_target := clampf(_accel * stretch_per_ms2, -max_stretch, max_stretch) - channel_crouch * effort
	_stretch_vel += (w * w * (stretch_target - _stretch) - 2.0 * spring_damping * w * _stretch_vel) * delta
	var limit := max_stretch * 1.5
	_stretch = clampf(_stretch + _stretch_vel * delta, -limit, limit)
	rotation.x = deg_to_rad(-_lean)
	var k := 1.0 + _stretch + pull - clap_bob * smoothstep(0.0, 1.0, _clap) * clap_bounce_now()  # bobbing along
	scale = Vector3(1.0 / sqrt(k), k, 1.0 / sqrt(k))


func set_head_look(pitch_deg := 0.0, yaw_deg := 0.0, roll_deg := 0.0) -> void:
	head_look = Vector3(pitch_deg, yaw_deg, roll_deg)
	_look_point = null


func look_at_point(world: Vector3) -> void:
	_look_point = world
	var from := get_eye_position()
	var d := global_basis.orthonormalized().inverse() * (world - from)  # he faces -Z, his left is -X
	var flat := Vector2(d.x, d.z).length()
	var yaw := rad_to_deg(atan2(-d.x, -d.z))
	if absf(yaw) > 140.0 and signf(yaw) != signf(head_look.y) and head_look.y != 0.0:
		yaw = -yaw  # right behind him: keep turning the way he already was
	head_look = Vector3(rad_to_deg(atan2(-d.y, flat)), clampf(yaw, -100.0, 100.0), head_look.z)


func motion_event(event: StringName, amount := 1.0) -> void:
	if event in BLINK_ON:
		blink()  # people blink as their head whips round
	match event:
		&"bump":
			close_eyes(0.12)
			_stretch_vel -= 1.6 * amount
			_lean_vel -= 230.0 * amount
			if _follow:
				_follow.kick(global_basis.z, 5.0 * amount)
		&"teeter":
			if _balance:
				_end_transition()
				_ledge_step = Basis(Vector3.UP, rotation.y) * Vector3.FORWARD * _step_to(teeter_gap)
				_balance.begin_teeter()
				_lean_vel += 95.0
				blink()
		&"surge":
			# The usual little recoil (a dip, rocking back), then tuck and drive.
			_stretch_vel -= surge_dip * amount
			_lean_vel -= 30.0 * amount
			_surge_amount = amount
			_surge_left = surge_hold
		&"start", &"start_sprint":
			# Dip first, then the acceleration stretches him up and away.
			_stretch_vel -= sprint_start_dip if event == &"start_sprint" else start_dip
			if transition in SOFT_TRANSITIONS:
				_end_transition()
		&"turn_step":
			# Setting off round on the spot (TurnSteps does the feet): a
			# bigger turn gets a little hop.
			if transition in SOFT_TRANSITIONS:
				_end_transition()
			_stretch_vel -= 0.6 * smoothstep(0.55, 1.0, amount)
		&"hard_stop":
			# After a proper sprint (the motor decides) he skids and settles.
			_replace_transition(&"stop", 0.12)
		&"stop":
			# Anything gentler settles: the back foot steps up beside the
			# planted one and he rocks to a halt (whichever foot leads now).
			var was := current
			var phase := 0.0
			if animation_player and was in GAITS:
				phase = animation_player.current_animation_position / maxf(animation_player.current_animation_length, 0.001)
			if transition != &"":
				_end_transition()
			if amount > 0.4 and was in GAITS:
				_play_transition(&"settle_l" if phase < 0.25 or phase >= 0.75 else &"settle_r", 0.12)
		&"skid":
			_play_transition(&"skid", 0.08)
		&"hairpin_left", &"hairpin_right":
			# Round a tight turn on one peg with a little hop; the motor then
			# sends "scramble" as he pushes off.
			_replace_transition(&"hairpin_l" if event == &"hairpin_left" else &"hairpin_r", 0.06)
		&"ledge_pivot", &"pivot_left", &"pivot_right":
			var ledge := event == &"ledge_pivot"
			if ledge and _balance:
				_balance.teeter = minf(_balance.teeter, 0.4)
			var clip := &"pivot_r" if event == &"pivot_right" else &"pivot_l"
			var start := CharacterMotor.PIVOT_PLANT if ledge else 0.0
			if _play_transition(clip, 0.09 if ledge else 0.08, start):
				animation_player.speed_scale = animation_player.get_animation(clips[clip]).length / maxf(amount, 0.01)
			elif transition != &"":
				_end_transition()
		&"resume_walk":
			_end_transition()
		&"trip":
			# Over onto his bottom: a bump of squash, then sliding along sat down.
			_stretch_vel -= 1.2
			_replace_transition(&"sit_slide", 0.12)
		&"get_up":
			# Popping up mid-slide: a quick spring up into the stride.
			_stretch_vel += 0.8
			_replace_transition(&"get_up", 0.08)
		&"jostle":
			# Thrown the way he was going (his facing hasn't come round yet).
			if _follow:
				_follow.kick(-global_basis.z, jostle_kick * (1.0 + jostle_growth * _jostles))
			_jostles += 1.0
		&"shake_off":
			_jostles = 0.0
			_replace_transition(&"shake_off", 0.1)
		&"release":
			# Letting go of what he held, the effort spent: his arms rebound
			# up and flop back down, and he springs up and rocks back, exhaling.
			_releasing = true
			if _follow:
				_follow.recoil(deg_to_rad(release_kick) * amount)
			_stretch_vel += 0.45
			_lean_vel -= release_lean * amount
		&"startle":
			# Shooed off a building site: a jolt up, arms flapping up and
			# rocking back, eyes wide open (no blink: the surprise shows).
			_stretch_vel += 1.5 * amount
			_lean_vel -= 140.0 * amount
			if _follow:
				_follow.recoil(deg_to_rad(startle_flap) * amount)
		&"scramble":
			_stretch_vel += pivot_push
			_scramble = scramble_time
			if transition in SCRAMBLE_PHASE and has_clip(&"run") and not _action_playing:
				# Straight into the stride the pivot ended on.
				animation_player.play(clips[&"run"], scramble_blend)
				animation_player.seek(SCRAMBLE_PHASE[transition] * animation_player.current_animation_length, true)
				transition = &""
				current = &"run"
			elif transition != &"":
				_end_transition()


func _replace_transition(clip: StringName, blend: float) -> void:
	if not _play_transition(clip, blend) and transition != &"":
		_end_transition()


func _play_transition(clip: StringName, blend: float, start := 0.0) -> bool:
	if animation_player == null or _action_playing or not has_clip(clip):
		return false
	animation_player.speed_scale = 1.0
	if start > 0.0:
		# Enter on the planted peg without a seek publishing an extra pose.
		animation_player.play_section(clips[clip], start * animation_player.get_animation(clips[clip]).length, -1.0, blend)
	else:
		animation_player.play(clips[clip], blend)
	current = clip
	transition = clip
	return true


func _end_transition() -> void:
	transition = &""
	current = &""  # locomotion picks the clip again


func _on_animation_finished(_clip: StringName) -> void:
	_action_playing = false
	if _then != &"":
		play_action(_then)
	if transition in AUTO_END_TRANSITIONS:
		_end_transition()


## Uphill, steps come quicker (and so shorter) than the ground speed alone.
func _climb_cadence() -> float:
	return 1.0 + uphill_cadence * maxf(_incline, 0.0)


## Play a clip once over everything else, `then` another straight after it.
func play_action(action: StringName, speed := 1.0, from := -1.0, then := &"") -> bool:
	if animation_player == null or not has_clip(action):
		return false
	animation_player.speed_scale = speed
	if from >= 0.0:
		animation_player.play(clips[action], 0.0)
		animation_player.seek(from, true)
	else:
		animation_player.play(clips[action], 0.04 if action == &"be_subjugated" else blend_time)
	current = action
	transition = &""
	_action_playing = true
	_then = then
	return true


func is_playing_action() -> bool:
	return _action_playing


func forget_motion() -> void:
	_last_yaw = NAN
	if _follow:
		_follow.reset()


func stop_action() -> void:
	if _action_playing:
		_action_playing = false
		_then = &""
		current = &""  # locomotion picks the clip again
