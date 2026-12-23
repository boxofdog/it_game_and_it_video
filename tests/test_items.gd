extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_items.gd.
## The placeholder stick lies on the ground (characters walk through it), the
## action button takes it in the right hand, pointing ahead, and the pick-up
## button drops it again (with empty hands it stashes: test_stash.gd); the
## action button then pokes with it: the arm thrusts, and whoever is
## in front within reach is jolted and turns to stare. Poked, a villager is
## annoyed for a while: facing the poker, it swats the next poke out of his
## hand before it lands, and the stick drops to the ground. Villagers can
## carry and poke too, and going limp lets go.

var failures := 0
var player: CharacterMotor
var villager: CharacterMotor
var stick: Stick
var controller: Node


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _registry() -> void:
	print("Item registry")
	check(ItemRegistry.has(&"stick") and ItemRegistry.has(&"cube"), "both items have stable IDs")
	check(not ItemRegistry.has(&"missing") and ItemRegistry.get_def(&"missing").is_empty(), "unknown IDs have no definition")
	var copy := ItemRegistry.get_def(&"stick")
	copy.name = "Renamed"
	check(ItemRegistry.get_def(&"stick").name == "Stick", "inspecting a definition cannot rename the item")
	for id: StringName in ItemRegistry.ids():
		var item := ItemRegistry.get_def(id)
		check(not item.name.is_empty() and ResourceLoader.exists(item.scene, "PackedScene"), "%s has a name and scene" % id)
		if item.has("world_kind"):
			check(WorldObjects.item_id_for_kind(item.world_kind) == id and WorldObjects.scenes.get(item.world_kind) == item.scene, "%s maps to and from placement" % id)
			check(item.footprint.x > 0 and item.footprint.y > 0, "%s occupies tiles" % id)
		else:
			var node := (load(item.scene) as PackedScene).instantiate()
			check(node is Item and node.item_id == id, "%s scene carries its registry ID" % id)
			node.free()
	check(WorldObjects.item_id_for_kind("test_cube") == &"cube", "existing cube saves resolve to the cube")
	check(WorldObjects.item_id_for_kind("test_pond") == &"", "a structure is not an item")


func _initialize() -> void:
	_registry()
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
	check(stick != null and stick.item_id == &"stick", "the range has a registered stick")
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
	var lie := _half_thickness(stick)
	check(absf(stick.global_position.y - ground - lie) < 0.02, "on the ground (%.3f m above it)" % (stick.global_position.y - ground))
	var resting := stick.global_position
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	var across := stick.global_basis.x.slide(Vector3.UP).normalized()
	player.teleport(resting - across * 1.2)
	await _steer(across, 70)
	check(stick.global_position.distance_to(resting) < 0.01, "walking through it doesn't kick it about")
	controller.process_mode = Node.PROCESS_MODE_INHERIT

	print("Picking it up")
	player.teleport(resting + across * 2.0)
	await _press(&"use_item")
	check(player.hands.held == null, "out of reach, the button picks nothing up")
	player.teleport(resting + across * 0.5)
	await _press(&"use_item")
	var hand := player.get_attachment(CharacterVisual.ATTACH_HAND_R)
	check(player.hands.held == stick and stick.holder == player.hands, "the action button takes it in hand")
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
	villager.teleport(player.global_position - ahead * 3.0)  # well out of the way
	for i in 30: await physics_frame
	var pokes := [0]
	villager.poked.connect(func(by: CharacterMotor) -> void:
		if by == player: pokes[0] += 1)
	var glb := player.visual as GlbCharacterVisual
	var rest := (hand.global_position - player.global_position).dot(ahead)
	controller.process_mode = Node.PROCESS_MODE_INHERIT
	await _press(&"use_item")
	check(stick.poking(), "the action button pokes")
	check(not player.hands.use(), "no second poke till the first is done")
	var stretch := 0.0
	var out := 0.0
	var tip := 0.0  # how far ahead of his middle the stick's tip gets
	for i in 40:
		await process_frame
		if glb:
			stretch = maxf(stretch, glb.poke_amount())
		out = maxf(out, (hand.global_position - player.global_position).dot(ahead) - rest)
		tip = maxf(tip, (stick.tip() - player.global_position).dot(ahead))
	if glb:
		check(stretch > 0.95, "the arm thrusts to full stretch (%.2f)" % stretch)
	check(out > 0.12, "the hand drives out ahead (%.2f m)" % out)
	check(pokes[0] == 0 and not stick.poking() and player.hands.can_act(), "a poke at nothing lands on nobody")

	# Where the tip really gets to decides who's in reach.
	villager.teleport(player.global_position + ahead * (tip - 0.06 + villager.girth()))
	villager.facing_yaw = player.facing_yaw  # facing away from him
	for i in 30: await physics_frame
	var start_y := villager.global_position.y
	var hop := 0.0
	check(player.hands.use(), "pokes again")
	for i in 40:
		await process_frame
		hop = maxf(hop, villager.global_position.y - start_y)
	check(pokes[0] == 1, "it lands on the villager just within the tip's reach (%.2f m), once (%d)" % [tip, pokes[0]])
	check(hop > 0.02, "the villager jolts up (%.3f m)" % hop)
	for i in 30: await physics_frame
	var to := player.global_position - villager.global_position
	var stare := absf(angle_difference(villager.facing_yaw, atan2(-to.x, -to.z)))
	check(stare < deg_to_rad(20.0), "and whips round to stare at him (%.0f degrees off)" % rad_to_deg(stare))
	check(brain.is_annoyed() and villager.swats_pokes and villager.visual.get(&"annoyed_hold") == true, "and it's annoyed: brow furrowed")

	print("Swatted away")
	var spot := player.global_position
	var swats := [0]
	villager.swatted.connect(func(by: CharacterMotor) -> void:
		if by == player: swats[0] += 1)
	var vglb := villager.visual as GlbCharacterVisual
	check(not stick.poking() and player.hands.use(), "it can poke again once done")
	var swing := 0.0
	for i in 40:
		await process_frame
		if vglb:
			swing = maxf(swing, vglb.swat_amount())
	check(swats[0] == 1 and pokes[0] == 1, "facing him, annoyed, it swats the poke away before it lands (swats %d, pokes %d)" % [swats[0], pokes[0] - 1])
	if vglb:
		check(swing > 0.9, "its arm swings out at the stick (%.2f)" % swing)
	check(player.hands.held == null and stick.holder == null and stick.get_parent() == player.get_parent(), "knocking it out of his hand")
	for i in 180:
		await physics_frame
		if stick.freeze:
			break
	ground = _ground_under(stick.global_position)
	check(stick.freeze and absf(stick.global_position.y - ground - lie) < 0.03, "and it drops onto the ground (%.3f m above it)" % (stick.global_position.y - ground))
	player.teleport(stick.global_position + Vector3.UP * 0.1)
	for i in 5: await physics_frame
	check(player.hands.pick_up(stick), "he can pick it up again")
	player.teleport(spot)
	for i in 30: await physics_frame
	brain.process_mode = Node.PROCESS_MODE_DISABLED  # held facing away from him
	villager.teleport(player.global_position + ahead * (tip - 0.06 + villager.girth()))
	villager.facing_yaw = player.facing_yaw
	for i in 10: await physics_frame
	player.hands.use()
	for i in 40: await physics_frame
	check(pokes[0] == 2 and swats[0] == 1, "facing away, annoyed or not, it doesn't see it coming: poked")
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	brain.set_annoyed(0.25)
	for i in 30: await physics_frame
	check(not brain.is_annoyed() and not villager.swats_pokes and villager.visual.get(&"annoyed_hold") == false, "annoyance wears off")
	villager.teleport(player.global_position - ahead * 1.0)
	for i in 10: await physics_frame
	pokes[0] = 0
	player.hands.use()
	for i in 40: await physics_frame
	check(pokes[0] == 0, "nobody behind him is poked")
	villager.teleport(player.global_position + ahead * (tip + 0.1 + villager.girth()))
	for i in 10: await physics_frame
	player.hands.use()
	for i in 40: await physics_frame
	check(pokes[0] == 0, "nor anybody just past the tip")
	villager.teleport(player.global_position - ahead * 3.0)  # clear of the drop
	for i in 10: await physics_frame

	print("Dropping it")
	await _press(&"pick_up")
	check(player.hands.held == null and stick.holder == null, "the pick-up button drops it")
	check(stick.get_parent() == player.get_parent() and stick.collision_layer == Item.LAYER, "back in the world")
	for i in 180:
		await physics_frame
		if stick.freeze:
			break
	ground = _ground_under(stick.global_position)
	check(stick.freeze and absf(stick.global_position.y - ground - lie) < 0.02, "it falls and lies still on the ground (%.3f m above it)" % (stick.global_position.y - ground))
	check(Vector2(stick.global_position.x - player.global_position.x, stick.global_position.z - player.global_position.z).length() < 1.2, "at his feet")

	print("Villagers carry and poke too")
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	villager.teleport(stick.global_position + Vector3(0.4, 0.05, 0.0))
	for i in 10: await physics_frame
	check(villager.hands.pick_up(), "a villager picks it up")
	var vahead := villager.hands.facing()
	player.teleport(villager.global_position + vahead * (tip - 0.06 + player.girth()))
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

	print("Dropped any which way")
	# Thin sticks dropped at once on tile corners and edges, where the ground's
	# slabs meet, tipped and turned every which way: none sinks through.
	var drops: Array[Item] = []
	for i in 24:
		var drop := stick.duplicate() as Item
		player.get_parent().add_child(drop)
		var turn := Basis(Vector3.UP, deg_to_rad(37.0 * (i % 5))) * Basis(Vector3.RIGHT, -deg_to_rad(12.0 * (i % 4)))
		drop.global_transform = Transform3D(turn, Vector3(float(i % 6), 0.35, 6.0 + float(i / 6) + 0.5 * (i % 2)))
		drop.freeze = false
		drops.append(drop)
	for i in 150: await physics_frame
	var grid := root.find_child("WorldGrid", true, false) as WorldGrid
	var sunk := drops.filter(func(d: Item) -> bool:
		return d.global_position.y < grid.get_surface_height(grid.world_to_cell(d.global_position)) - 0.01)
	check(sunk.is_empty(), "none sinks into the ground (%d of %d did)" % [sunk.size(), drops.size()])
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


## Half the stick's thickness: how high its middle lies off the ground.
func _half_thickness(item: Item) -> float:
	var col := item.get_node("Collision") as CollisionShape3D
	return col.shape.get_debug_mesh().get_aabb().size.y * 0.5

