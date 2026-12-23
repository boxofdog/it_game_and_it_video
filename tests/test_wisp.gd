extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_wisp.gd.
## The wisp ability with real input, on the keyboard (WASD and Shift, G, the
## scroll wheel, Space) and the pad (left stick and X, left trigger, a flick
## of the right stick with X let go for it): from a stand, a walk and a run he
## turns into a wisp and is flung in an arc across the river and up the cliff,
## never through the ground, splashing into a pool on dry open ground, his own
## body budding out of it (at a run, leaping forward), still going as fast as
## he was, in charge of himself at once. The wheel doesn't stop him walking.
## With nowhere to land he stays put; knocked over he's himself.

var failures := 0
var player: CharacterMotor
var stash: VoidStash
var grid: WorldGrid
var picker: AbilityPicker
var picked := &""


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	player = main.find_child("Player", true, false)
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	stash = player.get_node("Stash")
	grid = main.find_child("WorldGrid", true, false)
	picker = main.find_child("AbilityPicker", true, false)
	picker.chosen.connect(func(id: StringName) -> void: picked = id)
	for gait: String in ["standing", "walking", "running"]:
		for pad: bool in [false, true]:
			await _cross(gait, "the river", Vector2(19.5, 18.0), Vector2.LEFT, pad)
			await _cross(gait, "up the cliff", Vector2(27.0, 16.5), Vector2.UP, pad)
	await _cross("running", "the river", Vector2(18.4, 18.0), Vector2.LEFT, false)  # from the very bank
	await _cross("standing", "down the cliff", Vector2(27.0, 11.5), Vector2.DOWN, false)
	await _nowhere()
	await _knocked()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)


## `from` in tiles; `way` on the map (up is north).
func _cross(gait: String, what: String, from: Vector2, way: Vector2, pad: bool) -> void:
	print("%s, %s, %s" % [gait.capitalize(), what, "pad" if pad else "keyboard"])
	picked = &""
	var dir := Vector3(way.x, 0.0, way.y)
	var start := grid.cell_to_world(Vector2i(from)) + Vector3(fposmod(from.x, 1.0) - 0.5, 0.05, fposmod(from.y, 1.0) - 0.5)
	var speed := {"standing": 0.0, "walking": player.walk_speed, "running": player.sprint_speed}[gait] as float
	player.teleport(start - dir * speed * 0.9)
	player.facing_yaw = atan2(-dir.x, -dir.z)
	for i in 10: await physics_frame
	_steer(dir if speed > 0.0 else Vector3.ZERO, gait == "running", pad)
	for i in int(28 if speed > 0.0 else 0): await physics_frame
	if pad:
		await _open_radial()
	else:
		await _open_drum(gait == "running")
	for i in 14: await physics_frame
	var going := Vector2(player.velocity.x, player.velocity.z).length()
	check(picker.is_open() and going >= speed * 0.8, "the wheel up, he's still going (%.1f m/s)" % going)
	if pad:
		await _flick()
	else:
		await _tap(_key(KEY_SPACE, gait == "running"))
	for i in 10:
		if stash.blanket.phase != VoidBlanket.Phase.NONE:
			break
		await process_frame
	check(picked == &"wisp" and stash.blanket.phase != VoidBlanket.Phase.NONE, "off he goes")
	check(player.hands.held == null and not picker.is_open(), "and only that")
	if pad:
		_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
		_steer(dir if speed > 0.0 else Vector3.ZERO, gait == "running", true)  # thumb back on X
	var from_at := player.global_position
	var last := from_at
	var ticks := 0
	var clear := INF
	var biggest := 0.0
	var over_water := INF
	var pooled := false
	var leapt := -INF
	var body_frames := {VoidBlanket.Phase.MELT: 0, VoidBlanket.Phase.FORM: 0}
	var swapped := false
	var phase_was := stash.blanket.phase
	while stash.blanket.phase != VoidBlanket.Phase.POPPED and ticks < 240:
		await process_frame
		ticks += 1
		var b := stash.blanket
		if b.phase in [VoidBlanket.Phase.CURL, VoidBlanket.Phase.SHOOT]:
			var off := b._was_at.y - WispPath._top(player, grid, b._was_at)
			clear = minf(clear, off)
			if grid.get_kind(grid.world_to_cell(b._was_at)) == WorldGrid.Kind.WATER:
				over_water = minf(over_water, off)
		if b.phase in body_frames:
			body_frames[b.phase] += 1
			swapped = swapped or not player.visual.visible or not b._mesh.visible
			if b.phase != phase_was:  # just out of the pool, or about to be
				swapped = swapped or b._buds.whole > 0.1
		elif phase_was == VoidBlanket.Phase.MELT:
			swapped = swapped or b._lump_half.length() < 0.2
		pooled = pooled or b.phase == VoidBlanket.Phase.POOL
		if b.phase == VoidBlanket.Phase.FORM:
			leapt = maxf(leapt, player.global_position.y)
		if b.phase == VoidBlanket.Phase.SHOOT and phase_was == b.phase:
			biggest = maxf(biggest, b._was_at.distance_to(last))
		last = b._was_at
		phase_was = b.phase
	var took := ticks / 60.0
	check(not player.frozen, "in charge again the moment he's back (%.2f s in all)" % took)
	var out := Vector2(player.velocity.x, player.velocity.z).length()
	check(out >= speed * 0.9 and out <= speed + 0.3, "going as fast as he was (%.1f m/s)" % out)
	check(player.visual.visible and not stash.blanket._mesh.visible and player.collision_layer != 0 and player.is_physics_processing(), "all himself")
	if gait == "running":
		check(player.visual.current == &"run" and player.visual.tuck > 0.8, "already running, tucked (%s, %.2f)" % [player.visual.current, player.visual.tuck])
	for i in 40:
		if player.is_on_floor():
			break
		await physics_frame
		leapt = maxf(leapt, player.global_position.y)
	check(player.is_on_floor(), "feet on the ground")
	leapt -= player.global_position.y
	check(leapt < 0.05 if speed == 0.0 else leapt > 0.04 if gait == "walking" else leapt > 0.2, "leaping out of it as fast as he was going (%.2f m up)" % leapt)
	var cell := grid.world_to_cell(player.global_position)
	var gone := Vector2(player.global_position.x - from_at.x, player.global_position.z - from_at.z).length()
	check(grid.is_walkable(cell) and gone > 3.0, "landed %.1f m on, on tile %v" % [gone, cell])
	if what == "the river":
		check(cell.x < 16 and over_water > 0.5, "across it, well over the water (%.2f m)" % over_water)
	else:
		check(grid.get_level(cell) == (1 if "up" in what else 0), "on the other level")
	check(clear > 0.1, "never into the ground or water (%.2f m clear at least)" % clear)
	check(pooled, "down in a pool")
	check(not swapped and body_frames[VoidBlanket.Phase.MELT] >= 12 and body_frames[VoidBlanket.Phase.FORM] >= 22, "his own body goes into the lump and comes out of the pool (%d and %d frames)" % body_frames.values())
	check(not stash.blanket._buds.active and player.visual.get_skeleton().get_bone_global_pose(player.visual.get_skeleton().find_bone("hand.L")).basis.get_scale().distance_to(Vector3.ONE) < 0.05, "limbs their own size")
	check(biggest < 0.4, "no jumps on the way (%.2f m a frame at most)" % biggest)
	for i in 12: await physics_frame
	if gait == "running":
		for i in 20: await physics_frame
		check(player.visual.tuck < 0.3, "and unfurled again (%.2f)" % player.visual.tuck)
	if speed > 0.0:
		out = Vector2(player.velocity.x, player.velocity.z).length()
		check(out > speed * 0.75, "and carries straight on (%.1f m/s)" % out)
	_steer(Vector3.ZERO, false, pad)
	await _until_free()


func _nowhere() -> void:
	print("Nowhere to land")
	player.teleport(grid.cell_to_world(Vector2i(27, 5)) + Vector3.UP * 0.05)
	player.facing_yaw = 0.0  # north: nothing but forest to the edge of the map
	for i in 10: await physics_frame
	var at := player.global_position
	check(not Abilities.use(player, &"wisp") and not player.frozen and stash.blanket.phase == VoidBlanket.Phase.NONE, "nothing happens")
	for i in 10: await physics_frame
	check(player.global_position.distance_to(at) < 0.05, "he stays put")


func _knocked() -> void:
	print("Knocked over on the way")
	player.teleport(grid.cell_to_world(Vector2i(27, 20)) + Vector3.UP * 0.05)
	player.facing_yaw = PI
	for i in 10: await physics_frame
	check(Abilities.use(player, &"wisp"), "off he goes")
	while stash.blanket.phase != VoidBlanket.Phase.SHOOT:
		await process_frame
	player.ragdoll.go_limp(Vector3(0, 0, 1))
	for i in 5: await physics_frame
	check(player.visual.visible and not stash.blanket._mesh.visible and not stash.busy and player.collision_layer != 0, "he's himself again")
	player.ragdoll.get_up(false)
	for i in 30: await physics_frame
	check(player.is_physics_processing() and not player.frozen, "and gets up")


## Hold what steers him along `dir` (world), or let go of it all: the keys'
## actions (at an angle no key gives) and Shift, or the left stick and X.
func _steer(dir: Vector3, sprint: bool, pad: bool) -> void:
	var cam := player.get_viewport().get_camera_3d()
	var on_screen := Basis(Vector3.UP, -cam.global_rotation.y) * dir
	if pad:
		_axis(JOY_AXIS_LEFT_X, on_screen.x)
		_axis(JOY_AXIS_LEFT_Y, on_screen.z)
		_x(sprint)
		return
	for a: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(a)
	if absf(on_screen.x) > 0.01:
		Input.action_press(&"move_right" if on_screen.x > 0.0 else &"move_left", absf(on_screen.x))
	if absf(on_screen.z) > 0.01:
		Input.action_press(&"move_back" if on_screen.z > 0.0 else &"move_forward", absf(on_screen.z))
	var shift := _key(KEY_SHIFT, false)
	shift.pressed = sprint
	Input.parse_input_event(shift)


## Tap G and scroll to the wisp, Shift held or not.
func _open_drum(shift: bool) -> void:
	await _tap(_key(KEY_G, shift))
	for i in picker.count():
		if picker.id_of(picker.selected) == &"wisp":
			return
		var notch := InputEventMouseButton.new()
		notch.button_index = MOUSE_BUTTON_WHEEL_DOWN
		notch.shift_pressed = shift
		await _tap(notch)


## Hold the trigger, the thumb off X.
func _open_radial() -> void:
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	for i in 3: await process_frame
	_x(false)


## The right stick out to the wisp's slice and back, 0.1 s in all.
func _flick() -> void:
	var slot := 0
	while picker.id_of(slot) != &"wisp":
		slot += 1
	var lean := Vector2.UP.rotated(TAU * slot / picker.count())
	for share: float in [0.4, 1.0, 1.0, 0.6, 0.0]:
		_axis(JOY_AXIS_RIGHT_X, lean.x * share)
		_axis(JOY_AXIS_RIGHT_Y, lean.y * share)
		await process_frame


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)


func _x(down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_X
	e.pressed = down
	Input.parse_input_event(e)


func _key(key: Key, shift: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.shift_pressed = shift
	return e


## Pressed and let go, two frames apart.
func _tap(event: InputEvent) -> void:
	event.pressed = true
	Input.parse_input_event(event)
	for i in 2: await process_frame
	var up: InputEvent = event.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _until_free() -> void:
	for i in 120:
		if stash.blanket.phase == VoidBlanket.Phase.NONE:
			return
		await physics_frame
