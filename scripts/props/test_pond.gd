class_name TestPond
extends StaticBody3D
## The structure placement suite's test asset: a deliberately nondescript
## oval pond sunk into the ground tiles (WorldObjects "test_pond", 3 x 2
## tiles). The terrain leaves an oval hole over it (WorldObjects.INSETS); this
## fills the hole with earth banks, a bed and water, coloured like the
## world's painted ponds, behind an invisible oval wall. Built when made
## (not in the editor), so EntityPlacer's ghost sees the same meshes.

const KIND := "test_pond"
const SEGMENTS := WorldObjects.INSET_SEGMENTS

## How deep the bed is, and how far down the water sits (m below the ground).
@export var bed_depth := 0.7
@export var water_drop := 0.3
@export var bank_color := Color(0.47, 0.47, 0.44)
@export var bed_color := Color(0.30, 0.30, 0.25)
@export var water_color := Color(0.30, 0.48, 0.52)
## Filling up once placed: the water rises from the bed over this long.
@export var fill_time := 0.7

var radii := Vector2.ZERO
var body: Node3D
var water: MeshInstance3D


func _init() -> void:
	var size := Vector2(WorldObjects.SIZES[KIND]) * WorldGrid.TILE_SIZE
	radii = size * 0.5 - Vector2.ONE * float(WorldObjects.INSETS[KIND])
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	var basin := MeshInstance3D.new()
	basin.name = "Basin"
	basin.mesh = _basin_mesh()
	body.add_child(basin)
	water = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = _disc(-water_drop, water_color, 0.12)
	water.set_meta("no_ghost", true)  # the ghost is the empty hole; water fills it once placed
	body.add_child(water)
	var wall := CollisionShape3D.new()
	wall.name = "Collision"
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for i in 24:
		var e := _point(TAU * i / 24.0)
		points.append(Vector3(e.x, -bed_depth - 0.05, e.y))
		points.append(Vector3(e.x, 1.2, e.y))
	shape.points = points
	wall.shape = shape
	add_child(wall)


func _ready() -> void:
	# Take the world's own pond colours where there is one.
	var grid := get_tree().get_first_node_in_group("world_grid") as WorldGrid if is_inside_tree() else null
	if grid and (grid.cliff_color != bank_color or grid.pond_color != water_color or grid.lakebed_color != bed_color):
		bank_color = grid.cliff_color
		bed_color = grid.lakebed_color
		water_color = grid.pond_color
		(body.get_node("Basin") as MeshInstance3D).mesh = _basin_mesh()
		water.mesh = _disc(-water_drop, water_color, 0.12)


## Once placed: the water wells up from the bed and settles with a bob.
func land() -> void:
	water.position.y = -(bed_depth - water_drop) + 0.02
	var t := water.create_tween()
	t.tween_property(water, "position:y", 0.0, fill_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _point(angle: float) -> Vector2:
	return Vector2(cos(angle) * radii.x, sin(angle) * radii.y)


## Banks from the ground down to the bed, facing in, darkening toward the
## bottom like the painted ponds' banks, and the bed.
func _basin_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := bank_color.darkened(0.3)
	for i in SEGMENTS:
		var a := _point(TAU * i / SEGMENTS)
		var b := _point(TAU * (i + 1) / SEGMENTS)
		var n := -Vector3(a.x / (radii.x * radii.x), 0.0, a.y / (radii.y * radii.y)).normalized()
		var top_a := Vector3(a.x, 0.0, a.y)
		var top_b := Vector3(b.x, 0.0, b.y)
		var bot_a := Vector3(a.x, -bed_depth, a.y)
		var bot_b := Vector3(b.x, -bed_depth, b.y)
		# Wound to face in (clockwise seen from inside: Godot's front face),
		# so a ghost that culls back faces shows only the far bank, as a hole does.
		for v in [[top_a, bank_color], [top_b, bank_color], [bot_b, low], [top_a, bank_color], [bot_b, low], [bot_a, low]]:
			st.set_color(v[1])
			st.set_normal(n)
			st.add_vertex(v[0])
	_fan(st, -bed_depth + 0.001, bed_color)
	var mesh := st.commit()
	mesh.surface_set_material(0, _material(1.0))
	return mesh


func _disc(y: float, color: Color, roughness: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_fan(st, y, color)
	var mesh := st.commit()
	mesh.surface_set_material(0, _material(roughness))
	return mesh


## A flat oval facing up (clockwise seen from above: Godot's front face).
func _fan(st: SurfaceTool, y: float, color: Color) -> void:
	for i in SEGMENTS:
		var a := _point(TAU * i / SEGMENTS)
		var b := _point(TAU * (i + 1) / SEGMENTS)
		for v in [Vector3(0.0, y, 0.0), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y)]:
			st.set_color(color)
			st.set_normal(Vector3.UP)
			st.add_vertex(v)


static func _material(roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	m.cull_mode = BaseMaterial3D.CULL_DISABLED  # banks are seen from inside
	return m
