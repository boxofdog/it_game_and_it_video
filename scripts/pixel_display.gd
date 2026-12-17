extends Control
## Shows the 3D world rendered at low resolution, scaled up with crisp pixels.
##
## The game world lives inside the SubViewport "GameView/World". It renders at
## (window size / pixel_scale) and is blown back up with nearest-neighbour
## filtering for the chunky look. UI goes in the "UI" CanvasLayer instead so
## text stays sharp.

## How big each "pixel" is on screen. 3 at 1080p = a 640x360 render.
@export_range(1, 8) var pixel_scale: int = 3

@onready var game_view: SubViewportContainer = $GameView
@onready var world: SubViewport = $GameView/World


func _ready() -> void:
	if get_tree().current_scene == self:
		get_node("/root/GameState").start_session(world.find_child("WorldGrid", true, false))
	# Run after the camera has worked out its snap offset for this frame
	process_priority = 100
	game_view.stretch = true
	game_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var controller := world.find_child("Player", true, false).get_node("Controller")
	controller.mouse_look_changed.connect(_update_controls_hint)
	_update_controls_hint(controller.mouse_look)


func _process(_delta: float) -> void:
	game_view.stretch_shrink = pixel_scale
	# Render one extra low-res pixel on every side, so sliding the image
	# by a sub-pixel amount never reveals a gap at the screen edge.
	var border := Vector2.ONE * pixel_scale
	game_view.size = size + border * 2.0

	var offset := Vector2.ZERO
	var cam := world.get_camera_3d() as IsoCamera
	if cam:
		# Camera snapped right of where it should be -> slide image left, etc.
		offset = Vector2(-cam.snap_offset.x, cam.snap_offset.y) * pixel_scale
	game_view.position = -border + offset


## Read the primary keyboard bindings from the Input Map, not a second list.
func _key_label(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
			return OS.get_keycode_string(key)
	return "—"


func _update_controls_hint(mouse_look: bool) -> void:
	var move := PackedStringArray()
	for action in ["move_forward", "move_left", "move_back", "move_right"]:
		move.append(_key_label(action))
	var separator := ""
	for key in move:
		if key.length() != 1:
			separator = "/"
	var mouse := "mouse look  ·  " if mouse_look else ""
	$UI/ControlsHint.text = "%s move  ·  %s sprint  ·  %s%s / %s rotate camera  ·  mind the deep water" % [separator.join(move), _key_label("sprint"), mouse, _key_label("camera_rotate_left"), _key_label("camera_rotate_right")]
