class_name AbilityPicker
extends WheelPicker
## The ability picker: Abilities.LIST on the ability button (the left trigger
## on a gamepad, G on mouse and keyboard). They're the Imp's alone: it won't
## come up while the controls drive a villager. How picking works:
## WheelPicker.


func _init() -> void:
	open_action = &"ability"


func count() -> int:
	return Abilities.count()


func id_of(i: int) -> StringName:
	return Abilities.id_of(i)


func name_of(i: int) -> String:
	return Abilities.name_of(i)


func _allowed(controller: Node) -> bool:
	return controller.motor == controller.imp


func _do(id: StringName, who: CharacterMotor) -> void:
	Abilities.use(who, id)
