class_name Item
extends RigidBody3D
## Something a character can pick up, carry in its right hand and use with the
## action button (see ItemHolder). On the ground it is a rigid body that falls
## and settles, then freezes still: its layer is in no character's mask, so
## characters walk through it rather than kick it about. Held, it rides the
## hand (CharacterVisual.ATTACH_HAND_R) and the holder points it ahead.
##
## Its front is -Z. Subclasses say what using it does (`use`).

const GROUP := &"items"
## Collision layer value for items on the ground (layer 3): they rest on the
## world (mask 1) and nothing else collides with them.
const LAYER := 4

## The point the hand holds, in its own space.
@export var grip := Vector3.ZERO

## Who is holding it (null on the ground).
var holder: ItemHolder = null


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = LAYER
	collision_mask = 1
	sleeping_state_changed.connect(_on_sleeping_state_changed)


## Use it (the action button), held by `by`: false if nothing happens.
func use(_by: ItemHolder) -> bool:
	return false


## How far its front end reaches ahead of the grip (metres), from its
## collision shapes, so reshaping the item keeps its reach true.
func front_reach() -> float:
	var front := 0.0
	for child in get_children():
		var col := child as CollisionShape3D
		if col == null or col.shape == null:
			continue
		var box: AABB = col.transform * col.shape.get_debug_mesh().get_aabb()
		front = maxf(front, grip.z - box.position.z)
	return front


## Where its front end is now (world).
func tip() -> Vector3:
	return global_transform * Vector3(0.0, 0.0, grip.z - front_reach())


## Taken into `hand` by `by`: no longer a body in the world.
func take(by: ItemHolder, hand: Node3D) -> void:
	holder = by
	freeze = true
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	if get_parent():
		reparent(hand)
	else:
		hand.add_child(self)


## Let go into `world` where it is, moving at `velocity`: it falls and
## settles.
func release(world: Node, velocity := Vector3.ZERO) -> void:
	holder = null
	reparent(world)
	collision_layer = LAYER
	collision_mask = 1
	freeze = false
	sleeping = false
	linear_velocity = velocity


func _on_sleeping_state_changed() -> void:
	if sleeping and holder == null:
		freeze = true  # settled: lie still
