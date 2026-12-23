class_name ItemHolder
extends Node
## A character's hands (every CharacterMotor makes one, "Hands"): picks up the
## nearest Item in reach (the action button), carries it in the right hand
## pointing a little down at a spot ahead, uses it (the action button again)
## and drops it. Going limp, it lets go.

## How far (metres, along the ground from the character's middle) it reaches
## to pick something up.
@export var reach := 0.9
## The spot a held item points at: this far ahead (metres) and this high
## above the character's feet. A poke aims there too.
@export var aim_ahead := 1.4
@export var aim_height := 0.15

var motor: CharacterMotor
var held: Item = null


func _ready() -> void:
	motor = get_parent() as CharacterMotor
	motor.visual_changed.connect(_on_visual_changed)


## Which way the character faces (flat).
func facing() -> Vector3:
	return Basis(Vector3.UP, motor.facing_yaw) * Vector3.FORWARD


## The spot a held item points at (and a poke aims at).
func aim_point() -> Vector3:
	return motor.global_position + facing() * aim_ahead + Vector3.UP * aim_height


## Whether it can pick up, drop or use things now (not limp, frozen or
## out of the world).
func can_act() -> bool:
	return motor.is_inside_tree() and not motor.frozen and motor.present \
			and not (motor.ragdoll and (motor.ragdoll.limp or motor.ragdoll.rising))


## The nearest item on the ground within reach, or null.
func nearest_item() -> Item:
	var best: Item = null
	var best_d := reach
	for node in motor.get_tree().get_nodes_in_group(Item.GROUP):
		var item := node as Item
		if item == null or item.holder != null:
			continue
		var to := item.global_position - motor.global_position
		if absf(to.y) > 1.0:
			continue
		var d := Vector2(to.x, to.z).length()
		if d <= best_d:
			best = item
			best_d = d
	return best


## Pick up `item` (or the nearest in reach): false if the hands are full,
## there's nothing in reach or it can't now.
func pick_up(item: Item = null) -> bool:
	if held or not can_act():
		return false
	item = item if item else nearest_item()
	var hand := motor.get_attachment(CharacterVisual.ATTACH_HAND_R)
	if item == null or item.holder != null or hand == null:
		return false
	item.take(self, hand)
	held = item
	_align()
	return true


## Let go of what's held where it is, tossed on with the character's motion:
## false if nothing is held.
func drop() -> bool:
	return _let_go(motor.velocity * 0.5 + facing() * 0.5)


## Knocked out of the hand (swatted; see CharacterMotor.swat): flung off at
## `velocity`, spinning at `spin` (radians a second): false if nothing is
## held.
func knock_away(velocity: Vector3, spin := Vector3.ZERO) -> bool:
	var item := held
	if not _let_go(velocity):
		return false
	item.angular_velocity = spin
	return true


func _let_go(velocity: Vector3) -> bool:
	if held == null:
		return false
	var item := held
	held = null
	item.release(motor.get_parent(), velocity)
	return true


## Drop what's held, or pick up what's in reach.
func pick_up_or_drop() -> bool:
	return drop() if held else pick_up()


## The action button: use what's held, or take what's in reach in hand.
func act() -> bool:
	return use() if held else pick_up()


## Use what's held (false if nothing happens).
func use() -> bool:
	if held == null or not can_act():
		return false
	return held.use(self)


func _process(_delta: float) -> void:
	if held:
		_align()


func _physics_process(_delta: float) -> void:
	if held and motor.ragdoll and motor.ragdoll.limp:
		drop()


## Grip at the hand, front at the aim point.
func _align() -> void:
	var hand := held.get_parent() as Node3D
	var to := aim_point() - hand.global_position
	if to.length() < 0.05:
		return
	var b := Basis.looking_at(to.normalized(), Vector3.UP)
	held.global_transform = Transform3D(b, hand.global_position - b * held.grip)


func _on_visual_changed(_visual: CharacterVisual) -> void:
	if held == null:
		return
	var hand := motor.get_attachment(CharacterVisual.ATTACH_HAND_R)
	if hand:
		held.take(self, hand)
		_align()
	else:
		drop()
