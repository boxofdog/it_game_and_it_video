class_name BlobShadow
extends MeshInstance3D
## A character's contact shadow (proposal, awaiting owner review): a round
## patch of shade right under his feet, from every camera angle, in place of
## his cast shadow. His real shadow, thrown by the sun behind the camera, hid
## behind him or fell a metre off as a thin streak (his big head on peg legs),
## and didn't read as his. The world keeps its real shadows.
##
## It's projected straight down onto whatever is drawn under him, so it drapes
## over stair edges and risers, slopes and the water like a real shadow, and
## shrinks and fades as he rises off it.

## Radius on the ground (m).
@export var radius := 0.32
## How high above the ground it still shows, shrinking and fading on the way.
@export var fade_height := 1.2
## The column of shade: from this far above the ground under him...
@export var rise := 0.06
## ...to this far below it (a few stair treads).
@export var drop := 0.9
## How far down to look for ground.
@export var reach := 3.0

const SHADER := preload("res://shaders/blob_shadow.gdshader")

var _mat: ShaderMaterial
var _grid: WorldGrid
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	var box := BoxMesh.new()  # drawn from the inside: the column it shades
	box.subdivide_width = 2  # a few vertices, so it bends with the globe
	box.subdivide_depth = 2
	mesh = box
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 10  # after other see-through things (water), or they cover it
	material_override = _mat
	cast_shadow = SHADOW_CASTING_SETTING_OFF


func _physics_process(_delta: float) -> void:
	var body := get_parent() as CollisionObject3D
	if body == null or not is_inside_tree():
		return
	var offset := Vector3.ZERO
	if body is CharacterMotor and body.visual:
		offset = body.visual.global_position - body.global_position
		offset.y = 0.0
	var hit := _ground(body, offset)
	if hit.is_empty():
		visible = false
		return
	visible = true
	var ground: Vector3 = hit.position
	var grid := _find_grid()
	var center_run := grid.stair_run_at(ground) if grid else null
	if center_run:
		# Stairs collide as a smooth ramp under the visible steps: start the
		# column at the highest tread under the shadow, so it drapes down over
		# the lower ones.
		var top := ground.y + center_run.offset(ground)
		for k in 6:
			var a := TAU * k / 6.0
			var at := ground + Vector3(cos(a), 0, sin(a)) * radius * 0.8
			var rim := _ground(body, at - body.global_position)
			if not rim.is_empty():
				var run := grid.stair_run_at(rim.position)
				top = maxf(top, rim.position.y + (run.offset(rim.position) if run else 0.0))
		ground.y = top
	var water: float = body.call("get_water_depth") if body.has_method("get_water_depth") else 0.0
	if water > 0.0:  # wading: on the water's surface, not the lakebed under it
		ground.y = body.global_position.y + water  # (measured from his feet)
	var height := maxf(0.0, body.global_position.y - ground.y)
	var t := clampf(1.0 - height / fade_height, 0.0, 1.0)
	var r := radius * lerpf(0.6, 1.0, t)
	var side := r * 2.0 + 0.1  # a margin, for the globe's bend
	global_transform = Transform3D(Basis.from_scale(Vector3(side, rise + drop, side)),
			ground + Vector3.UP * (rise - drop) * 0.5)
	_mat.set_shader_parameter("centre", ground)
	_mat.set_shader_parameter("radius", r)
	_mat.set_shader_parameter("rise", rise)
	# Keep the teeter shadow on the lip instead of projecting down the cliff.
	_mat.set_shader_parameter("drop", minf(drop, 0.025) if not offset.is_zero_approx() else drop)
	_mat.set_shader_parameter("strength", t)


## The ground straight down from the character's feet (+ offset), or {}.
func _ground(body: CollisionObject3D, offset: Vector3) -> Dictionary:
	var from := body.global_position + offset + Vector3.UP * 0.5
	_ray.from = from
	_ray.to = from + Vector3.DOWN * reach
	_ray.exclude = [body.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _find_grid() -> WorldGrid:
	if _grid == null or not is_instance_valid(_grid):
		_grid = get_tree().get_first_node_in_group("world_grid") as WorldGrid
	return _grid
