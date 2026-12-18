extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_face_keys.gd.
## The face keys read at the game's pixel size, measured through the game
## camera from the meshes themselves (so a new eye shape or texture is checked
## as it is): the cheery "smize" is an arch at least about two screen pixels
## thick all along (thinner bands shimmer between pixel rows), and nobody
## blinks while an emotion shows on their face.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


## The eye surface's triangles with `key` fully on, in screen pixels of the
## game's own low-resolution picture, seen face-on from the game camera's
## height (its pitch; the face's own sway left out, so the numbers hold
## still): one PackedVector2Array per eye (left, right), three corners a
## triangle.
func eyes_on_screen(mi: MeshInstance3D, key: StringName, cam: Camera3D, px: float) -> Array:
	var mesh := mi.mesh as ArrayMesh
	var k: int = mi.find_blend_shape_by_name(key) if mesh else -1
	var out := []
	if k < 0:
		return out
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var shape: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[k][Mesh.ARRAY_VERTEX]
		var moved := false
		for i in base.size():
			if shape[i].distance_to(base[i]) > 1e-4:
				moved = true
				break
		if not moved:
			continue  # not the eyes
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var size := mi.global_transform.basis.get_scale().x / px
		var pitch := asin(clampf(cam.global_basis.z.y, -1.0, 1.0))  # how far the camera looks down
		var screen_up := Vector3(0, cos(pitch), -sin(pitch))  # in the mesh, which faces +Z
		var eyes := [PackedVector2Array(), PackedVector2Array()]
		for t in range(0, idx.size(), 3):
			var side := 1 if base[idx[t]].x > 0.0 else 0
			for j in 3:
				var v := shape[idx[t + j]]
				eyes[side].append(Vector2(v.x, -v.dot(screen_up)) * size)
		out = eyes
	return out


## Where a vertical line at `x` crosses the eye: Vector2(top, bottom) in
## screen pixels (y grows down), or an empty span.
func column(tris: PackedVector2Array, x: float) -> Vector2:
	var top := INF
	var bottom := -INF
	for t in range(0, tris.size(), 3):
		for j in 3:
			var a := tris[t + j]
			var b := tris[t + (j + 1) % 3]
			if (a.x - x) * (b.x - x) <= 0.0 and a.x != b.x:
				var y := lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
				top = minf(top, y)
				bottom = maxf(bottom, y)
	return Vector2(top, bottom)


## Thinnest vertical span (px) over the middle 70 % of an eye's width, how far
## its bottom in the middle stands above its bottom near the ends (px: the
## hollow under the arch that makes it read as a smile, not a blob), and its
## width (px). Exact, from the triangles.
func band(tris: PackedVector2Array) -> Vector3:
	var x0 := INF
	var x1 := -INF
	for p in tris:
		x0 = minf(x0, p.x)
		x1 = maxf(x1, p.x)
	var thin := INF
	for k in 29:
		var c := column(tris, lerpf(x0, x1, 0.15 + 0.7 * k / 28.0))
		if c.y > c.x:
			thin = minf(thin, c.y - c.x)
	var mid := column(tris, (x0 + x1) * 0.5).y
	var ends := (column(tris, lerpf(x0, x1, 0.1)).y + column(tris, lerpf(x0, x1, 0.9)).y) * 0.5
	return Vector3(thin, ends - mid, x1 - x0)


## A sloping lid, measured on one eye: Vector3(how far its top drops from the
## inside corner to the outside (px, + = lower outside), its height at the
## outside end (px), the gap to the nose side (px from the face's middle)).
func slant(tris: PackedVector2Array) -> Vector3:
	var x0 := INF
	var x1 := -INF
	for p in tris:
		x0 = minf(x0, p.x)
		x1 = maxf(x1, p.x)
	var inner := x0 if absf(x0) < absf(x1) else x1  # the end nearer the nose (x = 0)
	var outer := x1 if inner == x0 else x0
	var at_in := column(tris, lerpf(inner, outer, 0.2))
	var at_out := column(tris, lerpf(inner, outer, 0.8))
	return Vector3(at_out.x - at_in.x, at_out.y - at_out.x, absf(inner))


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	var menu: DebugMenu = main.find_child("DebugMenu", true, false)
	var player: CharacterMotor = main.find_child("Player", true, false)
	var brain: VillagerBrain = get_first_node_in_group(&"villager_brain")
	brain.set_mode(VillagerBrain.Mode.STATIC)
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	var villager := brain.get_parent() as CharacterMotor
	var cam := player.get_viewport().get_camera_3d()
	var rows := float((main as PixelDisplay).target_rows)  # the picture's rows on any screen
	var px := cam.size / rows  # metres a screen pixel covers
	var toward := cam.global_basis.z
	for who: CharacterMotor in [player, villager]:
		who.facing_yaw = atan2(-toward.x, -toward.z)
	for i in 60: await physics_frame

	print("Cheery eyes at the game's pixel size (%.0f rows, %.3f m a pixel)" % [rows, px])
	for who: CharacterMotor in [player, villager]:
		var label := "the Imp" if who == player else "the villager"
		for mi in who.visual.find_children("*", "MeshInstance3D", true, false):
			var eyes := eyes_on_screen(mi, &"cheery", cam, px)
			if eyes.is_empty():
				continue
			var trails := eyes_on_screen(mi, &"spin_smear", cam, px)
			if not trails.is_empty():
				var width := minf(band(trails[0]).z, band(trails[1]).z)
				check(width >= 10.0, "%s's spinning eyes sweep at least ten pixels each (%.2f px)" % [label, width])
			else:
				check(false, label + " has no spin trails")
			var a := band(eyes[0])
			var b := band(eyes[1])
			print("    %s: thinnest %.2f / %.2f px, hollow %.2f / %.2f px, width %.2f / %.2f px" % [label, a.x, b.x, a.y, b.y, a.z, b.z])
			check(minf(a.x, b.x) >= 1.8, "%s's smize is about two pixels thick all along (%.2f px)" % [label, minf(a.x, b.x)])
			check(minf(a.y, b.y) >= 2.0, "and arches over a hollow two pixels or more deep (%.2f px)" % minf(a.y, b.y))
			check(absf(a.x - b.x) < 0.3 and absf(a.y - b.y) < 0.3 and absf(a.z - b.z) < 0.3, "both eyes match")
			var gap := INF
			for p in eyes[0]:
				for q in eyes[1]:
					gap = minf(gap, absf(p.x - q.x))
			check(gap >= 2.0, "and stay two pixels or more apart (%.2f px)" % gap)

	print("Subjugated eyes (villagers only): drifted apart, lids sloping down outward")
	player.visual.set(&"subjugated", true)
	check(not player.visual.get(&"subjugated"), "the Imp can't be subjugated")
	for who: CharacterMotor in [villager]:
		var label := "the Imp" if who == player else "the villager"
		for mi in who.visual.find_children("*", "MeshInstance3D", true, false):
			var eyes := eyes_on_screen(mi, &"subjugated", cam, px)
			var plain := eyes_on_screen(mi, &"annoyed", cam, px)  # moves nothing sideways
			if eyes.is_empty() or plain.is_empty():
				continue
			var a := slant(eyes[0])
			var b := slant(eyes[1])
			var drift := minf(a.z - slant(plain[0]).z, b.z - slant(plain[1]).z)
			print("    %s: lid drops %.2f / %.2f px, outside end %.2f / %.2f px tall, drifted %.2f px" % [label, a.x, b.x, a.y, b.y, drift])
			check(minf(a.x, b.x) >= 2.0, "%s's lids slope down from inside to outside (%.2f px)" % [label, minf(a.x, b.x)])
			check(minf(a.y, b.y) >= 2.0, "and the outside end stays two pixels or more tall (%.2f px)" % minf(a.y, b.y))
			check(drift >= 3.0, "the eyes drift far apart, mindless (%.2f px each)" % drift)
			check(absf(a.x - b.x) < 0.3 and absf(a.y - b.y) < 0.3, "both eyes match")

	print("No blinking during an emotion")
	for who: CharacterMotor in [player, villager]:
		var label := "the Imp" if who == player else "the villager"
		var bl: Blinker = who.visual.blinker
		bl.every = Vector2(0.3, 0.5)  # blink often, so a slip shows
		bl._wait = 0.3
		var setters := {
			"cheery": func(on: bool) -> void: (menu.set_imp_cheery if who == player else menu.set_villager_cheery).call(on),
			"annoyed": func(on: bool) -> void: (menu.set_imp_annoyed if who == player else menu.set_villager_annoyed).call(on),
		}
		if who == villager:
			setters["scowl"] = func(on: bool) -> void: menu.set_villager_scowl(on)
			setters["subjugated"] = func(on: bool) -> void: menu.set_villager_subjugated(on)
		for emotion: String in setters:
			setters[emotion].call(true)
			for i in 30: await physics_frame  # eased in (a blink under way finishes)
			var c0 := bl.count
			var shut := 0.0
			for i in 180:
				bl.blink()  # a head whip asks for one too
				await physics_frame
				shut = maxf(shut, bl.amount)
			check(bl.count == c0 and shut < 0.5, "%s doesn't blink while %s (%d blinks in 3 s, eyes at most %.2f shut)" % [label, emotion, bl.count - c0, shut])
			setters[emotion].call(false)
			for i in 30: await physics_frame
			c0 = bl.count
			for i in 60: await physics_frame
			check(bl.count > c0, "and blinks again once it passes")
	# The grump (scowl after a tantrum) is an emotion too.
	var pbl: Blinker = player.visual.blinker
	var rag := player.find_child("Ragdoll", true, false)
	rag.get_grumpy(5.0)
	for i in 30: await physics_frame
	var g0 := pbl.count
	for i in 120: await physics_frame
	check(pbl.count == g0, "the Imp doesn't blink while grumpy")
	rag.get_grumpy(0.0)

	print("face keys: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures else 0)
