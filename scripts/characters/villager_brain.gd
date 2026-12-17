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
var _pause := 0.0
var _stuck := 0.0
var _last_pos := Vector3.ZERO
var _last_spot := Vector3.ZERO
var _turning := false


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
	if _performing and _motor and not (_motor.ragdoll and _motor.ragdoll.limp):
		if _motor.visual and _motor.visual.is_playing_action():
			return
		_performing = false
		_motor.frozen = false
	if _motor == null or _motor.ragdoll == null or _motor.ragdoll.limp or _motor.frozen:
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
	var grid := get_tree().get_first_node_in_group("world_grid") as WorldGrid
	for attempt in 12:
		var a := randf() * TAU
		var r := sqrt(randf()) * wander_radius
		var p := home + Vector3(cos(a), 0, sin(a)) * r
		if grid == null:
			return p
		var cell := grid.world_to_cell(p)
		if grid.is_walkable(cell) and grid.get_water_depth_at(p) <= 0.0 \
				and grid.get_level(cell) == grid.get_level(grid.world_to_cell(home)) \
				and grid.get_kind(cell) not in [WorldGrid.Kind.STAIRS, WorldGrid.Kind.RAMP]:
			return p
	return home


## Look at the Imp when he's near; turn to face him when stood still.
func _notice(delta: float, may_turn: bool) -> void:
	var imp := get_tree().get_first_node_in_group("player") as CharacterMotor
	if imp == null or _motor.visual == null:
		return
	var to := imp.global_position - _motor.global_position
	to.y = 0.0
	if to.length() > notice_distance:
		_motor.visual.set_head_look()
		return
	_motor.visual.look_at_point(imp.global_position + Vector3.UP * 0.7)
	if may_turn and to.length() > 0.1:
		var want := atan2(-to.x, -to.z)
		if absf(angle_difference(_motor.facing_yaw, want)) > deg_to_rad(turn_after) or _turning:
			_turning = absf(angle_difference(_motor.facing_yaw, want)) > deg_to_rad(8.0)
			_motor.facing_yaw = rotate_toward(_motor.facing_yaw, want, turn_rate * delta)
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
		go_home()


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
