class_name ConiferMesh
extends RefCounted
## Builds the placeholder Pacific Northwest fir: a trunk with stacked, drooping
## cone tiers. About 6.5 m tall before scaling. Swap for a Blockbench model
## whenever you like (see WorldGrid.tree_mesh).

const SIDES := 7
const TRUNK_COLOR := Color(0.32, 0.22, 0.16)
## (base height, tier height, radius, colour) from the bottom up
const TIERS := [
	[0.9, 2.5, 1.35, Color(0.13, 0.27, 0.20)],
	[2.2, 2.3, 1.08, Color(0.15, 0.31, 0.22)],
	[3.4, 2.1, 0.82, Color(0.17, 0.34, 0.24)],
	[4.5, 2.0, 0.55, Color(0.19, 0.37, 0.26)],
]


static func build() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	# Trunk
	for s in SIDES:
		var a0 := TAU * s / SIDES
		var a1 := TAU * (s + 1) / SIDES
		var p0 := Vector3(cos(a0), 0, sin(a0)) * 0.2
		var p1 := Vector3(cos(a1), 0, sin(a1)) * 0.2
		var up := Vector3(0, 1.4, 0)
		var n := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		_tri(verts, normals, colors, p0, p1 + up, p1, n, TRUNK_COLOR)
		_tri(verts, normals, colors, p0, p0 + up, p1 + up, n, TRUNK_COLOR)

	# Cone tiers; the rim gets a darker shade so the layers read clearly
	for tier in TIERS:
		var base_y: float = tier[0]
		var h: float = tier[1]
		var r: float = tier[2]
		var col: Color = tier[3]
		var tip := Vector3(0, base_y + h, 0)
		for s in SIDES:
			var a0 := TAU * s / SIDES
			var a1 := TAU * (s + 1) / SIDES
			var p0 := Vector3(cos(a0) * r, base_y, sin(a0) * r)
			var p1 := Vector3(cos(a1) * r, base_y, sin(a1) * r)
			var n := (p1 - p0).cross(tip - p0).normalized()
			if n.y < 0.0:
				n = -n
			_tri_cols(verts, normals, colors, p0, p1, tip, n, col.darkened(0.25), col.darkened(0.25), col)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _tri(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, a: Vector3, b: Vector3, d: Vector3, normal: Vector3, col: Color) -> void:
	_tri_cols(v, n, c, a, b, d, normal, col, col, col)


static func _tri_cols(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, a: Vector3, b: Vector3, d: Vector3, normal: Vector3, ca: Color, cb: Color, cd: Color) -> void:
	# Godot front faces are clockwise: make sure this one faces `normal`
	if (d - a).cross(b - a).dot(normal) < 0.0:
		var t := b; b = d; d = t
		var tc := cb; cb = cd; cd = tc
	v.append_array([a, b, d])
	n.append_array([normal, normal, normal])
	c.append_array([ca, cb, cd])
