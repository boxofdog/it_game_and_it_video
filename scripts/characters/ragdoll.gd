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
## tripping on it. Getting up puts the motor where the hips landed and plays
## the get-up clip. The player gets up when you steer again (after a moment);
## anyone else after lying still a few seconds.

signal went_limp
signal got_up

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

## Seconds limp before steering gets the player up, and how long anyone
## else lies still before getting up on their own (0 = stays down).
@export var player_min_time := 1.0
@export var npc_get_up_after := 4.0
## Added round every fitted shape, so the body rests on the ground with a
## hair's gap instead of flush with (and slicing into) it.
@export var skin_margin := 0.015
@export var linear_damp := 0.3
@export var angular_damp := 2.5

var limp := false
## Seconds since going limp (for tests and the debug menu).
var limp_time := 0.0

var _motor: CharacterMotor
var _sim: PhysicalBoneSimulator3D
var _bones: Array[PhysicalBone3D] = []
var _still_time := 0.0
var _fit_cache: Dictionary = {}  # piece -> fitted shape (see _fit_to_mesh)
var _floor_offsets: Dictionary = {}  # GeometryInstance3D -> its floor_offset


func _ready() -> void:
	_motor = get_parent() as CharacterMotor


func _skeleton() -> Skeleton3D:
	if _motor == null or _motor.visual == null:
		return null
	var found := _motor.visual.find_children("*", "Skeleton3D", true, false)
	return found.front() if not found.is_empty() else null


## Whether this character's rig has the bones the ragdoll needs.
func can_go_limp() -> bool:
	var sk := _skeleton()
	return sk != null and sk.find_bone("hips") >= 0 and sk.find_bone("head") >= 0


## Go limp, keeping the body's momentum plus `push` (m/s).
func go_limp(push := Vector3.ZERO) -> bool:
	if limp or not can_go_limp():
		return false
	var sk := _skeleton()
	var momentum := _motor.velocity + push
	_motor.visual.scale = Vector3.ONE  # no squash or stretch under physics
	_build(sk)
	_set_motor_active(false)
	_sim.physical_bones_start_simulation()
	for b in _bones:
		b.linear_velocity = momentum
	limp = true
	limp_time = 0.0
	_still_time = 0.0
	went_limp.emit()
	return true


## Get back up where the hips landed.
func get_up() -> void:
	if not limp:
		return
	var hips := hips_position()
	var fwd := _chest_forward()
	_sim.physical_bones_stop_simulation()
	_sim.queue_free()
	_sim = null
	_bones.clear()
	limp = false
	var floor_y := _floor_below(hips)
	_motor.teleport(Vector3(hips.x, floor_y + 0.05, hips.z))
	if fwd != Vector3.ZERO:
		_motor.facing_yaw = atan2(-fwd.x, -fwd.z)
	_set_motor_active(true)
	if _motor.visual and _motor.visual.has_method("has_clip") and _motor.visual.has_clip(&"get_up"):
		_motor.visual.play_action(&"get_up")
	got_up.emit()


## Where the hips are now (world): the hips body while limp (bone poses
## only carry the physics while the skeleton draws), else the bone.
func hips_position() -> Vector3:
	var body := _body("hips")
	if body:
		return body.global_transform * body.body_offset.affine_inverse().origin
	var sk := _skeleton()
	if sk == null:
		return _motor.global_position
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hips")).origin


func _body(bone_name: String) -> PhysicalBone3D:
	for b in _bones:
		if b.bone_name == bone_name:
			return b
	return null


func _physics_process(delta: float) -> void:
	if not limp:
		return
	limp_time += delta
	_track_ground()
	var moving := 0.0
	for b in _bones:
		moving = maxf(moving, b.linear_velocity.length())
	_still_time = _still_time + delta if moving < 0.15 else 0.0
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
		_motor.blob.visible = on
	# The hull outline hugs the floor near the model's lowest point (see
	# world_outline.gdshader): lying down that would smear the body into a
	# dark slab, so it switches to "lying", keeping its edge just above the
	# ground under the body (updated as it rolls; see _track_ground).
	if not on:
		_floor_offsets.clear()
	for geo in _motor.visual.find_children("*", "GeometryInstance3D", true, false):
		var g := geo as GeometryInstance3D
		if not on:
			_floor_offsets[g] = g.get_instance_shader_parameter("floor_offset")
			g.set_instance_shader_parameter("lying", 1.0)
		elif _floor_offsets.has(g):
			g.set_instance_shader_parameter("lying", 0.0)
			g.set_instance_shader_parameter("floor_offset", _floor_offsets[g] if _floor_offsets[g] != null else 0.0)
	if not on:
		_track_ground()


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
		if i != sk.find_bone("hips"):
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
				var local := sk.get_bone_global_rest(sk.find_bone(piece)).affine_inverse() * in_skel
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


## Tell the outline where the ground under the body is (relative to each
## mesh's origin, which stays where the character stood).
func _track_ground() -> void:
	var ground := _floor_below(hips_position())
	for g in _floor_offsets:
		if is_instance_valid(g):
			(g as GeometryInstance3D).set_instance_shader_parameter("floor_offset", ground - (g as GeometryInstance3D).global_position.y)


func _floor_below(at: Vector3) -> float:
	var space := _motor.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 3.0, 1, [_motor.get_rid()])
	var hit := space.intersect_ray(ray)
	return hit.position.y if hit else at.y
