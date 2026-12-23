extends Control
## Only the doodle fades. The shortcut stays readable mid-stride.

@onready var _map: TextureRect = $Map
@onready var _picker: AbilityPicker = $"../AbilityPicker"
@onready var _hint := $"../ControlsHint"
@onready var _controller := get_tree().get_first_node_in_group(&"player").get_node(^"Controller")
var _previous: Vector3
var _fade_delay := 0.0


func _ready() -> void:
	_previous = _controller.motor.global_position
	_picker.chosen.connect(queue_redraw.unbind(1))
	get_node(^"/root/InputMode").changed.connect(queue_redraw.unbind(1))


func _physics_process(delta: float) -> void:
	# Use actual travel so coasting and Wisp count. Bridge brief pauses in a stride.
	var pos: Vector3 = _controller.motor.global_position
	if pos.distance_to(_previous) > 0.03 * delta:
		_fade_delay = 0.12
	else:
		_fade_delay = maxf(0.0, _fade_delay - delta)
	_previous = pos
	var moving := _fade_delay > 0.0
	var was := _map.modulate.a
	_map.modulate.a = move_toward(_map.modulate.a, 0.0 if moving else 1.0, delta / (0.2 if moving else 0.32))
	if was != _map.modulate.a:
		queue_redraw()


func _draw() -> void:
	var slot := Rect2(308, 100, 94, 94)
	var ink := WheelPicker.LINE
	var paper := WheelPicker.CREAM
	var font := get_theme_default_font()
	draw_rect(slot, ink)
	draw_rect(slot.grow(-4), paper)
	var icon := _picker.last_icon()
	if icon:
		draw_texture_rect(icon, slot.grow(-7), false)
	else:
		draw_string(font, Vector2(308, 163), "?", HORIZONTAL_ALIGNMENT_CENTER, 94, 50, ink)
	_keycap("ability", 410, ink, paper)
	_keycap("world_map", 288, ink, paper, _map.modulate.a)


func _keycap(action: StringName, right: float, ink: Color, paper: Color, alpha := 1.0) -> void:
	var key: String = _hint.binding(action)
	var font := get_theme_default_font()
	ink.a = alpha
	paper.a = alpha
	var width := maxf(36, font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 16)
	draw_rect(Rect2(right - width, 168, width, 32), ink)
	draw_string(font, Vector2(right - width, 191), key, HORIZONTAL_ALIGNMENT_CENTER, width, 20, paper)
