extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_lighting.gd.
## The lighting rig puts each preset on the range's environment, sun and lamps
## without editing the level's saved resources, and the debug menu switches
## between them. Presets light the scene (a strong warm or white key over a
## cool fill) rather than grade it.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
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
	check(rig != null and rig.preset.resource_path.ends_with("noon.tres"), "the range starts at noon")
	check(absf(sun.rotation_degrees.x + rig.preset.sun_elevation) < 0.1 and absf(sun.rotation_degrees.y - rig.preset.sun_heading) < 0.1, "the sun stands where noon puts it")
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
	var presets := DebugMenu.lighting_presets()
	check(presets.size() == 4, "four reference looks (%d)" % presets.size())
	for path in presets:
		var p: LightingPreset = load(path)
		menu.set_lighting(path)
		await process_frame
		var ok := env.fog_light_color.is_equal_approx(p.fog_color) and is_equal_approx(env.ambient_light_energy, p.ambient_energy) \
				and sun.light_color.is_equal_approx(p.sun_color) and is_equal_approx(sun.light_energy, p.sun_energy) \
				and absf(sun.rotation_degrees.x + p.sun_elevation) < 0.1 and absf(sun.rotation_degrees.y - p.sun_heading) < 0.1 \
				and env.volumetric_fog_enabled == (p.haze > 0.0) \
				and is_equal_approx(rig.mist.amount, p.mist) and rig.mist.color.is_equal_approx(p.mist_color) \
				and rig.mist.visible == (p.mist > 0.0 and p.mist_opacity > 0.0)
		check(ok and not p.title.is_empty() and not p.notes.is_empty(), "%s: applied, titled and described" % p.title)
		var outline := cam.get_node("ScreenOutline").material_override as ShaderMaterial
		check(is_equal_approx(outline.get_shader_parameter("fog_end"), p.fog_end), "%s: the outline fades with its fog" % p.title)
		check(not env.adjustment_enabled and env.tonemap_mode == saved_env.tonemap_mode, "%s: grading stays neutral" % p.title)
		var key := p.sun_color.get_luminance() * p.sun_energy
		var fill := p.ambient_color.get_luminance() * p.ambient_energy
		check(key >= 2.0 * fill, "%s: the sun or moon outshines the fill (%.2f to %.2f)" % [p.title, key, fill])
		check(p.ambient_color.b > p.ambient_color.r, "%s: the shade is cool" % p.title)
		if p.sun_elevation > 45.0 and p.practicals == 0.0:
			check(p.sun_color.s < 0.1, "%s: a high sun is near white (saturation %.2f)" % [p.title, p.sun_color.s])
		check(is_equal_approx(rig.clouds, p.clouds), "%s: clouds %.1f" % [p.title, p.clouds])
		check(is_equal_approx(lantern.lit, p.practicals) and lantern.light.visible == (p.practicals > 0.0) \
				and is_equal_approx(lantern.light.light_energy, lantern.light_energy * p.practicals), "%s: lanterns lit %.1f" % [p.title, p.practicals])
	var edges := [0.0, 0.2, 0.5, 0.7, 1.0].map(func(c: float) -> float: return rig.cloud_edge(c))
	check(edges[0] < 0.0 and edges[4] > 1.0 and edges[1] > 0.0 and edges[1] < edges[2] and edges[2] < edges[3] and edges[3] < 1.0,
			"more cloud cuts the clouds from more of their noise (%s)" % str(edges))
	check(saved_env.fog_light_color.is_equal_approx(saved_fog) and env != saved_env, "the level's saved environment is untouched")
	print("Lighting: %d failing" % failures)
	quit(1 if failures else 0)
