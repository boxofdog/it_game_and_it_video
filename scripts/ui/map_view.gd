extends Control
## Full-grid, north-up overlook. Project the flat print and live pins through
## the same camera during the handoff. Walking and the simulation stay live.

const IMP := preload("res://assets/ui/map_imp.svg")
const VILLAGER := preload("res://assets/ui/map_villager.svg")
const PAPER := Color("fff0c9")
const INK := Color("11242c")

@onready var _display := get_node(^"../../..") as PixelDisplay
@onready var _grid := get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
@onready var _camera := _grid.get_viewport().get_camera_3d() as IsoCamera
@onready var _placer := get_tree().get_first_node_in_group(&"entity_placer") as EntityPlacer
@onready var _imp := get_tree().get_first_node_in_group(&"player") as CharacterMotor
@onready var _hint := $"../ControlsHint"
@onready var _corner := $"../CornerHUD"

var _terrain: ImageTexture


func _ready() -> void:
	process_priority = 101  # after PixelDisplay applies the camera snap offset
	_grid.rebuilt.connect(_rebuild)


func _outdoors() -> bool:
	var transit := get_tree().get_first_node_in_group(InteriorTransit.GROUP) as InteriorTransit
	return not transit or (not transit.inside and not transit.is_busy())


func _can_open() -> bool:
	if not _outdoors() or _placer.is_placing() or _imp.get_node("Controller").picking:
		return false
	# Let a build-mode descent finish. A map descent can reverse immediately.
	return _camera.showing_map() or _camera.overlook_weight == 0.0


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"world_map"):
		if _camera.map_open:
			_camera.set_map(false, _grid)
		elif _can_open():
			_camera.set_map(true, _grid)
			_rebuild()
		else:
			return
	elif _camera.showing_map() and event.is_action_pressed(&"place_cancel"):
		_camera.set_map(false, _grid)
	elif not _camera.showing_map() or not (event.is_action_pressed(&"pick_up") or event.is_action_pressed(&"use_item")):
		return
	get_viewport().set_input_as_handled()


## The debug menu can teleport or begin placement before another frame runs.
func dismiss() -> void:
	if _camera.showing_map():
		_camera.set_map(false, _grid, true)
		_show_hud(true)


func _show_hud(on: bool) -> void:
	if on:
		_display.world.disable_3d = false
	_corner.visible = on
	_hint.visible = on
	visible = not on


func _rebuild() -> void:
	if _camera.showing_map():
		_terrain = ImageTexture.create_from_image(MapTerrain.bake(_grid))


func _process(_delta: float) -> void:
	if not _camera.showing_map():
		if visible:
			_show_hud(true)
		return
	if not _outdoors():
		dismiss()
		return
	if not visible:
		_show_hud(false)
	modulate.a = smoothstep(0.69, 0.96, _camera.overlook_weight)
	# Stop rendering the covered forest, keeping physics and NPCs ticking.
	_display.world.disable_3d = _camera.overlook_weight == 1.0
	queue_redraw()


func _draw() -> void:
	if not _terrain or modulate.a == 0.0:
		return
	# A 2D transform from continuous grid-local metres to the camera's screen.
	var origin := _grid.global_position
	var center := _display.world_to_ui(origin)
	var east := _display.world_to_ui(origin + Vector3.RIGHT) - center
	var south := _display.world_to_ui(origin + Vector3.BACK) - center
	var projection := Transform2D(east, south, center)
	var extent := Vector2(_grid.width, _grid.depth) * WorldGrid.TILE_SIZE
	var bounds := Rect2(-extent * 0.5, extent)
	_draw_surround()
	draw_set_transform_matrix(projection)
	draw_rect(bounds.grow(0.68), INK)
	draw_rect(bounds.grow(0.48), PAPER)
	draw_rect(bounds.grow(0.16), INK)
	draw_texture_rect(_terrain, bounds, false)
	for wall: CSGBox3D in get_tree().get_nodes_in_group(&"map_obstacle"):
		var box := _grid.global_transform.affine_inverse() * wall.global_transform * AABB(-wall.size / 2, wall.size)
		var rect := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		draw_rect(rect.grow(0.13), INK)
		draw_rect(rect, Color("b8b1a1"))
	for door: HouseDoor in get_tree().get_nodes_in_group(HouseDoor.GROUP):
		var at := _grid.to_local(door.global_position)
		_house(Vector2(at.x, at.z))
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_pins(projection, bounds)


func _house(at: Vector2) -> void:
	draw_rect(Rect2(at - Vector2(1.55, 2.4), Vector2(3.1, 2.4)), INK)
	draw_rect(Rect2(at - Vector2(1.3, 2.1), Vector2(2.6, 1.9)), PAPER)
	draw_rect(Rect2(at - Vector2(0.45, 1.45), Vector2(0.9, 1.45)), INK)
	draw_colored_polygon([at + Vector2(-2, -2), at + Vector2(0, -4), at + Vector2(2, -2)], Color("d9563a"))


## Continuous position on the ground plane, including a tumbling body.
func marker_position(actor: CharacterMotor) -> Vector2:
	var pos := actor.global_position
	if actor.ragdoll and (actor.ragdoll.limp or actor.lying):
		pos = actor.ragdoll.hips_position()
	var local := _grid.to_local(pos)
	return Vector2(local.x, local.z)


func _draw_pins(projection: Transform2D, bounds: Rect2) -> void:
	var actors: Array[CharacterMotor] = [_imp]
	for brain in get_tree().get_nodes_in_group(&"villager_brain"):
		actors.append(brain.get_parent())
	var used: Array[Rect2] = []
	for actor in actors:
		if not actor.is_visible_in_tree():
			continue
		var point := marker_position(actor)
		if not bounds.has_point(point):
			continue
		var tip := (projection * point).round()
		var pin := _free_pin(tip, used)
		if pin.get_center().x != tip.x:
			draw_line(tip, pin.get_center(), INK, 7)
			draw_line(tip, pin.get_center(), PAPER, 3)
		draw_texture_rect(IMP if actor == _imp else VILLAGER, pin, false)
		used.append(pin)


## Search outward on alternating sides. A displaced face keeps a leader to its true position.
func _free_pin(tip: Vector2, used: Array[Rect2]) -> Rect2:
	var pin := Rect2(tip - Vector2(36, 69), Vector2(72, 72))
	var offset := 0
	while used.any(func(other: Rect2) -> bool: return pin.intersects(other)):
		offset = 1 - offset if offset <= 0 else -offset
		pin.position.x = tip.x - 36 + offset * pin.size.x
	return pin


func _draw_surround() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("19333a"))
	for x in range(0, int(size.x), 64):
		for y in range(0, int(size.y), 64):
			draw_rect(Rect2(x + 31, y + 31, 3, 3), Color("315052"))
	var left := size.x * 0.125
	var right := size.x - left
	var top := size.y * 0.5 - 370.0
	var font := get_theme_default_font()
	draw_string(font, Vector2(left - 32, top), "N", HORIZONTAL_ALIGNMENT_CENTER, 64, 28, PAPER)
	var arrow := Vector2(left, top + 12)
	draw_colored_polygon([arrow, arrow + Vector2(-19, 52), arrow + Vector2(0, 42)], PAPER)
	draw_colored_polygon([arrow, arrow + Vector2(19, 52), arrow + Vector2(0, 42)], Color("ef8766"))
	var key: String = _hint.binding(&"world_map")
	draw_string(font, Vector2(right - 150, top + 774), key + "   Close map", HORIZONTAL_ALIGNMENT_CENTER, 300, 24, PAPER)
	var row := Vector2(left - 80, top + 542)
	for entry in [["High ground", MapTerrain.GRASS[1]], ["Low ground", MapTerrain.GRASS[0]], ["Path", MapTerrain.PATH], ["Water", MapTerrain.RIVER]]:
		draw_rect(Rect2(row, Vector2(25, 25)), entry[1])
		draw_string(font, row + Vector2(40, 21), entry[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 23, PAPER)
		row.y += 46
	for i in 2:
		var at := Vector2(right - 90, top + i * 82)
		draw_texture_rect(IMP if i == 0 else VILLAGER, Rect2(at, Vector2(72, 72)), false)
		draw_string(font, at + Vector2(86, 47), "Imp" if i == 0 else "Villager", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, PAPER)
