extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_stash.gd.
## The pick-up button with empty hands. The Imp shoves an item front end first
## into a random part of his face until his arm is straight (it never
## stretches) and his face takes the rest; a large item he swallows whole as a
## blanket of void, his body melting into it, and buds back out where it stood.
## A villager steps up, bends down and pockets it, shrinking a large one first.
## Either way it's gone and they can move again; going limp partway through
## drops it.

var failures := 0
var main: Node
var player: CharacterMotor
var villager: CharacterMotor
var stash: VoidStash
var pocket: Pocket
var grid: WorldGrid
var stick: Item
var gone: Array[StringName] = []


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	player = main.find_child("Player", true, false)
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	villager = main.find_child("TestVillager", true, false)
	(villager.get_node("Brain") as VillagerBrain).set_mode(VillagerBrain.Mode.MOTIONLESS)
	grid = main.find_child("WorldGrid", true, false)
	stash = player.get_node("Stash")
	pocket = villager.get_node("Stash")
	stash.stashed.connect(func(what: StringName) -> void: gone.append(what))
	pocket.stashed.connect(func(what: StringName) -> void: gone.append(what))
	stick = main.find_child("Stick", true, false)
	for i in 120:
		await physics_frame
		if stick.freeze:
			break
	stick.global_position += Vector3(0.0, 0.0, 8.0)  # the original, kept out of the way
	await _face()
	await _blanket()
	await _villager()
	await _villager_large()
	print("%d failure(s)" % failures)
	quit(1 if failures > 0 else 0)


func _face() -> void:
	print("Into his face")
	var spots: Array[Vector3] = []
	var length := stick.box().size.z
	for go in 5:
		var item := _stick_by(player, Vector3(0.1, 0.0, -0.5), 40.0 + 70.0 * go)
		gone.clear()
		await _press(&"pick_up")
		check(stash.busy and player.frozen and player.hands.held == null, "the pick-up button starts stuffing it (go %d)" % (go + 1))
		if not stash.busy:
			return
		spots.append(stash.spot)
		var sk := stash._pose.get_skeleton()
		var hand := sk.find_bone("hand." + stash._pose.side)
		var arm := sk.find_bone("upper_arm." + stash._pose.side)
		var reach := 0.0
		var stretch := 0.0
		var tip_off := 0.0
		var showing := length  # how much still sticks out once his arm's done
		var straight := 0.0
		var most_out := 0.0
		for i in 200:
			await sk.skeleton_updated
			if stash._pose == null:
				break
			for j in stash._pose._arm.size() - 1:
				stretch = maxf(stretch, sk.get_bone_pose_position(stash._pose._arm[j + 1]).length() / sk.get_bone_rest(stash._pose._arm[j + 1]).origin.length())
			if stash._item and stash._t > stash.raise_time + stash.shove_time + stash.hold_time * 0.5 and stash._sucked() == 0.0:
				straight = stash._pose.straight
				reach = sk.get_bone_global_pose(arm).origin.distance_to(sk.get_bone_global_pose(hand).origin)
				showing = length - stash._deep
				tip_off = (sk.global_transform * stash._pose.at).distance_to(stash._item.tip())
				var fist := sk.global_transform * stash._pose.guard.fist(stash._pose.side)
				most_out = maxf(most_out, _off_line(fist, stash._item))
		check(stretch < 1.01, "his arm doesn't stretch (%.2f)" % stretch)
		check(straight > 0.97, "it ends up straight (%.2f, %.3f m)" % [straight, reach])
		check(showing > 0.05 and showing < length - 0.08, "%.2f m of the stick in, %.2f m left for his face to take" % [length - showing, showing])
		check(most_out < 0.03, "his fist's on the stick (%.3f m off)" % most_out)
		check(absf(tip_off - (length - showing)) < 0.02, "the pointy end's what's in there")
		await _until(func() -> bool: return not stash.busy, 120)
		check(not is_instance_valid(item) and gone == [&"stick"], "then it's gone")
		check(not player.frozen and not stash.busy and stash._pose == null, "and he's free again")
	var apart := 0.0
	for s in spots:
		apart = maxf(apart, rad_to_deg(s.angle_to(spots[0])))
	check(apart > 8.0, "not always the same spot (up to %.0f degrees apart)" % apart)

	var dropped := _stick_by(player, Vector3(0.1, 0.0, -0.5), 0.0)
	await _press(&"pick_up")
	for i in 32: await process_frame
	player.ragdoll.go_limp(Vector3(0, 0, 1))
	for i in 10: await physics_frame
	check(is_instance_valid(dropped) and dropped.holder == null and dropped.collision_layer == Item.LAYER, "knocked over partway, he drops it")
	check(not stash.busy and dropped.global_basis.get_scale().is_equal_approx(Vector3.ONE), "all of it")
	dropped.queue_free()
	await _up()


func _blanket() -> void:
	print("Swallowing the cube")
	var id := await _cube_by(player)
	if id == "":
		return
	var box := WorldObjects.bounds(grid.objects.body(id))
	var on_it := stick.duplicate() as Item
	main.add_child(on_it)
	on_it.global_position = Vector3(box.get_center().x, box.end.y + 0.02, box.get_center().z)
	on_it.freeze = true
	gone.clear()
	await _press(&"pick_up")
	if stash.blanket.phase == VoidBlanket.Phase.NONE:  # (the stick on top is nearer)
		await _until(func() -> bool: return not stash.busy, 200)
		gone.clear()
		await _press(&"pick_up")
	check(stash.blanket.phase != VoidBlanket.Phase.NONE and player.frozen, "the pick-up button sets him on it")
	var melted := await _count(VoidBlanket.Phase.MELT)
	check(stash.blanket.phase == VoidBlanket.Phase.FLY and melted >= 12 and stash.blanket._buds.whole == 1.0, "his body melts into it first (%d frames)" % melted)
	check(not player.visual.visible and stash.blanket._mesh.visible, "he's a blanket")
	await _until(func() -> bool: return stash.blanket.phase == VoidBlanket.Phase.CRUSH, 60)
	check(not id in grid.objects.ids() and gone == [&"cube"], "wrapped up, the cube's out of the world")
	await _until(func() -> bool: return stash.blanket.phase == VoidBlanket.Phase.FORM, 120)
	check(player.visual.visible and stash.blanket._mesh.visible and stash.blanket._buds.whole < 0.1, "he starts as buds in the ball")
	var formed := await _count(VoidBlanket.Phase.FORM)
	check(formed >= 15 and player.visual.visible and not stash.blanket._mesh.visible and not player.frozen, "and pops back out of it into himself (%d frames), free to move" % formed)
	await _until(func() -> bool: return not stash.busy, 200)
	var at := player.global_position - box.get_center()
	check(Vector2(at.x, at.z).length() < 0.1 and absf(player.global_position.y - box.position.y) < 0.05, "where the cube stood")
	if is_instance_valid(on_it):
		on_it.queue_free()

	gone.clear()
	id = await _cube_by(player)
	await _press(&"pick_up")
	await _until(func() -> bool: return stash.blanket.phase == VoidBlanket.Phase.WRAP, 60)
	grid.objects.remove(id)
	await _until(func() -> bool: return not stash.busy, 60)
	check(gone.is_empty() and not stash.busy and not player.frozen, "a vanished cube gives no pickup")
	check(player.visual.visible and is_zero_approx(player.visual.get(&"pull")), "the Imp returns to his usual shape")

	id = await _cube_by(player)
	await _press(&"pick_up")
	await _until(func() -> bool: return stash.blanket.phase == VoidBlanket.Phase.WRAP, 60)
	player.ragdoll.go_limp(Vector3(0, 0, 1))
	for i in 5: await physics_frame
	check(player.visual.visible and not stash.busy and id in grid.objects.ids() and gone.is_empty(), "knocked over partway he's himself again, the cube unharmed")
	grid.objects.remove(id)
	await _up()


func _villager() -> void:
	print("A villager pockets it")
	player.teleport(villager.global_position + Vector3(-3.0, 0.0, -3.0))
	for at: Vector3 in [Vector3(0.1, 0.0, -0.75), Vector3(-0.5, 0.0, 0.3)]:
		var item := _stick_by(villager, at, 30.0)
		gone.clear()
		check(pocket.pick_up(), "it goes for one at %v" % at)
		await _until(func() -> bool: return pocket._held, 200)
		var low := INF
		var hand_off := 0.0
		var sk := pocket._sk
		var tip_off := INF
		while pocket._item:
			await sk.skeleton_updated
			if pocket._item == null:
				break
			var guard := (villager.visual as GlbCharacterVisual).guard
			low = minf(low, guard.head_centre().y)
			var fist := sk.global_transform * guard.fist("R")
			if pocket._frame > Pocket.GRAB.y + 1.0 and pocket._frame < Pocket.SHOVES[0].x:
				hand_off = maxf(hand_off, _off_line(fist, item))
			if pocket._frame < Pocket.SHOVES[0].x:
				tip_off = item.tip().distance_to(sk.global_transform * (sk.get_bone_global_pose(sk.find_bone("hips")) * pocket._pocket_mouth()))
		check(low < 0.6, "it bends right down (head at %.2f m)" % low)
		check(hand_off < 0.05, "the stick's in its fist (%.3f m off)" % hand_off)
		check(tip_off < 0.05, "then pointing into its pocket (%.3f m off)" % tip_off)
		await _until(func() -> bool: return not pocket.busy, 120)
		check(not is_instance_valid(item) and gone == [&"stick"] and not villager.frozen and villager.errand == null, "gone, and it's free again")
	var dropped := _stick_by(villager, Vector3(0.24, 0.0, -0.3), 30.0)
	pocket.pick_up()
	await _until(func() -> bool: return pocket._held, 200)
	for i in 20: await process_frame
	villager.ragdoll.go_limp(Vector3(0, 0, 1))
	for i in 5: await physics_frame
	check(is_instance_valid(dropped) and dropped.holder == null and not pocket.busy, "knocked over partway, it drops it")
	dropped.queue_free()
	await _until(func() -> bool: return not villager.ragdoll.limp and not villager.ragdoll.rising and not villager.frozen, 900)


func _villager_large() -> void:
	print("A villager and the cube")
	var id := await _cube_by(villager)
	if id == "":
		return
	gone.clear()
	check(pocket.pick_up() and not id in grid.objects.ids(), "it takes the cube out of the world")
	var item := pocket._item
	await _until(func() -> bool: return not pocket._shrinking, 60)
	var size := WorldObjects.bounds(item).size
	check(size[size.max_axis_index()] < 0.25, "shrunk to fit its hand (%.2f m)" % size[size.max_axis_index()])
	await _until(func() -> bool: return not pocket.busy, 400)
	check(not is_instance_valid(item) and gone == [&"cube"] and not villager.frozen, "and pocketed")


## A fresh stick on the ground, `at` from someone (their own right, up, back).
func _stick_by(who: CharacterMotor, at: Vector3, yaw: float) -> Item:
	var item := stick.duplicate() as Item
	who.get_parent().add_child(item)
	item.name = "RenamedCopy"  # node names must never determine the stashed ID
	item.freeze = true
	item.global_position = who.global_position + Basis(Vector3.UP, who.facing_yaw) * at + Vector3.UP * 0.02
	item.rotation.y = deg_to_rad(yaw)
	return item


## The cube on the nearest free tile beside someone, who's stood by it.
func _cube_by(who: CharacterMotor) -> String:
	for turn: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var id := grid.objects.place(grid, "test_cube", grid.world_to_cell(who.global_position) + turn)
		if id == "":
			continue
		var c := grid.objects.body(id).global_position
		var off := (c - who.global_position).slide(Vector3.UP).normalized()
		who.teleport(c - off * 0.95)
		for i in 10: await physics_frame
		return id
	check(false, "there's room for a cube")
	return ""


## How far `point` is from the line down the middle of `item`.
func _off_line(point: Vector3, item: Item) -> float:
	var middle := item.global_transform * item.box().get_center()
	var way := item.global_basis.z.normalized()
	return ((point - middle) - way * (point - middle).dot(way)).length()


## The Imp back on his feet (he only gets up when steered).
func _up() -> void:
	player.ragdoll.get_up(false)
	for i in 30: await physics_frame


## How many frames the blanket stays in `phase`.
func _count(phase: VoidBlanket.Phase) -> int:
	var frames := 0
	while stash.blanket.phase == phase and frames < 200:
		frames += 1
		await process_frame
	return frames


func _until(done: Callable, frames: int) -> void:
	for i in frames:
		if done.call():
			return
		await process_frame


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
