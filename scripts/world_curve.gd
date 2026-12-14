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
## banded light), and a second pass draws a dark outline. Big surfaces opt out
## of the outline with a "no_outline" metadata entry on their material.

const CURVED_SHADER := preload("res://shaders/world_curved.gdshader")
const OUTLINE_SHADER := preload("res://shaders/world_outline.gdshader")

## Bent geometry can land somewhere its original bounding box wasn't, so give
## the renderer some slack before it decides something is off-screen.
const EXTRA_CULL_MARGIN := 8.0

var _cache: Dictionary = {}  # original material -> curved ShaderMaterial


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
	geo.material_override = curved(geo.material_override)

	if geo is CSGShape3D and "material" in geo:
		geo.set("material", curved(geo.get("material")))
	elif geo is MeshInstance3D:
		var mi := geo as MeshInstance3D
		if mi.mesh:
			for i in mi.mesh.get_surface_count():
				var mat := mi.get_surface_override_material(i)
				if mat == null:
					mat = mi.mesh.surface_get_material(i)
				mi.set_surface_override_material(i, curved(mat))


## Returns the curved version of a material (shared, so it's only made once).
func curved(mat: Material) -> Material:
	if not mat is BaseMaterial3D:
		return mat  # null, already a shader, or something exotic: leave alone
	if _cache.has(mat):
		return _cache[mat]

	var src := mat as BaseMaterial3D
	var out := ShaderMaterial.new()
	out.shader = CURVED_SHADER
	out.set_shader_parameter("albedo", src.albedo_color)
	if src.albedo_texture:
		out.set_shader_parameter("albedo_texture", src.albedo_texture)
	out.set_shader_parameter("uv1_scale", src.uv1_scale)
	out.set_shader_parameter("uv1_offset", src.uv1_offset)
	out.set_shader_parameter("roughness", src.roughness)
	out.set_shader_parameter("specular", src.metallic_specular)
	out.set_shader_parameter("use_vertex_color", src.vertex_color_use_as_albedo)
	out.set_shader_parameter("occlusion_fade", src.get_meta("occlusion_fade", false))
	out.set_shader_parameter("alpha_scissor", src.alpha_scissor_threshold if src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.5)
	if src.emission_enabled:
		out.set_shader_parameter("emission", src.emission)
		out.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
	if not src.get_meta("no_outline", false):
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
		outline.set_shader_parameter("occlusion_fade", src.get_meta("occlusion_fade", false))
		out.next_pass = outline
	_cache[mat] = out
	return out
