class_name DebugMenu
extends Control
## Developer menu (F1, or Back/Select on a controller). Opening it pauses the
## game; close it (F1, Back, Esc or B) to watch what you picked. Teleport to
## the test range's stations, play any idle animation, shorten the idle
## rhythm, place a test entity, change the game speed, switch the world outline and curve, the
## camera drift and the Imp's cursor look, vsync and chunky pixels, and show
## an info readout (FPS and frame time, the picture's size and pixel size,
## position, tile, idle schedule) that stays up while you
## play. A tool for testing, not part of the game: it lives in main.tscn's UI
## layer and builds itself in code.

## Test-range stations by map cell (see assets/maps/README.md).
const STATIONS := [
	["Spawn", Vector2i(27, 21)],
	["Stairs", Vector2i(23, 16)],
	["Ramp", Vector2i(31, 16)],
	["Cliff top", Vector2i(27, 10)],
	["Riverbank", Vector2i(18, 18)],
	["Lake shore", Vector2i(19, 34)],
	["Wall", Vector2i(32, 30)],
	["House door", Vector2i(21, 35)],
	["Villager", Vector2i(26, 26)],
]
const IDLES := [
	["Scratch", &"fidget_scratch"], ["Sneeze", &"fidget_sneeze"], ["Nails", &"fidget_hand"],
	["Dust off", &"fidget_dust"], ["Twist", &"fidget_sway"], ["Wave", &"wave"],
	["Wave big", &"wave_big"], ["Wave both", &"wave_both"],
]
## Clips from the shared animation set (assets/models/README.md) for villagers
## to show off on demand; the rest play by themselves as they move or tumble.
## A villager's tantrum has no smoke: the void head is the Imp's alone.
const VILLAGER_ANIMS := [
	["Scratch", &"fidget_scratch"], ["Sneeze", &"fidget_sneeze"], ["Nails", &"fidget_hand"],
	["Dust off", &"fidget_dust"], ["Twist", &"fidget_sway"], ["Shake off", &"shake_off"],
	["Wave", &"wave"], ["Wave big", &"wave_big"], ["Wave both", &"wave_both"],
	["Tantrum", &"tantrum"],
]
const SPEEDS := [0.25, 0.5, 1.0, 2.0]
## Idle rhythm with "quick idles" on, in seconds (first wait and gap).
const QUICK_IDLE := 3.0

var _panel: PanelContainer
var _info: Label
var _clock_label: Label
var _world_status: Label
@onready var _game := get_node("/root/GameState")
@onready var _clock: WorldClock = _game.clock
var _first_button: Button
var _speed_buttons: Array[Button] = []
var _mode_buttons: Array[Button] = []
var _normal_idle := Vector2(-1, -1)  # first_wait, gap as the scene set them


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_panel.visible = false
	_info.visible = false


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	set_open(not is_open())


func set_open(open: bool) -> void:
	_panel.visible = open
	get_tree().paused = open
	if open and _first_button:
		_first_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_menu") or (is_open() and event.is_action_pressed("ui_cancel")):
		toggle()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if is_open():
		var away: int = _game.seconds_away
		_clock_label.text = "%s  ·  Away %s%dh %dm %ds" % [_clock.display(),
				"~" if _game.estimated_away else "", away / 3600, away / 60 % 60, away % 60]
		if _game.session_error != "":
			_world_status.text = _game.session_error
	if _info.visible:
		_info.text = _info_text()


# --- what the buttons do ---

func _player() -> CharacterMotor:
	return get_tree().get_first_node_in_group("player") as CharacterMotor


func _fidgets() -> IdleFidgets:
	var p := _player()
	return p.get_node_or_null("IdleFidgets") as IdleFidgets if p else null


func _camera() -> IsoCamera:
	var p := _player()
	return p.get_viewport().get_camera_3d() as IsoCamera if p else null


func teleport(cell: Vector2i) -> void:
	var grid := get_tree().get_first_node_in_group("world_grid") as WorldGrid
	var p := _player()
	if grid and p:
		p.teleport(grid.cell_to_world(cell) + Vector3.UP * 0.05)


func play_idle(clip: StringName) -> void:
	var f := _fidgets()
	if f:
		set_open(false)
		f.play_now(clip)


func skip_idle() -> void:
	var f := _fidgets()
	if f:
		set_open(false)
		f.skip_ahead()


func set_quick_idles(on: bool) -> void:
	var f := _fidgets()
	if f == null:
		return
	if _normal_idle.x < 0.0:
		_normal_idle = Vector2(f.first_wait, f.gap)
	f.first_wait = QUICK_IDLE if on else _normal_idle.x
	f.gap = QUICK_IDLE if on else _normal_idle.y
	f._reset()


func set_speed(scale: float) -> void:
	Engine.time_scale = scale
	for b in _speed_buttons:
		b.set_pressed_no_signal(is_equal_approx(b.get_meta("speed"), scale))


func set_world_outline(on: bool) -> void:
	var cam := _camera()
	var quad := cam.get_node_or_null("ScreenOutline") as Node3D if cam else null
	if quad:
		quad.visible = on


func set_world_curve(on: bool) -> void:
	var cam := _camera()
	if cam:
		cam.world_curve_enabled = on


## Whether the Imp's eyes and head follow the mouse cursor (the right stick
## still steers his gaze). Off, he looks where he's going: for clean captures.
func set_cursor_look(on: bool) -> void:
	var ctrl := _player().get_node_or_null("Controller") if _player() else null
	if ctrl:
		ctrl.mouse_look = on


func set_camera_drift(on: bool) -> void:
	var cam := _camera()
	if cam:
		cam.idle_drift = on


func _brains() -> Array[Node]:
	return get_tree().get_nodes_in_group("villager_brain")


## Every villager into a mode; picking Motionless again sends them home.
func set_villager_mode(mode: VillagerBrain.Mode) -> void:
	for b in _brains():
		(b as VillagerBrain).set_mode(mode)
	_sync_mode_buttons()


func _sync_mode_buttons() -> void:
	var brains := _brains()
	var current: int = (brains[0] as VillagerBrain).mode if not brains.is_empty() else -1
	for b in _mode_buttons:
		b.set_pressed_no_signal(b.get_meta("mode") == current)


## The Imp goes limp, keeping his momentum plus `push` (m/s, plus a nudge
## the way he faces when there's an upward pop, so he topples over).
func ragdoll_player(push: Vector3) -> void:
	var p := _player()
	if p == null:
		return
	if push != Vector3.ZERO:
		push += Basis(Vector3.UP, p.facing_yaw) * Vector3.FORWARD * 1.5
	set_open(false)
	p.ragdoll.go_limp(push)


## Every villager plays `clip` once where it stands, then carries on.
func play_villagers(clip: StringName) -> void:
	set_open(false)
	for b in _brains():
		(b as VillagerBrain).perform(clip)


## Every villager in a grump for the usual while (as the Imp is after a
## tantrum): scowling, and stomping wherever it walks; a Testing villager sets
## off on a stroll straight away to show it.
func grumpy_villagers() -> void:
	set_open(false)
	for b in _brains():
		var motor := b.get_parent() as CharacterMotor
		if motor.ragdoll:
			motor.ragdoll.get_grumpy()
		(b as VillagerBrain).stroll_now()


## Villagers hold a scowl (on any head with a "scowl" key).
func set_villager_scowl(on: bool) -> void:
	for b in _brains():
		var v := (b.get_parent() as CharacterMotor).visual
		if v:
			v.set(&"scowl_hold", on)


## Villagers' eyes smile (on any head with a "cheery" key).
func set_villager_cheery(on: bool) -> void:
	for b in _brains():
		var v := (b.get_parent() as CharacterMotor).visual
		if v:
			v.set(&"cheery_hold", on)


## The Imp's eyes smile.
func set_imp_cheery(on: bool) -> void:
	var p := _player()
	if p and p.visual:
		p.visual.set(&"cheery_hold", on)


## Villagers' brows furrow (on any head with an "annoyed" key).
func set_villager_annoyed(on: bool) -> void:
	for b in _brains():
		var v := (b.get_parent() as CharacterMotor).visual
		if v:
			v.set(&"annoyed_hold", on)


## The Imp's brow furrows.
func set_imp_annoyed(on: bool) -> void:
	var p := _player()
	if p and p.visual:
		p.visual.set(&"annoyed_hold", on)


func ragdoll_villagers() -> void:
	set_open(false)
	for b in _brains():
		(b.get_parent() as CharacterMotor).ragdoll.go_limp()


func everyone_up() -> void:
	for m in get_tree().get_nodes_in_group("player") + _brains().map(func(b): return b.get_parent()):
		var motor := m as CharacterMotor
		if motor and motor.ragdoll.limp:
			motor.ragdoll.get_up()


func _placer() -> EntityPlacer:
	return get_tree().get_first_node_in_group("entity_placer") as EntityPlacer


## Place a `kind` of world object: the Imp picks it up with his powers, or a
## structure is placed from the map overlook (click to set it down, right
## click or Esc to let it go).
func place(kind: String) -> void:
	var p := _placer()
	if p == null:
		return
	set_open(false)
	p.begin(kind)


func clear_placed() -> void:
	var p := _placer()
	if p:
		p.clear_placed()


## The Imp's tantrum straight away (normally his third tumble in a while).
func tantrum_now() -> void:
	var p := _player()
	if p == null:
		return
	set_open(false)
	p.ragdoll.throw_tantrum()


## The pixel display (the main scene's root), or null outside it.
func _display() -> Control:
	var node := get_parent()
	while node and not ("target_rows" in node):
		node = node.get_parent()
	return node as Control


## Vsync on (the default: the frame rate follows the monitor, 120 on a 120 Hz
## screen) or off (as fast as it can draw, to see the headroom).
func set_vsync(on: bool) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)


## Chunky pixels: the earlier 360-row picture (4x at 1440p) instead of the
## usual 480, to compare on a real screen; off goes back to the crisper look.
func set_chunky_pixels(on: bool) -> void:
	var display := _display()
	if display:
		display.target_rows = 360 if on else 480


func set_info(on: bool) -> void:
	_info.visible = on


func _info_text() -> String:
	var fps := Engine.get_frames_per_second()
	var lines := ["%d fps (%.1f ms)  ·  speed %sx" % [fps, 1000.0 / maxf(1.0, fps), str(Engine.time_scale)]]
	var display := _display()
	if display:
		var picture: Vector2i = display.world.size - Vector2i(2, 2)  # less its spare edge pixels
		var vsync := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
		var screen: Vector2 = display.size.round()
		lines.append("picture %d x %d at %dx on %d x %d  ·  vsync %s" % [picture.x, picture.y, display.pixel_scale,
				int(screen.x), int(screen.y), "on" if vsync else "off"])
	lines.append(_clock.display())
	var p := _player()
	if p:
		var pos := p.global_position
		lines.append("pos %.1f, %.1f, %.1f" % [pos.x, pos.y, pos.z])
		var grid := get_tree().get_first_node_in_group("world_grid") as WorldGrid
		if grid:
			var cell := grid.world_to_cell(pos)
			lines.append("tile %d, %d  %s" % [cell.x, cell.y, WorldGrid.Kind.keys()[grid.get_kind(cell)].to_lower()])
	if p and p.ragdoll:
		var r := p.ragdoll
		var state := "limp" if r.limp else "getting up" if r.rising else "standing"
		lines.append("imp %s  ·  tumbles %d of %d for a tantrum%s" % [state, r.tumbles_counted(), r.tantrum_after,
				"  ·  grumpy %.0f s" % r.grumpy_left if r.grumpy_left > 0.0 else ""])
	var placer := _placer()
	if placer:
		lines.append(placer.describe())
	var f := _fidgets()
	if f:
		lines.append("idle %.0f s: %s" % [f.idle_time, f.describe()])
	for b in _brains():
		var brain := b as VillagerBrain
		var text := "%s: %s" % [brain.get_parent().name, VillagerBrain.Mode.keys()[brain.mode].to_lower()]
		if brain.return_in >= 0.0:
			text += ", back to its spot in %.0f s" % brain.return_in
		if (brain.get_parent() as CharacterMotor).ragdoll.limp:
			text += ", limp"
		lines.append(text)
	return "\n".join(lines)


# --- version ---

## "Version 0.1.0 · build 7eebabb": the game version from project.godot
## (application/config/version, bumped with every pushed change), plus the
## git commit when run from the repository (exported builds have no .git).
static func version_text() -> String:
	var text := "Version %s" % ProjectSettings.get_setting("application/config/version", "?")
	var commit := _git_commit()
	if commit != "":
		text += "  ·  build %s" % commit.left(7)
	return text


static func _git_commit() -> String:
	var head := FileAccess.get_file_as_string("res://.git/HEAD").strip_edges()
	if not head.begins_with("ref: "):
		return head  # detached: the commit itself (or empty)
	var ref := head.substr(5)
	var commit := FileAccess.get_file_as_string("res://.git/" + ref).strip_edges()
	if commit != "":
		return commit
	for line in FileAccess.get_file_as_string("res://.git/packed-refs").split("\n"):
		if line.ends_with(" " + ref):
			return line.left(40)
	return ""


# --- building the panel ---

func _build() -> void:
	_info = Label.new()
	_info.name = "Info"
	_info.position = Vector2(24, 64)
	_info.add_theme_font_size_override("font_size", 20)
	_info.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_info.add_theme_constant_override("outline_size", 6)
	add_child(_info)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -470
	_panel.offset_right = -16
	_panel.offset_top = 16
	_panel.offset_bottom = -16
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.04, 0.07, 0.88)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", bg)
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "Debug  (F1 / Back to close)"
	title.add_theme_font_size_override("font_size", 24)
	box.add_child(title)
	var version := Label.new()
	version.name = "Version"
	version.text = version_text()
	version.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	box.add_child(version)

	var grid := _section(box, "Teleport", 3)
	for s in STATIONS:
		_button(grid, s[0], teleport.bind(s[1]))

	grid = _section(box, "World clock • local time + debug offset", 4)
	_clock_label = Label.new()
	box.add_child(_clock_label)
	for hour in [6, 12, 18, 0]:
		_button(grid, "%02d:00" % hour, _clock.set_time.bind(hour, 0))
	for minutes in [-60, -1, 1, 60]:
		_button(grid, "%+d min" % minutes, _clock.advance_minutes.bind(minutes))
	grid = _section(box, "World • edit the tile ahead", 3)
	_button(grid, "Local time", _clock.reset)
	_button(grid, "Save now", _save_world)
	_button(grid, "Load save", _load_world)
	for action in ["Block", "Bench", "Rotate", "Remove", "Path", "Grass"]:
		_button(grid, action, _edit_tile.bind(action))
	_world_status = Label.new()
	_world_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_world_status)

	grid = _section(box, "Idle animations (closes the menu)", 3)
	for c in IDLES:
		_button(grid, c[0], play_idle.bind(c[1]))
	_button(grid, "Skip to next", skip_idle)
	_toggle(grid, "Quick idles", false, set_quick_idles)
	_toggle(grid, "Cheery eyes", false, set_imp_cheery)
	_toggle(grid, "Annoyed eyes", false, set_imp_annoyed)

	grid = _section(box, "Villagers (Motionless again: back to its spot)", 3)
	var chosen_mode := StyleBoxFlat.new()
	chosen_mode.bg_color = Color(0.42, 0.22, 0.6)
	chosen_mode.set_corner_radius_all(4)
	for m in [["Testing", VillagerBrain.Mode.TESTING], ["Static", VillagerBrain.Mode.STATIC], ["Motionless", VillagerBrain.Mode.MOTIONLESS]]:
		var b := Button.new()
		b.text = m[0]
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed", chosen_mode)
		b.set_meta("mode", m[1])
		b.pressed.connect(set_villager_mode.bind(m[1]))
		grid.add_child(b)
		_mode_buttons.append(b)
	_sync_mode_buttons()

	grid = _section(box, "Villager animations (closes the menu)", 3)
	for c in VILLAGER_ANIMS:
		_button(grid, c[0], play_villagers.bind(c[1]))
	_button(grid, "Grumpy: stomp 10 s", grumpy_villagers)
	_toggle(grid, "Scowl", false, set_villager_scowl)
	_toggle(grid, "Cheery eyes", false, set_villager_cheery)
	_toggle(grid, "Annoyed eyes", false, set_villager_annoyed)

	grid = _section(box, "Ragdoll (closes the menu; steer to get the Imp up)", 2)
	_button(grid, "Imp goes limp", ragdoll_player.bind(Vector3.ZERO))
	_button(grid, "Shove the Imp over", ragdoll_player.bind(Vector3(0, 1.2, 0)))
	_button(grid, "Villagers go limp", ragdoll_villagers)
	_button(grid, "Everyone up", everyone_up)
	_button(grid, "Imp throws a tantrum", tantrum_now)

	grid = _section(box, "Placement (closes the menu; click to place, right click / Esc to drop)", 2)
	_button(grid, "Test cube", place.bind("test_cube"))
	_button(grid, "Clear placed things", clear_placed)

	grid = _section(box, "Structures (from the map overlook: move pans, R/F or middle-drag tilts; click to place, right click / Esc to drop)", 2)
	_button(grid, "Test pond", place.bind("test_pond"))

	grid = _section(box, "Game speed", 4)
	var speeds := ButtonGroup.new()
	var chosen := StyleBoxFlat.new()
	chosen.bg_color = Color(0.42, 0.22, 0.6)
	chosen.set_corner_radius_all(4)
	for sp in SPEEDS:
		var b := Button.new()
		b.text = "%sx" % str(sp)
		b.toggle_mode = true
		b.button_pressed = is_equal_approx(sp, 1.0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_stylebox_override("pressed", chosen)
		b.toggled.connect(func(on): if on: set_speed(sp))
		grid.add_child(b)
		b.button_group = speeds
		b.set_meta("speed", sp)
		_speed_buttons.append(b)

	grid = _section(box, "Display", 2)
	_toggle(grid, "World outline", true, set_world_outline)
	_toggle(grid, "World curve", true, set_world_curve)
	_toggle(grid, "Camera drift", true, set_camera_drift)
	_toggle(grid, "Cursor look", true, set_cursor_look)
	_toggle(grid, "Info readout", false, set_info)
	_toggle(grid, "Vsync", true, set_vsync)
	_toggle(grid, "Chunky pixels", false, set_chunky_pixels)


func _section(box: VBoxContainer, heading: String, columns: int) -> GridContainer:
	var label := Label.new()
	label.text = heading
	label.add_theme_color_override("font_color", Color(0.75, 0.6, 0.95))
	box.add_child(label)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	return grid


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	parent.add_child(b)
	if _first_button == null:
		_first_button = b
	return b


## An on/off switch (or, given a group, one of a set of choices).
func _toggle(parent: Control, text: String, on: bool, action: Callable) -> Button:
	var b := CheckButton.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.toggled.connect(action)
	parent.add_child(b)
	return b


func _save_world() -> void:
	_world_status.text = "World saved" if _game.checkpoint() == OK else "Save unavailable"


func _load_world() -> void:
	var errors: Array = _game.reload_session()
	_world_status.text = "World restored" if errors.is_empty() else str(errors)


func _edit_tile(action: String) -> void:
	var grid := get_tree().get_first_node_in_group("world_grid") as WorldGrid
	var p := _player()
	if not grid or not p:
		return
	var facing := posmod(roundi(p.facing_yaw / (PI * 0.5)), 4)
	var step: Vector2i = WorldGrid.DIR_OFFSETS[posmod(-facing, 4)]
	var cell := grid.world_to_cell(p.global_position) + step
	var objects := grid.objects
	var id := objects.id_at(cell)
	var ok := false
	match action:
		"Remove":
			ok = objects.remove(id)
		"Grass", "Path":
			if objects.can_place(grid, "block", cell):
				grid.set_kind(cell, WorldGrid.Kind.GRASS if action == "Grass" else WorldGrid.Kind.PATH)
				grid.rebuild()
				ok = true
		_:
			var rec := objects.at(cell)
			if action == "Rotate" and rec.is_empty():
				_world_status.text = "No object at %s" % cell
				return
			var rotating := action == "Rotate"
			var kind: String = rec.kind if rotating else action.to_lower()
			var turns: int = rec.turns + 1 if rotating else facing
			var origin := Vector2i(rec.x, rec.z) if rotating else cell
			var area := objects.footprint(kind, origin, turns)
			for actor in [p] + _brains().map(func(b): return b.get_parent()):
				if area.has_point(grid.world_to_cell(actor.global_position)):
					_world_status.text = "A character is in the way"
					return
			ok = objects.move(grid, id, origin, turns) if rotating else objects.place(grid, kind, origin, turns) != ""
	_world_status.text = ("%s at %s" % [action, cell]) if ok else "Blocked or empty at %s" % cell
