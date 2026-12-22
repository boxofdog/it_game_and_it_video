class_name EmotePicker
extends WheelPicker
## The emote picker: Emotes.LIST on the emote button (D-pad up on a gamepad;
## B, or a click of the scroll wheel, on mouse and keyboard). Whoever the
## controls drive does the emote. How picking works: WheelPicker.


func _init() -> void:
	open_action = &"emote"


func count() -> int:
	return Emotes.count()


func id_of(i: int) -> StringName:
	return Emotes.id_of(i)


func name_of(i: int) -> String:
	return Emotes.name_of(i)


func _do(id: StringName, who: CharacterMotor) -> void:
	Emotes.perform(who, id)
