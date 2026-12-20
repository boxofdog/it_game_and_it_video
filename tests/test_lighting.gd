extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_lighting.gd.
## Replace --headless with --rendering-driver vulkan --disable-render-loop
## to check the rendered toon transitions and foot shadows as well.
## The lighting rig follows the world clock through the day cycle, putting
## each look on the range's environment, sun and lamps without editing the
## level's saved resources; the debug menu's clock drives it. Looks light the
## scene (a strong warm or white key over a cool fill) rather than grade it,
## and keep to the owner's day: a blanket of cloud from late night to 10:00,
## burnt off by early afternoon;
## mist only at night and early morning, the sun crossing east to west, dusk
## from gold to purple, lamps at night.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


# Isolate the world shader from shadows, textures, fog and the terrain checker.
# A flat face should brighten as one through both toon transitions.
func _flat_sun() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(32, 32)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = view.size.x * ProjectSettings.get_setting("shader_globals/pixel_world_size").value
	camera.position = Vector3.UP
	camera.rotation_degrees.x = -90
	view.add_child(camera)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/world_curved.gdshader")
	mat.set_shader_parameter("albedo", Color(0.5, 0.5, 0.5))
	ground.material_override = mat
	view.add_child(ground)
	var sun := DirectionalLight3D.new()
	view.add_child(sun)
	var previous := -1
	for angle in [7, 8, 30, 33, 36]:
		sun.rotation_degrees.x = -angle
		await process_frame
		RenderingServer.force_draw(false)
		var image := view.get_texture().get_image()
		var lo := 255
		var hi := 0
		for y in range(8, 24):
			for x in range(8, 24):
				var red := image.get_pixel(x, y).r8
				lo = mini(lo, red)
				hi = maxi(hi, red)
		check(hi - lo <= 2 and lo > previous, "sun at %d degrees lights the plane evenly (%d..%d)" % [angle, lo, hi])
		previous = hi
	# At the same angle the character shader should alternate distinct shades.
	mat.shader = preload("res://shaders/world_curved_hull.gdshader")
	sun.rotation_degrees.x = -33
	await process_frame
	RenderingServer.force_draw(false)
	var pixels := view.get_texture().get_image()
	var contrast := 0
	for y in range(14, 18):
		for x in range(14, 18):
			contrast += absi(pixels.get_pixel(x, y).r8 - pixels.get_pixel(x + 1, y).r8)
	check(contrast / 16.0 >= 16.0, "character band has distinct adjacent pixels (%.1f levels)" % (contrast / 16.0))
	view.queue_free()


# Toggle only the body caster, keeping the coat, terrain and pose identical.
# The lower-detail shadow mesh can lose both legs while still casting a head.
func _peg_shadows(player: CharacterMotor, cam: Camera3D, clock: WorldClock) -> void:
	var body := player.visual.find_child("Body", true, false) as MeshInstance3D
	var skel := body.get_parent() as Skeleton3D
	var view := cam.get_viewport()
	var casting := body.cast_shadow
	for minute in [1000, 1110]:
		clock.set_time(minute / 60, minute % 60)
		for i in 5: await process_frame
		RenderingServer.force_draw(false)
		var shadowed := view.get_texture().get_image()
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		RenderingServer.force_draw(false)
		var lit := view.get_texture().get_image()
		body.cast_shadow = casting
		var pixels_per_m := shadowed.get_height() / cam.size
		for foot in ["foot.L", "foot.R"]:
			var peg := skel.global_transform * skel.get_bone_global_pose(skel.find_bone(foot)).origin
			peg.y = player.global_position.y
			var at := cam.unproject_position(peg)
			var gap := INF
			for y in range(int(at.y) - 10, int(at.y) + 11):
				for x in range(int(at.x) - 10, int(at.x) + 11):
					if lit.get_pixel(x, y).r8 - shadowed.get_pixel(x, y).r8 > 15:
						gap = minf(gap, at.distance_to(Vector2(x + 0.5, y + 0.5)))
			check(gap <= pixels_per_m * 0.06, "%s: shadow reaches %s (%.1f pixels)" % [DayCycle.text_of(minute), foot, gap])


func _initialize() -> void:
	if DisplayServer.get_name() != "headless":
		await _flat_sun()
	var level := (load("res://scenes/levels/test_range.tscn") as PackedScene).instantiate()
	var saved_env: Environment = level.get_node("WorldEnvironment").environment
	var saved_fog := saved_env.fog_light_color
	level.free()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	var rig: LightingRig = get_first_node_in_group(LightingRig.GROUP)
	var menu: DebugMenu = main.find_child("DebugMenu", true, false)
	var env: Environment = rig.world_environment.environment
	var sun := rig.sun
	var cam: Camera3D = rig.get_viewport().get_camera_3d()
	var clock: WorldClock = root.get_node("GameState").clock
	var cycle := rig.day_cycle
	check(rig.following() and cycle != null, "the range's light follows the clock through the day cycle")
	var line := cycle.timeline()
	check(line.size() == cycle.keys.size() and line.size() >= 8, "every key is a time with a look (%d)" % line.size())
	var lantern: PracticalLight = main.find_child("Lantern", true, false)
	check(lantern != null and lantern.light and lantern.glass, "the range house has a lantern")

	print("Ground mist")
	var mist := rig.mist
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	check(mist.shells.size() == mist.layers and mist.shells.all(func(s: MeshInstance3D) -> bool: return s.mesh == grid.terrain_mesh_instance().mesh), "%d shells share the ground's mesh" % mist.layers)
	var heights := mist.shells.map(func(s: MeshInstance3D) -> float: return s.get_instance_shader_parameter(&"layer"))
	var uniforms := mist.material.shader.get_shader_uniform_list()
	check(uniforms.any(func(u: Dictionary) -> bool: return u.name == "shell_fraction"), "the mist shader compiles and exposes the shell fraction")
	var fraction: float = mist.material.get_shader_parameter(&"shell_fraction")
	check(is_equal_approx(fraction * mist.shells.size(), 1.0), "the shells share one column of mist")
	var sorted := heights.duplicate()
	sorted.sort()
	check(heights == sorted and heights[0] > 0.0 and heights[-1] < 1.0 and heights[0] != heights[-1], "stacked bottom to top")
	var player: CharacterMotor = main.find_child("Player", true, false)
	var villager: CharacterMotor = main.find_child("TestVillager", true, false)
	var touching := mist.contacts()
	check(touching.has(player.global_position) and touching.has(villager.global_position), "the Imp and the villager part it")
	var px := mist.trail_pixel(player.global_position)
	check(Rect2(Vector2.ZERO, Vector2(mist.trail.size)).has_point(px), "the Imp lands on the trail map (%s)" % px)
	check(mist.trail.size == Vector2i((grid.width * mist.trail_resolution), (grid.depth * mist.trail_resolution)), "the trail map covers the map at %d px/m" % mist.trail_resolution)
	player.visible = false
	check(not mist.contacts().has(player.global_position), "a hidden character doesn't")
	player.visible = true

	print("Ground dew")
	var terrain := grid.terrain_mesh_instance()
	var ground := terrain.get_active_material(0) as ShaderMaterial
	var water := terrain.get_active_material(1) as ShaderMaterial
	check(ground.shader.get_shader_uniform_list().any(func(u: Dictionary) -> bool: return u.name == "terrain_dew"), "the world shader compiles with terrain dew")
	check(ground.get_shader_parameter("terrain_dew") and not water.get_shader_parameter("terrain_dew"), "only terrain reads the dryness mask")
	var grass := grid._top_color(Vector2i.ZERO, WorldGrid.Kind.GRASS).a
	var forest := grid._top_color(Vector2i.ZERO, WorldGrid.Kind.FOREST).a
	check(grass < forest and forest < 1.0, "grass catches more dew than the forest floor")
	for kind in [WorldGrid.Kind.PATH, WorldGrid.Kind.SAND, WorldGrid.Kind.RAMP, WorldGrid.Kind.STAIRS, WorldGrid.Kind.WATER, WorldGrid.Kind.LAKE]:
		check(grid._top_color(Vector2i.ZERO, kind).a == 1.0, "%s stays free of dew" % WorldGrid.Kind.keys()[kind])

	print("The debug menu's clock drives the light")
	var buttons := menu.find_children("*", "Button", true, false)
	for key: Array in line:
		var minute: int = key[0]
		var p: LightingPreset = key[1]
		var stamp := "%02d:%02d" % [minute / 60, minute % 60]
		var found := buttons.filter(func(b: Button) -> bool: return b.text.begins_with(stamp))
		check(found.size() == 1, "%s: the menu has a button for %s" % [p.title, stamp])
		if found.is_empty():
			continue
		found[0].pressed.emit()
		for i in 2:  # the rig picks the new time up on its next frame
			await process_frame
		var ok := env.fog_light_color.is_equal_approx(p.fog_color) and is_equal_approx(env.ambient_light_energy, p.ambient_energy) \
				and sun.light_color.is_equal_approx(p.sun_color) and is_equal_approx(sun.light_energy, p.sun_energy) \
				and absf(sun.rotation_degrees.x + p.sun_elevation) < 0.1 and absf(sun.rotation_degrees.y - p.sun_heading) < 0.1 \
				and env.volumetric_fog_enabled == (p.haze > 0.0) \
				and is_equal_approx(rig.mist.amount, p.mist) and rig.mist.color.is_equal_approx(p.mist_color) \
				and rig.mist.visible == (p.mist > 0.0 and p.mist_opacity > 0.0)
		check(ok and not p.title.is_empty() and not p.notes.is_empty(), "%s: shown at %s, titled and described" % [p.title, stamp])
		var outline := cam.get_node("ScreenOutline").material_override as ShaderMaterial
		check(is_equal_approx(outline.get_shader_parameter("fog_end"), p.fog_end), "%s: the outline fades with its fog" % p.title)
		check(not env.adjustment_enabled and env.tonemap_mode == saved_env.tonemap_mode, "%s: grading stays neutral" % p.title)
		var key_light := p.sun_color.get_luminance() * p.sun_energy
		var fill := p.ambient_color.get_luminance() * p.ambient_energy
		if p.clouds < 1.0:  # under a full blanket the sky is the light
			check(key_light >= 2.0 * fill, "%s: where it breaks through, the sun or moon outshines the fill (%.2f to %.2f)" % [p.title, key_light, fill])
		check(p.ambient_color.b > p.ambient_color.r, "%s: the shade is cool" % p.title)
		if p.sun_elevation > 45.0 and p.practicals == 0.0:
			check(p.sun_color.s < 0.1, "%s: a high sun is near white (saturation %.2f)" % [p.title, p.sun_color.s])
		check(is_equal_approx(rig.clouds, p.clouds), "%s: clouds %.2f" % [p.title, p.clouds])
		check(is_equal_approx(lantern.lit, p.practicals) and lantern.light.visible == (p.practicals > 0.0) \
				and is_equal_approx(lantern.light.light_energy, lantern.light_energy * p.practicals), "%s: lanterns lit %.1f" % [p.title, p.practicals])

	print("Between keys the light drifts")
	clock.set_time(18, 30)
	for i in 2:
		await process_frame
	var golden := cycle.sample(18 * 60 + 30)
	var later := cycle.sample(19 * 60)
	clock.advance_minutes(30)
	for i in 2:
		await process_frame
	check(absf(sun.rotation_degrees.y - later.sun_heading) < 0.1 and later.sun_heading != golden.sun_heading,
			"half an hour on, the sun has moved on (heading %.1f to %.1f)" % [golden.sun_heading, sun.rotation_degrees.y])
	var before := clock.now()
	menu.set_day_lapse(true)
	for i in 30:
		await process_frame
	menu.set_day_lapse(false)
	check(clock.now() - before >= 8 * 60, "Day in a minute runs the clock on (%d clock minutes in 30 frames)" % ((clock.now() - before) / 60))

	print("The owner's day")
	var at := func(h: float) -> LightingPreset: return cycle.sample(h * 60.0)
	var mist_ok := true
	var overcast_ok := true
	var clear_ok := true
	var lamps_ok := true
	var sun_ok := true
	var dawn_ok := true
	var dew_ok := true
	for q in 96:
		var h := q / 4.0
		var p: LightingPreset = at.call(h)
		if h >= 10.0 and h <= 21.0 and p.mist > 0.0:
			mist_ok = false
		if h >= 1.0 and h <= 10.0 and p.clouds < 0.999:
			overcast_ok = false
		if h >= 12.5 and h <= 21.0 and p.clouds > 0.2:
			clear_ok = false
		if (h >= 10.0 and h <= 19.5 and p.practicals > 0.0) or ((h >= 21.0 or h <= 5.0) and p.practicals < 0.8):
			lamps_ok = false
		# Dawn is blue: the sky light, the shade and the mist.
		if h >= 5.0 and h <= 8.0 and (p.cloud_color.b - p.cloud_color.r < 0.15 \
				or p.ambient_color.b - p.ambient_color.r < 0.15 or p.mist_color.b <= p.mist_color.r):
			dawn_ok = false
		if (h >= 12.5 and h <= 21.0 and p.dew > 0.0) or (h >= 5.0 and h <= 8.0 and p.dew < 0.8):
			dew_ok = false
		if (h >= 6.25 and h <= 10.0 and p.sun_heading <= 0.0) or (h >= 14.0 and h <= 21.0 and p.sun_heading >= 0.0):
			sun_ok = false
	check(mist_ok and at.call(2.0).mist > 0.0 and at.call(6.5).mist > 0.0, "ground mist only at night and early morning")
	check(overcast_ok and clear_ok, "a blanket of cloud from late night to 10:00, burnt off by early afternoon")
	check(lamps_ok, "lanterns lit at night, out by day")
	check(dawn_ok, "dawn is blue: sky light, shade and mist")
	check(dew_ok, "dew at dawn, dry by the afternoon")
	check(sun_ok, "the sun rises in the east and sets in the west")
	var dusk := line.filter(func(k: Array) -> bool: return k[0] >= 18 * 60 and k[0] <= 22 * 60)
	var hues := dusk.map(func(k: Array) -> float:
		var h: float = k[1].sun_color.h
		return h - 1.0 if h > 0.5 else h)
	var falling := hues.size() >= 4
	for i in range(1, hues.size()):
		falling = falling and hues[i] < hues[i - 1]
	check(falling, "dusk goes gold, orange, pink, purple (sun hues %s)" % str(hues.map(func(h: float) -> int: return roundi(h * 360.0))))
	if DisplayServer.get_name() != "headless":
		await _peg_shadows(player, cam, clock)
	clock.reset()
	var edges := [0.0, 0.2, 0.5, 0.7, 1.0].map(func(c: float) -> float: return rig.cloud_edge(c))
	check(edges[0] < 0.0 and edges[4] > 1.0 and edges[1] > 0.0 and edges[1] < edges[2] and edges[2] < edges[3] and edges[3] < 1.0,
			"more cloud cuts the clouds from more of their noise (%s)" % str(edges))
	check(saved_env.fog_light_color.is_equal_approx(saved_fog) and env != saved_env, "the level's saved environment is untouched")
	print("Lighting: %d failing" % failures)
	quit(1 if failures else 0)
