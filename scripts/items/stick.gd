class_name Stick
extends Item
## A placeholder stick for testing (a plain cylinder). Using it pokes: the
## holder thrusts it at the spot ahead (CharacterVisual.poke) and, as the
## thrust lands, whoever the stick touches is poked
## (CharacterMotor.get_poked). Someone who swats pokes away (an annoyed
## villager; CharacterMotor.would_swat) swats it out of the holder's hand as
## it comes within `swat_reach` of them, before it can land.

## Seconds from the start of a poke to when it lands, and to when it can
## poke again.
@export var poke_lands := 0.09
@export var poke_time := 0.45
## How close (metres) the stick has to come to someone for a poke to land,
## and for someone to swat it away first.
@export var poke_touch := 0.04
@export var swat_reach := 0.15
## How hard a poke nudges whoever it lands on (m/s, away from the poker).
@export var poke_push := 1.5

var _poke_t := -1.0
var _swatted := false  # this poke was swatted away: it won't land


func use(by: ItemHolder) -> bool:
	if _poke_t >= 0.0:
		return false
	_poke_t = 0.0
	if by.motor.visual:
		by.motor.visual.poke(by.aim_point())
	return true


## Whether a poke is under way.
func poking() -> bool:
	return _poke_t >= 0.0


func _physics_process(delta: float) -> void:
	if _poke_t < 0.0:
		return
	var was := _poke_t
	_poke_t += delta
	if holder and not _swatted and was < poke_lands:
		var guard := poke_target(holder, swat_reach)
		if guard and guard.would_swat(holder.motor):
			_swatted = true
			guard.swat(self, holder.motor)
		elif _poke_t >= poke_lands:
			var hit := poke_target(holder)
			if hit:
				hit.get_poked(holder.motor, holder.facing() * poke_push)
	if _poke_t >= poke_time or holder == null:
		_poke_t = -1.0
		_swatted = false


## Who a poke by `by` lands on now: the nearest other character the stick
## touches anywhere from the hand to its tip, where it really is, so its
## reach follows the arm's stretch and the stick's shape; `slack` metres
## further for one within that of it. Null for nobody.
func poke_target(by: ItemHolder, slack := 0.0) -> CharacterMotor:
	var me := by.motor
	var length := front_reach()
	var along := CapsuleShape3D.new()
	along.radius = poke_touch + slack
	along.height = length + along.radius * 2.0
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = along
	# The capsule stands along Y: lay it along the stick, grip to tip.
	query.transform = global_transform * Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.0, 0.0, grip.z - length * 0.5))
	query.exclude = [me.get_rid()]
	var best: CharacterMotor = null
	var best_d := INF
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 16):
		var other := hit.collider as CharacterMotor
		if other == null or not other.present:
			continue
		var d := other.global_position.distance_to(me.global_position)
		if d < best_d:
			best = other
			best_d = d
	return best
