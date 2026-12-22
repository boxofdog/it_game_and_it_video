class_name WheelPicker
extends Control
## A picker on a button (proposal: the look is a placeholder), shared by the
## emote and ability pickers, which say what's on it and what picking one
## does. Its button (`open_action`) brings it up. Hold it, pick, and let go
## to do it; or tap it, pick, and press it again (or click) to do it. Only
## one picker is up at a time. Each pick shows as its picture (no text):
## <icon_folder>/<id>.png, see assets/ui/README.md.
##
## - On a gamepad (InputMode.pad) it's a radial round the Imp: lean the
##   right stick toward a slot to pick it (it stays picked when the stick
##   springs back). Let go with nothing picked and it just goes away.
## - On mouse and keyboard it's a drum to his right: the up and down arrows
##   or the scroll wheel turn it, and the row in the band across the middle
##   is the pick. It opens on the last one done. A left click does it at once.
##
## While it's up he stands still (the arrows turn the drum, not him) and
## doesn't look along the right stick. Esc, the pad's B or a right click puts
## it away. Switching controls while it's up switches it over. Pickers live
## in main.tscn's UI layer, drawn at UI size, round whoever the controls
## drive.

signal chosen(id: StringName)

enum Style { RADIAL, DRUM }

## Radial, round whoever the controls drive (feet to the top of the head): how far out
## the slots sit at least (further for someone tall on screen) and how big
## they are (UI pixels), and how far the stick must lean to pick one.
@export var ring_radius := 200.0
@export var slot_radius := 60.0
@export_range(0.1, 1.0) var stick_pick := 0.5
## Drum: where its middle sits from their middle on screen, its width
## and row height (UI pixels), and how many rows show either side of the pick.
@export var drum_offset := Vector2(170.0, 0.0)
@export var drum_width := 104.0
@export var drum_row := 78.0
@export var drum_rows := 3
## Let go of the button sooner than this (seconds) with nothing picked
## while holding it, and it stays up (a tap); otherwise letting go does it.
@export var tap_time := 0.25
## Seconds to pop up (and away), and roughly for the drum to turn a row.
@export var open_time := 0.1
@export var turn_time := 0.05

const PANEL := Color(0.09, 0.08, 0.11, 0.74)
const CREAM := Color(0.98, 0.94, 0.85)

## The button that brings it up (an input action) and the folder of the
## picks' pictures, <id>.png each (set by each picker).
var open_action := &""
var icon_folder := ""
var style := Style.RADIAL
## The index picked now (-1: none yet).
var selected := -1

var _open := false
var _held := 0.0  # seconds its button has been held since it opened
var _picked := false  # a pick was made since it opened
var _latched := false  # tapped open: stays up till the button's pressed again
var _shown := 0.0  # 0 away .. 1 up
var _turned := 0  # the drum's row, counted on round and round (selected is it wrapped)
var _turn_at := 0.0  # where the drum shows, easing to _turned
var _last := 0  # the last one done: the drum opens on it
var _grow := Transform2D.IDENTITY  # popping up: drawn scaled about their middle
var _middle := Vector2.ZERO  # their middle on screen (UI units)
var _ring := 0.0  # the radial's radius now
var _icons := {}  # id: its picture, loaded on first showing (null: none)
@onready var _modes := get_node(^"/root/InputMode")
@onready var _panel := _rounded(PANEL, 18)
@onready var _band := _rounded(CREAM, 12)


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
func _do(_id: StringName, _who: CharacterMotor) -> void:
	pass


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


func open() -> void:
	_open = true
	_held = 0.0
	_picked = false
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
		if _held < tap_time and not _picked:
			_latched = true
		else:
			_finish()
	if _open:
		_held += delta
	if _open and style == Style.RADIAL:
		var stick := Input.get_vector(&"look_left", &"look_right", &"look_forward", &"look_back")
		if stick.length() >= stick_pick:
			# Clockwise from straight up, like the slots.
			var step := TAU / count()
			selected = posmod(roundi(atan2(stick.x, -stick.y) / step), count())
			_picked = true
	var was := _shown
	if _open:
		_frame_driven()
	_shown = move_toward(_shown, 1.0 if _open else 0.0, delta / open_time)
	modulate.a = _shown
	var turning := absf(_turn_at - _turned) > 0.001
	_turn_at = lerpf(_turn_at, _turned, 1.0 - exp(-delta / turn_time)) if turning else float(_turned)
	if _shown > 0.0 or was > 0.0:
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed(&"ui_cancel") or _clicked(event, MOUSE_BUTTON_RIGHT):
		close()
	elif style == Style.DRUM and event.is_action_pressed(&"picker_down", true):
		turn(1)
	elif style == Style.DRUM and event.is_action_pressed(&"picker_up", true):
		turn(-1)
	elif event.is_action_pressed(&"use_item"):
		_finish()
	else:
		return
	get_viewport().set_input_as_handled()


static func _clicked(event: InputEvent, button: MouseButton) -> bool:
	return event is InputEventMouseButton and event.pressed and event.button_index == button


func _can_open() -> bool:
	var controller := _controller()
	if get_tree().paused or controller == null or not _allowed(controller):
		return false
	for other in get_tree().get_nodes_in_group(&"wheel_picker"):
		if other != self and other.is_open():
			return false
	var placer := get_tree().get_first_node_in_group(&"entity_placer") as EntityPlacer
	return placer == null or not placer.is_placing()


## Do the pick (if any) and put it away.
func _finish() -> void:
	var pick := selected
	close()
	if pick < 0:
		return
	_last = pick
	var id := id_of(pick)
	var controller := _controller()
	if controller:
		_do(id, controller.motor)
	chosen.emit(id)


func _on_controls_changed(pad: bool) -> void:
	if _open:
		_set_style(pad)


## The radial on the pad, else the drum, turned to the pick (or the last one
## done: the drum always has one).
func _set_style(pad: bool) -> void:
	style = Style.RADIAL if pad else Style.DRUM
	if style == Style.DRUM:
		_turned = selected if selected >= 0 else _last
		_turn_at = _turned
		selected = _turned
	_hold_still()
	queue_redraw()


## While it's up he stands still and stops looking along the right stick:
## the arrows and the stick are picking.
func _hold_still() -> void:
	var controller := _controller()
	if controller:
		controller.picking = _open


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
	_ring = maxf(ring_radius, feet.distance_to(crown) * 0.5 + slot_radius + 20.0)


func _display() -> PixelDisplay:
	var node := get_parent()
	while node and not node is PixelDisplay:
		node = node.get_parent()
	return node as PixelDisplay


func _controller() -> Node:
	var imp := get_tree().get_first_node_in_group(&"player")
	return imp.get_node_or_null(^"Controller") if imp else null


# --- drawing (placeholder look: rounded panels, cream on dusk) ---

func _draw() -> void:
	if _shown <= 0.0:
		return
	var grow := lerpf(0.85, 1.0, ease(_shown, 0.4))
	_grow = Transform2D(0.0, Vector2.ONE * grow, 0.0, _middle * (1.0 - grow))
	draw_set_transform_matrix(_grow)
	if style == Style.RADIAL:
		_draw_radial(_middle)
	else:
		_draw_drum(_middle + drum_offset)
	draw_set_transform(Vector2.ZERO)


func _draw_radial(middle: Vector2) -> void:
	var n := count()
	draw_arc(middle, _ring, 0.0, TAU, 96, PANEL, slot_radius * 2.0 + 24.0, true)
	for i in n:
		var angle := TAU * i / n - PI * 0.5
		var at := middle + Vector2(cos(angle), sin(angle)) * _ring
		var picked := i == selected
		draw_circle(at, slot_radius * (1.12 if picked else 0.92), CREAM if picked else Color(CREAM, 0.14), true, -1.0, true)
		_draw_icon(at, slot_radius * (1.45 if picked else 1.2), i, 1.0 if picked else 0.85)


func _draw_drum(middle: Vector2) -> void:
	var n := count()
	# No more rows either side than there are others, so none shows twice.
	var rows := mini(drum_rows, (n - 1) / 2)
	var tall := drum_row * (rows * 2 + 1) * 0.82
	draw_style_box(_panel, Rect2(middle - Vector2(drum_width, tall) * 0.5, Vector2(drum_width, tall)))
	draw_style_box(_band, Rect2(middle - Vector2(drum_width - 16.0, drum_row * 0.86) * 0.5, Vector2(drum_width - 16.0, drum_row * 0.86)))
	# Rows on a turning drum: spaced by `drum_row` at the middle, squashed and
	# fading toward its top and bottom edges.
	var step := PI * 0.5 / (rows + 0.7)
	var radius := drum_row / step
	var first := floori(_turn_at)
	for k in range(-rows - 1, rows + 2):
		var row := first + k
		var angle := (row - _turn_at) * step
		if absf(angle) >= PI * 0.5:
			continue
		var squash := cos(angle)
		var at := middle + Vector2(0.0, sin(angle) * radius)
		var picked := posmod(row, n) == selected and absf(row - _turn_at) < 0.5
		var flat := Vector2(1.0, squash)
		draw_set_transform_matrix(_grow * Transform2D(0.0, flat, 0.0, at * (Vector2.ONE - flat)))
		_draw_icon(at, drum_row * (0.82 if picked else 0.7), posmod(row, n), 1.0 if picked else 0.95 * squash)
	draw_set_transform_matrix(_grow)
	# Little arrows above and below: it turns.
	for s in [-1.0, 1.0]:
		var tip := middle + Vector2(0.0, s * (tall * 0.5 + 16.0))
		var base := tip - Vector2(0.0, s * 10.0)
		draw_colored_polygon(PackedVector2Array([tip, base + Vector2(10.0, 0.0), base - Vector2(10.0, 0.0)]), Color(CREAM, 0.8))


static func _rounded(color: Color, corner: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(corner)
	return box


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
