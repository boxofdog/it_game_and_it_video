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


func _process(_delta: float) -> void:
	var ui_scale := ui_to_screen()
	ui.scale = Vector2.ONE * ui_scale
	ui.size = size / ui_scale
	var cam := world.get_camera_3d() as IsoCamera
	pixel_scale = fixed_pixel_scale if fixed_pixel_scale > 0 else scale_for(size.y, target_rows)
	if cam and cam.showing_map() and fixed_pixel_scale == 0:
		# Coarsen the actual camera image, leaving UI and pins at native size.
		pixel_scale = roundi(lerpf(pixel_scale, scale_for(size.y, 216), cam.map_weight()))
	# Render one extra low-res pixel on every side, so sliding the image
	# by a sub-pixel amount never reveals a gap at the screen edge.
	var picture := (size / pixel_scale).ceil() + Vector2.ONE * 2.0
	world.size = Vector2i(picture)
	game_view.size = picture
	var texel := float(pixel_scale)  # one game pixel, in screen pixels
	game_view.scale = Vector2.ONE * texel

	var offset := Vector2.ZERO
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
