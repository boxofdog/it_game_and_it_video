extends SceneTree
## Character foundation checks (TECH-01, CHAR-02, CHAR-04).
## Run: godot --headless --path . -s res://tests/test_characters.gd
## Exits non-zero on failure.

const HOOD := "res://scenes/characters/visuals/hooded_placeholder.tscn"
const CRITTER := "res://scenes/characters/visuals/critter_placeholder.tscn"
const RIG := "res://assets/models/test_rig/test_rig.glb"
const TEMPLATE := "res://assets/models/character_template/character_template.glb"
const HAT := "res://scenes/characters/parts/pointy_hat.tscn"

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var player: CharacterMotor = main.find_child("Player", true, false)
	for i in 30: await physics_frame

	print("Player uses the owner's character template")
	var own := player.visual as GlbCharacterVisual
	check(own != null and own.get_child(0).scene_file_path == TEMPLATE, "player.tscn loads character_template.glb")
	check(own.has_clip(&"idle") and own.has_clip(&"walk") and own.has_clip(&"run"), "template has idle/walk/run: %s" % [own.clips.keys()])
	var missing_points := CharacterVisual.ATTACH_POINTS.filter(func(p): return own.get_attachment(p) == null)
	check(missing_points.is_empty(), "template has every attachment point (missing: %s)" % [missing_points])
	var top := own.get_attachment(CharacterVisual.ATTACH_HEAD).global_position.y - player.global_position.y
	check(top > 1.0 and top < 1.4, "template is about 1.2 m tall (head top %.2f m)" % top)

	print("TECH-01: swapping visuals leaves gameplay unchanged")
	var start := player.global_position
	var paths := {}
	for scene_path in [HOOD, CRITTER, RIG, TEMPLATE]:
		player.teleport(start)
		player.facing_yaw = 0.0
		player.set_visual(load(scene_path))
		for i in 5: await physics_frame
		paths[scene_path] = await _walk(player)
	check(player.visual is GlbCharacterVisual, "a raw .glb is wrapped as a GlbCharacterVisual")
	var same := true
	for scene_path in [CRITTER, RIG, TEMPLATE]:
		for i in paths[HOOD].size():
			same = same and paths[HOOD][i].distance_to(paths[scene_path][i]) < 0.001
	check(same, "identical walk/sprint path with hooded, critter, test rig and template visuals")
	check(paths[HOOD][-1].distance_to(start) > 3.0, "the walk actually moved (%.2f m)" % paths[HOOD][-1].distance_to(start))

	player.teleport(start)
	player.set_visual(load(HOOD))
	Input.action_press("move_right")
	for i in 20: await physics_frame
	var vel := player.velocity
	var pos := player.global_position
	player.set_visual(load(CRITTER))
	check(player.velocity == vel and player.global_position == pos, "swapping mid-walk keeps position and velocity")
	Input.action_release("move_right")

	print("CHAR-02: attachment points")
	for scene_path in [HOOD, CRITTER, RIG, TEMPLATE]:
		player.set_visual(load(scene_path))
		await physics_frame
		var missing := []
		for point in CharacterVisual.ATTACH_POINTS:
			if player.get_attachment(point) == null:
				missing.append(point)
		check(missing.is_empty(), "%s has every attachment point (missing: %s)" % [scene_path.get_file(), missing])
		var v := player.visual
		var hat := v.mount(CharacterVisual.ATTACH_HEAD, load(HAT))
		var neck := v.get_attachment(CharacterVisual.ATTACH_NECK)
		check(hat != null and hat.global_position.y > neck.global_position.y + 0.2, "%s: hat sits above the neck" % scene_path.get_file())
		v.mount(CharacterVisual.ATTACH_HEAD, load(HAT))
		await process_frame
		check(v.get_attachment(CharacterVisual.ATTACH_HEAD).get_child_count() == 1, "%s: remounting replaces the part" % scene_path.get_file())

	print("CHAR-04: GLB import, facing and animation transitions")
	player.teleport(start)
	var glb := player.set_visual(load(RIG)) as GlbCharacterVisual
	await physics_frame
	check(glb.animation_player != null, "AnimationPlayer found")
	check(glb.has_clip(&"idle") and glb.has_clip(&"walk") and glb.has_clip(&"run") and glb.has_clip(&"wave"), "clips mapped: %s" % [glb.clips.keys()])
	check(glb.animation_player.get_animation(glb.clips[&"walk"]).loop_mode == Animation.LOOP_LINEAR, "locomotion clips loop")
	var model_front: Vector3 = (glb.get_child(0) as Node3D).transform.basis * Vector3.BACK
	check(model_front.distance_to(Vector3.FORWARD) < 0.01, "Blender-front (+Z) model faces the motor's forward (-Z)")
	for i in 10: await physics_frame
	check(glb.current == &"idle", "standing still plays idle")
	Input.action_press("move_left")
	for i in 30: await physics_frame
	check(glb.current == &"walk", "walking plays walk (speed scale %.2f)" % glb.animation_player.speed_scale)
	Input.action_press("sprint")
	for i in 30: await physics_frame
	check(glb.current == &"run", "sprinting plays run")
	Input.action_release("sprint")
	Input.action_release("move_left")
	for i in 40: await physics_frame
	check(glb.current == &"idle", "stopping returns to idle")
	var hand := player.get_attachment(CharacterVisual.ATTACH_HAND_R)
	var hand_before := hand.global_position
	check(glb.play_action(&"wave"), "one-off action plays")
	for i in 20: await physics_frame
	check(hand.global_position.distance_to(hand_before) > 0.1, "bone attachment follows the animation")
	for i in 60: await physics_frame
	check(glb.current == &"idle", "returns to locomotion after the action")

	print("Drowning still handled by the controller")
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	var deep := _find_deep_water(grid)
	var drowned := [false]
	player.drowned.connect(func(): drowned[0] = true)
	player.teleport(deep + Vector3.UP * 0.5)
	for i in 30: await physics_frame
	check(drowned[0] and player.frozen, "drowns in deep water and freezes")
	for i in 400:
		await physics_frame
		if not player.frozen:
			break
	check(not player.frozen and player.global_position.distance_to(start) < 1.0, "respawns at spawn and regains control")

	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


## Walk forward, then sprint right; return sampled positions.
func _walk(player: CharacterMotor) -> Array:
	var samples := []
	Input.action_press("move_forward")
	for i in 40:
		await physics_frame
		if i % 5 == 0: samples.append(player.global_position)
	Input.action_release("move_forward")
	Input.action_press("move_right")
	Input.action_press("sprint")
	for i in 40:
		await physics_frame
		if i % 5 == 0: samples.append(player.global_position)
	Input.action_release("move_right")
	Input.action_release("sprint")
	for i in 20: await physics_frame
	samples.append(player.global_position)
	return samples


func _find_deep_water(grid: WorldGrid) -> Vector3:
	for x in range(0, 80):
		for z in range(0, 80):
			var p := grid.cell_to_world(Vector2i(x, z))
			if grid.get_water_depth_at(p) > grid.deadly_depth + 0.5:
				return p
	return Vector3.ZERO
