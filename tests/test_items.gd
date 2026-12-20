extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_items.gd.
## The placeholder stick lies on the ground (characters walk through it), the
## pick-up button picks it up into the right hand, pointing ahead, and drops
## it again; the action button pokes with it: the arm thrusts, and whoever is
## in front within reach is jolted and turns to stare. Villagers can carry
## and poke too, and going limp lets go.

var failures := 0
var player: CharacterMotor
var villager: CharacterMotor
var stick: Stick
var controller: Node


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	player = main.find_child("Player", true, false)
	controller = player.get_node("Controller")
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	villager = main.find_child("TestVillager", true, false)
	var brain: VillagerBrain = villager.get_node("Brain")
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	stick = main.find_child("Stick", true, false) as Stick
	check(stick != null, "the range has a stick")
	if stick == null:
		_finish()
		return

	print("Lying on the ground")
	for i in 120:
		await physics_frame
		if stick.freeze:
			break
	check(stick.freeze and stick.holder == null, "it falls, settles and lies still")
	check(absf(stick.global_basis.z.y) < 0.1, "lying flat (its length %.2f off level)" % stick.global_basis.z.y)
	var ground := _ground_under(stick.global_position)
	check(absf(stick.global_position.y - ground - 0.03) < 0.03, "on the ground (%.3f m above it)" % (stick.global_position.y - ground))
	var resting := stick.global_position
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	var across := stick.global_basis.x.slide(Vector3.UP).normalized()
	player.teleport(resting - across * 1.2)
	await _steer(across, 70)
	check(stick.global_position.distance_to(resting) < 0.01, "walking through it doesn't kick it about")
	controller.process_mode = Node.PROCESS_MODE_INHERIT

	print("Picking it up")
	player.teleport(resting + across * 2.0)
	await _press(&"pick_up")
	check(player.hands.held == null, "out of reach, the button picks nothing up")
	player.teleport(resting + across * 0.5)
	await _press(&"pick_up")
	var hand := player.get_attachment(CharacterVisual.ATTACH_HAND_R)
	check(player.hands.held == stick and stick.holder == player.hands, "the pick-up button picks it up")
	check(stick.get_parent() == hand and stick.collision_layer == 0 and stick.freeze, "it rides the right hand, out of the world's way")
	for i in 3: await process_frame
	_check_held("held")
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	await _steer(across, 50)
	await process_frame
	check(player.hands.held == stick, "still held after a walk")
	_check_held("carried")

	print("Poking")
	var ahead := player.hands.facing()
	villager.teleport(player.global_position + ahead * 1.1)
	villager.facing_yaw = player.facing_yaw  # facing away from him
	for i in 30: await physics_frame
	var pokes := [0]
	villager.poked.connect(func(by: CharacterMotor) -> void:
		if by == player: pokes[0] += 1)
	var glb := player.visual as GlbCharacterVisual
	var rest := (hand.global_position - player.global_position).dot(ahead)
	var start_y := villager.global_position.y
	controller.process_mode = Node.PROCESS_MODE_INHERIT
	await _press(&"use_item")
	check(stick.poking(), "the action button pokes")
	check(not player.hands.use(), "no second poke till the first is done")
	var stretch := 0.0
	var out := 0.0
	var hop := 0.0
	for i in 40:
		await process_frame
		if glb:
			stretch = maxf(stretch, glb.poke_amount())
		out = maxf(out, (hand.global_position - player.global_position).dot(ahead) - rest)
		hop = maxf(hop, villager.global_position.y - start_y)
	if glb:
		check(stretch > 0.95, "the arm thrusts to full stretch (%.2f)" % stretch)
	check(out > 0.12, "the hand drives out ahead (%.2f m)" % out)
	check(pokes[0] == 1, "it lands on the villager in front, once (%d)" % pokes[0])
	check(hop > 0.02, "the villager jolts up (%.3f m)" % hop)
	for i in 30: await physics_frame
	var to := player.global_position - villager.global_position
	var stare := absf(angle_difference(villager.facing_yaw, atan2(-to.x, -to.z)))
	check(stare < deg_to_rad(20.0), "and whips round to stare at him (%.0f degrees off)" % rad_to_deg(stare))
	check(not stick.poking() and player.hands.use(), "it can poke again once done")
	for i in 40: await physics_frame
	villager.teleport(player.global_position - ahead * 1.0)
	for i in 10: await physics_frame
	pokes[0] = 0
	player.hands.use()
	for i in 40: await physics_frame
	check(pokes[0] == 0, "nobody behind him is poked")
	villager.teleport(player.global_position + ahead * 2.5)
	for i in 10: await physics_frame
	player.hands.use()
	for i in 40: await physics_frame
	check(pokes[0] == 0, "nor anybody out of reach")

	print("Dropping it")
	await _press(&"pick_up")
	check(player.hands.held == null and stick.holder == null, "the pick-up button drops it")
	check(stick.get_parent() == player.get_parent() and stick.collision_layer == Item.LAYER, "back in the world")
	for i in 180:
		await physics_frame
		if stick.freeze:
			break
	ground = _ground_under(stick.global_position)
	check(stick.freeze and absf(stick.global_position.y - ground - 0.03) < 0.03, "it falls and lies still on the ground")
	check(Vector2(stick.global_position.x - player.global_position.x, stick.global_position.z - player.global_position.z).length() < 1.2, "at his feet")

	print("Villagers carry and poke too")
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	villager.teleport(stick.global_position + Vector3(0.4, 0.05, 0.0))
	for i in 10: await physics_frame
	check(villager.hands.pick_up(), "a villager picks it up")
	var vahead := villager.hands.facing()
	player.teleport(villager.global_position + vahead * 1.0)
	for i in 10: await physics_frame
	var poked_imp := [0]
	player.poked.connect(func(by: CharacterMotor) -> void:
		if by == villager: poked_imp[0] += 1)
	check(villager.hands.use(), "and pokes with it")
	for i in 30: await physics_frame
	check(poked_imp[0] == 1, "the Imp in front is poked")
	villager.ragdoll.go_limp(Vector3(0, 0, 1))
	for i in 5: await physics_frame
	check(villager.hands.held == null and stick.holder == null, "going limp lets go of it")
	_finish()


## Grip at the hand, pointing ahead and a little down.
func _check_held(what: String) -> void:
	var hand := player.get_attachment(CharacterVisual.ATTACH_HAND_R)
	var grip := stick.global_transform * stick.grip
	check(grip.distance_to(hand.global_position) < 0.02, "%s: gripped at the hand (%.3f m off)" % [what, grip.distance_to(hand.global_position)])
	var front := -stick.global_basis.z
	check(front.dot(player.hands.facing()) > 0.8 and front.y < 0.0, "%s: pointing ahead and a little down" % what)


func _ground_under(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 2.0, 1)
	q.exclude = [player.get_rid(), villager.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else 0.0


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in 2: await process_frame
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await process_frame


func _steer(dir: Vector3, frames: int) -> void:
	for i in frames:
		player.move_direction = dir if not player.frozen else Vector3.ZERO
		await physics_frame
	player.move_direction = Vector3.ZERO
	for i in 30: await physics_frame


func _finish() -> void:
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)
