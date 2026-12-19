class_name Ragdoll
extends Node
## Lets a character go limp and flop about under physics, then get back up.
## A child of the CharacterMotor (the motor adds one to every character).
##
## The physical bones are built on the visual's skeleton only when it goes
## limp and freed when it gets up, so nothing sits in the physics world while
## it isn't used. One shared layout fits the shared rig (both templates): a
## round tummy and chest, a big head, noodle arms and stubby legs, each a
## capsule (the head a ball) laid along its bone and fitted to the mesh it
## carries (so the model doesn't sink into the ground), joined at cones that
## let it flop but not fold through itself. Bones not listed (forearm tips, hands,
## feet, belly, bum) ride along with the nearest one above them.
##
## While limp the motor stops steering, its capsule is switched off so the
## body can roll anywhere, its contact shadow is hidden and its outline
## switches from hugging the floor to keeping just clear of the ground. The ragdoll collides with the world (layer 1)
## from its own layer (2), so characters walk through a heap rather than
## tripping on it. Getting up puts the motor where the hips landed, facing
## the way the head lies, and plays the prone get-up clip (from the roll over
## if they landed on their back, else from face down), blending from the
## pose they lay in (PoseFade); they can't be steered until they're up. The
## player gets up when you steer again (after a moment); anyone else after
## lying still a few seconds. The player's third tumble in a short while ends
## in a tantrum (stomping, glaring, blowing void smoke out of his head).

signal went_limp
signal got_up
## The get-up clip (and any tantrum after it) is over: steerable again.
signal stood_up
signal tantrum_started

const LAYER := 2  # collision layer bit value for ragdoll bodies (layer 2)
## bone: [end bone (or length in metres), fallback radius, mass kg, swing deg,
## twist deg]. Shapes are fitted to the mesh; the sizes here are only for a
## model without one.
const LAYOUT := {
	"hips": ["midsection", 0.13, 3.0, 0.0, 0.0],
	"midsection": ["head", 0.12, 2.5, 30.0, 15.0],
	"head": [0.3, 0.17, 2.0, 40.0, 25.0],
	"upper_arm.L": ["forearm.L", 0.035, 0.4, 85.0, 30.0],
	"forearm.L": ["hand.L", 0.035, 0.35, 70.0, 20.0],
	"upper_arm.R": ["forearm.R", 0.035, 0.4, 85.0, 30.0],
	"forearm.R": ["hand.R", 0.035, 0.35, 70.0, 20.0],
	"thigh.L": ["shin.L", 0.05, 0.6, 50.0, 15.0],
	"shin.L": ["foot.L", 0.05, 0.5, 55.0, 10.0],
	"thigh.R": ["shin.R", 0.05, 0.6, 50.0, 15.0],
	"shin.R": ["foot.R", 0.05, 0.5, 55.0, 10.0],
}

## Times in the clips (rig_character_template.py, at 30 fps): where
## get_up_prone is face down past the roll, where he's up enough to be
## steered away, and the tantrum's seethe (head shaking, smoke bubbling out
## of his face) and blow.
const PRONE_ROLL_END := 34.0 / 30.0
const PRONE_STEERABLE := 78.0 / 30.0
const TANTRUM_SEETHE := 36.0 / 30.0
const TANTRUM_BLOW := 64.0 / 30.0
## How far behind the clip's root its lying hips are (metres; the root is
## where he ends up standing).
const PRONE_HIPS_BEHIND := 0.04

## Seconds limp before steering gets the player up, and how long anyone
## else lies still before getting up on their own (0 = stays down).
@export var player_min_time := 1.0
@export var npc_get_up_after := 4.0
## Added round every fitted shape, so the body rests on the ground with a
## hair's gap instead of flush with (and slicing into) it.
@export var skin_margin := 0.015
@export var linear_damp := 0.3
@export var angular_damp := 2.5
## Seconds to blend from the pose they lay in into the get-up clip.
@export var get_up_blend := 0.35
## Going limp, the arms are flung out from the body this fast (m/s), so they
## flop away and lie loose instead of staying tucked at its sides.
@export var arm_fling := 2.5
## The player's tumble that ends in a tantrum (0 = never), counting those
## within `tantrum_window` seconds (proposal, awaiting owner review).
@export var tantrum_after := 3
@export var tantrum_window := 30.0
## After a tantrum he stays in a grump this long (seconds; owner's brief):
## scowling, and stomping about at the stomp walk's own pace, no sprinting.
@export var grumpy_time := 10.0

var limp := false
## Kept down (CleanseSequence): no getting up by itself or by steering.
var hold_down := false
## Seconds since going limp (for tests and the debug menu).
var limp_time := 0.0
## Getting up (the clip, and any tantrum after it, still playing).
var rising := false
var tantrums := 0
## Seconds left of his grump (paused while limp or mid-tantrum).
var grumpy_left := 0.0

const HEAD_PUSH_SHARE := {"head": 1.0, "midsection": 0.4, "hips": -0.1, "thigh": -0.25, "shin": -0.35}

var _motor: CharacterMotor
var _sim: PhysicalBoneSimulator3D
var _bones: Array[PhysicalBone3D] = []
var _still_time := 0.0
var _fit_cache: Dictionary = {}  # piece -> fitted shape (see _fit_to_mesh)
var _lying_shown := 0.0  # the outline's lying weight as last set
var _tumbles: Array[float] = []  # when the player went limp (seconds of game time)
var _clock := 0.0  # game time (paused and slowed with the game)
var _tantrum_due := false
var _in_tantrum := false
var _blown := false
var _seethed := false
var _grump_active := false
var _cached_visual: CharacterVisual
var _cached_sk: Skeleton3D
var _hips_bone := -1
var _head_bone := -1


func _ready() -> void:
	_motor = get_parent() as CharacterMotor


func _skeleton() -> Skeleton3D:
	if _motor == null or _motor.visual == null:
		return null
	if _motor.visual != _cached_visual or (_cached_sk != null and not is_instance_valid(_cached_sk)):
		_cached_visual = _motor.visual
		_cached_sk = _cached_visual.get_skeleton()
		_hips_bone = _cached_sk.find_bone("hips") if _cached_sk else -1
		_head_bone = _cached_sk.find_bone("head") if _cached_sk else -1
	return _cached_sk


## Whether this character's rig has the bones the ragdoll needs.
func can_go_limp() -> bool:
	return _skeleton() != null and _hips_bone >= 0 and _head_bone >= 0


## Go limp, keeping the body's momentum plus `push` (m/s), and the head
## flung `head_push` more: the chest a share of it and the legs a little the
## other way, so the body whips over after it, feet out from under it.
func go_limp(push := Vector3.ZERO, head_push := Vector3.ZERO) -> bool:
	if limp or not can_go_limp():
		return false
	var sk := _skeleton()
	var momentum := _motor.velocity + push
	_motor.visual.scale = Vector3.ONE  # no squash or stretch under physics
	_build(sk)
	_set_motor_active(false)
	_sim.physical_bones_start_simulation()
	var chest := _body("midsection")
	for b in _bones:
		var part := String(b.bone_name).get_slice(".", 0)
		var share: float = HEAD_PUSH_SHARE.get(part, 0.0)
		b.linear_velocity = momentum + head_push * share
		if chest and part in ["upper_arm", "forearm"]:
			var out := (b.global_position - chest.global_position).slide(Vector3.UP).normalized()
			b.linear_velocity += (out + Vector3.UP * 0.4) * arm_fling * (1.0 if part == "forearm" else 0.6)
	limp = true
	limp_time = 0.0
	_still_time = 0.0
	rising = false
	_in_tantrum = false
	_count_tumble()
	went_limp.emit()
	return true


func _recent_tumbles() -> Array[float]:
	var out: Array[float] = []
	for t in _tumbles:
		if _clock - t <= tantrum_window:
			out.append(t)
	return out


func _count_tumble() -> void:
	if tantrum_after <= 0 or not _motor.is_in_group("player"):
		return
	_tumbles.append(_clock)
	_tumbles = _recent_tumbles()
	if _tumbles.size() >= tantrum_after:
		_tantrum_due = true
		_tumbles.clear()


## How many tumbles count toward the next tantrum right now.
func tumbles_counted() -> int:
	return _recent_tumbles().size()


## Get back up where the hips landed: with the get-up clip, or (`animate`
## false) straight onto their feet, as when being put back somewhere.
func get_up(animate := true) -> void:
	if not limp:
		return
	var hips := hips_position()
	var head_body := _body("head")
	var along := (head_body.global_position - hips) if head_body else -_chest_forward()
	along.y = 0.0
	var face_down := _front().y < 0.0
	var held := {}  # the pose they lie in, to blend from
	var sk := _skeleton()
	for b in _bones:
		held[sk.find_bone(b.bone_name)] = b.global_transform * b.body_offset.affine_inverse()
	_sim.physical_bones_stop_simulation()
	_sim.queue_free()
	_sim = null
	_bones.clear()
	limp = false
	hold_down = false
	# The clip's head lies the way he faces, its hips a touch behind the root.
	var ahead := along.normalized() if along.length() > 0.05 else Vector3.ZERO
	var spot := hips + ahead * PRONE_HIPS_BEHIND
	var floor_y := _floor_below(hips)
	_motor.teleport(Vector3(spot.x, floor_y + 0.05, spot.z))
	if ahead != Vector3.ZERO:
		_motor.facing_yaw = atan2(-ahead.x, -ahead.z)
	_set_motor_active(true)
	var v := _motor.visual
	var prone: bool = animate and v != null and v.has_method("has_clip") and v.has_clip(&"get_up_prone")
	if prone:
		_motor.frozen = true  # no steering till he's up
		rising = true
		v.play_action(&"get_up_prone", 1.0, PRONE_ROLL_END if face_down else 0.0)
		v.forget_motion()
		if sk:
			var fade := PoseFade.new()
			fade.name = "GetUpBlend"
			fade.poses = held
			fade.floor_y = floor_y
			fade.duration = get_up_blend
			sk.add_child(fade)  # last: over every other pose layer
	elif animate and v and v.has_method("has_clip") and v.has_clip(&"get_up"):
		v.play_action(&"get_up")
	got_up.emit()


## Throw a tantrum now, standing (debug menu): as after a third tumble.
func throw_tantrum() -> void:
	if limp or rising:
		return
	if _motor.visual:
		_motor.visual.stop_action()
	_motor.frozen = true
	rising = true
	_tantrum_due = true


## Stop getting up and stand still right away (a teleport home, say).
func cancel_rising() -> void:
	if not rising:
		return
	_tantrum_due = false
	var sk := _skeleton()
	if sk:
		for fade in sk.find_children("*", "PoseFade", false, false):
			fade.queue_free()
	if _motor.visual:
		_motor.visual.stop_action()
	_finish_rising()


## How far each arm lies out from the body (degrees between the upper arm,
## shoulder to elbow, and the line from the head down to the hips).
func arm_spread() -> Vector2:
	var head := _body("head")
	var sk := _skeleton()
	if head == null or sk == null:
		return Vector2.ZERO
	var down := (hips_position() - head.global_position).normalized()
	var out := Vector2.ZERO
	for k in 2:
		var side := "L" if k == 0 else "R"
		var shoulder := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("upper_arm." + side)).origin
		var elbow := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("forearm." + side)).origin
		out[k] = rad_to_deg((elbow - shoulder).angle_to(down))
	return out


## Which way a body's front faces (world): the model's front (+Z) carried
## into the bone's own frame through its rest pose, so any bone roll works.
func _face_of(body: PhysicalBone3D) -> Vector3:
	var sk := _skeleton()
	var rest := sk.get_bone_global_rest(sk.find_bone(body.bone_name)).basis.orthonormalized() if sk else Basis()
	return (body.global_transform.basis.orthonormalized() * (rest.inverse() * Vector3.BACK)).normalized()


## Lying on its back, roll the head round so its face looks up at the sky,
## steering the head body within its neck's reach. True once it does.
func face_up(strength := 6.0) -> bool:
	var head := _body("head")
	if head == null:
		return true
	var face := _face_of(head)
	head.angular_velocity = head.angular_velocity.lerp(face.cross(Vector3.UP) * strength, 0.3)
	return face.y > 0.9


## Lying on its back (its front facing up), as far as the chest shows.
func on_back() -> bool:
	return limp and _front().y > 0.5


## Lying still (nothing moving faster than a crawl) for `seconds`.
func still_for(seconds: float) -> bool:
	return limp and _still_time >= seconds


## Roll the limp body over about its length (head to hips), a half turn's
## worth of spin to whichever side its front is already tipped, plus a hop.
func roll_over() -> void:
	if not limp:
		return
	var hips := hips_position()
	var head := _body("head")
	var along := (head.global_position - hips) if head else Vector3.RIGHT
	along.y = 0.0
	if along.length() < 0.05:
		return
	along = along.normalized()
	var side := Vector3.UP.cross(along)
	var spin := along * (7.0 if _front().dot(side) < 0.0 else -7.0)
	for b in _bones:
		b.angular_velocity = spin
		b.linear_velocity = spin.cross(b.global_position - hips) + Vector3.UP * 1.2
	_still_time = 0.0


## Which way the body's front faces (world), from the chest body: +Z of the
## model (see _chest_forward).
func _front() -> Vector3:
	var body := _body("midsection")
	return body.global_transform.basis.z.normalized() if body else Vector3.FORWARD


func _update_rising(delta: float) -> void:
	var v := _motor.visual
	var anim: AnimationPlayer = v.get("animation_player") if v else null
	var playing: bool = v != null and v.is_playing_action()
	var at: float = anim.current_animation_position if anim and playing else INF
	if _in_tantrum:
		if at < 0.5:
			# He rounds on the camera to throw it (as he does to wave).
			var diff := angle_difference(_motor.facing_yaw, CharacterVisual.camera_facing_yaw(get_viewport().get_camera_3d()))
			_motor.facing_yaw += diff * (1.0 - exp(-12.0 * delta))
		if not _seethed and at >= TANTRUM_SEETHE:
			_seethed = true
			_motor.motion.emit(&"tantrum_seethe")
		if not _blown and at >= TANTRUM_BLOW:
			_blown = true
			get_grumpy()
			_motor.motion.emit(&"tantrum_blow")
		if not playing:
			_finish_rising()
		return
	if _tantrum_due:
		if not playing or at >= PRONE_STEERABLE:
			if v.has_method("has_clip") and v.has_clip(&"tantrum"):
				_in_tantrum = true
				_blown = false
				_seethed = false
				tantrums += 1
				v.play_action(&"tantrum")
				tantrum_started.emit()
			_tantrum_due = false
		return
	if not playing:
		_finish_rising()
	elif at >= PRONE_STEERABLE:
		# Up enough: steering cuts the last of the wobble short.
		_motor.frozen = false
		if Vector2(_motor.move_direction.x, _motor.move_direction.z).length() > 0.1:
			v.stop_action()
			_finish_rising()


func _finish_rising() -> void:
	rising = false
	_in_tantrum = false
	_motor.frozen = false
	stood_up.emit()


## Puts anyone in a grump for `seconds` (the Imp after a tantrum; villagers
## from the debug menu): scowling, stomping about at the stomp walk's pace.
func get_grumpy(seconds := grumpy_time) -> void:
	grumpy_left = seconds
	_apply_grump()


## Hands his grump to the visual (scowl, stomp walk) and the motor (the
## stomp's own pace, so his feet keep to the ground).
func _apply_grump() -> void:
	_grump_active = grumpy_left > 0.0
	var v := _motor.visual
	var pace := 0.0
	if v:
		v.set(&"grumpy", grumpy_left)
		var speeds = v.get(&"natural_speed")
		if _grump_active and speeds is Dictionary:
			pace = speeds.get(&"stomp_walk", 0.0)
	_motor.pace_override = pace


## Where the hips are now (world): the hips body while limp (bone poses
## only carry the physics while the skeleton draws), else the bone.
func hips_position() -> Vector3:
	var body := _body("hips")
	if body:
		return body.global_transform * body.body_offset.affine_inverse().origin
	var sk := _skeleton()
	if sk == null or _hips_bone < 0:
		return _motor.global_position
	return sk.global_transform * sk.get_bone_global_pose(_hips_bone).origin


func _body(bone_name: String) -> PhysicalBone3D:
	for b in _bones:
		if b.bone_name == bone_name:
			return b
	return null


func _physics_process(delta: float) -> void:
	_clock += delta
	if not limp and not _in_tantrum:
		grumpy_left = maxf(0.0, grumpy_left - delta)
	if grumpy_left > 0.0 or _grump_active:
		_apply_grump()
	if rising and not limp:
		_update_rising(delta)
	_update_outline(lying_weight())
	if not limp:
		return
	limp_time += delta
	var moving := 0.0
	for b in _bones:
		if not String(b.bone_name).contains("arm"):  # loose arms may keep twitching
			moving = maxf(moving, b.linear_velocity.length())
	_still_time = _still_time + delta if moving < 0.15 else 0.0
	if hold_down:
		return
	if _motor.is_in_group("player"):
		var steer := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if limp_time >= player_min_time and steer.length() > 0.3:
			get_up()
	elif npc_get_up_after > 0.0 and _still_time >= npc_get_up_after:
		get_up()


func _set_motor_active(on: bool) -> void:
	_motor.frozen = not on
	_motor.velocity = Vector3.ZERO
	_motor.set_physics_process(on)
	var shape := _motor.get_node_or_null("Collision") as CollisionShape3D
	if shape:
		shape.set_deferred("disabled", not on)
	if _motor.blob:
		_motor.blob.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		_motor.blob.visible = false  # it shows itself once it has found the ground where he is now
		_motor.blob.reset_physics_interpolation()
	if not on:
		_update_outline(1.0)


func _build(sk: Skeleton3D) -> void:
	if _fit_cache.is_empty():
		_fit_cache = _fit_to_mesh(sk)
	_sim = PhysicalBoneSimulator3D.new()
	_sim.name = "Ragdoll"
	sk.add_child(_sim)  # last, so it overrides every other pose layer
	for bone_name in LAYOUT:
		var i := sk.find_bone(bone_name)
		if i < 0:
			continue
		var spec: Array = LAYOUT[bone_name]
		var fit: Dictionary = _fit_cache.get(bone_name, _fallback_fit(sk, i, spec))
		var centre: Vector3 = fit.centre
		var body := PhysicalBone3D.new()
		body.name = "Bone_" + bone_name.replace(".", "_")
		body.bone_name = bone_name
		body.mass = spec[2]
		body.friction = 0.9
		body.linear_damp = linear_damp
		body.angular_damp = angular_damp
		body.collision_layer = LAYER
		body.collision_mask = 1
		# body_offset moves the body from the bone (in the bone's frame) to the
		# middle of the mesh it carries; the joint stays at the bone's root,
		# where it meets its parent (joint_offset is in the body's frame).
		body.body_offset = Transform3D(Basis(), centre)
		if bone_name != "hips":
			body.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			body.joint_offset = Transform3D(Basis(), -centre)
			body.set("joint_constraints/swing_span", spec[3])
			body.set("joint_constraints/twist_span", spec[4])
		var shape := CollisionShape3D.new()
		if fit.height <= 0.0:
			var ball := SphereShape3D.new()
			ball.radius = fit.radius + skin_margin
			shape.shape = ball
		else:
			var capsule := CapsuleShape3D.new()
			capsule.radius = fit.radius + skin_margin
			capsule.height = fit.height + skin_margin * 2.0
			shape.shape = capsule
		body.add_child(shape)
		_sim.add_child(body)
		body.add_collision_exception_with(_motor)
		_bones.append(body)
	for a in _bones:
		for b in _bones:
			if a != b:
				a.add_collision_exception_with(b)


## Fits each ragdoll piece to the mesh it carries, so the model never sinks
## into the ground with its shapes resting on it. Every skinned vertex goes
## to the piece its strongest bone rides on (a hand to its forearm, the belly
## to the hips); a piece's capsule runs along its bone, as wide as its widest
## vertex and long enough that the rounded ends still enclose every vertex.
## The head gets a ball round all of it. In each bone's own frame, at rest:
## {centre: Vector3, radius: float, height: float (0 = a ball)}.
func _fit_to_mesh(sk: Skeleton3D) -> Dictionary:
	var points := {}  # bone name -> PackedVector3Array in that bone's frame
	var owner_of := {}  # skeleton bone index -> ragdoll piece name
	var piece_inv := {}  # ragdoll piece name -> bone rest inverse
	for piece in LAYOUT:
		var bi := sk.find_bone(piece)
		if bi >= 0:
			piece_inv[piece] = sk.get_bone_global_rest(bi).affine_inverse()
	for b in sk.get_bone_count():
		var j := b
		while j >= 0 and not LAYOUT.has(sk.get_bone_name(j)):
			j = sk.get_bone_parent(j)
		if j >= 0:
			owner_of[b] = sk.get_bone_name(j)
	for node in sk.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or mi.mesh == null:
			continue
		var binds: Array[int] = []
		var bind_xf: Array[Transform3D] = []
		for k in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(k)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(k))
			binds.append(bone)
			bind_xf.append(sk.get_bone_global_rest(bone) * mi.skin.get_bind_pose(k) if bone >= 0 else Transform3D())
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			if bones == null or weights == null or verts.is_empty():
				continue
			var per := (bones as PackedInt32Array).size() / verts.size()
			for v in verts.size():
				var best := 0
				for w in per:
					if weights[v * per + w] > weights[v * per + best]:
						best = w
				var k: int = bones[v * per + best]
				if k >= binds.size() or binds[k] < 0 or not owner_of.has(binds[k]):
					continue
				var piece: String = owner_of[binds[k]]
				var in_skel := bind_xf[k] * verts[v]
				var local: Vector3 = (piece_inv[piece] as Transform3D) * in_skel
				if not points.has(piece):
					points[piece] = PackedVector3Array()
				points[piece].append(local)
	var fits := {}
	for piece in points:
		var pts: PackedVector3Array = points[piece]
		var lo := pts[0]
		var hi := pts[0]
		for q in pts:
			lo = lo.min(q)
			hi = hi.max(q)
		var mid := (lo + hi) * 0.5
		if piece == "head":
			var r := 0.0
			for q in pts:
				r = maxf(r, q.distance_to(mid))
			fits[piece] = {"centre": mid, "radius": r, "height": 0.0}
			continue
		var radius := 0.0
		for q in pts:
			radius = maxf(radius, Vector2(q.x - mid.x, q.z - mid.z).length())
		# The shortest segment along the bone whose capsule holds every point.
		var s0 := INF
		var s1 := -INF
		for q in pts:
			var reach := sqrt(maxf(radius * radius - Vector2(q.x - mid.x, q.z - mid.z).length_squared(), 0.0))
			s0 = minf(s0, q.y + reach)
			s1 = maxf(s1, q.y - reach)
		if s1 < s0:
			s0 = (s0 + s1) * 0.5
			s1 = s0
		fits[piece] = {"centre": Vector3(mid.x, (s0 + s1) * 0.5, mid.z), "radius": radius, "height": (s1 - s0) + radius * 2.0}
	# Left and right get the same shape (the bigger), mirrored, so skin
	# weights that differ a little side to side don't make it lopsided.
	for piece in fits.keys():
		if not piece.ends_with(".L"):
			continue
		var twin: String = piece.trim_suffix(".L") + ".R"
		if not fits.has(twin):
			continue
		var a: Dictionary = fits[piece]
		var b: Dictionary = fits[twin]
		var big: Dictionary = a if a.radius * 2.0 + a.height >= b.radius * 2.0 + b.height else b
		var c: Vector3 = big.centre
		var mirrored := Vector3(-c.x, c.y, c.z)
		fits[piece] = {"centre": c if big == a else mirrored, "radius": big.radius, "height": big.height}
		fits[twin] = {"centre": c if big == b else mirrored, "radius": big.radius, "height": big.height}
	return fits


## The hand-made size, for a model without a skinned mesh to fit.
func _fallback_fit(sk: Skeleton3D, i: int, spec: Array) -> Dictionary:
	var length: float = spec[0] if spec[0] is float else _bone_gap(sk, i, sk.find_bone(spec[0]))
	var radius: float = spec[1]
	if sk.get_bone_name(i) == "head":
		return {"centre": Vector3(0, length * 0.5, 0), "radius": radius, "height": 0.0}
	return {"centre": Vector3(0, length * 0.5, 0), "radius": radius, "height": maxf(length, radius * 2.0 + 0.01)}


## Distance from bone i to bone j at rest (along the bone), in metres.
func _bone_gap(sk: Skeleton3D, i: int, j: int) -> float:
	if j < 0:
		return 0.1
	return sk.get_bone_global_rest(i).origin.distance_to(sk.get_bone_global_rest(j).origin)


func _chest_forward() -> Vector3:
	var body := _body("midsection")
	if body == null:
		return Vector3.ZERO
	# The model's front is its local +Z (Blender front view), turned round by
	# the visual to face the motor's -Z: so the chest's +Z is "forward".
	var b := body.global_transform.basis
	var f := b.z
	f.y = 0.0
	return -f.normalized() if f.length() > 0.2 else Vector3.ZERO


## How much the body lies down right now (0 upright .. 1 flat), from its
## pose: how far the hips-to-head line tips from upright. Limp counts as lying.
func lying_weight() -> float:
	if limp:
		return 1.0
	var sk := _skeleton()
	if sk == null or _hips_bone < 0 or _head_bone < 0:
		return 0.0
	var up := sk.global_basis * (sk.get_bone_global_pose(_head_bone).origin - sk.get_bone_global_pose(_hips_bone).origin)
	if up.length() < 1e-4:
		return 0.0
	var tilt := rad_to_deg(up.angle_to(Vector3.UP))
	return smoothstep(35.0, 60.0, tilt)


## The hull outline hugs the floor near the character's feet (see
## world_outline.gdshader): lying down, in a ragdoll or in any clip (the
## get-up, a slide), that would smear the body into a dark slab, so it
## switches to "lying" by how much the body lies down, keeping its edge just
## above the ground under the body (followed as it rolls). It reads the pose,
## not the clip or the clothes, so new clips and outfits need nothing.
func _update_outline(weight: float) -> void:
	if weight == 0.0 and _lying_shown == 0.0:
		return
	_lying_shown = weight
	var visual := _motor.visual
	if visual == null:
		return
	var ground := _floor_below(hips_position()) if weight > 0.0 else _motor.global_position.y
	for geo in visual.find_children("*", "GeometryInstance3D", true, false):
		var g := geo as GeometryInstance3D
		g.set_instance_shader_parameter("lying", weight)
		g.set_instance_shader_parameter("floor_offset", ground - g.global_position.y)


func _floor_below(at: Vector3) -> float:
	var space := _motor.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 3.0, 1, [_motor.get_rid()])
	var hit := space.intersect_ray(ray)
	return hit.position.y if hit else at.y
