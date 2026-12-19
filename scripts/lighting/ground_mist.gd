class_name GroundMist
extends Node3D
## Low, thin ground mist that parts round whoever walks through it.
##
## `layers` shells share the ground's mesh (WorldGrid), each raised a little
## higher and drawn by shaders/ground_mist.gdshader: drifting noise, dithered
## into game pixels. Characters (CharacterMotor.GROUP; a limp one by its
## hips) stamp a trail map, a small SubViewport over the map that fades back
## to empty over `refill_time`; the shader thins the mist along it and
## shoves it aside. LightingRig sets its look from the preset.

const SHADER := preload("res://shaders/ground_mist.gdshader")

## Shells stacked between the ground and `height`.
@export var layers := 6
## Trail map resolution, pixels per metre.
@export var trail_resolution := 6.0
## Seconds a trail takes to fill back in.
@export var refill_time := 2.5
## Radius of the patch a character disturbs (metres).
@export var stamp_radius := 0.55
## Trail map updates a second (fixed, so the fade doesn't depend on frame rate).
@export var trail_rate := 30.0

var amount := 0.45:
	set(v):
		amount = v
		_set_param(&"amount", v)
var color := Color(0.97, 0.94, 0.96):
	set(v):
		color = v
		_set_param(&"color", v)
var opacity := 0.55:
	set(v):
		opacity = v
		_set_param(&"opacity", v)
var height := 0.35:
	set(v):
		height = v
		_set_param(&"height", v)

var material: ShaderMaterial
var trail: SubViewport
var trail_rect := Rect2()
var shells: Array[MeshInstance3D] = []
var _grid: WorldGrid
var _stamps: _Stamps
var _fade: ColorRect
var _tick := 0.0


func _ready() -> void:
	material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"shell_fraction", 1.0 / maxi(layers, 1))
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	tex.noise = noise
	material.set_shader_parameter(&"noise_tex", tex)
	for p in [&"amount", &"color", &"opacity", &"height"]:
		_set_param(p, get(p))
	_attach.call_deferred()


func _set_param(p: StringName, v: Variant) -> void:
	if material:
		material.set_shader_parameter(p, v)
	visible = amount > 0.0 and opacity > 0.0


## Find the ground and drape the shells over it, and size the trail map to it.
func _attach() -> void:
	_grid = get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
	if _grid == null:
		return
	if not _grid.rebuilt.is_connected(_drape):
		_grid.rebuilt.connect(_drape)
	var half := Vector2(_grid.width, _grid.depth) * WorldGrid.TILE_SIZE * 0.5
	var middle := Vector2(_grid.global_position.x, _grid.global_position.z)
	trail_rect = Rect2(middle - half, half * 2.0)
	_make_trail()
	_drape()


func _drape() -> void:
	var ground := _grid.terrain_mesh_instance()
	for i in maxi(layers, 1):
		if i >= shells.size():
			var s := MeshInstance3D.new()
			s.name = "Shell%d" % i
			s.material_override = material
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s.extra_cull_margin = WorldCurve.EXTRA_CULL_MARGIN
			s.set_meta("no_curve", true)  # it bends itself
			s.set_instance_shader_parameter(&"layer", (i + 0.5) / layers)
			add_child(s)
			shells.append(s)
		shells[i].mesh = ground.mesh
		shells[i].global_transform = ground.global_transform


func _make_trail() -> void:
	if trail:
		return
	trail = SubViewport.new()
	trail.name = "Trail"
	trail.size = Vector2i(ceili(trail_rect.size.x * trail_resolution), ceili(trail_rect.size.y * trail_resolution))
	trail.disable_3d = true
	trail.transparent_bg = false
	trail.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	trail.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(trail)
	_fade = ColorRect.new()
	_fade.size = Vector2(trail.size)
	var sub := CanvasItemMaterial.new()
	sub.blend_mode = CanvasItemMaterial.BLEND_MODE_SUB
	_fade.material = sub
	_fade.color = Color.BLACK
	trail.add_child(_fade)
	_stamps = _Stamps.new()
	_stamps.mist = self
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_stamps.material = add
	trail.add_child(_stamps)
	material.set_shader_parameter(&"trail_tex", trail.get_texture())
	material.set_shader_parameter(&"trail_rect", Vector4(trail_rect.position.x, trail_rect.position.y, trail_rect.size.x, trail_rect.size.y))


func _physics_process(delta: float) -> void:
	if trail == null or not visible:
		return
	_tick += delta
	var step := 1.0 / trail_rate
	if _tick < step:
		return
	_tick -= step
	var fade := step / maxf(refill_time, 0.01)
	_fade.color = Color(fade, fade, fade, 1.0)
	_stamps.strength = minf(1.0, step * 12.0)
	_stamps.queue_redraw()
	trail.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	trail.render_target_update_mode = SubViewport.UPDATE_ONCE


## Where a world point lands on the trail map (pixels).
func trail_pixel(point: Vector3) -> Vector2:
	return (Vector2(point.x, point.z) - trail_rect.position) * trail_resolution


## Where each character touches the mist now.
func contacts() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for m: CharacterMotor in get_tree().get_nodes_in_group(CharacterMotor.GROUP):
		if not m.is_inside_tree() or not m.is_visible_in_tree():
			continue
		var at := m.global_position
		if m.ragdoll and m.ragdoll.limp:
			at = m.ragdoll.hips_position()
		found.append(at)
	return found


class _Stamps:
	extends Node2D
	var mist: GroundMist
	var strength := 0.4
	var _soft: GradientTexture2D

	func _draw() -> void:
		if _soft == null:
			var g := Gradient.new()
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(1, 1, 1, 0))
			g.add_point(0.55, Color(1, 1, 1, 0.9))
			_soft = GradientTexture2D.new()
			_soft.gradient = g
			_soft.fill = GradientTexture2D.FILL_RADIAL
			_soft.fill_from = Vector2(0.5, 0.5)
			_soft.fill_to = Vector2(0.5, 0.0)
			_soft.width = 32
			_soft.height = 32
		var r := mist.stamp_radius * mist.trail_resolution
		for at in mist.contacts():
			var p := mist.trail_pixel(at)
			draw_texture_rect(_soft, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, strength))
