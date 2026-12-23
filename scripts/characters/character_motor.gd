class_name CharacterMotor
extends CharacterBody3D
## Shared body for the player and NPCs: physics, collision, wading and facing.
##
## A controller (player input, NPC AI) steers it by setting `move_direction`
## and `sprinting`. It knows nothing about how the character looks: the
## appearance is a swappable CharacterVisual in the "Visual" slot, driven only
## through that interface. Swap looks with set_visual() or `visual_scene`.

signal drowned
signal visual_changed(visual: CharacterVisual)
## A transition happened (start, hard_stop, pivot_left, trip, shake_off, ...;
## see CharacterVisual.motion_event). Sent after the visual has been told.
signal motion(event: StringName)
## Poked by `by` (a stick; see get_poked).
signal poked(by: CharacterMotor)
## Swatted a poke by `by` out of their hand (see swat).
signal swatted(by: CharacterMotor)

## Which way the character faces when the scene starts, in degrees around Y
## (0 = facing -Z, away from the default camera; 180 = toward it). Turn this,
## not the node: the body's own rotation stays put.
@export_range(-180.0, 180.0, 1.0) var start_facing_degrees := 0.0
## Whether others walking into this character shove it along (villagers in
## some debug states; see VillagerBrain), and how much of the pusher's speed
## into it carries over.
@export var pushable := false
@export_range(0.0, 1.0) var push_share := 0.85
@export_group("Movement")
@export var walk_speed: float = 2.0
@export var sprint_speed: float = 4.0
@export var acceleration: float = 14.0
@export var air_control: float = 0.4
@export var turn_speed: float = 14.0
## How quickly a sprint builds up past walking pace (m/s per second).
@export var sprint_ramp: float = 4.0
## Letting go after sprinting flat out this long (seconds) is a hard stop.
@export var hard_stop_after: float = 0.6
## Reversing faster than this (m/s) skids to a halt before turning around:
## the stick at least `skid_angle` degrees from where he's going.
@export var skid_speed: float = 3.0
@export var skid_angle: float = 150.0
## Keys are let go a moment before the next is pressed (or both are briefly
## held, cancelling out): a reversal still counts as one for this long
## (seconds) after the last steer, judged on the speed he had then, and a
## gap this short doesn't cut a skid or pivot short.
@export var reverse_grace: float = 0.2
## A hairpin: the stick swung `hairpin_angle` degrees or more from where he's
## going (short of a skid) faster than `hairpin_speed` m/s. Too tight to bank
## round, so he plants his inside peg, spins round on it with a little hop
## over `hairpin_time` seconds, and pushes off the new way keeping
## `hairpin_keep` of his speed.
@export var hairpin_angle: float = 100.0
@export var hairpin_speed: float = 2.5
@export var hairpin_time: float = 0.33
@export_range(0.0, 1.0) var hairpin_keep: float = 0.85
## How hard a skid brakes (like acceleration; lower slides further).
@export var skid_friction: float = 10.0
## How long (seconds) turning round on one peg takes after a skid.
@export_range(0.1, 1.0) var pivot_time: float = 0.5
## Already balanced on the support peg at a ledge. Skip the step onto it.
const PIVOT_PLANT := 0.25
## Speeding back up after easing off (sprint let go and pressed again, or the
## stick eased back and pushed again; any mix): once he has dropped
## `surge_drop` m/s below his recent pace and is asked for at least
## `surge_gap` m/s more than he's going, he tucks forward and drives back up.
## His remembered pace eases down to his speed at `surge_memory` m/s a second,
## so after cruising slower for a couple of seconds it's a plain speed-up.
@export var surge_drop: float = 0.8
@export var surge_gap: float = 1.0
@export var surge_memory: float = 0.6
## Setting off (or nearly stopped) more than `turn_spot_angle` degrees from
## where he faces, he turns on the spot first: feet pattering round at
## `turn_spot_rate` degrees a second, only walking off once he's nearly round.
@export var turn_spot_angle: float = 60.0
@export var turn_spot_rate: float = 720.0
## Include the first scramble step so reversing again goes straight into a turn.
@export var turn_spot_speed: float = 1.0
## Slopes: speed changes by this fraction per unit of incline (rise over run),
## slower uphill and faster down. A starter ramp is about 0.6.
@export var slope_speed: float = 0.25
## Stairs are clambered up on all fours: this much of the usual pace.
@export var stairs_climb_speed: float = 0.6
## Going downhill faster than this (m/s) for `trip_after` seconds trips him onto
## his bottom: he slides down without losing speed and, `slide_past` seconds
## after the slope ends, pops back up and carries straight on.
@export var trip_speed: float = 4.2
@export var trip_after: float = 0.12
@export var slide_past: float = 0.12
## Spamming direction changes: each reversal jostles him (his head and arms
## sway), and too many too fast (an internal tally that each reversal adds 1 to
## and that drains at `jostle_recovery` a second) make him stop and shake it
## off for `shake_time` seconds.
@export var shake_after: float = 6.0
@export var jostle_recovery: float = 1.2
## Spinning round and round (the stick circled, or WASD pressed in turn):
## how far his steering has wound round one way is tallied, draining at
## `spin_unwind` degrees a second (faster when let go), and a reversal
## breaks it. From `spin_turns.x` turns wound up to `spin_turns.y` he goes
## from not spinning to fully (`spin`, eased), and flings his arms out like
## a little kid (proposal). It takes sustained, deliberate spinning: a
## circle or two of the stick, or WASD pressed in turn briskly (about four
## keys a second); a slower WASD round, or ordinary curving, never winds fast
## enough to beat the drain.
@export var spin_turns := Vector2(1.0, 1.75)
@export var spin_unwind: float = 160.0
@export var shake_time: float = 1.2
## How slow you get just before the water becomes deadly (0.5 = half speed).
@export_range(0.1, 1.0, 0.05) var deep_water_speed: float = 0.45
## How far the fitted collision stands clear of the mesh (metres; see
## _fit_collision).
@export var collision_margin: float = 0.02
## Poked (get_poked): how fast it jolts up off the ground (m/s).
@export var poke_hop: float = 1.4
## Swatting a poke away (see swat): it only sees one coming this many degrees
## either side of straight ahead, and flings the item off sideways and up
## this fast (m/s).
@export var swat_angle: float = 100.0
@export var swat_fling := Vector2(1.5, 1.5)

@export_group("Appearance")
## Any CharacterVisual scene, or an imported .glb (wrapped automatically).
@export var visual_scene: PackedScene:
	set(value):
		visual_scene = value
		if is_node_ready():
			set_visual(value)

## Set by the controller each frame: desired world-space direction (length 0..1).
var move_direction := Vector3.ZERO
## Somewhere he's walking to by himself (a Vector3, or null), whatever
## move_direction says: whoever sets it clears it.
var errand = null
var sprinting := false
## When above 0, the pace (m/s) he moves at whatever is asked (a gentle push
## or a sprint alike):
## stomping about in a grump after a tantrum (Ragdoll sets it).
var pace_override := 0.0
## While frozen the body ignores steering (cutscenes, dialogue, dying...).
var frozen := false
## Lying on the ground of his own accord (Flop), his body off behind him.
var lying := false
## Which way the character faces, in radians around Y (0 = facing -Z).
var facing_yaw := 0.0
## True while skidding to a halt before a turnaround (facing is held).
var skidding := false
## True while pivoting round on the spot after a skid (then he scrambles off).
var pivoting := false
## True while spinning round a hairpin on one peg.
var hairpinning := false
## True while turning round on the spot before setting off.
var turning_on_spot := false
## How far (radians, + to his left) where he's heading is from where he faces
## right now: his head and eyes lead a turn by this much (see the controller).
var heading_lead := 0.0
var _hairpin_left := 0.0
var _hairpin_from := 0.0
var _hairpin_to := 0.0
var _hairpin_speed := 0.0
var visual: CharacterVisual

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _grid: WorldGrid
var _was_steering := false
var _face_yaw = null  # face(): the heading he's turning to, or null
## face(): the point his eyes stay on for now (a Vector3), or null.
var watch_point = null
var _watch_left := 0.0
## Rise over run of the ground in the direction of travel (+ uphill).
var incline := 0.0
var _full_sprint_time := 0.0
var _pivot_left := 0.0
var _pivot_duration := 0.0
var _ledge_pivot := false
## Tripped going downhill: sliding on his bottom (or getting up after it).
var sliding := false
var _too_fast := 0.0
var _slide_flat := 0.0
## Stopped, shaking off a spell of frantic back-and-forth.
var shaking := false
## Hidden tally of recent direction reversals (drains over time).
var jostled := 0.0
## How much he's spinning round, 0..1 (see `spin_turns`).
var spin := 0.0
var _wind := 0.0
var _wind_yaw := NAN
var _shake_left := 0.0
var _last_steer := Vector3.ZERO
var _pivot_sign := 1.0
var _pivot_want := 0.0
## Seconds since he was last steered, and his speed then (see `reverse_grace`).
var _since_steer := 0.0
var _steer_speed := 0.0
## Recent top pace (m/s), for telling a speed-up after easing off.
var _pace := 0.0
var _impact_cooldown := 0.0
## Outward normal of the drop once he has deliberately edged closer.
var ledge_direction := Vector3.ZERO
var _ledge_push := 0.0

@onready var _visual_slot: Node3D = $Visual
## Goes limp and gets back up (see Ragdoll); every character has one.
var ragdoll: Ragdoll
## Picks up, carries and uses items (see ItemHolder); every character has one.
var hands: ItemHolder
## Being shoved by someone walking into it (m/s, horizontal), kept apart from
## its own steering so its feet don't think they chose it. Dies away quickly.
var _shove := Vector3.ZERO


## Every character body is in this group (ground mist parts round them).
const GROUP := &"characters"


func _ready() -> void:
	add_to_group(GROUP)
	facing_yaw = deg_to_rad(start_facing_degrees)
	ragdoll = Ragdoll.new()
	ragdoll.name = "Ragdoll"
	add_child(ragdoll)
	hands = ItemHolder.new()
	hands.name = "Hands"
	add_child(hands)
	if visual_scene:
		set_visual(visual_scene)
	else:
		for child in _visual_slot.get_children():
			if child is CharacterVisual:
				_attach_visual(child)


## Replace the character's appearance. Gameplay state (position, velocity,
## facing) is untouched.
func set_visual(scene: PackedScene) -> CharacterVisual:
	for child in _visual_slot.get_children():
		child.queue_free()
		_visual_slot.remove_child(child)
	if scene == null:
		visual = null
		return null
	var inst := scene.instantiate()
	if not inst is CharacterVisual:
		inst = GlbCharacterVisual.wrap(inst)
	_visual_slot.add_child(inst)
	_attach_visual(inst)
	return visual


func _attach_visual(v: CharacterVisual) -> void:
	visual = v
	visual.set_facing(facing_yaw)
	_fit_collision()
	visual_changed.emit(visual)


## Fit the body's collision to its model, so it follows the art: a capsule
## as wide as the torso (the skin on the ragdoll's hips and midsection) from
## the ground up to the middle of the head, and a ball as wide as the head
## round its middle, each `collision_margin` clear of the mesh. Arms and legs
## are left out (the arms give way at walls). A visual without a rig keeps
## the scene's capsule.
func _fit_collision() -> void:
	var col := get_node_or_null(^"Collision") as CollisionShape3D
	var sk := visual.get_skeleton() if visual else null
	if col == null or sk == null:
		return
	var to_body := global_transform.affine_inverse() * sk.global_transform
	var torso := 0.0
	var head_radius := 0.0
	var head_low := INF
	var head_high := -INF
	var by_bone := SkinFit.points_by_bone(sk)
	for b: int in by_bone:
		var piece := Ragdoll.piece_of(sk, b)
		if piece not in ["hips", "midsection", "head"]:
			continue
		for q: Vector3 in by_bone[b]:
			var p := to_body * q
			var out := Vector2(p.x, p.z).length()
			if piece == "head":
				head_radius = maxf(head_radius, out)
				head_low = minf(head_low, p.y)
				head_high = maxf(head_high, p.y)
			else:
				torso = maxf(torso, out)
	if torso <= 0.0 or head_radius <= 0.0:
		return
	var head := Vector3(0.0, (head_low + head_high) * 0.5, 0.0)
	var capsule := CapsuleShape3D.new()
	capsule.radius = torso + collision_margin
	capsule.height = maxf(head.y, capsule.radius * 2.0)
	col.shape = capsule
	col.position = Vector3(0.0, capsule.height * 0.5, 0.0)
	var ball_col := get_node_or_null(^"HeadCollision") as CollisionShape3D
	if ball_col == null:
		ball_col = CollisionShape3D.new()
		ball_col.name = "HeadCollision"
		add_child(ball_col)
	var ball := SphereShape3D.new()
	ball.radius = head_radius + collision_margin
	ball_col.shape = ball
	ball_col.position = Vector3(0.0, head.y, 0.0)
	ball_col.disabled = col.disabled
	visual.lip_distance = breadth()


## A named attachment point (see CharacterVisual.ATTACH_*), or null.
func get_attachment(point: StringName) -> Node3D:
	return visual.get_attachment(point) if visual else null


## Whether the character is in the world at all (the debug menu takes either
## one out for testing): absent, it's hidden (the Imp's smoke hair is part of
## his head, so it goes too), stands still and
## nothing collides with it.
var present := true:
	set(on):
		if on == present:
			return
		present = on
		move_direction = Vector3.ZERO
		velocity = Vector3.ZERO
		if on:
			collision_layer = _present_layers.x
			collision_mask = _present_layers.y
		else:
			_present_layers = Vector2i(collision_layer, collision_mask)
			collision_layer = 0
			collision_mask = 0
		process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		visible = on
		# Anything hung off a plain (non-3D) node wouldn't inherit that:
		# hide those too, so nothing of it is left floating.
		for node in find_children("*", "Node3D", true, false):
			if not node.get_parent() is Node3D:
				(node as Node3D).visible = on
var _present_layers := Vector2i.ZERO


## How far its body reaches out from its middle (metres): its body capsule's
## radius (the head may be wider; see breadth).
func girth() -> float:
	var col := get_node_or_null(^"Collision") as CollisionShape3D
	return col.shape.radius if col and col.shape and "radius" in col.shape else 0.3


## How far any of its collision reaches out from its middle (metres): the
## head ball, when the head is wider than the body. Walls and cliff barriers
## stop its middle this far off.
func breadth() -> float:
	var widest := 0.0
	for col in find_children("*", "CollisionShape3D", false, false):
		if col.shape and "radius" in col.shape:
			widest = maxf(widest, col.shape.radius)
	return widest if widest > 0.0 else girth()


## Poked by `by` (Stick): a startled jolt up and a nudge along `push` (m/s),
## then `poked` for whoever minds (VillagerBrain turns to look). Not while
## limp, lying down or getting up.
func get_poked(by: CharacterMotor, push: Vector3) -> void:
	if lying or (ragdoll and (ragdoll.limp or ragdoll.rising)):
		return
	if not frozen:
		velocity += Vector3(push.x, 0.0, push.z)
		if is_on_floor():
			velocity.y = poke_hop
	if visual:
		visual.motion_event(&"startle", 0.6)
	poked.emit(by)


## Whether it swats pokes away rather than taking them (its brain sets this
## while it's annoyed; see VillagerBrain).
var swats_pokes := false


## Whether it would swat away a poke coming from `by`: swats_pokes, able to
## move, and facing them closely enough to see it coming.
func would_swat(by: CharacterMotor) -> bool:
	if not swats_pokes or frozen or not present or (ragdoll and (ragdoll.limp or ragdoll.rising)):
		return false
	var to := by.global_position - global_position
	to.y = 0.0
	var ahead := Basis(Vector3.UP, facing_yaw) * Vector3.FORWARD
	return to.length() < 0.01 or rad_to_deg(ahead.angle_to(to)) <= swat_angle


## Swat `item` (on its way at it, held by `by`) out of their hand: the arm on
## the side its tip is on sweeps out that way, and as the hand meets it the
## item is flung off that way too, spinning.
func swat(item: Item, by: CharacterMotor) -> void:
	var at := item.tip()
	var right := Basis(Vector3.UP, facing_yaw) * Vector3.RIGHT
	var across := right if (at - global_position).dot(right) >= 0.0 else -right
	var meets := visual.swat(at, across) if visual else 0.0
	swatted.emit(by)
	var fling := across * swat_fling.x + Vector3.UP * swat_fling.y
	get_tree().create_timer(meets, false, true).timeout.connect(func() -> void:
		if is_instance_valid(item) and item.holder and item.holder.motor == by:
			item.holder.knock_away(fling, Vector3.UP * 12.0))


## Turn to face `point` where he stands: round on the spot, feet pattering,
## when it's well off his facing (as setting off would), else straight round.
## His eyes stay on it for `watch` seconds, whatever the cursor or stick
## says. Steering lets go of both.
func face(point: Vector3, watch := 1.5) -> void:
	watch_point = point
	_watch_left = watch
	var to := point - global_position
	if Vector2(to.x, to.z).length() > 0.05:
		_face_yaw = atan2(-to.x, -to.z)


func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_pace = 0.0
	_impact_cooldown = 0.0
	ledge_direction = Vector3.ZERO
	_ledge_push = 0.0
	reset_physics_interpolation()  # jump there, don't glide


func _motion_event(event: StringName, amount := 1.0) -> void:
	if visual:
		visual.motion_event(event, amount)
	motion.emit(event)


## Water depth at the character's feet (0 when dry).
func get_water_depth() -> float:
	return _grid.get_water_depth_at(global_position) if _grid else 0.0


func _physics_process(delta: float) -> void:
	if _grid == null:
		_grid = get_tree().get_first_node_in_group("world_grid") as WorldGrid

	if not is_on_floor():
		velocity.y -= _gravity * delta

	var water_depth := get_water_depth()
	var deadly := _grid.deadly_depth if _grid else INF
	if water_depth > deadly and not frozen:
		frozen = true
		velocity = Vector3.ZERO
		drowned.emit()

	var wanted: Vector3 = (errand - global_position) / 0.3 if errand is Vector3 else move_direction  # slowing up as he gets there
	var direction := Vector3.ZERO if frozen else Vector3(wanted.x, 0, wanted.z).limit_length(1.0)
	var speed := pace_override if pace_override > 0.0 else sprint_speed if sprinting else walk_speed
	speed *= lerpf(1.0, deep_water_speed, clampf(water_depth / deadly, 0.0, 1.0))
	var steering := direction.length() > 0.1
	# Climbing is a little slower and going downhill a little faster.
	if is_on_floor():
		var n := get_floor_normal()
		var d := direction.normalized() if steering else Vector3.ZERO
		if sliding:  # the slope along where he's sliding, whatever the stick says
			d = Vector3(velocity.x, 0, velocity.z).normalized()
		incline = -(n.x * d.x + n.z * d.z) / maxf(n.y, 0.1)
	speed *= clampf(1.0 - slope_speed * incline, 0.6, 1.4)
	var on_stairs := _grid != null and _grid.get_kind(_grid.world_to_cell(global_position)) == WorldGrid.Kind.STAIRS
	if on_stairs and incline > 0.2:
		speed *= stairs_climb_speed
	# Stomping in a grump there's one pace, however gently he's steered.
	var target := (direction.normalized() if pace_override > 0.0 and steering else direction) * speed
	var ground := Vector2(velocity.x, velocity.z)
	_update_spin(direction, steering, delta)
	if _update_shake(direction, steering, delta):
		_pace = 0.0
		_finish_move(on_stairs, delta)
		return
	if _update_slide(ground, delta, on_stairs):
		_finish_move(on_stairs, delta)
		return
	# A reversal straight after letting go (the next key a beat late) is
	# judged on the speed he had while still steered, and brief gaps keep a
	# skid or pivot going (`held`).
	var gap := _since_steer
	var held := steering or gap <= reverse_grace
	var pace := ground.length()
	if steering and gap > 0.0 and gap <= reverse_grace:
		pace = maxf(pace, _steer_speed)
	var off_course := rad_to_deg(Vector2(direction.x, direction.z).angle_to(ground)) if steering and ground.length() > 0.1 else 0.0
	var reversal := not skidding and not hairpinning and steering and pace > skid_speed and absf(off_course) >= skid_angle
	if steering:
		_since_steer = 0.0
		_steer_speed = ground.length()
	else:
		_since_steer += delta
	var steer_yaw := atan2(-direction.x, -direction.z) if steering else facing_yaw
	# Moments the visual can react to: setting off, letting go, skidding into
	# a turnaround, pivoting round on one peg and scrambling off.
	if steering and not _was_steering and not pivoting:
		if not reversal:  # a reversal goes straight into the skid below
			_motion_event(&"start_sprint" if sprinting and pace_override <= 0.0 else &"start")
	elif _was_steering and not steering and not pivoting:
		if ledge_direction == Vector3.ZERO and not frozen and ground.length() > 1.0 and _faces_drop(Vector3(velocity.x, 0, velocity.z).normalized()):
			_motion_event(&"teeter")
			_impact_cooldown = 0.5
		else:
			_motion_event(&"hard_stop" if _full_sprint_time >= hard_stop_after else &"stop", minf(ground.length() / walk_speed, 1.0))
	_was_steering = steering
	if reversal:
		skidding = true
		_motion_event(&"skid")
	elif not _in_turn_maneuver() and steering and ground.length() > hairpin_speed \
			and absf(off_course) >= hairpin_angle:
		# Round on the inside peg: the side the stick swung to.
		hairpinning = true
		_hairpin_left = hairpin_time
		_hairpin_from = facing_yaw
		_hairpin_to = steer_yaw
		_hairpin_speed = ground.length()
		_motion_event(&"hairpin_left" if angle_difference(facing_yaw, _hairpin_to) >= 0.0 else &"hairpin_right")
	elif skidding and not held:
		skidding = false
	elif skidding and steering and ground.length() < 0.6:
		skidding = false
		_start_pivot(steer_yaw, false)
	if ledge_direction != Vector3.ZERO and not _in_turn_maneuver() \
			and direction.dot(ledge_direction) < -0.35 \
			and direction.dot(Basis(Vector3.UP, facing_yaw) * Vector3.FORWARD) < -0.35:
		_start_pivot(steer_yaw, true)
	if pivoting:
		# Spend the eased turn remaining this frame. Steering can shorten
		# the arc without winding back the part already played.
		var remaining := smoothstep(0.0, _pivot_duration, _pivot_left)
		_pivot_left = maxf(0.0, _pivot_left - delta)
		var share := 1.0 - smoothstep(0.0, _pivot_duration, _pivot_left) / remaining
		if steering:
			_pivot_want = steer_yaw
		var turn := angle_difference(facing_yaw, _pivot_want)
		if turn * _pivot_sign < 0.0 and absf(turn) > PI * 0.85:
			turn += _pivot_sign * TAU
		var limit := TAU * delta / _pivot_duration
		facing_yaw += clampf(turn * share, -limit, limit)
		if not held or (_ledge_pivot and not steering) or is_zero_approx(_pivot_left):
			pivoting = false
			if not steering:
				_motion_event(&"stop", 0.0)
			else:
				_motion_event(&"resume_walk" if _ledge_pivot else &"scramble")
	if not pivoting:
		_ledge_pivot = false
	_update_surge(ground, Vector2(target.x, target.z), steering)
	var push_off := false
	if hairpinning:
		_hairpin_left -= delta
		if steering:
			_hairpin_to = steer_yaw
		# Spin round on the peg (done a little before he pushes off).
		var k := smoothstep(0.0, 1.0, clampf(1.0 - _hairpin_left / (hairpin_time * 0.85), 0.0, 1.0))
		facing_yaw = _hairpin_from + angle_difference(_hairpin_from, _hairpin_to) * k
		if not steering:
			hairpinning = false
		elif _hairpin_left <= 0.0:
			hairpinning = false
			push_off = true
	_watch_left -= delta
	if steering or frozen:
		_face_yaw = null
	if steering or frozen or _watch_left <= 0.0:
		watch_point = null
	if _face_yaw == null:
		_update_turn_on_spot(steer_yaw, steering, on_stairs, ground, delta)
	else:
		_update_turn_on_spot(_face_yaw, true, on_stairs, ground, delta)
		if not turning_on_spot:  # a small turn, or the last of a big one
			facing_yaw = rotate_toward(facing_yaw, _face_yaw, deg_to_rad(turn_spot_rate) * delta)
		if absf(angle_difference(facing_yaw, _face_yaw)) < 0.01:
			_face_yaw = null
	if turning_on_spot:
		# Hold off walking until he's nearly round.
		var err := absf(angle_difference(facing_yaw, steer_yaw))
		target *= 1.0 - smoothstep(deg_to_rad(25.0), deg_to_rad(80.0), err)
	# Letting go at speed slides like a skid for the grace window, so a skid
	# from a late key still has its slide.
	var coasting := not steering and _since_steer <= reverse_grace and _steer_speed > skid_speed
	var rate := skid_friction if skidding or coasting else acceleration
	if _ledge_pivot:
		# Start stepping clear immediately, then carry the turn into the stride.
		target *= lerpf(1.0, 0.12, smoothstep(0.0, pivot_time * 0.4, _pivot_left))
	elif skidding or pivoting:
		target = Vector3.ZERO  # brake to a halt and turn round before setting off
	elif hairpinning:
		# Nearly stopped on the peg, drifting the way he faces.
		target = Basis(Vector3.UP, facing_yaw) * Vector3.FORWARD * _hairpin_speed * 0.1
		rate = 45.0
	var weight := clampf((rate if is_on_floor() else rate * air_control) * delta, 0.0, 1.0)
	var was_speed := ground.length()
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)
	# Past walking pace a sprint builds up gradually instead of snapping to speed.
	var now := Vector2(velocity.x, velocity.z)
	var cap := maxf(walk_speed, was_speed + sprint_ramp * delta)
	if now.length() > cap:
		now = now.limit_length(cap)
		velocity.x = now.x
		velocity.z = now.y
	if push_off:
		# Off the peg the new way, most of his speed back at once.
		var out := Basis(Vector3.UP, facing_yaw) * Vector3.FORWARD * _hairpin_speed * hairpin_keep
		velocity.x = out.x
		velocity.z = out.z
		_motion_event(&"scramble")
	if sprinting and pace_override <= 0.0 and steering and now.length() > sprint_speed * 0.9:
		_full_sprint_time += delta
	else:
		_full_sprint_time = 0.0

	if steering and not _in_turn_maneuver() and not turning_on_spot:
		facing_yaw = lerp_angle(facing_yaw, steer_yaw, clampf(turn_speed * delta, 0.0, 1.0))
	var leading := steering and not (_in_turn_maneuver() or sliding or shaking or frozen)
	heading_lead = angle_difference(facing_yaw, steer_yaw) if leading else 0.0
	if visual:
		visual.intended_speed = Vector2(target.x, target.z).length()

	_finish_move(on_stairs, delta)


func _start_pivot(want: float, ledge: bool) -> void:
	pivoting = true
	_ledge_pivot = ledge
	_pivot_want = want
	_pivot_sign = 1.0 if ledge or angle_difference(facing_yaw, want) >= 0.0 else -1.0
	_pivot_duration = pivot_time * (1.0 - PIVOT_PLANT) if ledge else pivot_time
	_pivot_left = _pivot_duration
	var event := &"pivot_left" if _pivot_sign > 0.0 else &"pivot_right"
	_motion_event(&"ledge_pivot" if ledge else event, pivot_time)


func _in_turn_maneuver() -> bool:
	return skidding or pivoting or hairpinning


## Turning round on the spot: from a standstill (or nearly) to a heading well
## away from his facing. The motor turns him at a steady rate and TurnSteps
## patters his feet round.
func _update_turn_on_spot(want: float, steering: bool, on_stairs: bool, ground: Vector2, delta: float) -> void:
	var err := angle_difference(facing_yaw, want)
	if not turning_on_spot:
		if steering and is_on_floor() and not on_stairs and not frozen and ground.length() < turn_spot_speed \
				and not (_in_turn_maneuver() or sliding or shaking) and ledge_direction == Vector3.ZERO \
				and absf(err) > deg_to_rad(turn_spot_angle):
			turning_on_spot = true
			_motion_event(&"turn_step", absf(err) / PI)
		return
	if not steering or absf(err) < deg_to_rad(12.0) or _in_turn_maneuver():
		turning_on_spot = false
		return
	facing_yaw = rotate_toward(facing_yaw, want, deg_to_rad(turn_spot_rate) * delta)


## Driving back up to speed after easing off: he tucks forward into it.
## Only straight on: speeding back up after a reversal is a turnaround.
func _update_surge(ground: Vector2, target: Vector2, steering: bool) -> void:
	var delta := get_physics_process_delta_time()
	var pace := ground.length()
	var asked := target.length()
	if not steering or _in_turn_maneuver():
		_pace = 0.0  # a fresh start (or a scramble) has its own moves
	elif pace > walk_speed * 0.5 and ground.normalized().dot(target.normalized()) > 0.8 \
			and _pace - pace >= surge_drop and asked - pace >= surge_gap:
		_motion_event(&"surge", clampf((asked - pace) / maxf(sprint_speed - walk_speed, 0.1), 0.3, 1.0))
		_pace = pace
	else:
		_pace = maxf(pace, _pace - surge_memory * delta)


const NON_DROP_KINDS := [WorldGrid.Kind.RAMP, WorldGrid.Kind.STAIRS, WorldGrid.Kind.LAKE, WorldGrid.Kind.WATER]
const SHOULDER_SIDES := [1, -1]
var _shoulder_ray := PhysicsRayQueryParameters3D.new()


# Look just past the capsule on release, or across the barrier on impact.
func _faces_drop(direction: Vector3, reach := 0.58) -> bool:
	if not _grid or not is_on_floor():
		return false
	var here := _grid.world_to_cell(global_position)
	var ahead := _grid.world_to_cell(global_position + direction * reach)
	if not _grid.in_bounds(ahead) or here == ahead:
		return false
	if _grid.get_kind(here) in NON_DROP_KINDS or _grid.get_kind(ahead) in NON_DROP_KINDS:
		return false
	return _grid.get_level(here) > _grid.get_level(ahead)


# A parallel walk can skim the wall without a slide collision. Probe both
# shoulders so the pose also holds when the player pauses alongside it.
func _probe_shoulders(delta: float) -> void:
	var start := global_position + Vector3.UP * 0.53
	var left := Basis(Vector3.UP, facing_yaw) * Vector3.LEFT
	var space := get_world_3d().direct_space_state
	_shoulder_ray.from = start
	_shoulder_ray.collision_mask = collision_mask
	_shoulder_ray.exclude = [get_rid()]
	for side in SHOULDER_SIDES:
		var axis := left * float(side)
		_shoulder_ray.to = start + axis * 0.85
		var hit := space.intersect_ray(_shoulder_ray)
		var wall := Plane()
		if not hit.is_empty() and _is_scenery(hit.collider) and absf(hit.normal.y) < 0.2:
			var normal: Vector3 = hit.normal
			if axis.dot(normal) < -0.48 and not _faces_drop(-normal):
				wall = Plane(normal, hit.position)
		visual.set_side_contact(side, wall, delta)


## Whether `collider` is fixed scenery he can brace on: anything solid that
## isn't a moving body (a character, a ragdoll piece, a loose item). Static
## bodies, the terrain and CSG walls (the test wall, the house) all count.
static func _is_scenery(collider: Object) -> bool:
	return collider is StaticBody3D or not collider is PhysicsBody3D


## Someone walked into this character: carry it along at `v` (if pushable).
func shove(v: Vector3) -> void:
	if not pushable:
		return
	v.y = 0.0
	if v.length() > _shove.length():
		_shove = v


func _finish_move(on_stairs: bool, delta: float) -> void:
	var incoming := Vector3(velocity.x, 0, velocity.z)
	var shoved := _shove
	velocity += shoved
	move_and_slide()
	velocity -= shoved
	_shove *= exp(-10.0 * delta)
	if _shove.length() < 0.02:
		_shove = Vector3.ZERO
	# Walking into someone pushable carries them along.
	var pushed_someone := false
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var other := hit.get_collider() as CharacterMotor
		if other and other.pushable:
			var into := -hit.get_normal()
			into.y = 0.0
			into = into.normalized()
			var impact := incoming.dot(into)
			if impact > 0.1:
				other.shove(into * impact * other.push_share)
				pushed_someone = true
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	var busy := frozen or sliding or shaking or pivoting or skidding or hairpinning
	# Once perched, no input is needed. A stationary capsule loses its
	# slide collision, so check the lip at foot level until he steps clear.
	if ledge_direction != Vector3.ZERO and not _faces_drop(ledge_direction, 0.375):
		ledge_direction = Vector3.ZERO
	var pushing := false
	if is_on_wall() and is_on_floor() and not busy and ledge_direction == Vector3.ZERO:
		# Only the speed into the wall counts. Sliding along it or holding
		# the stick against it shouldn't keep knocking him back.
		var into := -get_wall_normal()
		var impact := incoming.dot(into)
		if _faces_drop(into):
			if impact > 1.0 and _impact_cooldown <= 0.0:
				_motion_event(&"teeter")
				_impact_cooldown = 0.5
			pushing = move_direction.dot(into) > 0.35
			if pushing:
				_ledge_push += delta
				if _ledge_push >= 0.32:
					ledge_direction = into
		elif not pushed_someone and _impact_cooldown <= 0.0 and impact > walk_speed * 0.8 and impact > incoming.length() * 0.8:
			_motion_event(&"bump", clampf(impact / sprint_speed, 0.0, 1.0))
			_impact_cooldown = 0.35
	if not pushing:
		_ledge_push = 0.0
	if visual:
		visual.ledge_direction = Vector3.ZERO if _ledge_pivot else ledge_direction
		visual.set_facing(facing_yaw)
		visual.standing = is_on_floor() and not (sliding or shaking or _in_turn_maneuver())
		_probe_shoulders(delta)
		visual.set_immersion(clampf(get_water_depth() / _grid.deadly_depth, 0.0, 1.0) if _grid else 0.0)
		visual.update_ground(incline, on_stairs, _grid.stair_support(global_position) if _grid else null, delta)
		visual.update_locomotion(Vector2(velocity.x, velocity.z).length(), walk_speed, sprint_speed, delta)


## Winding his steering round one way, over and over: see `spin_turns`.
func _update_spin(direction: Vector3, steering: bool, delta: float) -> void:
	if steering and not (frozen or sliding or shaking):
		var yaw := atan2(-direction.x, -direction.z)
		if not is_nan(_wind_yaw):
			var step := rad_to_deg(angle_difference(_wind_yaw, yaw))
			_wind = 0.0 if absf(step) > 135.0 else _wind + step  # a reversal isn't a spin
		_wind_yaw = yaw
	else:
		_wind_yaw = NAN
	var most := spin_turns.y * 360.0 + 90.0
	_wind = move_toward(clampf(_wind, -most, most), 0.0, spin_unwind * delta * (1.0 if steering else 3.0))
	var goal := smoothstep(spin_turns.x * 360.0, spin_turns.y * 360.0, absf(_wind))
	spin = move_toward(spin, goal, delta * (3.0 if goal > spin else 1.2))
	if visual:
		visual.spin = spin


## Reversals jostle him; too many too fast and he stops to shake it off.
## Returns true while shaking (steering is ignored and he brakes to a halt).
func _update_shake(direction: Vector3, steering: bool, delta: float) -> bool:
	if not shaking:
		jostled = maxf(jostled - jostle_recovery * delta, 0.0)
		if not steering or frozen or sliding:
			return false
		var d := direction.normalized()
		if _last_steer != Vector3.ZERO and d.dot(_last_steer) < -0.5:
			jostled += 1.0
			_motion_event(&"jostle")
			if jostled >= shake_after:
				shaking = true
				skidding = false
				pivoting = false
				_shake_left = shake_time
				_motion_event(&"shake_off")
		_last_steer = d
		if not shaking:
			return false
	var weight := clampf(acceleration * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, 0.0, weight)
	velocity.z = lerpf(velocity.z, 0.0, weight)
	_shake_left -= delta
	if _shake_left <= 0.0:
		shaking = false
		jostled = 0.0
		_last_steer = Vector3.ZERO
		_was_steering = false  # moving again counts as a fresh start
		return false
	return true


## Tripping and sliding on his bottom after going downhill too fast. Returns
## true while it has control of the body (steering is ignored).
func _update_slide(ground: Vector2, delta: float, on_stairs: bool) -> bool:
	if not sliding:
		var downhill := is_on_floor() and incline < -0.25 and ground.length() > trip_speed
		_too_fast = _too_fast + delta if downhill else 0.0
		# A short flight would be half over by the usual trip delay.
		var delay := minf(trip_after, 0.035) if on_stairs else trip_after
		if not downhill or _too_fast < delay or frozen:
			return false
		sliding = true
		skidding = false
		pivoting = false
		_too_fast = 0.0
		_slide_flat = 0.0
		_motion_event(&"trip")
	var slope := 0.0
	if is_on_floor():
		var n := get_floor_normal()
		slope = Vector2(n.x, n.z).length() / maxf(n.y, 0.1)
	_slide_flat = _slide_flat + delta if slope < 0.2 else 0.0
	if _slide_flat >= slide_past or frozen:
		# Back on his feet mid-stride, speed kept: steering takes over again.
		sliding = false
		_motion_event(&"get_up")
		return false
	return true  # velocity carries on as it was: no braking while sliding
