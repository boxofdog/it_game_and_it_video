class_name VoidHead
extends Node
## The player's head as a boundless void (owner's pick: event horizon + smoke).
## A child of the CharacterMotor: whenever its visual changes, the head and eye
## surfaces of its "Body" mesh get the void shaders and a smoke plume is hung
## on the head bone. The plume trails as he moves and boils up when he shakes
## himself off, flinging smoke from wherever his head is swinging.

const HEAD_SHADER := preload("res://shaders/void_head.gdshader")
const SMOKE_SHADER := preload("res://shaders/void_smoke.gdshader")
const PUFF_SHADER := preload("res://shaders/void_puff.gdshader")

@export var head_surface := 1
@export var eye_surface := 2
@export var eye_color := Color(1.0, 0.98, 0.93)
@export var smoke_color := Color(0.03, 0.0, 0.05)
## Head ball centre above the head bone, and its radius (metres).
@export var head_centre := 0.29
@export var head_radius := 0.29

@export_group("Plume")
## Where the plume starts, above the head centre (metres).
@export var plume_base := 0.08
@export var plume_size := Vector2(0.9, 1.1)
## How far the plume's top trails per m/s of head speed (metres).
@export var trail_per_speed := 0.14
@export var max_trail := 0.6
@export var trail_hz := 2.0
@export var trail_damping := 0.6

@export_group("Shake off")
## Puffs flung off per second while he shakes, and how much of the head's
## swing speed they keep.
@export var shake_puffs_per_second := 70.0
@export var fling := 0.55
@export var shake_time := 1.2
@export var burst_life := 1.1
## Flung smoke slows down (per second) and drifts up (m/s²).
@export var burst_drag := 4.5
@export var burst_rise := 0.5
@export var burst_size := 1.0
const burst_pool := 240

## Smoke puffs flung off by shakes so far (for tests).
var puffs_flung := 0
var plume: MeshInstance3D

var _motor: CharacterMotor
var _attach: BoneAttachment3D
var _centre: Node3D
var _wisps: CPUParticles3D
var _burst: MultiMeshInstance3D
var _puffs_pos: Array[Vector3] = []
var _puffs_vel: Array[Vector3] = []
var _puffs_age: Array[float] = []
var _next_puff := 0
var _smoke_mat: ShaderMaterial
var _last_xform := Transform3D()
var _has_last := false
var _trail := Vector3.ZERO
var _trail_vel := Vector3.ZERO
var _shake_left := 0.0
var _puff_debt := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_motor = get_parent() as CharacterMotor
	if _motor == null:
		push_warning("VoidHead must be a child of a CharacterMotor")
		return
	_motor.visual_changed.connect(_apply)
	_motor.motion.connect(_on_motion)
	if _motor.visual:
		_apply(_motor.visual)


func _apply(visual: CharacterVisual) -> void:
	if is_instance_valid(_attach):
		_attach.queue_free()
	_attach = null
	_has_last = false
	if visual == null:
		return
	var body := visual.find_child("Body", true, false) as MeshInstance3D
	var skel := body.get_parent() as Skeleton3D if body else null
	if skel == null or body.mesh.get_surface_count() <= maxi(head_surface, eye_surface) or skel.find_bone("head") < 0:
		return  # not a body this knows how to dress
	var head := ShaderMaterial.new()
	head.shader = HEAD_SHADER
	# Keep the pixel outline: WorldCurve gives his own head material one.
	var own := body.get_surface_override_material(head_surface)
	if own == null:
		own = body.mesh.surface_get_material(head_surface)
	var world_curve := get_node_or_null(^"/root/WorldCurve")
	if world_curve and own is BaseMaterial3D:
		own = world_curve.curved(own)
	head.next_pass = own.next_pass if own else null
	body.set_surface_override_material(head_surface, head)
	var eyes := ShaderMaterial.new()
	eyes.shader = HEAD_SHADER
	eyes.set_shader_parameter("core", eye_color)
	eyes.set_shader_parameter("rim", 0.0)
	body.set_surface_override_material(eye_surface, eyes)

	_attach = BoneAttachment3D.new()
	_attach.name = "VoidHead"
	_attach.bone_name = "head"
	skel.add_child(_attach)
	_centre = Node3D.new()
	_centre.position = Vector3(0, head_centre, 0)
	_attach.add_child(_centre)

	plume = MeshInstance3D.new()
	plume.name = "Plume"
	var quad := QuadMesh.new()
	plume.mesh = quad
	_smoke_mat = ShaderMaterial.new()
	_smoke_mat.shader = SMOKE_SHADER
	_smoke_mat.set_shader_parameter("size", plume_size)
	_smoke_mat.set_shader_parameter("base_width", head_radius * 1.7)
	_smoke_mat.set_shader_parameter("smoke", smoke_color)
	plume.material_override = _smoke_mat
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.position = Vector3(0, plume_base, 0)
	plume.custom_aabb = AABB(Vector3(-1.5, -0.5, -1.5), Vector3(3, 2.5, 3))  # the shader moves it
	_centre.add_child(plume)

	# Wisps tearing off the top of the plume; world space, so they trail.
	_wisps = _puffs(14, 1.3, 0.16)
	_wisps.position = Vector3(0, plume_base + plume_size.y * 0.45, 0)
	_wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_wisps.emission_sphere_radius = 0.1
	_wisps.gravity = Vector3(0, 0.35, 0)
	_wisps.direction = Vector3.UP
	_wisps.spread = 40.0
	_wisps.initial_velocity_min = 0.1
	_wisps.initial_velocity_max = 0.25
	_centre.add_child(_wisps)
	# Smoke flung off by a shake: a pool of puffs simulated here (CPUParticles
	# can't emit one at a chosen place and speed), drawn in world space.
	_burst = MultiMeshInstance3D.new()
	_burst.name = "ShakeSmoke"
	_burst.top_level = true
	var burst_quad := QuadMesh.new()
	burst_quad.size = Vector2(0.22, 0.22)
	burst_quad.material = (_wisps.mesh as QuadMesh).material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = burst_quad
	mm.instance_count = burst_pool
	mm.visible_instance_count = 0
	_burst.multimesh = mm
	_burst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_burst.custom_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	_attach.add_child(_burst)
	_burst.global_transform = Transform3D()
	_puffs_pos.resize(burst_pool)
	_puffs_vel.resize(burst_pool)
	_puffs_age.resize(burst_pool)
	_puffs_age.fill(burst_life)


func _on_motion(event: StringName) -> void:
	if event == &"shake_off":
		_shake_left = shake_time


func _process(delta: float) -> void:
	if not is_instance_valid(_attach) or delta <= 0.0:
		return
	var xform := _centre.global_transform
	var vel := Vector3.ZERO
	if _has_last:
		vel = (xform.origin - _last_xform.origin) / delta
		if vel.length() > 20.0:  # a teleport
			vel = Vector3.ZERO
	# The plume top lags behind the head on a spring.
	var target := (-vel * trail_per_speed).limit_length(max_trail)
	var w := TAU * trail_hz
	_trail_vel += (w * w * (target - _trail) - 2.0 * trail_damping * w * _trail_vel) * delta
	_trail += _trail_vel * delta
	_smoke_mat.set_shader_parameter("drag", _trail)

	var shaking := _shake_left > 0.0
	_shake_left = maxf(0.0, _shake_left - delta)
	var agitation := sin(PI * clampf(_shake_left / shake_time, 0.0, 1.0)) if shaking else 0.0
	_smoke_mat.set_shader_parameter("agitation", agitation)
	_smoke_mat.set_shader_parameter("density", 1.0 + 0.6 * agitation)
	if shaking and _has_last:
		_puff_debt += shake_puffs_per_second * (0.4 + 0.6 * agitation) * delta
		while _puff_debt >= 1.0:
			_puff_debt -= 1.0
			_fling(xform, delta)
	_update_burst(delta)
	_last_xform = xform
	_has_last = true


func _update_burst(delta: float) -> void:
	var mm := _burst.multimesh
	var shown := 0
	for i in burst_pool:
		if _puffs_age[i] >= burst_life:
			continue
		_puffs_age[i] += delta
		_puffs_vel[i] = _puffs_vel[i] * exp(-burst_drag * delta) + Vector3(0, burst_rise * delta, 0)
		_puffs_pos[i] += _puffs_vel[i] * delta
		var t := _puffs_age[i] / burst_life
		if t >= 1.0:
			continue
		var scale := burst_size * (0.6 + 1.2 * sqrt(t))  # swells as it thins, merging into clouds
		mm.set_instance_transform(shown, Transform3D(Basis().scaled(Vector3.ONE * scale), _puffs_pos[i]))
		mm.set_instance_color(shown, Color(smoke_color, 0.95 * (1.0 - t)))
		shown += 1
	mm.visible_instance_count = shown


## Throw one puff off a random point on the upper head, moving as that point
## of the swinging head does, plus a little outward.
func _fling(xform: Transform3D, delta: float) -> void:
	var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.2, 1), _rng.randf_range(-1, 1)).normalized()
	var local := dir * head_radius
	var now := xform * local
	var vel := (now - _last_xform * local) / delta * fling + xform.basis * dir * 0.4
	_puffs_pos[_next_puff] = now
	_puffs_vel[_next_puff] = vel.limit_length(2.5)
	_puffs_age[_next_puff] = 0.0
	_next_puff = (_next_puff + 1) % burst_pool
	puffs_flung += 1


func _puffs(amount: int, life: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.1
	var grow := Curve.new()  # puffs swell as they thin out
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(0.4, 1.0))
	grow.add_point(Vector2(1, 0.7))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(smoke_color, 0.95))
	fade.set_color(1, Color(smoke_color, 0.0))
	p.color_ramp = fade
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := ShaderMaterial.new()
	mat.shader = PUFF_SHADER
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
