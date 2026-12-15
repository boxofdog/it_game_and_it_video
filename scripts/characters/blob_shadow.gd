class_name BlobShadow
extends MeshInstance3D
## A character's contact shadow (proposal, awaiting owner review): a round
## patch of shade right under his feet, from every camera angle, in place of
## his cast shadow. His real shadow, thrown by the sun behind the camera, hid
## behind him or fell a metre off as a thin streak (his big head on peg legs),
## and didn't read as his. The world keeps its real shadows.
##
## It lies on whatever is under him (a ray straight down: slopes, stair
## treads, a lakebed), and shrinks and fades as he rises off it.

## Radius on the ground (m).
@export var radius := 0.32
## How high above the ground it still shows, shrinking and fading on the way.
@export var fade_height := 1.2
## Lifted off the ground this far, so the ground doesn't cover it.
@export var lift := 0.015
## How far down to look for ground.
@export var reach := 3.0

const SHADER := preload("res://shaders/blob_shadow.gdshader")

var _mat: ShaderMaterial
var _grid: WorldGrid


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.orientation = PlaneMesh.FACE_Y
	quad.subdivide_width = 3  # a few vertices, so it bends with the globe
	quad.subdivide_depth = 3
	mesh = quad
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.render_priority = 10  # after other see-through things (water), or they cover it
	material_override = _mat
	cast_shadow = SHADOW_CASTING_SETTING_OFF


func _physics_process(_delta: float) -> void:
	var body := get_parent() as CollisionObject3D
	if body == null or not is_inside_tree():
		return
	var hit := _ground(body, Vector3.ZERO)
	if hit.is_empty():
		visible = false
		return
	visible = true
	var n: Vector3 = hit.normal
	var ground: Vector3 = hit.position
	var grid := _find_grid(body)
	if grid and grid.stair_run_at(ground):
		# Stairs collide as a smooth ramp under the visible steps: lie flat on
		# the highest tread under the shadow, hovering over the lower ones
		# rather than sinking into the next riser.
		n = Vector3.UP
		var top := -INF
		for k in 7:
			var a := TAU * k / 6.0
			var at := ground + (Vector3(cos(a), 0, sin(a)) * radius * 0.8 if k < 6 else Vector3.ZERO)
			var rim := _ground(body, at - body.global_position)
			if not rim.is_empty():
				var run := grid.stair_run_at(rim.position)
				top = maxf(top, rim.position.y + (run.offset(rim.position) if run else 0.0))
		ground.y = top
	var water: float = body.call("get_water_depth") if body.has_method("get_water_depth") else 0.0
	if water > 0.0:  # wading: on the water's surface, not the lakebed under it
		ground.y = body.global_position.y + water  # (measured from his feet)
		n = Vector3.UP
	var height := maxf(0.0, body.global_position.y - ground.y)
	var t := clampf(1.0 - height / fade_height, 0.0, 1.0)
	var b := Basis(Quaternion(Vector3.UP, n)).scaled(Vector3.ONE * radius * 2.0 * lerpf(0.6, 1.0, t))
	global_transform = Transform3D(b, ground + n * lift)
	_mat.set_shader_parameter("strength", t)


## The ground straight down from the character's feet (+ offset), or {}.
func _ground(body: CollisionObject3D, offset: Vector3) -> Dictionary:
	var from := body.global_position + offset + Vector3.UP * 0.5
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * reach)
	query.exclude = [body.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


func _find_grid(_body: Node) -> WorldGrid:
	if _grid == null or not is_instance_valid(_grid):
		_grid = get_tree().get_first_node_in_group("world_grid") as WorldGrid
	return _grid
