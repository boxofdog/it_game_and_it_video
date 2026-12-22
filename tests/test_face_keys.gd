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


## Screen up in the head mesh's frame (which faces +Z), from the game camera's pitch.
func _screen_up(cam: Camera3D) -> Vector3:
	var pitch := asin(clampf(cam.global_basis.z.y, -1.0, 1.0))
	return Vector3(0, cos(pitch), -sin(pitch))


## The screen bounds (pixels) of each of a material's two disks (left, right)
## in the requested key, or [] if the mesh lacks it.
func disk_on_screen(mi: MeshInstance3D, mat_name: String, cam: Camera3D, px: float, key := &"subjugated") -> Array:
	var mesh := mi.mesh as ArrayMesh
	var k: int = mi.find_blend_shape_by_name(key) if mesh else -1
	if k < 0:
		return []
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if mat == null or mat.resource_name != mat_name:
			continue
		var shape: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[k][Mesh.ARRAY_VERTEX]
		var size := mi.global_transform.basis.get_scale().x / px
		var screen_up := _screen_up(cam)
		var sides := [PackedVector2Array(), PackedVector2Array()]
		# A long trail can cross the nose. Use the undeformed side.
		var base: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for i in shape.size():
			var v := shape[i]
			sides[1 if base[i].x > 0.0 else 0].append(Vector2(v.x, -v.dot(screen_up)) * size)
		return [_bounds(sides[0]), _bounds(sides[1])]
	return []


## How far from round each of a material's two disks is on the model itself
## (in the "subjugated" key): (farthest rim point from its centre / nearest) - 1,
## worst eye. Round on the model is round from any side.
func disk_out_of_round(mi: MeshInstance3D, mat_name: String) -> float:
	var mesh := mi.mesh as ArrayMesh
	var k: int = mi.find_blend_shape_by_name(&"subjugated") if mesh else -1
	if k < 0:
		return INF
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if mat == null or mat.resource_name != mat_name:
			continue
		var shape: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[k][Mesh.ARRAY_VERTEX]
		var worst := 0.0
		for side in 2:
			var pts := PackedVector3Array()
			for v in shape:
				if (v.x > 0.0) == (side == 1):
					pts.append(v)
			var c := Vector3.ZERO
			for p in pts:
				c += p
			c /= pts.size()
			var far := 0.0
			for p in pts:
				far = maxf(far, p.distance_to(c))
			var near := INF
			for p in pts:
				var r := p.distance_to(c)
				if r > far * 0.75:  # the rim (the inner ring sits at half)
					near = minf(near, r)
			worst = maxf(worst, far / near - 1.0)
		return worst
	return INF


## The "sub_wince" key over "subjugated", for a disk material: (how far one
## eye's bottom rises, as a share of its height; the same for the other eye;
## where that eye's new bottom sits, as a share of the white's height up from
## the white's open bottom). Heights up the screen, as the game camera sees it.
func _wince(mi: MeshInstance3D, mat_name: String, cam: Camera3D) -> Vector3:
	var mesh := mi.mesh as ArrayMesh
	var ks: int = mi.find_blend_shape_by_name(&"subjugated")
	var kw: int = mi.find_blend_shape_by_name(&"sub_wince")
	if ks < 0 or kw < 0:
		return Vector3(-1, -1, -1)
	var up := _screen_up(cam)
	var white_low := [INF, INF]
	var white_high := [-INF, -INF]
	for s in mesh.get_surface_count():  # the white's own extent, open
		var m := mesh.surface_get_material(s)
		if m and m.resource_name == "Char_SubEye":
			for v in mesh.surface_get_blend_shape_arrays(s)[ks][Mesh.ARRAY_VERTEX]:
				var side := 1 if v.x > 0.0 else 0
				white_low[side] = minf(white_low[side], v.dot(up))
				white_high[side] = maxf(white_high[side], v.dot(up))
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m == null or m.resource_name != mat_name:
			continue
		var base: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var open: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[ks][Mesh.ARRAY_VERTEX]
		var shut: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[kw][Mesh.ARRAY_VERTEX]
		var low_open := [INF, INF]
		var low_shut := [INF, INF]
		for i in base.size():
			var side := 1 if open[i].x > 0.0 else 0
			low_open[side] = minf(low_open[side], open[i].dot(up))
			low_shut[side] = minf(low_shut[side], (open[i] + shut[i] - base[i]).dot(up))
		var rise := [0.0, 0.0]
		for side in 2:
			rise[side] = (low_shut[side] - low_open[side]) / (white_high[side] - white_low[side])
		var one := 1 if rise[1] > rise[0] else 0
		return Vector3(rise[one], rise[1 - one], (low_shut[one] - white_low[one]) / (white_high[one] - white_low[one]))
	return Vector3(-1, -1, -1)


## Under the "sub_blink" key, how tall each eye's `mat_name` disk is next to
## open (subjugated), the taller of the two eyes (screen up, as in _wince).
func _shut_share(mi: MeshInstance3D, mat_name: String, cam: Camera3D) -> float:
	var mesh := mi.mesh as ArrayMesh
	var ks: int = mi.find_blend_shape_by_name(&"subjugated")
	var kb: int = mi.find_blend_shape_by_name(&"sub_blink")
	if ks < 0 or kb < 0:
		return -1.0
	var up := _screen_up(cam)
	var worst := 0.0
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m == null or m.resource_name != mat_name:
			continue
		var base: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var open: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[ks][Mesh.ARRAY_VERTEX]
		var shut: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[kb][Mesh.ARRAY_VERTEX]
		for side in 2:
			var o := Vector2(INF, -INF)
			var c := Vector2(INF, -INF)
			for i in base.size():
				if (open[i].x > 0.0) != (side == 1):
					continue
				var h := open[i].dot(up)
				var hs := (open[i] + shut[i] - base[i]).dot(up)
				o = Vector2(minf(o.x, h), maxf(o.y, h))
				c = Vector2(minf(c.x, hs), maxf(c.y, hs))
			worst = maxf(worst, (c.y - c.x) / (o.y - o.x))
	return worst


func _bounds(pts: PackedVector2Array) -> Rect2:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


## Whether a material is a flat, unlit `color` (all emission, no lit base),
## at least `energy` strong.
func _flat(mi: MeshInstance3D, mat_name: String, color: Color, energy := 1.0) -> bool:
	var mesh := mi.mesh as ArrayMesh
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s) as StandardMaterial3D
		if mat and mat.resource_name == mat_name:
			var e := mat.emission
			return mat.emission_enabled and mat.albedo_color.v < 0.02 and mat.emission_energy_multiplier >= energy \
				and absf(e.r - color.r) < 0.03 and absf(e.g - color.g) < 0.03 and absf(e.b - color.b) < 0.03
	return false


## Whether, in the "subjugated" key, the dark eye pills shrink well inside the head.
func _pill_hidden(mi: MeshInstance3D) -> bool:
	var mesh := mi.mesh as ArrayMesh
	var k: int = mi.find_blend_shape_by_name(&"subjugated")
	for s in mesh.get_surface_count():
		var mat := mesh.surface_get_material(s)
		if mat == null or not mat.resource_name.begins_with("Char_Eyes"):
			continue
		var base: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var shape: PackedVector3Array = mesh.surface_get_blend_shape_arrays(s)[k][Mesh.ARRAY_VERTEX]
		var spread_before := 0.0
		var spread_after := 0.0
		for side in 2:  # each eye on its own (both share the surface)
			var cb := Vector3.ZERO
			var ca := Vector3.ZERO
			var n := 0
			for i in base.size():
				if (base[i].x > 0.0) == (side == 1):
					cb += base[i]
					ca += shape[i]
					n += 1
			cb /= maxf(1, n)
			ca /= maxf(1, n)
			for i in base.size():
				if (base[i].x > 0.0) == (side == 1):
					spread_before = maxf(spread_before, base[i].distance_to(cb))
					spread_after = maxf(spread_after, shape[i].distance_to(ca))
		return spread_after < spread_before * 0.3
	return false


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
		var screen_up := _screen_up(cam)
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

	print("Wide eyes pop, sad lids droop at the outer corners")
	for who: CharacterMotor in [player, villager]:
		var label := "the Imp" if who == player else "the villager"
		for mi in who.visual.find_children("*", "MeshInstance3D", true, false):
			var wide := eyes_on_screen(mi, &"wide", cam, px)
			var sad := eyes_on_screen(mi, &"sad", cam, px)
			var level := eyes_on_screen(mi, &"annoyed", cam, px)
			if wide.is_empty() or sad.is_empty() or level.is_empty():
				continue
			var l := _bounds(wide[0])
			var r := _bounds(wide[1])
			var plain := _bounds(level[0])  # the annoyed lid leaves the width alone
			check(l.size.x > 1.4 * plain.size.x and minf(l.size.x, r.size.x) >= 7.0 and r.position.x - l.end.x >= 2.0,
				"%s's eyes pop to %.1f px wide from %.1f, still %.1f px apart" % [label, l.size.x, plain.size.x, r.position.x - l.end.x])
			var slants := []
			for side in 2:
				var box := _bounds(sad[side])
				var tops := [column(sad[side], lerpf(box.position.x, box.end.x, 0.2)), column(sad[side], lerpf(box.position.x, box.end.x, 0.8))]
				# Screen heights count down; his nose is to the right of the left eye.
				slants.append((tops[0].x - tops[1].x) * (1.0 if side == 0 else -1.0))
			check(slants.min() >= 2.0 and absf(slants[0] - slants[1]) < 0.3, "sad, their lids fall %.1f px from the nose outward, both alike" % slants.min())

	print("Rubbing his cheek squeezes the eye on that side")
	for who: CharacterMotor in [player, villager]:
		var label := "the Imp" if who == player else "the villager"
		var bl: Blinker = who.visual.blinker
		for mi in who.visual.find_children("*", "MeshInstance3D", true, false):
			var eyes := eyes_on_screen(mi, &"squint_r", cam, px)
			if eyes.is_empty():
				continue
			var right := _bounds(eyes[0])  # his right is the mesh's -X
			var open := _bounds(eyes[1])
			check(right.size.y >= 2.5 and right.size.y < 0.6 * open.size.y,
				"%s's right eye narrows to %.1f px tall, his left stays %.1f" % [label, right.size.y, open.size.y])
		for i in 30: await physics_frame
		who.visual.play_action(&"fidget_scratch")
		bl.every = Vector2(0.3, 0.5)  # blink often, so a slip shows
		bl._wait = 0.3
		for i in 60: await physics_frame
		var c0 := bl.count
		var least := 1.0
		for i in 120:
			await physics_frame
			least = minf(least, bl.squint_r)
		check(least == 1.0 and bl.count == c0, "%s holds it all through the rub, without blinking" % label)
		for i in 90: await physics_frame
		check(bl.squint_r == 0.0, "and opens it after")

	print("Subjugated eyes (villagers only): perfect circles, pure white, purple outline, far apart")
	player.visual.set(&"subjugated", true)
	check(not player.visual.get(&"subjugated"), "the Imp can't be subjugated")
	var found := false
	for mi in villager.visual.find_children("*", "MeshInstance3D", true, false):
		var white := disk_on_screen(mi, "Char_SubEye", cam, px)
		var ring := disk_on_screen(mi, "Char_SubEyeRing", cam, px)
		var plain := eyes_on_screen(mi, &"annoyed", cam, px)  # where the eyes normally sit
		if white.is_empty() or ring.is_empty():
			continue
		found = true
		var pills := eyes_on_screen(mi, &"splay", cam, px)
		var streaks := disk_on_screen(mi, "Char_SubEyeRing", cam, px, &"spin_ring")
		if plain.is_empty() or pills.is_empty() or streaks.is_empty():
			check(false, "missing freeze or spin eye geometry")
			continue
		for side in 2:
			var pill := _bounds(pills[side])
			var spread := absf(pill.get_center().x) - absf(_bounds(plain[side]).get_center().x)
			check(spread > 2.5 and pill.size.y > 1.5 * pill.size.x,
				"dark eye stays tall and moves outward %.2f px" % spread)
			check(streaks[side].size.x > ring[side].size.x + 4.0, "purple rim streaks before settling")
		var round_worst := 0.0
		var outline := INF
		var size := INF
		var drift := INF
		for side in 2:
			var w: Rect2 = white[side]
			var r: Rect2 = ring[side]
			round_worst = maxf(round_worst, absf(w.size.x / w.size.y - 1.0))
			size = minf(size, minf(w.size.x, w.size.y))
			outline = minf(outline, minf(w.position.x - r.position.x, r.end.x - w.end.x))
			outline = minf(outline, minf(w.position.y - r.position.y, r.end.y - w.end.y))
			var pill := _bounds(plain[side])
			drift = minf(drift, absf(w.get_center().x) - absf(pill.get_center().x))
		print("    the villager: white %.1f px across, %.0f%% off round, outline %.2f px, drifted %.2f px" % [size, round_worst * 100.0, outline, drift])
		var teardrop := maxf(disk_out_of_round(mi, "Char_SubEye"), disk_out_of_round(mi, "Char_SubEyeRing"))
		print("    on the model: rim %.1f%% from round; on screen %.0f%% wide-to-tall" % [teardrop * 100.0, round_worst * 100.0])
		check(teardrop < 0.02, "each eye a true circle on the head, no teardrop (rim %.1f%% from round)" % (teardrop * 100.0))
		check(round_worst < 0.35, "and still reads round-ish from the game camera (%.0f%% wide-to-tall)" % (round_worst * 100.0))
		check(size >= 4.0, "big enough to read (%.1f px across at the narrowest)" % size)
		check(outline >= 1.0, "ringed by a purple outline a pixel or more wide (%.2f px)" % outline)
		check(drift >= 2.5, "drifted far apart, mindless (%.2f px each)" % drift)
		check(_flat(mi, "Char_SubEye", Color.WHITE, 4.0) and _flat(mi, "Char_SubEyeRing", Color(0.46, 0.2, 0.66)),
			"stark pure white (glowing past the tonemapper), outlined in the Imp's purple, unlit")
		check(_pill_hidden(mi), "the dark eyes sink out of sight under them")
		var w := _wince(mi, "Char_SubEye", cam)
		var wr := _wince(mi, "Char_SubEyeRing", cam)
		print("    wince: one eye's white rises %.0f%% from the bottom (other %.0f%%), the outline still %.0f%% of the white below it" % [w.x * 100.0, w.y * 100.0, (w.z - wr.z) * 100.0])
		check(w.x > 0.4 and w.x < 0.6 and w.y < 0.01, "one eye twitches half-closed from the bottom, the other doesn't (%.0f%%, %.0f%%)" % [w.x * 100.0, w.y * 100.0])
		check(wr.z < w.z - 0.05, "its lid keeps a purple edge")
		var white_shut := _shut_share(mi, "Char_SubEye", cam)
		var ring_shut := _shut_share(mi, "Char_SubEyeRing", cam)
		check(white_shut >= 0.0 and white_shut < 0.05 and ring_shut > 0.05 and ring_shut < 0.3,
			"they blink shut: the white gone (%.0f%% of its height), a purple slit left (%.0f%%)" % [white_shut * 100.0, ring_shut * 100.0])
	check(found, "the villager has the subjugated eyes")

	print("No blinking during an emotion")
	# (An idle sneeze or cheek scratch of his own shuts or squints his eyes.)
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	for who: CharacterMotor in [player, villager]:
		var label := "the Imp" if who == player else "the villager"
		var bl: Blinker = who.visual.blinker
		bl.every = Vector2(0.3, 0.5)  # blink often, so a slip shows
		bl._wait = 0.3
		var setters := {
			"cheery": func(on: bool) -> void: (menu.set_imp_cheery if who == player else menu.set_villager_cheery).call(on),
			"annoyed": func(on: bool) -> void: (menu.set_imp_annoyed if who == player else menu.set_villager_annoyed).call(on),
			"wide": func(on: bool) -> void: (menu.set_imp_wide if who == player else menu.set_villager_wide).call(on),
			"sad": func(on: bool) -> void: (menu.set_imp_sad if who == player else menu.set_villager_sad).call(on),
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
