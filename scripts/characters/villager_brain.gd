class_name VillagerBrain
extends Node
## What a villager does on its own, in one of three modes (switched from the
## debug menu). A child of the villager's CharacterMotor. No memory: nothing
## here is saved, and the test villager has no save entry.
##
## - TESTING: a live villager, as "normal" is defined so far (proposal,
##   awaiting owner review): it potters about near home, strolling to a spot
##   a few metres away, pausing a while, strolling on; when the Imp comes
##   near it looks at him, and stood still it turns to face him. The Imp can
##   shove it along by walking into it.
## - STATIC: locked to its starting spot and facing; it doesn't move itself
##   and can't be moved.
## - MOTIONLESS: alive like TESTING (it looks at and turns to the Imp) but it
##   never walks anywhere itself. The Imp can shove it off its spot; 10 s
##   after it was last moved it pops back to its starting spot, as it does
##   whenever MOTIONLESS is picked again.
##
## Shooed (`scurry`, when a structure is placed over it from the overlook):
## in TESTING or MOTIONLESS it jumps a little, startled, and scurries off at
## a sprint to the nearest open spot clear of the building site (proposal,
## awaiting owner review). STATIC stands its ground.
##
## Poked (CharacterMotor.poked, a stick): in TESTING or MOTIONLESS it stops
## and whips round to stare at whoever did it for `poked_stare` seconds
## (proposal). STATIC stands its ground.
##
## Annoyed (proposal): poked, in any mode, it's annoyed for `annoyed_time`
## seconds (or till the debug menu calms it): its brow furrows (the annoyed
## eyes) and it swats the next poke it sees coming out of the poker's hand
## (CharacterMotor.swat), before it lands, then stares at them as if poked.
## Each poke or swat starts the time again.
##
## In build mode (the map overlook up, IsoCamera.overlook) TESTING and
## MOTIONLESS villagers carry on but keep their eyes up on the high camera,
## like Miis looking up at you (owner request): stood still they turn to face
## it, and shooed they whip round to face it as they jump, so their surprise
## shows; they look down to scurry off, then back up.
##
## Interactions (INT-01, not built yet) will treat it like any villager in
## TESTING and MOTIONLESS.

enum Mode { TESTING, STATIC, MOTIONLESS }

@export var mode: Mode = Mode.STATIC:
	set(value):
		mode = value
		if _motor and _motor.is_node_ready():
			_enter_mode()
@export_group("Testing")
## How far from home it strolls, and its pace (share of walking speed).
@export var wander_radius := 3.0
@export_range(0.2, 1.0) var stroll_pace := 0.7
## Seconds it pauses between strolls.
@export var pause_min := 4.0
@export var pause_max := 9.0
@export_group("Noticing")
## Within this distance it looks at the Imp; stood still it turns to face him
## once he's more than `turn_after` degrees off to one side.
@export var notice_distance := 3.0
@export var turn_after := 60.0
@export var turn_rate := 2.5
@export_group("Shooed")
## The startled jump (upward speed, m/s), how long it hangs before it runs,
## and how long it'll scurry before giving up on reaching its spot.
@export var hop_speed := 2.3
@export var hop_time := 0.22
@export var scurry_limit := 3.0
## In build mode they look this far (m) up the camera's line of sight from
## their head (far enough to read as "at the camera").
@export var look_up_distance := 30.0
## Startled, how fast it whips round to face the camera (radians a second).
@export var startle_turn_rate := 16.0
@export_group("Poked")
## How long it stares at whoever poked it.
@export var poked_stare := 1.5
@export_group("Annoyed")
## How long a poke leaves it annoyed (seconds).
@export var annoyed_time := 10.0
@export_group("Motionless")
## Seconds after it was last moved before it pops back to its spot.
@export var return_after := 10.0

var home := Vector3.ZERO
var home_facing := 0.0
## Seconds left before a shoved MOTIONLESS villager pops home (-1: not shoved).
var return_in := -1.0

var _motor: CharacterMotor
var _goal := Vector3.ZERO
var _walking := false
var _performing := false  # playing a clip from the debug menu, held still
## Being cleansed (see CleanseSequence), while it's under way.
var _cleanse: CleanseSequence = null
## Being subjugated: by whom (it turns to face them as it rises), and seconds in.
var _subjugator: Node3D = null
var _subjugated_for := 0.0
## The subjugator's side of it (his arms out at it, hair on end...), if he can.
var _channel: SubjugationChannel = null
## While rising (seconds into the be_subjugated clip) it turns to face its
## subjugator, at most this fast (degrees a second).
@export var subjugate_turn := Vector2(0.45, 2.4)
@export var subjugate_turn_rate := 150.0
## Locking up, it's shoved straight back from its subjugator (if nearer than
## `subjugate_distance` metres) over `subjugate_push_time` seconds, fast then
## easing off, stopping at anything in the way: room to rise and be seen.
@export var subjugate_distance := 2.2
@export var subjugate_push_time := 0.13
var _push := Vector3.ZERO
var _pause := 0.0
var _stuck := 0.0
var _last_pos := Vector3.ZERO
var _last_spot := Vector3.ZERO
var _turning := false
## Shooed: seconds left of the startled hop, then of scurrying, and where to.
var scurrying := false
var _hop_left := 0.0
var _scurry_left := 0.0
var _scurry_goal := Vector3.ZERO
## Poked: who by, and seconds left of staring at them.
var _poked_by: CharacterMotor = null
var _stare_left := 0.0
## Seconds left of being annoyed (INF: till calmed; 0: not annoyed).
var annoyed_left := 0.0


func _ready() -> void:
	_motor = get_parent() as CharacterMotor
	if _motor == null:
		push_warning("VillagerBrain must be a child of a CharacterMotor")
		return
	add_to_group("villager_brain")
	# The motor readies after its children (and only then has its Ragdoll).
	if _motor.is_node_ready():
		_setup()
	else:
		_motor.ready.connect(_setup, CONNECT_ONE_SHOT)


func _setup() -> void:
	home = _motor.global_position
	home_facing = deg_to_rad(_motor.start_facing_degrees)
	_motor.drowned.connect(_on_drowned)
	_motor.ragdoll.stood_up.connect(_on_got_up)
	_motor.poked.connect(_on_poked)
	_motor.swatted.connect(_on_swatted)
	_enter_mode()


## Pick a mode (the debug menu). Picking MOTIONLESS again sends it home.
func set_mode(new_mode: Mode) -> void:
	if new_mode == mode and mode == Mode.MOTIONLESS:
		go_home()
		return
	mode = new_mode


## Back to the starting spot and facing at once.
func go_home() -> void:
	if _motor.ragdoll.limp:
		_motor.ragdoll.get_up(false)
	_motor.ragdoll.cancel_rising()
	_motor.teleport(home)
	_motor.facing_yaw = home_facing
	_motor.move_direction = Vector3.ZERO
	_walking = false
	_pause = randf_range(pause_min, pause_max)
	return_in = -1.0
	_last_spot = home


func _enter_mode() -> void:
	_motor.move_direction = Vector3.ZERO
	_walking = false
	_pause = randf_range(pause_min * 0.5, pause_max * 0.5)
	return_in = -1.0
	_motor.pushable = mode != Mode.STATIC
	if mode == Mode.STATIC or mode == Mode.MOTIONLESS:
		go_home()
	if _motor.visual:
		_motor.visual.set_head_look()


func _physics_process(delta: float) -> void:
	if annoyed_left > 0.0:
		annoyed_left -= delta
		if annoyed_left <= 0.0:
			set_annoyed(0.0)
	if _cleanse:
		if _cleanse.step(delta):
			return
		_cleanse = null
	if _performing and _motor and not (_motor.ragdoll and _motor.ragdoll.limp):
		if _motor.visual and _motor.visual.is_playing_action():
			_face_subjugator(delta)
			return
		_performing = false
		if _subjugator_active():
			_subjugator = null
			_end_channel(true)  # it's over: he lets go
			_motor.visual.set(&"subjugated", true)  # lands in the subjugated idle's own pose
		_motor.frozen = false
	if _channel and _motor and _motor.ragdoll and _motor.ragdoll.limp:
		_end_channel()  # knocked out of it: he loses his hold
	if _motor == null or _motor.ragdoll == null or _motor.ragdoll.limp or _motor.frozen:
		return
	if scurrying:
		_scurry(delta)
		return
	if _stare_left > 0.0:
		_stare(delta)
		return
	match mode:
		Mode.STATIC:
			_motor.move_direction = Vector3.ZERO
			if _motor.global_position.distance_to(home) > 0.05:
				go_home()  # nothing moves it
		Mode.MOTIONLESS:
			_motor.move_direction = Vector3.ZERO
			_notice(delta, true)
			_count_back(delta)
		Mode.TESTING:
			_wander(delta)
			_notice(delta, not _walking)


const NON_FLAT_KINDS := [WorldGrid.Kind.STAIRS, WorldGrid.Kind.RAMP]
var _grid: WorldGrid
var _imp: CharacterMotor


func _world_grid() -> WorldGrid:
	if _grid == null or not is_instance_valid(_grid):
		_grid = get_tree().get_first_node_in_group("world_grid") as WorldGrid
	return _grid


func _player() -> CharacterMotor:
	if _imp == null or not is_instance_valid(_imp):
		_imp = get_tree().get_first_node_in_group("player") as CharacterMotor
	return _imp


## Shooed off `area` (tiles: a building site): jump, startled, and scurry
## to the nearest open spot clear of it, away from its middle. False if it
## can't (STATIC, limp, busy, or nowhere to go).
func scurry(area: Rect2i) -> bool:
	if mode == Mode.STATIC or _motor == null or _motor.frozen or (_motor.ragdoll and (_motor.ragdoll.limp or _motor.ragdoll.rising)):
		return false
	if scurrying:
		return true
	var grid := _world_grid()
	if grid == null:
		return false
	var here := grid.world_to_cell(_motor.global_position)
	var here_level := grid.get_level(here)
	var middle := Vector2(area.position) + Vector2(area.size) * 0.5 - Vector2(0.5, 0.5)
	var clear := area.grow(1)
	var best := Vector2i(-1, -1)
	var best_score := INF
	var search := area.grow(5)
	for x in range(search.position.x, search.end.x):
		for z in range(search.position.y, search.end.y):
			var c := Vector2i(x, z)
			if clear.has_point(c) or not grid.in_bounds(c) or not grid.is_walkable(c) \
					or grid.get_level(c) != here_level or grid.get_water_depth_at(grid.cell_to_world(c)) > 0.0 \
					or grid.get_kind(c) in NON_FLAT_KINDS:
				continue
			# Near, and away from the middle of the site rather than across it.
			var score := Vector2(c - here).length() - 0.6 * Vector2(c).distance_to(middle)
			if score < best_score:
				best_score = score
				best = c
	if best.x < 0:
		return false
	_scurry_goal = grid.cell_to_world(best)
	scurrying = true
	_hop_left = hop_time
	_scurry_left = scurry_limit
	_walking = false
	_turning = false
	_motor.move_direction = Vector3.ZERO
	_motor.velocity.y = hop_speed
	if _motor.visual:
		_motor.visual.motion_event(&"startle")
	return true


func _scurry(delta: float) -> void:
	if _hop_left > 0.0:
		_hop_left -= delta
		_motor.move_direction = Vector3.ZERO
		var cam := build_view()
		if cam and _motor.visual:
			# Startled: whips round to stare up at whoever clicked.
			_motor.facing_yaw = rotate_toward(_motor.facing_yaw, CharacterVisual.camera_facing_yaw(cam), startle_turn_rate * delta)
			_look_up(cam)
		return
	var to := _scurry_goal - _motor.global_position
	to.y = 0.0
	_scurry_left -= delta
	if to.length() < 0.25 or _scurry_left <= 0.0:
		scurrying = false
		_motor.sprinting = false
		_motor.move_direction = Vector3.ZERO
		_pause = randf_range(1.5, 3.0)
		_last_spot = Vector3.INF  # MOTIONLESS: counts as just moved
		return
	if not _motor.sprinting and _motor.visual:
		_motor.visual.set_head_look()  # eyes down: where it's going
		_motor.visual.motion_event(&"start_sprint")
	_motor.sprinting = true
	_motor.move_direction = to.normalized()


## Play `clip` once where it stands (debug menu), held still till it ends.
func perform(clip: StringName) -> bool:
	if _motor == null or _motor.visual == null or (_motor.ragdoll and (_motor.ragdoll.limp or _motor.ragdoll.rising)):
		return false
	_motor.move_direction = Vector3.ZERO
	_motor.velocity = Vector3.ZERO
	if not _motor.visual.play_action(clip):
		return false
	_motor.frozen = true
	_performing = true
	return true


## Be subjugated by `by` (the Imp): it locks up as if bound (shoved back from
## `by` to `subjugate_distance`), rises into the
## air (turning to face `by`), is crucified, its head snapping back, twitching
## and spinning round, then slumps and sinks back down subjugated (the
## be_subjugated clip, then the subjugated mood). Its paths don't change. False
## if it can't (limp, getting up, already subjugated or no such clip).
func subjugate(by: Node3D) -> bool:
	if _motor == null or _motor.visual == null or _motor.visual.get(&"subjugated") or _subjugator_active():
		return false
	if not _motor.visual.has_clip(&"be_subjugated") or not perform(&"be_subjugated"):
		return false
	_walking = false
	scurrying = false
	_subjugator = by
	_subjugated_for = 0.0
	var away := _motor.global_position - by.global_position
	away.y = 0.0
	if away.length() < 0.05:
		away = Basis(Vector3.UP, _motor.facing_yaw) * Vector3.BACK  # right on top: back the way it faces
	# A static villager stands its ground (nothing moves it): no shove.
	_push = Vector3.ZERO if mode == Mode.STATIC else away.normalized() * maxf(subjugate_distance - away.length(), 0.0)
	_end_channel()
	if by is CharacterMotor and (by as CharacterMotor).visual:
		_channel = SubjugationChannel.new(by, _motor)
	return true


func _end_channel(released := false) -> void:
	if _channel:
		_channel.finish(released)
		_channel = null


## Cleanse a subjugated villager back to itself: its head snaps back as if
## shot, it falls into a ragdoll, rolls onto its back, blinks its own eyes
## back and gets up (see CleanseSequence). False if it isn't subjugated, is
## limp, or is already being cleansed or subjugated.
func cleanse() -> bool:
	if _motor == null or _motor.visual == null or not _motor.visual.get(&"subjugated") or _cleanse != null:
		return false
	if _subjugator_active() or _motor.ragdoll == null or _motor.ragdoll.limp or _motor.ragdoll.rising:
		return false
	_performing = false
	_walking = false
	_cleanse = CleanseSequence.new(_motor)
	return true


## Whether it's being cleansed right now.
func is_being_cleansed() -> bool:
	return _cleanse != null


## Whether it's being subjugated right now (the sequence under way).
func is_being_subjugated() -> bool:
	return _subjugator_active() and _performing


func _subjugator_active() -> bool:
	return _subjugator != null and is_instance_valid(_subjugator)


static func _push_ease(t: float, duration: float) -> float:
	return 1.0 - pow(1.0 - clampf(t / duration, 0.0, 1.0), 3.0)


func _face_subjugator(delta: float) -> void:
	if not _subjugator_active():
		return
	var was := _subjugated_for
	# Follow the sampled pose, including playback rate changes and holds.
	var ap: AnimationPlayer = _motor.visual.animation_player
	_subjugated_for = ap.current_animation_position
	if was < subjugate_push_time and _push != Vector3.ZERO:
		_motor.move_and_collide(_push * (_push_ease(_subjugated_for, subjugate_push_time) - _push_ease(was, subjugate_push_time)))
	if _channel and not _channel.drive(_subjugated_for, delta):
		_channel = null
	if _subjugated_for < subjugate_turn.x or _subjugated_for > subjugate_turn.y:
		return
	var to := _subjugator.global_position - _motor.global_position
	if Vector2(to.x, to.z).length() < 0.05:
		return
	var want := atan2(-to.x, -to.z)
	_motor.facing_yaw = rotate_toward(_motor.facing_yaw, want, deg_to_rad(subjugate_turn_rate) * delta)


## TESTING: set off on the next stroll now instead of after the pause.
func stroll_now() -> void:
	if mode == Mode.TESTING and not _walking:
		_pause = 0.0


func _wander(delta: float) -> void:
	if not _walking:
		_motor.move_direction = Vector3.ZERO
		_pause -= delta
		if _pause <= 0.0:
			_goal = _pick_goal()
			_walking = true
			_stuck = 0.0
			_last_pos = _motor.global_position
		return
	var to := _goal - _motor.global_position
	to.y = 0.0
	if to.length() < 0.3:
		_walking = false
		_motor.move_direction = Vector3.ZERO
		_pause = randf_range(pause_min, pause_max)
		return
	_motor.move_direction = to.normalized() * stroll_pace
	# Blocked (a wall, the Imp in the way): give up on this stroll.
	_stuck += delta
	if _stuck > 1.5:
		if _motor.global_position.distance_to(_last_pos) < 0.3:
			_walking = false
			_motor.move_direction = Vector3.ZERO
			_pause = randf_range(1.0, 2.0)
		_stuck = 0.0
		_last_pos = _motor.global_position


## A walkable, dry spot within wander_radius of home (or home itself).
func _pick_goal() -> Vector3:
	var grid := _world_grid()
	var home_level := grid.get_level(grid.world_to_cell(home)) if grid else 0
	for attempt in 12:
		var a := randf() * TAU
		var r := sqrt(randf()) * wander_radius
		var p := home + Vector3(cos(a), 0, sin(a)) * r
		if grid == null:
			return p
		var cell := grid.world_to_cell(p)
		if grid.is_walkable(cell) and grid.get_water_depth_at(p) <= 0.0 \
				and grid.get_level(cell) == home_level \
				and grid.get_kind(cell) not in NON_FLAT_KINDS:
			return p
	return home


## The camera, while build mode (the map overlook) is up, else null.
func build_view() -> IsoCamera:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() as IsoCamera if vp else null
	return cam if cam and cam.overlook and cam.overlook_weight > 0.25 else null


## Eyes up on the high camera.
func _look_up(cam: IsoCamera) -> void:
	var head := _motor.global_position + Vector3.UP * 0.9
	_motor.visual.look_at_point(head + cam.global_basis.z * look_up_distance)


func _turn_toward(want: float, start_deg: float, stop_deg: float, delta: float) -> void:
	var off := absf(angle_difference(_motor.facing_yaw, want))
	if off > deg_to_rad(start_deg) or _turning:
		_turning = off > deg_to_rad(stop_deg)
		_motor.facing_yaw = rotate_toward(_motor.facing_yaw, want, turn_rate * delta)


## Look at the Imp when he's near; turn to face him when stood still. In
## build mode, look up at the camera instead (the Imp is hidden).
func _notice(delta: float, may_turn: bool) -> void:
	var imp := _player()
	if imp == null or _motor.visual == null:
		return
	var cam := build_view()
	if cam:
		_look_up(cam)
		if may_turn:
			_turn_toward(CharacterVisual.camera_facing_yaw(cam), 30.0, 6.0, delta)
		else:
			_turning = false
		return
	var to := imp.global_position - _motor.global_position
	to.y = 0.0
	var dist := to.length()
	if dist > notice_distance:
		_motor.visual.set_head_look()
		return
	_motor.visual.look_at_point(imp.global_position + Vector3.UP * 0.7)
	if may_turn and dist > 0.1:
		_turn_toward(atan2(-to.x, -to.z), turn_after, 8.0, delta)
	else:
		_turning = false


## MOTIONLESS: once shoved off its spot, count down from the last shove.
func _count_back(delta: float) -> void:
	var moved := _motor.global_position.distance_to(_last_spot) > 0.01
	_last_spot = _motor.global_position
	var away := _motor.global_position.distance_to(home) > 0.1
	if not away:
		return_in = -1.0
		return
	if moved or return_in < 0.0:
		return_in = return_after
	return_in -= delta
	if return_in <= 0.0:
		var grid := _world_grid()
		if grid and not grid.is_walkable(grid.world_to_cell(home)):
			home = _motor.global_position  # something's been built on its spot: this is home now
			return_in = -1.0
			return
		go_home()


## Annoyed for `seconds` (INF: till calmed), or calmed down with 0.
func set_annoyed(seconds: float) -> void:
	annoyed_left = maxf(seconds, 0.0)
	_motor.swats_pokes = annoyed_left > 0.0
	if _motor.visual:
		_motor.visual.set(&"annoyed_hold", annoyed_left > 0.0)


func is_annoyed() -> bool:
	return annoyed_left > 0.0


func _on_poked(by: CharacterMotor) -> void:
	set_annoyed(maxf(annoyed_left, annoyed_time))
	if mode == Mode.STATIC or by == null:
		return
	_poked_by = by
	_stare_left = poked_stare
	_walking = false
	_turning = false


func _on_swatted(by: CharacterMotor) -> void:
	_on_poked(by)


## Poked: stopped, whipping round to stare at whoever did it.
func _stare(delta: float) -> void:
	_stare_left -= delta
	_motor.move_direction = Vector3.ZERO
	if not is_instance_valid(_poked_by):
		_stare_left = 0.0
		return
	var to := _poked_by.global_position - _motor.global_position
	if Vector2(to.x, to.z).length() > 0.05:
		_motor.facing_yaw = rotate_toward(_motor.facing_yaw, atan2(-to.x, -to.z), startle_turn_rate * delta)
	if _motor.visual and _poked_by.visual:
		_motor.visual.look_at_point(_poked_by.visual.get_eye_position())
	if _stare_left <= 0.0:
		_pause = randf_range(0.5, 1.5)


func _on_drowned() -> void:
	# Villagers don't die in testing: back home, dry.
	_motor.frozen = false
	_motor.velocity = Vector3.ZERO
	go_home()


func _on_got_up() -> void:
	if mode == Mode.STATIC:
		go_home()
	else:
		_last_spot = Vector3.INF  # counts as just moved
