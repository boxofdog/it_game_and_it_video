extends Node
## TEMPORARY: try void-head looks on the player in game (same idea as the old
## render-style swapper). Keys 0-7 pick a look, Z cycles the camera zoom.
## Delete this node from main.tscn (and this file) once a look is chosen.

const ZOOMS := [6.0, 4.0, 2.6]
const HEAD_SURFACE := 1
const EYE_SURFACE := 2

const FLAT := "shader_type spatial; render_mode unshaded;
void fragment() { ALBEDO = vec3(0.0); }"

const EYES := "shader_type spatial; render_mode unshaded;
void fragment() { ALBEDO = vec3(1.0, 0.98, 0.93); }"

# Stars are pinned to the screen, so the head looks like a hole in the world.
const STARS := "shader_type spatial; render_mode unshaded;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 px = floor(FRAGCOORD.xy + vec2(TIME * 1.5, TIME * 0.6));
	float s = h(px);
	float star = step(0.975, s) * (0.4 + 0.6 * h(px + 7.0)) * (0.7 + 0.3 * sin(TIME * 3.0 + s * 40.0));
	float neb = n(FRAGCOORD.xy / 18.0 + TIME * 0.05);
	vec3 col = vec3(0.005, 0.0, 0.02) + vec3(0.10, 0.03, 0.16) * smoothstep(0.55, 0.95, neb);
	ALBEDO = col + vec3(star);
}"

const HORIZON := "shader_type spatial; render_mode unshaded;
void fragment() {
	float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 col = mix(vec3(0.0), vec3(0.30, 0.08, 0.42), smoothstep(0.55, 1.0, rim));
	col += vec3(0.55, 0.30, 0.75) * smoothstep(0.88, 1.0, rim);
	ALBEDO = col;
}"

# Skinned mesh: VERTEX writes need world_vertex_coords in Compatibility.
const BOIL := "shader_type spatial; render_mode unshaded, world_vertex_coords;
float h(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
void vertex() {
	float t = floor(TIME * 10.0);
	VERTEX += NORMAL * (h(floor(VERTEX * 14.0) + t) - 0.3) * 0.05;
}
void fragment() { ALBEDO = vec3(0.0); }"

# Compatibility renders alpha-hash particles as grey squares, so dither by hand.
const BAYER := "float bayer(vec2 f) { int x = int(mod(f.x, 4.0)), y = int(mod(f.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5); return (float(m[x + y * 4]) + 0.5) / 16.0; }
"

const AURA := "shader_type spatial; render_mode unshaded, cull_disabled, depth_draw_never;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
" + BAYER + "void fragment() {
	float rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float wob = h(floor(FRAGCOORD.xy / 2.0) + floor(TIME * 6.0));
	float a = smoothstep(0.1, 0.9, rim) * 0.85 * (0.6 + 0.4 * wob);
	if (a < bayer(FRAGCOORD.xy)) discard;
	ALBEDO = vec3(0.03, 0.0, 0.06);
}"

const PUFF := "shader_type spatial; render_mode unshaded, cull_disabled;
" + BAYER + "void vertex() {
	mat4 bb = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float sc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb * mat4(vec4(sc, 0, 0, 0), vec4(0, sc, 0, 0), vec4(0, 0, sc, 0), vec4(0, 0, 0, 1));
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = COLOR.a * (1.0 - smoothstep(0.5, 1.0, d));
	if (a < bayer(FRAGCOORD.xy)) discard;
	ALBEDO = COLOR.rgb;
}"

## name, head shader ("" = his own head), keep outline, extras
const LOOKS := [
	["His own head", "", true, []],
	["Flat void", FLAT, false, []],
	["Starry void", STARS, true, []],
	["Event horizon", HORIZON, true, []],
	["Smoke wisps", FLAT, false, ["wisps"]],
	["Dripping aura", FLAT, false, ["aura", "drips"]],
	["Boiling edge", BOIL, false, []],
	["Stars + wisps", STARS, true, ["wisps"]],
]

var look := 0
var zoom := 0
var _label: Label
var _main: Node
var _player: CharacterMotor
var _extras: Node3D
var _shaders := {}


func _ready() -> void:
	_main = get_parent()
	_player = _main.find_child("Player", true, false) as CharacterMotor
	if _player:
		_player.visual_changed.connect(func(_v): _apply())
	_label = Label.new()
	_label.position = Vector2(24, 56)
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_color", Color(1, 0.95, 0.7, 0.9))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	_label.add_theme_constant_override("outline_size", 6)
	_main.get_node("UI").add_child(_label)
	_update_label()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode >= KEY_0 and key.keycode < KEY_0 + LOOKS.size():
		look = key.keycode - KEY_0
		_apply()
		_update_label()
	elif key.keycode == KEY_Z:
		zoom = (zoom + 1) % ZOOMS.size()
		var cam := _main.find_children("*", "Camera3D", true, false).front() as Camera3D
		if cam is IsoCamera:
			cam.zoom = ZOOMS[zoom]
		_update_label()


func _apply() -> void:
	if is_instance_valid(_extras):
		_extras.queue_free()
	if _player == null or _player.visual == null:
		return
	var body := _player.visual.find_child("Body", true, false) as MeshInstance3D
	if body == null or body.mesh.get_surface_count() <= EYE_SURFACE:
		return
	var entry: Array = LOOKS[look]
	if entry[1] == "":
		body.set_surface_override_material(HEAD_SURFACE, null)
		body.set_surface_override_material(EYE_SURFACE, null)
		return
	var head := _material(entry[1])
	if entry[2]:
		var own := body.mesh.surface_get_material(HEAD_SURFACE)
		head.next_pass = own.next_pass if own else null
	body.set_surface_override_material(HEAD_SURFACE, head)
	body.set_surface_override_material(EYE_SURFACE, _material(EYES))
	if entry[3].is_empty():
		return
	# Effects ride on the head bone, centred on the orb.
	var skel := _player.visual.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	var att := BoneAttachment3D.new()
	att.bone_name = "head"
	skel.add_child(att)
	_extras = att
	var centre := Node3D.new()
	centre.position = Vector3(0, 0.29, 0)
	att.add_child(centre)
	if "wisps" in entry[3]:
		centre.add_child(_puffs(Vector3(0, 0.9, 0), 0.25, 1.4, 0.3))
	if "aura" in entry[3]:
		var aura := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.36
		sphere.height = 0.72
		aura.mesh = sphere
		aura.material_override = _material(AURA)
		aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		centre.add_child(aura)
	if "drips" in entry[3]:
		var drips := _puffs(Vector3(0, -1.2, 0), 0.22, 0.9, 0.1)
		drips.position = Vector3(0, -0.15, 0)
		drips.emission_sphere_radius = 0.2
		centre.add_child(drips)


func _material(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[code]
	return mat


## Dark dithered puffs drifting off the head (world space, so they trail).
func _puffs(gravity: Vector3, size: float, life: float, speed: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 26
	p.lifetime = life
	p.preprocess = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.24
	p.gravity = gravity
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 0.1))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.04, 0.0, 0.07, 0.9))
	ramp.set_color(1, Color(0.04, 0.0, 0.07, 0.0))
	p.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = _material(PUFF)
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


func _update_label() -> void:
	_label.text = "TRIAL  void head %d: %s   (0-%d swap, Z zoom %.1f)" % [look, LOOKS[look][0], LOOKS.size() - 1, ZOOMS[zoom]]
