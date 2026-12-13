class_name ProceduralVisual
extends CharacterVisual
## For placeholder characters built from primitive shapes: fakes locomotion
## with a bob, waddle and lean so movement reads without any animation data.

@export var bob_height: float = 0.06
@export var waddle_degrees: float = 6.0
@export var lean_degrees: float = 8.0
@export var steps_per_metre: float = 1.6

## The part that bobs and leans (everything except attachment-free extras).
@onready var body: Node3D = get_node_or_null("Body")

var _phase := 0.0
var _amount := 0.0


func update_locomotion(speed: float, walk_speed: float, sprint_speed: float, delta: float) -> void:
	if body == null:
		return
	_amount = lerpf(_amount, clampf(speed / walk_speed, 0.0, 1.0), clampf(10.0 * delta, 0.0, 1.0))
	_phase += speed * steps_per_metre * TAU * 0.5 * delta
	var sprint := clampf((speed - walk_speed) / maxf(sprint_speed - walk_speed, 0.01), 0.0, 1.0)
	body.position.y = absf(sin(_phase)) * bob_height * _amount
	body.rotation.z = deg_to_rad(sin(_phase) * waddle_degrees * _amount)
	body.rotation.x = deg_to_rad(-lean_degrees * (_amount * 0.5 + sprint * 0.5))
