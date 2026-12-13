extends SceneTree
## Builds the disposable test rig (assets/models/test_rig/test_rig.glb): a
## skinned blocky figure with Blender-style bone names, facing +Z the way a
## Blender export arrives, with idle/walk/run/wave animations. It exists only
## to exercise the GLB pipeline until real Blender characters land.
##
## Run: godot --headless --path . -s res://tools/make_test_rig.gd

const OUT := "res://assets/models/test_rig/test_rig.glb"

# name, parent, rest position (relative to parent), box size, box centre (bone space)
const BONES := [
	["hips", "", Vector3(0, 0.42, 0), Vector3(0.42, 0.2, 0.3), Vector3(0, 0.0, 0)],
	["chest", "hips", Vector3(0, 0.12, 0), Vector3(0.46, 0.3, 0.32), Vector3(0, 0.14, 0)],
	["head", "chest", Vector3(0, 0.3, 0), Vector3(0.5, 0.42, 0.44), Vector3(0, 0.22, 0)],
	["leg.L", "hips", Vector3(-0.12, -0.08, 0), Vector3(0.15, 0.34, 0.17), Vector3(0, -0.17, 0)],
	["leg.R", "hips", Vector3(0.12, -0.08, 0), Vector3(0.15, 0.34, 0.17), Vector3(0, -0.17, 0)],
	["upper_arm.L", "chest", Vector3(-0.28, 0.24, 0), Vector3(0.12, 0.24, 0.12), Vector3(0, -0.12, 0)],
	["upper_arm.R", "chest", Vector3(0.28, 0.24, 0), Vector3(0.12, 0.24, 0.12), Vector3(0, -0.12, 0)],
	["hand.L", "upper_arm.L", Vector3(0, -0.24, 0), Vector3(0.14, 0.1, 0.14), Vector3(0, -0.04, 0)],
	["hand.R", "upper_arm.R", Vector3(0, -0.24, 0), Vector3(0.14, 0.1, 0.14), Vector3(0, -0.04, 0)],
]


func _initialize() -> void:
	var root := Node3D.new()
	root.name = "TestRig"
	var skel := Skeleton3D.new()
	skel.name = "Skeleton3D"
	root.add_child(skel)
	skel.owner = root
	for b in BONES:
		var i := skel.add_bone(b[0])
		if b[1] != "":
			skel.set_bone_parent(i, skel.find_bone(b[1]))
		skel.set_bone_rest(i, Transform3D(Basis(), b[2]))
	skel.reset_bone_poses()

	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "Body"
	mesh_instance.mesh = _build_mesh(skel)
	skel.add_child(mesh_instance)
	mesh_instance.owner = root
	mesh_instance.skin = skel.create_skin_from_rest_transforms()
	mesh_instance.skeleton = NodePath("..")

	# Empties for points no bone gives us, parented to bones as in Blender.
	for e in [["attach_face", "head", Vector3(0, 0.2, 0.3)], ["attach_back", "chest", Vector3(0, 0.12, -0.2)]]:
		var bone_attach := BoneAttachment3D.new()
		bone_attach.name = e[0] + "_bone"
		bone_attach.bone_name = e[1]
		skel.add_child(bone_attach)
		bone_attach.owner = root
		var marker := Node3D.new()
		marker.name = e[0]
		marker.position = e[2]
		bone_attach.add_child(marker)
		marker.owner = root

	var anim := AnimationPlayer.new()
	anim.name = "AnimationPlayer"
	root.add_child(anim)
	anim.owner = root
	var lib := AnimationLibrary.new()
	lib.add_animation(&"idle", _idle())
	lib.add_animation(&"walk", _gait(0.6, 28.0, 0.04, 6.0))
	lib.add_animation(&"run", _gait(0.4, 50.0, 0.08, 16.0))
	lib.add_animation(&"wave", _wave())
	anim.add_animation_library(&"", lib)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(OUT))
	print("test rig export: ", error_string(err), " -> ", OUT)
	root.free()
	quit(err)


func _build_mesh(skel: Skeleton3D) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.set_skin_weight_count(SurfaceTool.SKIN_4_WEIGHTS)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.7, 0.62)
	st.set_material(mat)
	for b in BONES:
		var bone := skel.find_bone(b[0])
		var centre: Vector3 = skel.get_bone_global_rest(bone).origin + b[4]
		_box(st, bone, centre, b[3], Color.WHITE)
	# Nose on +Z: the front, as a Blender export facing Front view arrives.
	var head := skel.find_bone("head")
	_box(st, head, skel.get_bone_global_rest(head).origin + Vector3(0, 0.2, 0.25), Vector3(0.12, 0.1, 0.1), Color.WHITE)
	st.generate_normals()
	return st.commit()


func _box(st: SurfaceTool, bone: int, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
	]
	for f in faces:
		var n: Vector3 = f[0]; var u: Vector3 = f[1]; var v: Vector3 = f[2]
		var corners := []
		for k in [[-1, -1], [-1, 1], [1, 1], [1, -1]]:
			corners.append(c + (n + u * k[1] + v * k[0]) * h)
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(col)
			st.set_bones(PackedInt32Array([bone, 0, 0, 0]))
			st.set_weights(PackedFloat32Array([1, 0, 0, 0]))
			st.add_vertex(corners[idx])


func _rot_track(a: Animation, bone: String, keys: Array) -> void:
	var t := a.add_track(Animation.TYPE_ROTATION_3D)
	a.track_set_path(t, NodePath("Skeleton3D:" + bone))
	for k in keys:
		a.rotation_track_insert_key(t, k[0], Quaternion.from_euler(k[1] * PI / 180.0))


func _pos_track(a: Animation, bone: String, rest: Vector3, keys: Array) -> void:
	var t := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(t, NodePath("Skeleton3D:" + bone))
	for k in keys:
		a.position_track_insert_key(t, k[0], rest + k[1])


func _idle() -> Animation:
	var a := Animation.new()
	a.length = 1.6
	a.loop_mode = Animation.LOOP_LINEAR
	_pos_track(a, "hips", BONES[0][2], [[0.0, Vector3.ZERO], [0.8, Vector3(0, -0.02, 0)], [1.6, Vector3.ZERO]])
	_rot_track(a, "head", [[0.0, Vector3.ZERO], [0.8, Vector3(4, 0, 0)], [1.6, Vector3.ZERO]])
	return a


func _gait(length: float, swing: float, bob: float, lean: float) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR
	var q := length / 4.0
	var fwd := func(deg): return [[0.0, Vector3(deg, 0, 0)], [q * 2, Vector3(-deg, 0, 0)], [length, Vector3(deg, 0, 0)]]
	_rot_track(a, "leg.L", fwd.call(swing))
	_rot_track(a, "leg.R", fwd.call(-swing))
	_rot_track(a, "upper_arm.L", fwd.call(-swing))
	_rot_track(a, "upper_arm.R", fwd.call(swing))
	_rot_track(a, "chest", [[0.0, Vector3(lean, 0, 0)], [length, Vector3(lean, 0, 0)]])
	_pos_track(a, "hips", BONES[0][2], [[0.0, Vector3.ZERO], [q, Vector3(0, bob, 0)], [q * 2, Vector3.ZERO], [q * 3, Vector3(0, bob, 0)], [length, Vector3.ZERO]])
	return a


func _wave() -> Animation:
	var a := Animation.new()
	a.length = 1.2
	_rot_track(a, "upper_arm.R", [[0.0, Vector3.ZERO], [0.25, Vector3(0, 0, 150)], [0.5, Vector3(0, 0, 120)], [0.75, Vector3(0, 0, 150)], [1.2, Vector3.ZERO]])
	return a
