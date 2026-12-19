class_name LightingRig
extends Node
## Puts a LightingPreset on the level's WorldEnvironment and sun.
##
## The environment and sky are copied once so presets never edit the level's
## saved resources. It owns the level's GroundMist.

const GROUP := &"lighting_rig"

@export var world_environment: WorldEnvironment
@export var sun: DirectionalLight3D
@export var preset: LightingPreset:
	set(value):
		preset = value
		if is_node_ready() and value:
			apply(value)

var _env: Environment
var _sky: ProceduralSkyMaterial
var mist: GroundMist


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	if world_environment and world_environment.environment:
		_env = world_environment.environment.duplicate(true)
		world_environment.environment = _env
		if _env.sky and _env.sky.sky_material is ProceduralSkyMaterial:
			_sky = _env.sky.sky_material
	mist = GroundMist.new()
	mist.name = "GroundMist"
	add_child(mist)
	if preset:
		apply(preset)


func apply(p: LightingPreset) -> void:
	if _env:
		if _sky:
			_sky.sky_top_color = p.sky_top
			_sky.sky_horizon_color = p.sky_horizon
			_sky.ground_horizon_color = p.ground_horizon
			_sky.ground_bottom_color = p.ground_bottom
			_sky.sky_energy_multiplier = p.sky_energy
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if p.ambient_from_color >= 1.0 else Environment.AMBIENT_SOURCE_SKY
		_env.ambient_light_color = p.ambient_color
		_env.ambient_light_sky_contribution = 1.0 - p.ambient_from_color
		_env.ambient_light_energy = p.ambient_energy
		_env.ssao_intensity = p.ssao_intensity
		_env.fog_light_color = p.fog_color
		_env.fog_density = p.fog_density
		_env.fog_depth_begin = p.fog_begin
		_env.fog_depth_end = p.fog_end
		_env.fog_sun_scatter = p.fog_sun_scatter
		_env.volumetric_fog_enabled = p.haze > 0.0
		_env.volumetric_fog_density = p.haze
		_env.volumetric_fog_albedo = p.fog_color
		_env.volumetric_fog_anisotropy = p.haze_rays
		_env.volumetric_fog_length = 64.0
		_env.tonemap_mode = p.tonemap as Environment.ToneMapper
		_env.tonemap_exposure = p.exposure
		_env.adjustment_enabled = true
		_env.adjustment_brightness = p.brightness
		_env.adjustment_contrast = p.contrast
		_env.adjustment_saturation = p.saturation
		_env.glow_intensity = p.glow_intensity
		_env.glow_bloom = p.glow_bloom
	if mist:
		mist.amount = p.mist
		mist.color = p.mist_color
		mist.opacity = p.mist_opacity
		mist.height = p.mist_height
	if sun:
		sun.light_color = p.sun_color
		sun.light_energy = p.sun_energy
		sun.shadow_opacity = p.shadow_opacity
		sun.rotation = Vector3(deg_to_rad(-p.sun_elevation), deg_to_rad(p.sun_heading), 0.0)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam and cam.has_method("sync_fog") and _env:
		cam.sync_fog(_env)
