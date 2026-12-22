class_name LightingRig
extends Node
## Puts a LightingPreset on the level's WorldEnvironment and sun: the day
## cycle's look for the world clock's time, or a fixed preset. The clock is
## local time plus the debug offset, so over a session the light drifts on
## its own, and a jump of the clock (debug menu, loading a save) shows at once.
##
## The environment and sky are copied once so presets never edit the level's
## saved resources. It owns the level's GroundMist.

const GROUP := &"lighting_rig"
## Nodes in this group have set_night(0..1) called as night comes and goes.
const NIGHT_GROUP := &"follows_night"
## Seconds of clock time between refreshes of the day cycle's look.
const REFRESH_SECONDS := 10.0
## Texels across the cloud noise (it spans CLOUD_SIZE metres in the shader).
const CLOUD_TEXTURE_SIZE := 512

@export var world_environment: WorldEnvironment
@export var sun: DirectionalLight3D
## Lighting through the day, following the world clock.
@export var day_cycle: DayCycle
## Off (or with no day cycle): `preset` holds.
@export var follow_clock := true
@export var preset: LightingPreset:
	set(value):
		preset = value
		if is_node_ready() and value and not following():
			apply(value)

var _env: Environment
var _sky: ProceduralSkyMaterial
var mist: GroundMist
var clock: WorldClock
## The look currently shown while following the clock.
var shown := LightingPreset.new()
var _refreshed := -1  # the refresh slot last shown
## How lit the lamps are, how much it's night and how cloudy it is (the shown
## preset's).
var lamps := 0.0
var night := 0.0
var clouds := 0.0
var _cloud_levels := PackedInt32Array()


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
	_make_clouds()
	var game := get_node_or_null(^"/root/GameState")
	clock = game.clock if game else WorldClock.new()
	if following():
		_show_now()
	elif preset:
		apply(preset)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"cloud_edge", -1.0)
	RenderingServer.global_shader_parameter_set(&"cloud_color", Color.WHITE)
	RenderingServer.global_shader_parameter_set(&"dew", 0.0)


## The noise the cloud shadows are cut from, and how much of it lies at or
## below each grey level (so a preset's `clouds` covers that share exactly).
func _make_clouds() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.0125
	var img := noise.get_seamless_image(CLOUD_TEXTURE_SIZE, CLOUD_TEXTURE_SIZE)
	img.convert(Image.FORMAT_L8)
	_cloud_levels = PackedInt32Array()
	_cloud_levels.resize(256)
	for level in img.get_data():
		_cloud_levels[level] += 1
	for level in range(1, 256):
		_cloud_levels[level] += _cloud_levels[level - 1]
	RenderingServer.global_shader_parameter_set(&"cloud_tex", ImageTexture.create_from_image(img))


## The noise level (0..1) below which ground lies under cloud when `cover`
## (0..1) of the sky is cloud: -1 for a clear sky, 2 for a full one.
func cloud_edge(cover: float) -> float:
	if cover <= 0.0 or _cloud_levels.is_empty():
		return -1.0
	if cover >= 1.0:
		return 2.0
	var want := cover * _cloud_levels[255]
	for level in 256:
		if _cloud_levels[level] >= want:
			return (level + 0.5) / 255.0
	return 2.0


func _process(_delta: float) -> void:
	if following() and _slot() != _refreshed:
		_show_now()


func following() -> bool:
	return day_cycle != null and follow_clock


## Minutes past local midnight on the world clock.
func day_minute() -> float:
	return fposmod(clock.now() / 60.0, 1440.0)


func _slot() -> int:
	return floori(clock.now() / REFRESH_SECONDS)


func _show_now() -> void:
	_refreshed = _slot()
	apply(day_cycle.sample(day_minute(), shown))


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
		# Grading stays neutral (the level's tonemapper, no adjustments).
		_env.adjustment_enabled = false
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
	clouds = p.clouds
	RenderingServer.global_shader_parameter_set(&"cloud_edge", cloud_edge(clouds))
	RenderingServer.global_shader_parameter_set(&"cloud_color", p.cloud_color)
	RenderingServer.global_shader_parameter_set(&"dew", p.dew)
	lamps = p.practicals
	night = p.night
	if is_inside_tree():
		get_tree().call_group(PracticalLight.GROUP, &"set_lit", lamps)
		get_tree().call_group(NIGHT_GROUP, &"set_night", night)
	# Indoors the camera has the room's environment: leave its outline be.
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam and cam.has_method("sync_fog") and _env and cam.environment == null:
		cam.sync_fog(_env)
