extends Node
## Autoload: makes everything in the game bend around the "tiny globe".
##
## Watches every node that enters the scene tree and swaps any
## StandardMaterial3D on it for an equivalent world_curved shader material.
## That means you (and Blockbench imports) can keep using normal materials in
## the editor, where the world stays flat and easy to build in, and the curve
## only appears when the game runs.
##
## To keep something flat (e.g. a UI-ish 3D element), give the node a
## metadata entry called "no_curve" set to true.
##
## The curved shader also gives the game its low-poly toon look (flat facets,
## banded light). Outlines come two ways:
##  - Characters (anything under a CharacterMotor or CharacterVisual), and any
##    node with a "hull_outline" metadata entry (on it or a parent), keep a hull
##    outline: a second pass per material, so it can be coloured per part (his
##    void bits purple, his coat dark). They mark the stencil, and so does an
##    invisible shell a few pixels bigger (outline_mask.gdshader), which keeps
##    the world outline from drawing a second line round them: characters are
##    off limits to it.
##  - Everything else is outlined by the camera's screen-space pass (see
##    screen_outline.gdshader), which follows the finished picture, so a
##    building made of several pieces gets one clean outline along its real
##    silhouette and creases.

const CURVED_SHADER := preload("res://shaders/world_curved.gdshader")
const CURVED_HULL_SHADER := preload("res://shaders/world_curved_hull.gdshader")
const OUTLINE_SHADER := preload("res://shaders/world_outline.gdshader")
const MASK_SHADER := preload("res://shaders/outline_mask.gdshader")

## Bent geometry can land somewhere its original bounding box wasn't, so give
## the renderer some slack before it decides something is off-screen.
const EXTRA_CULL_MARGIN := 8.0

var _cache: Dictionary = {}  # [original material, hull] -> curved ShaderMaterial


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(node: Node) -> void:
	apply_to(node)


## Curves one node's materials. Called automatically for every node that enters
## the tree; call it yourself after swapping a mesh on a node that's already in it.
func apply_to(node: Node) -> void:
	if not node is GeometryInstance3D or node.get_meta("no_curve", false):
		return
	var geo := node as GeometryInstance3D
	geo.extra_cull_margin = maxf(geo.extra_cull_margin, EXTRA_CULL_MARGIN)
	var hull := wants_hull(geo)
	if hull:
		geo.set_instance_shader_parameter("floor_offset", floor_offset_for(geo))
	if geo.material_override:
		var c := curved(geo.material_override, hull)
		if c != geo.material_override:
			geo.material_override = c

	if geo is CSGShape3D and "material" in geo:
		var mat = geo.get("material")
		if mat:
			var c := curved(mat, hull)
			if c != mat:
				geo.set("material", c)
	elif geo is MeshInstance3D:
		var mi := geo as MeshInstance3D
		if mi.mesh:
			for i in mi.mesh.get_surface_count():
				var mat := mi.get_surface_override_material(i)
				if mat == null:
					mat = mi.mesh.surface_get_material(i)
				if mat:
					var c := curved(mat, hull)
					if c != mat:
						mi.set_surface_override_material(i, c)


## Whether a node keeps the per-material hull outline (see above).
func wants_hull(node: Node) -> bool:
	var n := node
	while n:
		if n is CharacterMotor or n is CharacterVisual or n.get_meta("hull_outline", false):
			return true
		n = n.get_parent()
	return false


## Where a hull-outlined node's floor is, below its origin (world metres):
## for any part of a character, the character's feet (its motor's origin), so
## a coat, collar or hat hugs the ground he stands on, not its own lowest
## point; for a prop, its own lowest point (see below).
func floor_offset_for(geo: GeometryInstance3D) -> float:
	var n: Node = geo
	while n:
		if n is CharacterMotor:
			return (n as Node3D).global_position.y - geo.global_position.y
		n = n.get_parent()
	return _lowest_point(geo)


## How far below its origin a node's lowest point sits, in world metres, so
## the hull outline hugs the floor there and not at a mid-air origin.
func _lowest_point(geo: GeometryInstance3D) -> float:
	var box := geo.get_aabb()
	var basis := geo.global_basis
	var low := INF
	for i in 8:
		low = minf(low, (basis * box.get_endpoint(i)).y)
	return low if low < INF else 0.0


## The invisible shell that keeps the world outline off a character (shared).
var _mask_mat: ShaderMaterial
func _mask() -> ShaderMaterial:
	if _mask_mat == null:
		_mask_mat = ShaderMaterial.new()
		_mask_mat.shader = MASK_SHADER
		_mask_mat.render_priority = -128  # just before the world outline (-127)
	return _mask_mat


## Returns the curved version of a material (shared, so it's only made once).
## With `hull`, it marks the stencil and carries the hull outline pass.
func curved(mat: Material, hull := false) -> Material:
	if not mat is BaseMaterial3D:
		return mat  # null, already a shader, or something exotic: leave alone
	var key := [mat, hull]
	if _cache.has(key):
		return _cache[key]

	var src := mat as BaseMaterial3D
	var out := ShaderMaterial.new()
	out.shader = CURVED_HULL_SHADER if hull else CURVED_SHADER
	out.set_shader_parameter("albedo", src.albedo_color)
	if src.albedo_texture:
		out.set_shader_parameter("albedo_texture", src.albedo_texture)
	out.set_shader_parameter("uv1_scale", src.uv1_scale)
	out.set_shader_parameter("uv1_offset", src.uv1_offset)
	out.set_shader_parameter("roughness", src.roughness)
	out.set_shader_parameter("specular", src.metallic_specular)
	out.set_shader_parameter("use_vertex_color", src.vertex_color_use_as_albedo)
	out.set_shader_parameter("terrain_dew", src.get_meta("terrain_dew", false))
	out.set_shader_parameter("occlusion_fade", src.get_meta("occlusion_fade", false))
	out.set_shader_parameter("alpha_scissor", src.alpha_scissor_threshold if src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.5)
	if src.emission_enabled:
		out.set_shader_parameter("emission", src.emission)
		out.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
	if hull:
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
		outline.set_shader_parameter("occlusion_fade", src.get_meta("occlusion_fade", false))
		outline.next_pass = _mask()
		out.next_pass = outline
	_cache[key] = out
	return out
