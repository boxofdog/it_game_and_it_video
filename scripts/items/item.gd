class_name Item
extends RigidBody3D
## Something a character can pick up, carry in its right hand and use with the
## action button (see ItemHolder), or, the Imp only, stuff in his face with the
## pick-up button (see VoidStash). On the ground it is a rigid body that falls
## and settles, then freezes still: its layer is in no character's mask, so
## characters walk through it rather than kick it about. Held, it rides the
## hand (CharacterVisual.ATTACH_HAND_R) and the holder points it ahead.
##
## Its front is -Z. Subclasses say what using it does (`use`).

const GROUP := &"items"
## Collision layer value for items on the ground (layer 3): they rest on the
## world (mask 1) and nothing else collides with them.
const LAYER := 4

## Stable ItemRegistry key, independent of the node name.
@export var item_id: StringName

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


## The box round it, in its own space, from its collision shapes, so
## reshaping the item keeps its reach and length true.
func box() -> AABB:
	var all := AABB(grip, Vector3.ZERO)
	for child in get_children():
		var col := child as CollisionShape3D
		if col and col.shape:
			all = all.merge(col.transform * col.shape.get_debug_mesh().get_aabb())
	return all


## How far its front end reaches ahead of the grip (metres).
func front_reach() -> float:
	return grip.z - box().position.z


## Put it with its front end `deep` metres into something at `mouth` (world),
## the rest sticking out along `out`. However long it is, no more than `room`
## metres of it is ever in there, so it can't come out the other side.
func sink(mouth: Vector3, out: Vector3, deep: float, room: float) -> void:
	var around := box()
	var length := maxf(around.size.z, 0.01)
	var inside := minf(deep, room)
	var left := clampf(1.0 - (deep - inside) / length, 0.05, 1.0)
	var b := Basis.looking_at(-out, Vector3.UP if absf(out.y) < 0.95 else Vector3.FORWARD).scaled_local(Vector3(1.0, 1.0, left))
	var middle := around.get_center()
	global_transform = Transform3D(b, mouth - out * inside - b * Vector3(middle.x, middle.y, around.position.z))


## Items lying still in `area` (world) fall again: what was under them is gone.
static func wake(tree: SceneTree, area: AABB) -> void:
	for item: Item in tree.get_nodes_in_group(GROUP):
		if item.holder == null and area.has_point(item.global_position):
			item.freeze = false
			item.sleeping = false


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
	global_basis = global_basis.orthonormalized()  # (part of it may have been sunk into something)
	collision_layer = LAYER
	collision_mask = 1
	freeze = false
	sleeping = false
	linear_velocity = velocity


func _on_sleeping_state_changed() -> void:
	if sleeping and holder == null:
		freeze = true  # settled: lie still
