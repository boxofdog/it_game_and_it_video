class_name AbilityPicker
extends WheelPicker
## The ability picker: Abilities.LIST on the ability button (the left trigger
## on a gamepad, G on mouse and keyboard). They're the Imp's alone, and only
## work outdoors: it won't come up while the controls drive a villager or he's
## in a house. How picking works: WheelPicker.


func _init() -> void:
	open_action = &"ability"
	icon_folder = "res://assets/ui/abilities"
	repeat_on_tap = true
	walk_on = true  # so he can wisp off mid-stride


func count() -> int:
	return Abilities.count()


func id_of(i: int) -> StringName:
	return Abilities.id_of(i)


func _allowed(controller: Node) -> bool:
	return controller.motor == controller.imp and Abilities.work_here(controller.imp)


func _do(id: StringName, who: CharacterMotor) -> bool:
	return Abilities.use(who, id)
