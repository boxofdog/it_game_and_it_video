class_name WheelPicker
extends Control
## A picker on a button (proposal: the look is a placeholder), shared by the
## emote and ability pickers, which say what's on it and what picking one
## does. Its button (`open_action`) brings it up. Hold it, pick, and let go
## to do it; or tap it, pick, and press it again (or click) to do it.
## Abilities repeat the last successful cast on a tap once there is one.
## Only one picker is up at a time. Each pick shows as its picture (no text):
## <icon_folder>/<id>.png, see assets/ui/README.md.
##
## - On a gamepad (InputMode.pad) it's a radial round the Imp: lean the
##   right stick toward a slice to pick it, and let it spring back to do it
##   (a flick), or let go of the button. With nothing picked it just goes away.
## - On mouse and keyboard it's a drum to his right: the up and down arrows
##   or the scroll wheel turn it, and the big picture in the middle is the
##   preview. Space or a left click confirms that preview. Releasing the
##   opener only acts after the player turns the drum.
##
## While it's up he stands still, unless the picker lets him `walk_on`, and
## doesn't look along the right stick (the arrows turn the drum, not him).
## Esc, the pad's B or a right click puts it away. Switching controls while
## it's up switches it over. Pickers live in main.tscn's UI layer, drawn at UI
## size, round whoever the controls drive.

signal chosen(id: StringName)

enum Style { RADIAL, DRUM }
enum Stick { UNSEEN, CENTRED, FLICKED }

## Radial, round whoever the controls drive (feet to the top of the head): a
## ring cut into a slice per pick, its picture in the middle of the slice.
## How far out the ring's middle sits at least (further for someone tall on
## screen), how wide it is and the line between slices (UI pixels), how far
## the stick must lean to pick one, and how near its middle it's back.
@export var ring_radius := 200.0
@export var ring_width := 144.0
@export var slice_line := 3.0
@export_range(0.1, 1.0) var stick_pick := 0.5
@export_range(0.0, 1.0) var stick_back := 0.3
## Drum: pictures floating beside them, the pick in the middle and one above
## and below. Where the pick sits from their middle on screen, how big its
## picture is and how far apart they sit (UI pixels), and how big (a share of
## the pick's) and how solid the ones above and below are.
@export var drum_offset := Vector2(170.0, 0.0)
@export var drum_size := 104.0
@export var drum_row := 100.0
@export_range(0.1, 1.0) var drum_side := 0.7
@export_range(0.0, 1.0) var drum_fade := 0.45
## With no new selection, a shorter press (seconds) repeats the last
## ability if available, or leaves the picker open.
@export var tap_time := 0.25
## Seconds to pop up (and away), and roughly for the drum to turn a row.
@export var open_time := 0.1
@export var turn_time := 0.05

const PANEL := Color(0.09, 0.08, 0.11, 0.74)
const CREAM := Color(0.98, 0.94, 0.85)
const LINE := Color(0.09, 0.08, 0.11)

## The button that brings it up (an input action) and the folder of the
## picks' pictures, <id>.png each (set by each picker).
var open_action := &""
var icon_folder := ""
## He can keep moving while it's up (set by each picker).
var walk_on := false
var repeat_on_tap := false
var style := Style.RADIAL
## The highlighted slice or drum preview (-1 when no slice is highlighted).
var selected := -1

var _open := false
var _held := 0.0  # seconds its button has been held since it opened
var _picked := false  # a pick was made since it opened
var _stick := Stick.UNSEEN  # a flick only counts out from the middle and back
var _latched := false  # tapped open: stays up till the button's pressed again
var _shown := 0.0  # 0 away .. 1 up
var _turned := 0  # the drum's row, counted on round and round (selected is it wrapped)
var _turn_at := 0.0  # where the drum shows, easing to _turned
var _last := -1  # last successful pick, shared by the drum and quick cast
var _middle := Vector2.ZERO  # their middle on screen (UI units)
var _ring := 0.0  # the radial's radius now
var _icons := {}  # id: its picture, loaded on first showing (null: none)
@onready var _modes := get_node(^"/root/InputMode")


func _ready() -> void:
	add_to_group(&"wheel_picker")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modes.changed.connect(_on_controls_changed)


# --- what's on it: each picker says ---

## How many there are to pick from.
func count() -> int:
	return 0


func id_of(_i: int) -> StringName:
	return &""




## Whether it can come up now for the character the controls drive (via
## `controller`, the player's PlayerController).
func _allowed(_controller: Node) -> bool:
	return true


## Do pick `id` with `who` (the character the controls drive).
func _do(_id: StringName, _who: CharacterMotor) -> bool:
	return false


# ---

## Pick `i`'s picture: <icon_folder>/<id>.png (null if there's none yet).
func icon_of(i: int) -> Texture2D:
	var id := id_of(i)
	if not _icons.has(id):
		var path := "%s/%s.png" % [icon_folder, id]
		_icons[id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _icons[id]


func is_open() -> bool:
	return _open


## Whether what's on it can be done now (the hints and corner HUD follow it).
func available() -> bool:
	var controller := _controller()
	return controller != null and _allowed(controller)


func last_icon() -> Texture2D:
	return icon_of(_last) if _last >= 0 else null


## Reserve the input immediately, but don't flash the menu during a quick cast.
func is_showing() -> bool:
	return _open and (not can_repeat() or _held >= tap_time or _picked or _latched)


func can_repeat() -> bool:
	return repeat_on_tap and _last >= 0


func open() -> void:
	_open = true
	_held = 0.0
	_latched = false
	selected = -1
	_set_style(_modes.pad)


## Put it away without doing anything.
func close() -> void:
	_open = false
	_hold_still()
	queue_redraw()


## Turn the drum `rows` rows on (down the list; round past the end).
func turn(rows: int) -> void:
	_turned += rows
	selected = posmod(_turned, count())
	_picked = true
	queue_redraw()


func _process(delta: float) -> void:
	# Both can come in one frame (a quick tap): the press, then the release.
	if Input.is_action_just_pressed(open_action):
		if not _open and _can_open():
			open()
		elif _open and _latched:
			_finish()
	if Input.is_action_just_released(open_action) and _open and not _latched:
		if _picked or _held >= tap_time:
			_finish()
		elif can_repeat():
			selected = _last
			_finish(true)
		else:
			_latched = true
	if _open and not available():
		close()  # (gone indoors with it up)
	if _open:
		_held += delta
	if _open and style == Style.RADIAL:
		var stick := Input.get_vector(&"look_left", &"look_right", &"look_forward", &"look_back")
		if _stick != Stick.UNSEEN and stick.length() >= stick_pick:
			# Clockwise from straight up, like the slices.
			var step := TAU / count()
			selected = posmod(roundi(atan2(stick.x, -stick.y) / step), count())
			_picked = true
			_stick = Stick.FLICKED
		elif stick.length() <= stick_back:
			if _stick == Stick.FLICKED:
				_finish()
			else:
				_stick = Stick.CENTRED
	var was := _shown
	var showing := is_showing()
	if showing:
		_frame_driven()
	_shown = move_toward(_shown, 1.0 if showing else 0.0, delta / open_time)
	modulate.a = _shown
	var turning := absf(_turn_at - _turned) > 0.001
	_turn_at = lerpf(_turn_at, _turned, 1.0 - exp(-delta / turn_time)) if turning else float(_turned)
	if _shown > 0.0 or was > 0.0:
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	# An arrow held for walking can auto-repeat. Only repeat after a fresh pick.
	if event.is_action_pressed(&"ui_cancel") or _clicked(event, MOUSE_BUTTON_RIGHT):
		close()
	elif style == Style.DRUM and event.is_action_pressed(&"picker_down", _picked):
		turn(1)
	elif style == Style.DRUM and event.is_action_pressed(&"picker_up", _picked):
		turn(-1)
	elif event.is_action_pressed(&"use_item"):
		_finish(true)
	else:
		return
	get_viewport().set_input_as_handled()


static func _clicked(event: InputEvent, button: MouseButton) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == button


func _can_open() -> bool:
	if get_tree().paused or not available():
		return false
	var cam := _controller().get_viewport().get_camera_3d() as IsoCamera
	if cam and cam.showing_map():
		return false
	for other in get_tree().get_nodes_in_group(&"wheel_picker"):
		if other != self and other.is_open():
			return false
	var placer := get_tree().get_first_node_in_group(&"entity_placer") as EntityPlacer
	return placer == null or not placer.is_placing()


## Do the pick (if any) and put it away.
func _finish(confirm := false) -> void:
	var pick := selected if _picked or confirm else -1
	close()
	if pick < 0:
		return
	var id := id_of(pick)
	if available() and _do(id, _controller().motor):
		_last = pick
	chosen.emit(id)


func _on_controls_changed(pad: bool) -> void:
	if _open:
		_set_style(pad)


## Opening or switching devices never arms a pick. A stick already aiming
## the gaze must return to centre before it can choose a slice.
func _set_style(pad: bool) -> void:
	_picked = false
	_stick = Stick.UNSEEN
	style = Style.RADIAL if pad else Style.DRUM
	if pad:
		selected = -1
	else:
		_turned = selected if selected >= 0 else maxi(_last, 0)
		_turn_at = _turned
		selected = _turned
	_hold_still()
	queue_redraw()


## While it's up he stands still (unless he can walk on) and stops looking
## along the right stick: the arrows and the stick are picking.
func _hold_still() -> void:
	var controller := _controller()
	if controller:
		controller.picking = _open
		controller.held_still = _open and not walk_on


## Centre on whoever the controls drive, feet to the top of the head as the
## screen shows them, the radial's ring clear of them.
func _frame_driven() -> void:
	var display := _display()
	var controller := _controller()
	var who: CharacterMotor = controller.motor if controller else null
	if display == null or who == null or who.visual == null:
		_middle = size * 0.5
		_ring = ring_radius
		return
	var head := who.visual.get_attachment(CharacterVisual.ATTACH_HEAD)
	var top := head.global_position if head else who.visual.get_eye_position()
	var feet := display.world_to_ui(who.global_position)
	var crown := display.world_to_ui(top)
	_middle = (feet + crown) * 0.5
	_ring = maxf(ring_radius, feet.distance_to(crown) * 0.5 + ring_width * 0.5 + 8.0)


func _display() -> PixelDisplay:
	var node := get_parent()
	while node and not node is PixelDisplay:
		node = node.get_parent()
	return node as PixelDisplay


func _controller() -> Node:
	var imp := get_tree().get_first_node_in_group(&"player")
	return imp.get_node_or_null(^"Controller") if imp else null


# --- drawing (placeholder look: the ring cream on dusk) ---

func _draw() -> void:
	if _shown <= 0.0:
		return
	var grow := lerpf(0.85, 1.0, ease(_shown, 0.4))
	draw_set_transform(_middle * (1.0 - grow), 0.0, Vector2.ONE * grow)  # popping up about their middle
	if style == Style.RADIAL:
		_draw_radial(_middle)
	else:
		_draw_drum(_middle + drum_offset)
	draw_set_transform(Vector2.ZERO)


func _draw_radial(middle: Vector2) -> void:
	var n := count()
	var half := PI / n
	draw_arc(middle, _ring, 0.0, TAU, 160, PANEL, ring_width, true)
	if selected >= 0:
		var angle := _slice_angle(selected)
		draw_arc(middle, _ring, angle - half, angle + half, 160, CREAM, ring_width, true)
	# As big as sits clear of the slice's edges, many slices or few.
	var side := minf(ring_width, 2.0 * _ring * sin(minf(half, PI * 0.5))) * 0.7
	for i in n:
		var edge := Vector2.from_angle(_slice_angle(i) + half)
		draw_line(middle + edge * (_ring - ring_width * 0.5), middle + edge * (_ring + ring_width * 0.5), LINE, slice_line, true)
		_draw_icon(middle + Vector2.from_angle(_slice_angle(i)) * _ring, side, i, 1.0 if i == selected else 0.85)


## The middle of slice `i`: clockwise from straight up.
func _slice_angle(i: int) -> float:
	return TAU * i / count() - PI * 0.5


func _draw_drum(middle: Vector2) -> void:
	var first := floori(_turn_at)
	for row in range(first - 1, first + 3):
		var off := row - _turn_at  # rows below the middle
		var away := absf(off)
		# Three show at rest. As it turns the next fades in, the last one out.
		var side := drum_size * lerpf(1.0, drum_side, minf(away, 1.0))
		var opacity := lerpf(1.0, drum_fade, away) if away < 1.0 else drum_fade * maxf(2.0 - away, 0.0)
		if not _picked:
			opacity *= 0.7
		_draw_icon(middle + Vector2(0.0, off * drum_row), side, posmod(row, count()), opacity)


## Pick `i`'s picture centred on `at`, `side` UI pixels square, at
## `opacity` (a crossed-out box while it has none).
func _draw_icon(at: Vector2, side: float, i: int, opacity: float) -> void:
	var box := Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	var icon := icon_of(i)
	if icon:
		draw_texture_rect(icon, box, false, Color(1.0, 1.0, 1.0, opacity))
	else:
		draw_rect(box, Color(CREAM, opacity), false, 3.0)
		draw_line(box.position, box.end, Color(CREAM, opacity), 3.0)
