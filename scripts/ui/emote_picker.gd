class_name EmotePicker
extends WheelPicker
## The emote picker: Emotes.LIST on the emote button (D-pad up on a gamepad;
## B, or a click of the scroll wheel, on mouse and keyboard). Whoever the
## controls drive does the emote. How picking works: WheelPicker.


func _init() -> void:
	open_action = &"emote"
	icon_folder = "res://assets/ui/emotes"


func count() -> int:
	return Emotes.count()


func id_of(i: int) -> StringName:
	return Emotes.id_of(i)


func _do(id: StringName, who: CharacterMotor) -> bool:
	return Emotes.perform(who, id)
