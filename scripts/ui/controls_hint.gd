extends Label
## Show only the actions available in the current context. Read their bindings
## from the Input Map so hints and controls stay together.

enum Mode { EXPLORE, PICK, PLACE, OVERLOOK }
const BUTTONS := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "D-pad up",
	JOY_BUTTON_DPAD_DOWN: "D-pad down",
}
const TRIGGERS := {JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}
const MOUSE := {MOUSE_BUTTON_LEFT: "LMB", MOUSE_BUTTON_RIGHT: "RMB", MOUSE_BUTTON_MIDDLE: "MMB"}

@onready var _modes := get_node(^"/root/InputMode")
@onready var _controller := get_tree().get_first_node_in_group(&"player").get_node(^"Controller")
@onready var _placer := get_tree().get_first_node_in_group(&"entity_placer") as EntityPlacer
@onready var _abilities: AbilityPicker = $"../AbilityPicker"
@onready var _emotes: EmotePicker = $"../EmotePicker"
var _mode := Mode.EXPLORE
var _at_door := false
var _can_cast := true


func _ready() -> void:
	_modes.changed.connect(_refresh.unbind(1))
	_abilities.chosen.connect(_refresh.unbind(1))
	_controller.mouse_look_changed.connect(_refresh.unbind(1))
	_refresh()


func _process(_delta: float) -> void:
	var next := Mode.EXPLORE
	if _placer and _placer.is_placing():
		next = Mode.OVERLOOK if _placer.overlook else Mode.PLACE
	elif _abilities.is_showing() or _emotes.is_showing():
		next = Mode.PICK
	var at_door := next == Mode.EXPLORE and HouseDoor.at(_controller.motor) != null
	var can_cast := _abilities.available()
	if next != _mode or at_door != _at_door or can_cast != _can_cast:
		_mode = next
		_can_cast = can_cast
		_at_door = at_door
		_refresh()


func binding(action: StringName) -> String:
	var labels := PackedStringArray()
	for event in InputMap.action_get_events(action):
		if _modes.pad:
			if event is InputEventJoypadButton:
				labels.append(BUTTONS.get(event.button_index, event.as_text()))
			elif event is InputEventJoypadMotion:
				labels.append(TRIGGERS.get(event.axis, event.as_text()))
		elif event is InputEventKey:
			var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
			labels.append("Esc" if key == KEY_ESCAPE else OS.get_keycode_string(key))
			break  # primary keyboard binding
		elif event is InputEventMouseButton:
			labels.append(MOUSE.get(event.button_index, event.as_text()))
	return "/".join(labels)


func _refresh() -> void:
	var pad: bool = _modes.pad
	var hints := PackedStringArray()
	if _mode == Mode.PICK:
		hints.append("Right stick to pick · flick back to choose" if pad else "Scroll or up/down to pick")
		hints.append(binding("use_item") + " choose")
		hints.append(binding("place_cancel") + " cancel")
	else:
		var move := "Left stick" if pad else binding("move_forward") + binding("move_left") + binding("move_back") + binding("move_right")
		var rotate := binding("camera_rotate_left") + "/" + binding("camera_rotate_right") + " rotate camera"
		if _mode == Mode.EXPLORE:
			hints.append(move + " move")
			hints.append(binding("sprint") + " sprint")
			if pad or _controller.mouse_look:
				hints.append("Right stick look" if pad else "mouse look")
			hints.append(rotate)
			hints.append(binding("use_item") + (" enter" if _at_door else " take/use"))
			hints.append(binding("pick_up") + " stash/drop")
			hints.append(binding("emote") + " emote")
			if _can_cast:
				var ability := binding("ability")
				hints.append(ability + " hold abilities · tap repeat" if _abilities.can_repeat() else ability + " abilities")
			hints.append("mind the deep water")
		else:
			if _mode == Mode.OVERLOOK:
				hints.append(move + " pan")
				hints.append("Right stick tilt" if pad else binding("camera_tilt_up") + "/" + binding("camera_tilt_down") + " tilt")
			if not pad or _mode == Mode.PLACE:
				hints.append("Left stick aim" if pad else "Mouse aim")
			hints.append(rotate)
			hints.append(binding("place_confirm") + " place")
			hints.append(binding("place_cancel") + " cancel")
	text = "  ·  ".join(hints)
