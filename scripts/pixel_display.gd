class_name PixelDisplay
extends Control
## Shows the 3D world rendered at low resolution, scaled up with crisp pixels.
##
## The game world lives inside the SubViewport "GameView/World". It renders at
## (window size / pixel_scale) and is blown back up with nearest-neighbour
## filtering for the chunky look. UI goes in the "UI" CanvasLayer instead so
## text stays sharp.
##
## The pixel size follows the screen (owner request): it is picked from the
## window height so the picture stays about `target_rows` rows tall on any
## screen, in whole steps so every game pixel is an even square: 3 at 1440p
## (853x480), 2 at 1080p (960x540), 5 at 4K (432 rows). The camera shows
## the same patch of world whatever the size, so a screen only changes how
## big the pixels are, never how much you see (wider screens see further to
## the sides).
##
## The UI is laid out for 1080p (UI/Scaled) and scaled here to fit the screen
## (1.33x at 1440p, 2x at 4K), its text kept sharp at any size by
## distance-field fonts (project settings). The game picture is drawn straight
## to the screen in whole screen pixels, so it stays even at any size, 1600p
## and ultrawides included. (Godot's own "canvas items" window stretch would
## scale the UI too, but draws the whole screen oversized and shrinks it,
## nudging the game's pixels uneven.)

## The screen size the UI is laid out for.
const UI_SIZE := Vector2(1920, 1080)

## Rows of game pixels to aim for: 480, the crisper look the owner picked
## (853x480 at 1440p). Fewer rows means chunkier pixels (the debug menu's
## "Chunky pixels" tries the earlier 360).
@export var target_rows := 480
## A fixed pixel size instead (0 = pick from the window), for captures.
@export_range(0, 8) var fixed_pixel_scale := 0
## How big each game pixel is on screen right now (picked every frame).
var pixel_scale := 3


## The whole-number pixel size that gets `height` closest to `rows` rows.
static func scale_for(height: float, rows: int) -> int:
	return maxi(1, roundi(height / float(maxi(1, rows))))

@onready var game_view: SubViewportContainer = $GameView
@onready var world: SubViewport = $GameView/World
@onready var ui: Control = $UI/Scaled


func _ready() -> void:
	if get_tree().current_scene == self:
		get_node("/root/GameState").start_session(world.find_child("WorldGrid", true, false))
	# Run after the camera has worked out its snap offset for this frame
	process_priority = 100
	game_view.stretch = false  # sized by hand in _process, in whole screen pixels
	game_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var controller := world.find_child("Player", true, false).get_node("Controller")
	controller.mouse_look_changed.connect(_update_controls_hint)
	_update_controls_hint(controller.mouse_look)


func _process(_delta: float) -> void:
	var ui_scale := ui_to_screen()
	ui.scale = Vector2.ONE * ui_scale
	ui.size = size / ui_scale
	pixel_scale = fixed_pixel_scale if fixed_pixel_scale > 0 else scale_for(size.y, target_rows)
	# Render one extra low-res pixel on every side, so sliding the image
	# by a sub-pixel amount never reveals a gap at the screen edge.
	var picture := (size / pixel_scale).ceil() + Vector2.ONE * 2.0
	world.size = Vector2i(picture)
	game_view.size = picture
	var texel := float(pixel_scale)  # one game pixel, in screen pixels
	game_view.scale = Vector2.ONE * texel

	var offset := Vector2.ZERO
	var cam := world.get_camera_3d() as IsoCamera
	if cam:
		# Camera snapped right of where it should be -> slide image left, etc.
		offset = Vector2(-cam.snap_offset.x, cam.snap_offset.y) * texel
	game_view.position = -Vector2.ONE * texel + offset


## Screen pixels per UI unit: 1 at 1080p, 1.33 at 1440p, 2 at 4K (the UI
## fits whole, so a wide screen goes by its height, a tall one by its width).
func ui_to_screen() -> float:
	return maxf(0.25, minf(size.x / UI_SIZE.x, size.y / UI_SIZE.y))


## Where `point` (in the world) shows on screen, in UI units (the space of
## the UI layer's Scaled control), as the camera sees it now.
func world_to_ui(point: Vector3) -> Vector2:
	var cam := world.get_camera_3d()
	if cam == null:
		return UI_SIZE * 0.5
	return (game_view.position + cam.unproject_position(point) * game_view.scale) / ui.scale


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
	ui.get_node("ControlsHint").text = "%s move  ·  %s sprint  ·  %s%s / %s rotate camera  ·  %s emote  ·  %s abilities  ·  mind the deep water" % [separator.join(move), _key_label("sprint"), mouse, _key_label("camera_rotate_left"), _key_label("camera_rotate_right"), _key_label("emote"), _key_label("ability")]
