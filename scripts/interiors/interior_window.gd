class_name InteriorWindow
extends Node3D
## A window in an interior that shows the real outside, live, like a
## peepshow box: the picture shifts with the game camera, so it reads as depth
## behind the glass, not a flat picture.
##
## The room is built off the map, so the view is a second camera in the world
## (a SubViewport sharing it). The glass is laid over the real house 1:1 (room
## middle on the house's origin), its middle `view_height` above the house's
## ground; the glass faces into the room (+Z). Each frame an eye is put
## `eye_distance` back toward the game camera from what it looks at, and the
## view camera sits at that eye's spot outside with an off-axis frustum whose
## near plane is exactly the glass: a portal. Turning the camera or walking
## about swings the view, and stepping up to the window widens it.
##
## Cost: one more render of the world per window, at the window's own few
## pixels; sun shadows are left out unless InteriorTransit.window_shadows. A
## window on a cut-away wall stops rendering (see Interior).

## Glass size (metres).
@export var size := Vector2(1.2, 0.9)
## Eye height of the view above the house's ground (metres): about 1.4 for a
## ground-floor window, about 4 for one upstairs.
@export var view_height := 1.4
## How far back toward the game camera, from the spot it looks at, the eye
## looking through the glass is (metres). Less swings the view more.
@export var eye_distance := 4.0
## The eye never comes nearer the glass than this (metres).
@export var min_eye := 0.4
## Picture resolution: rendered pixels per metre of glass. About 90 matches
## the game's pixels at the default zoom.
@export var pixels_per_metre := 90.0
## Frame colour round the glass.
@export var frame_color := Color(0.3, 0.26, 0.24)

var viewport: SubViewport
var camera: Camera3D
var _glass: MeshInstance3D
var _room_to_house := Transform3D.IDENTITY
var _placed := false


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.name = "View"
	viewport.size = Vector2i(maxi(8, roundi(size.x * pixels_per_metre)), maxi(8, roundi(size.y * pixels_per_metre)))
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.positional_shadow_atlas_size = 0  # the room's lamp is far away
	add_child(viewport)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_FRUSTUM
	camera.far = 90.0
	camera.cull_mask = 0xFFFFF & ~IsoCamera.SCREEN_PASS_LAYER & ~InteriorTransit.INDOOR_LAYER & ~InteriorTransit.SUN_LAYER
	viewport.add_child(camera)
	camera.current = true

	_glass = MeshInstance3D.new()
	_glass.name = "Glass"
	var quad := QuadMesh.new()
	quad.size = size
	_glass.mesh = quad
	_glass.position.z = 0.01
	_glass.set_meta("no_curve", true)  # a picture, not a surface to light
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture = viewport.get_texture()
	_glass.material_override = mat
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glass)

	var frame := MeshInstance3D.new()
	frame.name = "Frame"
	var box := BoxMesh.new()
	box.size = Vector3(size.x + 0.16, size.y + 0.16, 0.02)
	frame.mesh = box
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = frame_color
	frame.material_override = fmat
	add_child(frame)


## Lay the room over `house` (its global transform), given the room's own
## global transform, and aim the view from the game camera.
func look_from(house: Transform3D, room: Transform3D) -> void:
	var lift := view_height - (room.affine_inverse() * global_position).y
	_room_to_house = house * Transform3D(Basis.IDENTITY, Vector3.UP * lift) * room.affine_inverse()
	_placed = true
	var cam := get_viewport().get_camera_3d()
	if cam:
		peek_from(eye_for(cam))


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if _placed and cam and visible:
		peek_from(eye_for(cam))


## Where the eye looking through the glass is (room space): `eye_distance`
## back toward `cam` from the spot it looks at.
func eye_for(cam: Camera3D) -> Vector3:
	var reach: float = cam.get(&"distance") if &"distance" in cam else 10.0
	var focus := cam.global_position - cam.global_basis.z * reach
	return focus + cam.global_basis.z * eye_distance


## Put the view camera at `eye`'s spot outside, framing exactly the glass.
func peek_from(eye: Vector3) -> void:
	var e := global_transform.affine_inverse() * eye  # glass space: z out of the glass into the room
	e.z = maxf(e.z, min_eye)
	var eye_room := global_transform * e
	camera.global_transform = Transform3D((_room_to_house.basis * global_basis).orthonormalized(), _room_to_house * eye_room)
	camera.set_frustum(size.y, Vector2(-e.x, -e.y), e.z, e.z + 90.0)


## Show or hide the window; hidden, it doesn't render at all.
func set_shown(on: bool) -> void:
	visible = on
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func is_rendering() -> bool:
	return viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED
