class_name Stick
extends Item
## A placeholder stick for testing (a plain cylinder). Using it pokes: the
## holder thrusts it at the spot ahead (CharacterVisual.poke) and, as the
## thrust lands, whoever is in front within its reach is poked
## (CharacterMotor.get_poked).

## Seconds from the start of a poke to when it lands, and to when it can
## poke again.
@export var poke_lands := 0.09
@export var poke_time := 0.45
## How far either side of straight ahead (degrees) a poke still finds someone.
@export var poke_angle := 35.0
## How far the hand reaches out at full stretch (metres from the character's
## middle); the stick reaches on past it.
@export var arm_reach := 0.45
## How hard a poke nudges whoever it lands on (m/s, away from the poker).
@export var poke_push := 1.5

var _poke_t := -1.0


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
	if holder and was < poke_lands and _poke_t >= poke_lands:
		var hit := poke_target(holder)
		if hit:
			hit.get_poked(holder.motor, holder.facing() * poke_push)
	if _poke_t >= poke_time or holder == null:
		_poke_t = -1.0


## Who a poke by `by` lands on now: the nearest other character in front
## within the arm's and stick's reach (plus its own girth), or null.
func poke_target(by: ItemHolder) -> CharacterMotor:
	var me := by.motor
	var ahead := by.facing()
	var reach := arm_reach + front_reach()
	var best: CharacterMotor = null
	var best_d := INF
	for node in me.get_tree().get_nodes_in_group(CharacterMotor.GROUP):
		var other := node as CharacterMotor
		if other == null or other == me or not other.present:
			continue
		var to := other.global_position - me.global_position
		if absf(to.y) > 1.0:
			continue
		to.y = 0.0
		var d := to.length()
		if d > reach + other.girth() or (d > 0.01 and rad_to_deg(ahead.angle_to(to)) > poke_angle):
			continue
		if d < best_d:
			best = other
			best_d = d
	return best
