class_name DebugMenu
extends Control
## Developer menu (F1, or Back/Select on a controller). Opening it pauses the
## game; close it (F1, Back, Esc or B) to watch what you picked. Teleport to
## the test range's stations, drive the villager or take either character out
## of the world, play any idle animation, shorten the idle
## rhythm, place a test entity, change the game speed, switch the world outline and curve, the
## camera drift and the Imp's cursor look, vsync and chunky pixels, and show
## an info readout (FPS and frame time, the picture's size and pixel size,
## position, tile, idle schedule) that stays up while you
## play. Five tabs (Move, World, Imp, Villagers, Display) in a fixed-width
## column whose text wraps rather than widening it. A tool for testing, not
## part of the game: it lives in main.tscn's UI layer and builds itself in code.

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
	["Hello?", &"wave_hello"], ["Wave big", &"wave_big"], ["Fed up", &"wave_fed_up"],
	["Wave both", &"wave_both"], ["Flop", &"flop"],
]
## Clips from the shared animation set (assets/models/README.md) for villagers
## to show off on demand; the rest play by themselves as they move or tumble.
## A villager's tantrum has no smoke: the void head is the Imp's alone.
const VILLAGER_ANIMS := [
	["Scratch", &"fidget_scratch"], ["Sneeze", &"fidget_sneeze"], ["Nails", &"fidget_hand"],
	["Dust off", &"fidget_dust"], ["Twist", &"fidget_sway"], ["Shake off", &"shake_off"],
	["Wave", &"wave"], ["Hello?", &"wave_hello"], ["Wave big", &"wave_big"],
	["Fed up", &"wave_fed_up"], ["Wave both", &"wave_both"],
	["Flop", &"flop"], ["Tantrum", &"tantrum"], ["Pocket", &"pocket"],
]
const SPEEDS := [0.25, 0.5, 1.0, 2.0]
## Idle rhythm with "quick idles" on, in seconds (first wait and gap).
const QUICK_IDLE := 3.0

## The panel's width in UI space (1920x1080, scaled to the screen).
const PANEL_WIDTH := 500

var _panel: PanelContainer
var _tabs: TabContainer
var _tab_first: Array = []  # each tab's first control, focused on switching to it
var _info: Label
var _clock_label: Label
var _day_lapse := false
var _lapse_minutes := 0.0
var _world_status: Label
@onready var _game := get_node("/root/GameState")
@onready var _clock: WorldClock = _game.clock
var _choice_style: StyleBoxFlat
var _speed_buttons: Array[Button] = []
var _mode_buttons: Array[Button] = []
var _cast_buttons: Array[Button] = []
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
	if open:
		var map := get_node_or_null(^"../MapView")
		if map:
			map.dismiss()
		for picker: WheelPicker in get_tree().get_nodes_in_group(&"wheel_picker"):
			if picker.is_open():
				picker.close()
		_focus_tab()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_menu") or (is_open() and event.is_action_pressed("ui_cancel")):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open() and (event.is_action_pressed("ui_tab_prev") or event.is_action_pressed("ui_tab_next")):
		# The bumpers (or Page Up / Down) flip through the tabs, round and round.
		var step := -1 if event.is_action_pressed("ui_tab_prev") else 1
		_tabs.current_tab = posmod(_tabs.current_tab + step, _tabs.get_tab_count())
		_focus_tab(true)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _day_lapse:
		_lapse_minutes += delta * 24.0
		var whole := floori(_lapse_minutes)
		if whole > 0:
			_lapse_minutes -= whole
			_clock.advance_minutes(whole)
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


func _grid() -> WorldGrid:
	return get_tree().get_first_node_in_group("world_grid") as WorldGrid


func _controller() -> Node:
	var p := _player()
	return p.get_node_or_null("Controller") if p else null


func _fidgets() -> IdleFidgets:
	var p := _player()
	return p.get_node_or_null("IdleFidgets") as IdleFidgets if p else null


func _camera() -> IsoCamera:
	var p := _player()
	return p.get_viewport().get_camera_3d() as IsoCamera if p else null


## The level's lighting rig, or null.
func _rig() -> LightingRig:
	return get_tree().get_first_node_in_group(LightingRig.GROUP) as LightingRig


## Run the world clock at a day a minute (24 clock minutes a second), to
## watch the light go round.
func set_day_lapse(on: bool) -> void:
	_day_lapse = on
	_lapse_minutes = 0.0


func teleport(cell: Vector2i) -> void:
	var grid := _grid()
	var p := _player()
	if grid and p:
		_leave_interior(p)
		p.teleport(grid.cell_to_world(cell) + Vector3.UP * 0.05)


## Through the first house door in the level (see InteriorTransit).
func go_inside() -> void:
	var p := _player()
	var door := get_tree().get_first_node_in_group(HouseDoor.GROUP) as HouseDoor
	if p and door:
		set_open(false)
		InteriorTransit.find_or_make(door).enter(door, p)


func _leave_interior(p: CharacterMotor) -> void:
	var transit := get_tree().get_first_node_in_group(InteriorTransit.GROUP) as InteriorTransit
	if transit:
		transit.abandon(p)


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


## As if he'd stood (or lain) idle for so long that he minds being moved.
func pass_an_hour() -> void:
	var f := _fidgets()
	if f:
		set_open(false)
		f.idle_time = f.long_idle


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
	var ctrl := _controller()
	if ctrl:
		ctrl.mouse_look = on


func set_camera_drift(on: bool) -> void:
	var cam := _camera()
	if cam:
		cam.idle_drift = on


func _brains() -> Array[Node]:
	return get_tree().get_nodes_in_group("villager_brain")


## Every villager into a mode; picking Motionless again sends them home.
## Hand the player's controls (and the camera) to the first villager, or
## back to the Imp. A driven villager's brain sleeps until it's let go.
func set_control_villager(on: bool) -> void:
	var controller := _controller()
	var brains := _brains()
	if controller == null or brains.is_empty():
		return
	var brain := brains[0] as VillagerBrain
	var villager := brain.get_parent() as CharacterMotor
	if on and not villager.present:
		set_villager_present(true)
	if not on and not _player().present:
		set_imp_present(true)
	brain.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	controller.drive(villager if on else null)


## Whether the player's controls drive a villager right now.
func controlling_villager() -> bool:
	var controller := _controller()
	return controller != null and controller.motor != controller.imp


## Take the Imp out of the world (or put him back). Without him the controls
## go to the villager.
func set_imp_present(on: bool) -> void:
	var imp := _player()
	if imp == null:
		return
	if not on and not controlling_villager():
		set_control_villager(true)
	imp.present = on
	# The controls live on the Imp: keep them running while he's away.
	var controller := imp.get_node_or_null("Controller")
	if controller:
		controller.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_PAUSABLE
	_sync_cast()


## Take the first villager out of the world (or put it back). Without it the
## controls go back to the Imp.
func set_villager_present(on: bool) -> void:
	var brains := _brains()
	if brains.is_empty():
		return
	var villager := (brains[0] as VillagerBrain).get_parent() as CharacterMotor
	if not on and controlling_villager():
		set_control_villager(false)
	villager.present = on
	brains[0].process_mode = Node.PROCESS_MODE_INHERIT if on and not controlling_villager() else Node.PROCESS_MODE_DISABLED
	_sync_cast()


func _sync_cast() -> void:
	for b: Button in _cast_buttons:
		match b.get_meta("cast"):
			"villager": b.set_pressed_no_signal(controlling_villager())
			"imp_here": b.set_pressed_no_signal(_player().present)
			"villager_here":
				var brains := _brains()
				b.set_pressed_no_signal(not brains.is_empty() and brains[0].get_parent().present)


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


## Every villager is subjugated by the Imp, the whole way (be_subjugated:
## bound, lifted, crucified, its head spun round, set down subjugated).
func subjugate_villagers() -> void:
	set_open(false)
	if controlling_villager():
		set_control_villager(false)  # the Imp does the subjugating
		_sync_cast()
	for b in _brains():
		(b as VillagerBrain).subjugate(_player())


## Every subjugated villager is cleansed back to itself (shot back, down,
## blinking its own eyes back, up again).
func cleanse_villagers() -> void:
	set_open(false)
	for b in _brains():
		(b as VillagerBrain).cleanse()


func _set_villager_visual(prop: StringName, on: bool) -> void:
	for b in _brains():
		var v := (b.get_parent() as CharacterMotor).visual
		if v:
			v.set(prop, on)


func _set_imp_visual(prop: StringName, on: bool) -> void:
	var p := _player()
	if p and p.visual:
		p.visual.set(prop, on)


## Villagers bow over and trudge (subjugated_walk, subjugated_idle) until
## switched off; a Testing villager strolls off to show it.
func set_villager_subjugated(on: bool) -> void:
	_set_villager_visual(&"subjugated", on)
	if on:
		for b in _brains():
			(b as VillagerBrain).stroll_now()


## Villagers are annoyed till switched off: brow furrowed, swatting pokes
## out of the poker's hand (see VillagerBrain).
func set_villager_annoyed_mood(on: bool) -> void:
	for b in _brains():
		(b as VillagerBrain).set_annoyed(INF if on else 0.0)


## Villagers hold a scowl (on any head with a "scowl" key).
func set_villager_scowl(on: bool) -> void:
	_set_villager_visual(&"scowl_hold", on)


## Villagers' eyes smile (on any head with a "cheery" key).
func set_villager_cheery(on: bool) -> void:
	_set_villager_visual(&"cheery_hold", on)


## The Imp's eyes smile.
func set_imp_cheery(on: bool) -> void:
	_set_imp_visual(&"cheery_hold", on)


## Villagers' brows furrow (on any head with an "annoyed" key).
func set_villager_annoyed(on: bool) -> void:
	_set_villager_visual(&"annoyed_hold", on)


## The Imp's brow furrows.
func set_imp_annoyed(on: bool) -> void:
	_set_imp_visual(&"annoyed_hold", on)


## Villagers' eyes pop wide (on any head with a "wide" key).
func set_villager_wide(on: bool) -> void:
	_set_villager_visual(&"wide_hold", on)


## The Imp's eyes pop wide.
func set_imp_wide(on: bool) -> void:
	_set_imp_visual(&"wide_hold", on)


## Villagers' lids droop (on any head with a "sad" key).
func set_villager_sad(on: bool) -> void:
	_set_villager_visual(&"sad_hold", on)


## The Imp's lids droop.
func set_imp_sad(on: bool) -> void:
	_set_imp_visual(&"sad_hold", on)


## A fresh stick on the ground just ahead of whoever the controls drive.
func spawn_stick() -> Stick:
	var controller := _controller()
	var who: CharacterMotor = controller.motor if controller else _player()
	if who == null:
		return null
	var stick := (load(ItemRegistry.get_def(&"stick").scene) as PackedScene).instantiate() as Stick
	who.get_parent().add_child(stick)
	stick.global_position = who.global_position + who.hands.facing() * 0.6 + Vector3.UP * 0.3
	stick.rotation.y = who.facing_yaw + PI * 0.5  # lying across his path
	return stick


## Every villager takes what's in reach in hand, or drops what it holds.
func villagers_pick_up_or_drop() -> void:
	for b in _brains():
		(b.get_parent() as CharacterMotor).hands.pick_up_or_drop()


## Every villager pockets what's in reach (its pick-up button).
func villagers_pocket() -> void:
	for b in _brains():
		var pocket := b.get_parent().get_node_or_null(^"Stash") as Pocket
		if pocket:
			pocket.pick_up()


## Every villager uses what it holds (a stick pokes).
func villagers_use_item() -> void:
	for b in _brains():
		(b.get_parent() as CharacterMotor).hands.use()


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
		var grid := _grid()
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

	# A fixed-width column on the right (UI space is 1920x1080, scaled to the
	# screen), growing leftward; text inside wraps rather than widening it.
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = -PANEL_WIDTH - 16
	_panel.offset_right = -16
	_panel.offset_top = 16
	_panel.offset_bottom = -16
	_panel.clip_contents = true
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.04, 0.07, 0.9)
	bg.set_corner_radius_all(8)
	bg.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", bg)
	add_child(_panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	_panel.add_child(outer)

	var title := Label.new()
	title.text = "Debug"
	title.add_theme_font_size_override("font_size", 24)
	outer.add_child(title)
	var version := Label.new()
	version.name = "Version"
	version.text = version_text()
	version.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	outer.add_child(version)
	outer.add_child(_hint("F1 / Back / B / Esc closes. Bumpers (or Page Up / Down) switch tabs; A (or Enter) presses."))

	_tabs = TabContainer.new()
	_tabs.name = "Tabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_focus_mode = Control.FOCUS_ALL
	_tabs.tab_changed.connect(func(_t: int) -> void: _focus_tab())
	outer.add_child(_tabs)

	var box := _tab("Move")
	var grid := _section(box, "Teleport", 3)
	for st in STATIONS:
		_button(grid, st[0], teleport.bind(st[1]))
	_button(grid, "Inside the house", go_inside)
	grid = _section(box, "Cast", 1, "Drive the villager with the player's controls, or take either one out of the world.")
	for c in [["Control the villager", "villager", false, set_control_villager], ["Imp in the world", "imp_here", true, set_imp_present], ["Villager in the world", "villager_here", true, set_villager_present]]:
		var t := _toggle(grid, c[0], c[2], func(on: bool) -> void:
			c[3].call(on)
			_sync_cast())
		t.set_meta("cast", c[1])
		_cast_buttons.append(t)
	grid = _section(box, "Items", 3, "The action button takes it in hand, then uses it (a stick pokes). The pick-up button stashes it, or drops what's in hand.")
	_button(grid, "A stick here", spawn_stick)
	_button(grid, "Villager: hold/drop", villagers_pick_up_or_drop)
	_button(grid, "Villager: pocket it", villagers_pocket)
	_button(grid, "Villager: use it", villagers_use_item)
	grid = _section(box, "Game speed", 4)
	var speeds := ButtonGroup.new()
	for sp in SPEEDS:
		var b := _choice(grid, "%sx" % str(sp), is_equal_approx(sp, 1.0))
		b.toggled.connect(func(on): if on: set_speed(sp))
		b.button_group = speeds
		b.set_meta("speed", sp)
		_speed_buttons.append(b)

	box = _tab("World")
	grid = _section(box, "World clock", 4, "Local time plus a debug offset.")
	_clock_label = Label.new()
	_clock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_clock_label)
	box.move_child(_clock_label, grid.get_index())
	for hour in [6, 12, 18, 0]:
		_button(grid, "%02d:00" % hour, _clock.set_time.bind(hour, 0))
	for minutes in [-60, -1, 1, 60]:
		_button(grid, "%+d min" % minutes, _clock.advance_minutes.bind(minutes))
	_button(_section(box, "", 1), "Back to local time", _clock.reset)
	grid = _section(box, "Time of day", 2, "The lighting follows the clock: jump to a look (data/lighting/day_cycle.tres).")
	var rig := _rig()
	if rig and rig.day_cycle:
		for key: Array in rig.day_cycle.timeline():
			var minute: int = key[0]
			var look: LightingPreset = key[1]
			_button(grid, "%s %s" % [DayCycle.text_of(minute), look.title], _clock.set_time.bind(minute / 60, minute % 60))
	_toggle(_section(box, "", 1), "Day in a minute", false, set_day_lapse)
	grid = _section(box, "Save", 2)
	_button(grid, "Save now", _save_world)
	_button(grid, "Load save", _load_world)
	grid = _section(box, "Edit the tile ahead", 3)
	for action in ["Block", "Bench", "Rotate", "Remove", "Path", "Grass"]:
		_button(grid, action, _edit_tile.bind(action))
	_world_status = Label.new()
	_world_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_world_status)
	grid = _section(box, "Placement", 2, "Closes the menu. Click, Space or A to place. Right click, Esc or B to cancel.")
	_button(grid, "Test cube", place.bind(ItemRegistry.get_def(&"cube").world_kind))
	_button(grid, "Clear placed", clear_placed)
	grid = _section(box, "Structures", 2, "From the map overlook: move pans, R/F or middle-drag tilts. Click, Space or A to place. Right click, Esc or B to cancel.")
	_button(grid, "Test pond", place.bind("test_pond"))

	box = _tab("Imp")
	grid = _section(box, "Idle animations", 3, "Closes the menu.")
	for c in IDLES:
		_button(grid, c[0], play_idle.bind(c[1]))
	_button(grid, "Skip to next", skip_idle)
	_button(grid, "An hour later", pass_an_hour)
	grid = _section(box, "Idles and face", 2)
	_toggle(grid, "Quick idles", false, set_quick_idles)
	_toggle(grid, "Cheery eyes", false, set_imp_cheery)
	_toggle(grid, "Annoyed eyes", false, set_imp_annoyed)
	_toggle(grid, "Wide eyes", false, set_imp_wide)
	_toggle(grid, "Sad eyes", false, set_imp_sad)
	grid = _section(box, "Ragdoll", 2, "Closes the menu. Steer to get him up.")
	_button(grid, "Go limp", ragdoll_player.bind(Vector3.ZERO))
	_button(grid, "Shove over", ragdoll_player.bind(Vector3(0, 1.2, 0)))
	_button(grid, "Tantrum", tantrum_now)
	_button(grid, "Everyone up", everyone_up)

	box = _tab("Villagers")
	grid = _section(box, "Mode", 3, "Motionless again sends them back to their spot.")
	for m in [["Testing", VillagerBrain.Mode.TESTING], ["Static", VillagerBrain.Mode.STATIC], ["Motionless", VillagerBrain.Mode.MOTIONLESS]]:
		var b := _choice(grid, m[0], false)
		b.set_meta("mode", m[1])
		b.pressed.connect(set_villager_mode.bind(m[1]))
		_mode_buttons.append(b)
	_sync_mode_buttons()
	grid = _section(box, "Animations", 3, "Closes the menu.")
	for c in VILLAGER_ANIMS:
		_button(grid, c[0], play_villagers.bind(c[1]))
	grid = _section(box, "Moods", 1, "Subjugate plays the whole thing (closes the menu) and leaves them subjugated; Cleanse brings subjugated ones back. Subjugated and Annoyed stay on until switched off; a Testing villager sets off on a stroll to show subjugation.")
	_button(grid, "Grumpy: stomp about for 10 s", grumpy_villagers)
	_button(grid, "Subjugate: the whole sequence", subjugate_villagers)
	_button(grid, "Cleanse: shot back to itself", cleanse_villagers)
	_toggle(grid, "Subjugated: bowed, trudging", false, set_villager_subjugated)
	_toggle(grid, "Annoyed: swats pokes away", false, set_villager_annoyed_mood)
	grid = _section(box, "Face", 2)
	_toggle(grid, "Scowl", false, set_villager_scowl)
	_toggle(grid, "Cheery eyes", false, set_villager_cheery)
	_toggle(grid, "Annoyed eyes", false, set_villager_annoyed)
	_toggle(grid, "Wide eyes", false, set_villager_wide)
	_toggle(grid, "Sad eyes", false, set_villager_sad)
	grid = _section(box, "Ragdoll", 2, "Closes the menu.")
	_button(grid, "Go limp", ragdoll_villagers)
	_button(grid, "Everyone up", everyone_up)

	box = _tab("Display")
	grid = _section(box, "Picture", 1)
	_toggle(grid, "World outline", true, set_world_outline)
	_toggle(grid, "World curve", true, set_world_curve)
	_toggle(grid, "Chunky pixels", false, set_chunky_pixels)
	_toggle(grid, "Vsync", true, set_vsync)
	grid = _section(box, "Camera and look", 1)
	_toggle(grid, "Camera drift", true, set_camera_drift)
	_toggle(grid, "Cursor look", true, set_cursor_look)
	grid = _section(box, "Readout", 1)
	_toggle(grid, "Info readout", false, set_info)


## A tab: a scrolling column of sections.
func _tab(title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_tabs.add_child(scroll)
	# A little room all round, so a focused button's outline (drawn just
	# outside it) isn't cut off by the scroll's edge.
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		room.add_theme_constant_override("margin_" + side, _focus_room())
	scroll.add_child(room)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	room.add_child(box)
	_tab_first.append(null)
	return box


func tab_count() -> int:
	return _tabs.get_tab_count()


func show_tab(index: int) -> void:
	_tabs.current_tab = index


func _focus_tab(even_from_tabs := false) -> void:
	var first: Button = _tab_first[_tabs.current_tab] if _tabs.current_tab < _tab_first.size() else null
	if is_open() and first and (even_from_tabs or not _tabs.get_tab_bar().has_focus()):
		first.grab_focus()


## How far a focused button's outline reaches outside it (the theme's focus
## box's widest expand margin and border), plus a pixel to spare.
static func _focus_room() -> int:
	var theme := ThemeDB.get_project_theme() if ThemeDB.get_project_theme() else ThemeDB.get_default_theme()
	var box := theme.get_stylebox(&"focus", &"Button") if theme.has_stylebox(&"focus", &"Button") else ThemeDB.get_default_theme().get_stylebox(&"focus", &"Button")
	var reach := 0.0
	if box is StyleBoxFlat:
		var flat := box as StyleBoxFlat
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			reach = maxf(reach, flat.get_expand_margin(side))
	return ceili(reach) + 2


## A small grey line of help that wraps to the panel.
func _hint(text: String) -> Label:
	var hint := Label.new()
	hint.text = text
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 1  # wrap to the panel, never widen it
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(0.62, 0.6, 0.68))
	return hint


func _section(box: VBoxContainer, heading: String, columns: int, hint := "") -> GridContainer:
	if heading != "":
		var label := Label.new()
		label.text = heading
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = 1
		label.add_theme_color_override("font_color", Color(0.75, 0.6, 0.95))
		if box.get_child_count() > 0:
			var gap := Control.new()
			gap.custom_minimum_size.y = 6
			box.add_child(gap)
		box.add_child(label)
	if hint != "":
		box.add_child(_hint(hint))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	return grid


func _init_button(parent: Control, b: Button, text: String) -> Button:
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	parent.add_child(b)
	if not _tab_first.is_empty() and _tab_first[-1] == null:
		_tab_first[-1] = b
	return b


## One of a set of choices, highlighted while chosen.
func _choice(parent: Control, text: String, on: bool) -> Button:
	var b := _init_button(parent, Button.new(), text)
	b.toggle_mode = true
	b.button_pressed = on
	if _choice_style == null:
		_choice_style = StyleBoxFlat.new()
		_choice_style.bg_color = Color(0.42, 0.22, 0.6)
		_choice_style.set_corner_radius_all(4)
	b.add_theme_stylebox_override("pressed", _choice_style)
	return b


func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := _init_button(parent, Button.new(), text)
	b.pressed.connect(action)
	return b


## An on/off switch (or, given a group, one of a set of choices).
func _toggle(parent: Control, text: String, on: bool, action: Callable) -> Button:
	var b := _init_button(parent, CheckButton.new(), text)
	b.toggle_mode = true
	b.button_pressed = on
	b.toggled.connect(action)
	return b


func _save_world() -> void:
	_world_status.text = "World saved" if _game.checkpoint() == OK else "Save unavailable"


func _load_world() -> void:
	var errors: Array = _game.reload_session()
	_world_status.text = "World restored" if errors.is_empty() else str(errors)


func _edit_tile(action: String) -> void:
	var grid := _grid()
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
