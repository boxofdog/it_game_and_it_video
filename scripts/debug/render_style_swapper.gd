extends Node
## TEMPORARY: try pixel render styles in game. Keys 1-5 pick a style, Z
## cycles the camera zoom. Delete this node from main.tscn (and the files it
## names) once a style is chosen.

const STYLE_SHADER := preload("res://shaders/character_style.gdshader")
const OUTLINE_SHADER := preload("res://shaders/character_outline.gdshader")
const LOWPOLY := "res://assets/models/character_template/character_template_lowpoly.glb"
const ZOOMS := [6.0, 4.5, 3.0]

## name, pixel scale, low-poly model, shader settings (empty = his own
## materials), outline
const STYLES := [
	["Now (smooth)", 3, false, {}, false],
	["Chunky pixels", 5, false, {}, false],
	["Low-poly facets", 3, true, {"flat_shade": true}, false],
	["Voxel snap", 3, false, {"grid_size": 0.045, "flat_shade": true}, false],
	["Low-poly toon + outline", 3, true, {"flat_shade": true, "toon": true}, true],
]

var style := 0
var zoom := 0
var _label: Label
var _main: Node
var _player: CharacterMotor
var _model: PackedScene


func _ready() -> void:
	_main = get_parent()
	_player = _main.find_child("Player", true, false) as CharacterMotor
	if _player:
		_model = _player.visual_scene
		_player.visual_changed.connect(func(_v): _restyle())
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
	if key.keycode >= KEY_1 and key.keycode < KEY_1 + STYLES.size():
		_set_style(key.keycode - KEY_1)
	elif key.keycode == KEY_Z:
		zoom = (zoom + 1) % ZOOMS.size()
		var cam := _main.find_children("*", "Camera3D", true, false).front() as Camera3D
		if cam is IsoCamera:
			cam.zoom = ZOOMS[zoom]
		_update_label()


func _set_style(i: int) -> void:
	var was_lowpoly: bool = STYLES[style][2]
	style = i
	_main.pixel_scale = STYLES[i][1]
	if _player and STYLES[i][2] != was_lowpoly:
		_player.set_visual(load(LOWPOLY) if STYLES[i][2] else _model)  # restyles via visual_changed
	else:
		_restyle()
	_update_label()


func _restyle() -> void:
	if _player == null or _player.visual == null:
		return
	var settings: Dictionary = STYLES[style][3]
	var outline: ShaderMaterial = null
	if STYLES[style][4]:
		outline = ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
	for mesh: MeshInstance3D in _player.visual.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			if settings.is_empty():
				mesh.set_surface_override_material(s, null)
				continue
			var own := mesh.mesh.surface_get_material(s) as BaseMaterial3D
			var mat := ShaderMaterial.new()
			mat.shader = STYLE_SHADER
			mat.set_shader_parameter("albedo", own.albedo_color if own else Color.WHITE)
			for k in settings:
				mat.set_shader_parameter(k, settings[k])
			mat.next_pass = outline
			mesh.set_surface_override_material(s, mat)


func _update_label() -> void:
	_label.text = "TRIAL  render style %d/%d: %s   (1-%d swap, Z zoom %.1f)" % [style + 1, STYLES.size(), STYLES[style][0], STYLES.size(), ZOOMS[zoom]]
