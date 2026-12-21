extends Node
## Which controls the player is on: a gamepad (any the OS reports: XInput
## pads on Windows and the rest) or mouse and keyboard. Whichever was used
## last wins, so picking up the pad or nudging the mouse switches at once.
## An autoload (InputMode); UI that differs between the two (the emote
## picker) asks `pad` and listens to `changed`.

signal changed(pad: bool)

## How far a stick or trigger has to move to count as using the pad (resting
## drift doesn't), and the mouse (pixels in one event).
const PAD_WAKE := 0.5
const MOUSE_WAKE := 3.0

## On the pad (true) or mouse and keyboard (false). Starts on the pad if one
## is plugged in.
var pad := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pad = not Input.get_connected_joypads().is_empty()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		set_pad(true)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > PAD_WAKE:
		set_pad(true)
	elif (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		set_pad(false)
	elif event is InputEventMouseMotion and event.relative.length() > MOUSE_WAKE:
		set_pad(false)


func set_pad(on: bool) -> void:
	if on == pad:
		return
	pad = on
	changed.emit(on)
