class_name CharacterMotor
extends CharacterBody3D
## Shared body for the player and NPCs: physics, collision, wading and facing.
##
## A controller (player input, NPC AI) steers it by setting `move_direction`
## and `sprinting`. It knows nothing about how the character looks: the
## appearance is a swappable CharacterVisual in the "Visual" slot, driven only
## through that interface. Swap looks with set_visual() or `visual_scene`.

signal drowned
signal visual_changed(visual: CharacterVisual)

@export_group("Movement")
@export var walk_speed: float = 2.0
@export var sprint_speed: float = 4.0
@export var acceleration: float = 14.0
@export var air_control: float = 0.4
@export var turn_speed: float = 14.0
## How slow you get just before the water becomes deadly (0.5 = half speed).
@export_range(0.1, 1.0, 0.05) var deep_water_speed: float = 0.45

@export_group("Appearance")
## Any CharacterVisual scene, or an imported .glb (wrapped automatically).
@export var visual_scene: PackedScene:
	set(value):
		visual_scene = value
		if is_node_ready():
			set_visual(value)

## Set by the controller each frame: desired world-space direction (length 0..1).
var move_direction := Vector3.ZERO
var sprinting := false
## While frozen the body ignores steering (cutscenes, dialogue, dying...).
var frozen := false
## Which way the character faces, in radians around Y (0 = facing -Z).
var facing_yaw := 0.0
var visual: CharacterVisual

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _grid: WorldGrid

@onready var _visual_slot: Node3D = $Visual


func _ready() -> void:
	if visual_scene:
		set_visual(visual_scene)
	else:
		for child in _visual_slot.get_children():
			if child is CharacterVisual:
				_attach_visual(child)


## Replace the character's appearance. Gameplay state (position, velocity,
## facing) is untouched.
func set_visual(scene: PackedScene) -> CharacterVisual:
	for child in _visual_slot.get_children():
		child.queue_free()
		_visual_slot.remove_child(child)
	if scene == null:
		visual = null
		return null
	var inst := scene.instantiate()
	if not inst is CharacterVisual:
		inst = GlbCharacterVisual.wrap(inst)
	_visual_slot.add_child(inst)
	_attach_visual(inst)
	return visual


func _attach_visual(v: CharacterVisual) -> void:
	visual = v
	visual.set_facing(facing_yaw)
	visual_changed.emit(visual)


## A named attachment point (see CharacterVisual.ATTACH_*), or null.
func get_attachment(point: StringName) -> Node3D:
	return visual.get_attachment(point) if visual else null


func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	reset_physics_interpolation()  # jump there, don't glide


## Water depth at the character's feet (0 when dry).
func get_water_depth() -> float:
	return _grid.get_water_depth_at(global_position) if _grid else 0.0


func _physics_process(delta: float) -> void:
	if _grid == null:
		_grid = get_tree().get_first_node_in_group("world_grid") as WorldGrid

	if not is_on_floor():
		velocity.y -= _gravity * delta

	var water_depth := get_water_depth()
	var deadly := _grid.deadly_depth if _grid else INF
	if water_depth > deadly and not frozen:
		frozen = true
		velocity = Vector3.ZERO
		drowned.emit()

	var direction := Vector3.ZERO if frozen else Vector3(move_direction.x, 0, move_direction.z).limit_length(1.0)
	var speed := sprint_speed if sprinting else walk_speed
	speed *= lerpf(1.0, deep_water_speed, clampf(water_depth / deadly, 0.0, 1.0))
	var target := direction * speed
	var weight := clampf((acceleration if is_on_floor() else acceleration * air_control) * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)

	if direction.length() > 0.1:
		facing_yaw = lerp_angle(facing_yaw, atan2(-direction.x, -direction.z), clampf(turn_speed * delta, 0.0, 1.0))

	move_and_slide()

	if visual:
		visual.set_facing(facing_yaw)
		visual.update_locomotion(Vector2(velocity.x, velocity.z).length(), walk_speed, sprint_speed, delta)
