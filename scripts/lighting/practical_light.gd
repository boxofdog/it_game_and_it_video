class_name PracticalLight
extends Node3D
## A lamp in the world (a lantern, a lit window) that the LightingRig turns up
## at night by the preset's `practicals`: its warm light and its glowing glass.

const GROUP := &"practical_lights"

## The light's energy and the glass's glow when fully lit.
@export var light_energy := 1.6
@export var glow_energy := 3.0
@export var light: OmniLight3D
@export var glass: GeometryInstance3D

## 0 off .. 1 fully lit.
var lit := 0.0


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	var rig := get_tree().get_first_node_in_group(LightingRig.GROUP) as LightingRig
	set_lit(rig.lamps if rig else lit)


func set_lit(amount: float) -> void:
	lit = clampf(amount, 0.0, 1.0)
	if light:
		light.light_energy = light_energy * lit
		light.visible = lit > 0.0
	if glass:
		var mat := glass.material_override
		if mat is ShaderMaterial:  # curved by WorldCurve
			mat.set_shader_parameter(&"emission_energy", glow_energy * lit)
		elif mat is BaseMaterial3D:
			mat.emission_energy_multiplier = glow_energy * lit
