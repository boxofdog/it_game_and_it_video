class_name HouseDoor
extends Area3D
## A house's front door: walk up to it and press the action button to go
## inside (PlayerController), or shoot through it as a wisp (VoidBlanket).
##
## Put this Area3D just outside the door, its origin on the ground and its -Z
## pointing into the house.
## The player can go in when standing in it and facing the door, and comes back
## out `step_out` metres in front of it, facing away.

const GROUP := &"house_door"
## A wisp can miss the door by this much (metres) either side and still go in.
const AIM_SLACK := 0.35

@export var interior_scene: PackedScene = preload("res://scenes/interiors/basic_interior.tscn")
## How far in front of the door (metres, along +Z) the player reappears.
@export var step_out := 0.9
## How squarely the player must face the door (1 = dead on).
@export_range(0.0, 1.0, 0.05) var facing_needed := 0.5
## The door itself: how wide and high it is, and how far behind this its front
## is (metres).
@export var leaf := Vector2(0.9, 1.5)
@export var set_back := 0.21


func _enter_tree() -> void:
	add_to_group(GROUP)


## The door the player's standing at and facing, free to go in, or null.
static func at(motor: CharacterMotor) -> HouseDoor:
	if not motor.is_in_group("player") or not motor.hands.can_act() or not motor.is_on_floor():
		return null
	for door: HouseDoor in motor.get_tree().get_nodes_in_group(GROUP):
		if door.overlaps_body(motor) and motor.hands.facing().dot(-door.out()) > door.facing_needed:
			return door
	return null


## The nearest door that something shot from `motor` along `way` (flat, length
## 1) hits the front of within `reach` metres, nothing standing in between.
static func in_line(motor: CharacterMotor, way: Vector3, reach: float) -> HouseDoor:
	var best: HouseDoor = null
	for door: HouseDoor in motor.get_tree().get_nodes_in_group(GROUP):
		var square := way.dot(-door.out())
		if square < door.facing_needed:
			continue
		var to := door.front() - motor.global_position
		var far := to.dot(-door.out()) / square
		var miss := absf((way * far - to).dot(door.out().cross(Vector3.UP)))
		if far > 0.0 and far <= reach and miss <= door.leaf.x * 0.5 + AIM_SLACK and door._in_sight(motor):
			best = door
			reach = far
	return best


## Take the player in, as if walking (InteriorTransit): false if he can't.
func enter(motor: CharacterMotor) -> bool:
	var transit := InteriorTransit.find_or_make(self)
	if transit.is_busy() or transit.inside:
		return false
	transit.enter(self, motor)
	return true


## Which way is out of the house (flat).
func out() -> Vector3:
	return Vector3(global_basis.z.x, 0.0, global_basis.z.z).normalized()


## The middle of the door's front.
func front() -> Vector3:
	return global_position - out() * set_back + Vector3.UP * leaf.y * 0.5


## Where the player stands on coming back out: in front of the door, facing out.
func outside_transform() -> Transform3D:
	return Transform3D(Basis.looking_at(out()), global_position + out() * step_out)


func _in_sight(motor: CharacterMotor) -> bool:
	var up := Vector3.UP * 0.5
	var ray := PhysicsRayQueryParameters3D.create(motor.global_position + up, global_position + up, 1, [motor.get_rid()])
	var grid := get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
	if grid:
		ray.exclude += [grid.barrier_rid()]
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
