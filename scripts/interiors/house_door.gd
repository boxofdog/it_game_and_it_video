class_name HouseDoor
extends Area3D
## A house's front door: walk into it and the player goes inside.
##
## Put this Area3D just outside the door, its origin on the ground and its -Z
## pointing into the house.
## The player goes in when standing in it and steering into the door (not
## just brushing past), and comes back out `step_out` metres in front of it,
## facing away.

const GROUP := &"house_door"

@export var interior_scene: PackedScene = preload("res://scenes/interiors/basic_interior.tscn")
## How far in front of the door (metres, along +Z) the player reappears.
@export var step_out := 0.9
## How squarely the player must steer into the door (1 = dead on).
@export_range(0.0, 1.0, 0.05) var push_needed := 0.5


func _enter_tree() -> void:
	add_to_group(GROUP)


func _physics_process(_delta: float) -> void:
	for body in get_overlapping_bodies():
		var motor := body as CharacterMotor
		if motor and motor.is_in_group("player") and not motor.frozen and pushing_in(motor):
			var transit := InteriorTransit.find_or_make(self)
			if not transit.is_busy() and not transit.inside:
				transit.enter(self, motor)
			return


func pushing_in(motor: CharacterMotor) -> bool:
	var into := -global_basis.z
	into.y = 0.0
	return motor.move_direction.dot(into.normalized()) > push_needed


## The house this door belongs to (its parent): interior windows look out
## from it.
func house() -> Node3D:
	return get_parent() as Node3D


## Where the player stands on coming back out: in front of the door, facing out.
func outside_transform() -> Transform3D:
	var out := global_basis.z
	out.y = 0.0
	out = out.normalized()
	return Transform3D(Basis.looking_at(out), global_position + out * step_out)
