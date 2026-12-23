extends Control
## Only markers and controls live here. Terrain, buildings, foliage and
## objects stay in the same 3D camera throughout the flight.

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

var _edge := ShaderMaterial.new()


func _ready() -> void:
	process_priority = 101  # after PixelDisplay applies the camera snap offset
	_edge.shader = preload("res://shaders/map_edge.gdshader")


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
	_display.game_view.material = null if on else _edge
	_corner.visible = on
	_hint.visible = on
	visible = not on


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
	_edge.set_shader_parameter("span", _camera.size * Vector2(_display.world.size) / _display.world.size.y)
	_edge.set_shader_parameter("extent", Vector2(_grid.width, _grid.depth) * WorldGrid.TILE_SIZE)
	_edge.set_shader_parameter("margin", float(_grid.outer_margin) * WorldGrid.TILE_SIZE)
	modulate.a = smoothstep(0.58, 0.92, _camera.overlook_weight)
	queue_redraw()


func _draw() -> void:
	if modulate.a == 0.0:
		return
	_draw_pins()
	_draw_controls()


## Project the feet (or tumbling hips) with the same globe bend and
## subpixel correction as the meshes, even on the way up.
func marker_position(actor: CharacterMotor) -> Vector2:
	var pos := actor.get_global_transform_interpolated().origin
	if actor.ragdoll and (actor.ragdoll.limp or actor.lying):
		pos = actor.ragdoll.hips_position()
	return _display.world_to_ui(_camera.bend(pos))


func _draw_pins() -> void:
	var actors: Array[CharacterMotor] = [_imp]
	for brain in get_tree().get_nodes_in_group(&"villager_brain"):
		actors.append(brain.get_parent())
	var used: Array[Rect2] = []
	for actor in actors:
		if not actor.is_visible_in_tree():
			continue
		if not _grid.in_bounds(_grid.world_to_cell(actor.global_position)):
			continue
		var tip := marker_position(actor).round()
		var pin := _free_pin(tip, used)
		if pin.get_center().x != tip.x:
			draw_line(tip, pin.get_center(), INK, 7)
			draw_line(tip, pin.get_center(), PAPER, 3)
		draw_texture_rect(IMP if actor == _imp else VILLAGER, pin, false)
		used.append(pin)


## Search outward on alternating sides. A displaced face keeps a leader to its true position.
func _free_pin(tip: Vector2, used: Array[Rect2]) -> Rect2:
	var pin := Rect2(tip - Vector2(36, 41), Vector2(72, 72))
	var offset := 0
	while used.any(func(other: Rect2) -> bool: return pin.intersects(other)):
		offset = 1 - offset if offset <= 0 else -offset
		pin.position.x = tip.x - 36 + offset * pin.size.x
	return pin


func _draw_controls() -> void:
	var font := get_theme_default_font()
	var north := Vector2(82, 85)
	draw_string_outline(font, north - Vector2(32, 10), "N", HORIZONTAL_ALIGNMENT_CENTER, 64, 26, 7, INK)
	draw_string(font, north - Vector2(32, 10), "N", HORIZONTAL_ALIGNMENT_CENTER, 64, 26, PAPER)
	draw_colored_polygon([north, north + Vector2(-18, 48), north + Vector2(0, 38)], PAPER)
	draw_colored_polygon([north, north + Vector2(18, 48), north + Vector2(0, 38)], Color("ef8766"))
	var label: String = _hint.binding(&"world_map") + "   Close map"
	var at := size - Vector2(350, 50)
	draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_RIGHT, 300, 24, 7, INK)
	draw_string(font, at, label, HORIZONTAL_ALIGNMENT_RIGHT, 300, 24, PAPER)
