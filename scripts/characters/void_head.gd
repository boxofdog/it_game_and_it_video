class_name VoidHead
extends Node3D
## The player's head as a boundless void (owner's pick: event horizon + smoke).
## A child of the CharacterMotor: whenever its visual changes, the head and eye
## surfaces of its "Body" mesh get the void shaders and the head grows hair
## made of smoke: strands rooted over the crown, sides and back, each a little
## chain of world-space points that floats up, blooms out from the head and is
## held back by the air, so it drifts up when he stands, sweeps back as he
## walks and streams out behind at a sprint. The strands themselves are
## unseen: blobs of smoke ride along them, pitch black and running together
## like ink in water, with one dithered purple rim round the lot (owner's
## pick; see void_ink.gdshaderinc). Shaking himself off whips the strands about
## and flings smoke off his swinging head; scratching his head lets a little
## void off-gas from under his fist, and a sneeze blasts it out of his face
## (see IdleFidgets).

const HEAD_SHADER := preload("res://shaders/void_head.gdshader")
const EYES_THROUGH_SHADER := preload("res://shaders/void_eyes_through.gdshader")
const PUFF_SHADER := preload("res://shaders/void_puff.gdshader")
const PUFF_RIM_SHADER := preload("res://shaders/void_puff_rim.gdshader")
const PUFF_MASK_SHADER := preload("res://shaders/void_puff_mask.gdshader")

## Smoke hair roots: degrees down from the crown, degrees round from the back
## of the head (+ = toward his right), strand length (metres).
const STRANDS := [
	[8.0, 0.0, 0.68], [30.0, 180.0, 0.5], [32.0, 140.0, 0.52], [32.0, -140.0, 0.52],
	[26.0, 90.0, 0.6], [26.0, -90.0, 0.6], [38.0, 45.0, 0.68], [38.0, -45.0, 0.68],
	[52.0, 0.0, 0.76], [58.0, 105.0, 0.47], [58.0, -105.0, 0.47], [70.0, 30.0, 0.55],
	[70.0, -30.0, 0.55],
]
const POINTS := 8  # per strand, root included
const SHED_POOL := 240

@export var body_surface := 0
@export var head_surface := 1
@export var eye_surface := 2
@export var eye_color := Color(1.0, 0.98, 0.93)
## At night his eyes glow as a subjugated villager's do (owner's brief): this
## many times brighter than by day, so they bloom. Half as bright as theirs (SUB_WHITE_GLOW
## in the rig script): against black that much bloom fogs his whole face grey.
@export var eye_glow := 6.0
@export var smoke_color := Color(0.0, 0.0, 0.0)
## The smoke's rim, purple, and how wide it is (game pixels). It flares
## (proposal): now and then a strand's rim widens out along its outer half
## (over `flare_charge` seconds), it pops a few blobs out of his skull at its
## root that drift out and up over `flare_life` seconds (slowed by
## `flare_drag`, lifted by `flare_rise`; each a pixel at first, slowly swelling,
## then dwindling away; owner's brief), and settles for a while (`flare_gap`
## seconds, shorter when he's agitated). All slow on purpose, so it never
## grates on repeat.
@export var smoke_rim := Color(0.46, 0.2, 0.66)
@export var smoke_rim_pixels := 3.0
@export var flare_gap := Vector2(4.0, 8.0)
@export var flare_charge := 1.0
@export var flare_puffs := 2
@export var flare_speed := 0.9
@export var flare_life := 3.0
@export var flare_drag := 2.0
@export var flare_rise := 0.45
## The outline round his void head and body: purple, so his void-black limbs
## read against the ground (his clothes keep the usual dark outline).
@export var outline_color := Color(0.46, 0.2, 0.66)
## Head ball centre above the head bone, and its radius (metres).
@export var head_centre := 0.29
@export var head_radius := 0.29

@export_group("Smoke hair")
## Upward pull on the smoke (m/s²), its push out from the head, and a slight
## lean toward the back of his head.
@export var buoyancy := 2.0
@export var bloom := 1.4
@export var back_lean := 1.3
## How hard the wind of his movement sweeps the smoke back, per m/s at up to
## `drag_ref_speed`, growing with the square of speed above it; with buoyancy
## this sets how far back the hair goes (about atan(wind / buoyancy)).
@export var air_drag := 1.1
@export var drag_ref_speed := 2.0
## How fast his speed becomes wind (per second), and how quickly strand roots
## and tips catch up with where they're being blown (per second).
@export var wind_rate := 6.0
@export var root_follow := 18.0
@export var tip_follow := 5.0
@export var sway := 0.5
## Strands are this fraction of their length while he stands still, growing
## to full length at `full_length_speed` (m/s) and while he shakes.
@export var rest_length := 0.5
@export var full_length_speed := 4.0
@export var length_rate := 3.0
## The smoke itself: blobs that well up out of his head and ride each strand
## outward, drawn out along it (`wisp_stretch`), swelling then dwindling.
@export var wisps_per_strand := 6
@export var wisp_size := 0.26
@export var wisp_stretch := 1.2
## Strand lengths travelled per second (faster when he shakes or sneezes).
@export var wisp_flow := 0.8
@export var wisp_drift := 0.05
## How much of his head's own motion (wobbles, nods, shakes, turns) the
## strand tips are dragged along by at once; the rest they catch up on, with
## momentum, so they lag, overshoot and settle like the rest of him. His
## body's travel always carries the hair whole (the wind handles that).
@export var head_carry_tip := 0.25
## How quickly that momentum dies away (per second): lower is wobblier.
@export var hair_damping := 5.0

@export_group("Shake off")
## Puffs flung off per second while his head swings at `shake_swing` radians a
## second or faster (fewer as it slows, none under a third of that: he's only
## settling), and how much of the swing's speed they keep. Off the top, sides
## and back: never his face.
@export var shake_puffs_per_second := 80.0
@export var shake_swing := 12.0
@export var fling := 0.6
@export var shake_time := 1.2
@export var shake_puff_size := 0.62
## Loose smoke bursts out at full size, slows down (per second), drifts up
## (m/s²), is drawn out the way it's going (per m/s) and curls as it goes
## (m/s²), dwindling to nothing over `puff_life` seconds.
@export var puff_life := 1.0
@export var puff_drag := 4.5
@export var puff_rise := 0.5
@export var puff_stretch := 0.32
@export var puff_curl := 1.6

@export_group("Fidgets")
## Puffs a second off-gassing while he scratches, and puffs in a sneeze.
@export var scratch_puffs_per_second := 14.0
@export var sneeze_puffs := 30
## The sneeze's slowest and fastest smoke (m/s): it leaves strung out in a jet.
@export var sneeze_speed := Vector2(1.0, 4.8)

@export_group("Tantrum")
## Blowing his top (the Imp's tantrum, &"tantrum_blow"): a plume of void
## smoke shooting straight up out of his head for `plume_time` seconds.
@export var plume_time := 0.8
@export var plume_puffs_per_second := 90.0
@export var plume_speed := 3.6
## Plume smoke slows far less than flung smoke, so it climbs into a column.
@export var plume_drag := 1.7
@export var plume_life := 1.8
@export var plume_size := 1.3
## Seething before he blows (&"tantrum_seethe" to &"tantrum_blow"): smoke
## bubbles out round his face, faster as he builds up, and flows up over his head
## into where the plume comes out.
@export var bubble_puffs_per_second := Vector2(25.0, 90.0)
@export var bubble_life := 1.0
@export var bubble_rise := 2.6
@export var bubble_drag := 2.4
@export var bubble_size := Vector2(0.38, 0.7)
## In a grump after (Ragdoll.get_grumpy, owner's brief): his head simmers,
## bubbling smoke off his skull (`simmer_puffs_per_second`) and his hair kept
## worked up (`grump_agitation`: standing up longer, swaying harder, flaring
## more often), easing off as the grump ends.
@export var simmer_puffs_per_second := 14.0
@export var grump_agitation := 0.45
## Using his powers (GlbCharacterVisual.channel), his hair stands up and flares
## this worked up (proposal).
@export var channel_agitation := 0.6
## On end (subjugating): every strand at full length, bristling stiffly
## straight out from his skull and up (`on_end_spread` of the way outward),
## crackling `on_end_crackle` with the power. Comes and goes over
## `on_end_time` seconds (proposal).
@export var on_end_spread := 0.45
@export var on_end_crackle := 0.35
@export var on_end_time := 0.15
## Deflated (nobody waved back): the hair goes limp and hangs, pulled down this
## hard, streaming half as fast. Comes and goes over `droop_time` seconds.
@export var droop_weight := 1.1
@export var droop_time := 0.9

## Smoke puffs flung off by shakes so far (for tests).
var puffs_flung := 0
var _eyes: Array[ShaderMaterial] = []  # their own material, and through smoke
var _round_head: Array[ShaderMaterial] = []  # those that need to know where his head is
var plume_puffs := 0
var _plume_left := 0.0
var bubble_puffs := 0
var _seething := false
var _seethe_time := 0.0
var _bubble_debt := 0.0
var simmer_puffs := 0
var _simmer_debt := 0.0
var _plume_debt := 0.0
## The smoke hair mesh, and each strand's points in world space (for tests).
var hair: MultiMeshInstance3D
var strands: Array[PackedVector3Array] = []
var _prev: Array[PackedVector3Array] = []  # last frame's points, for momentum
var _last_body := Vector3.ZERO

var _motor: CharacterMotor
var _visual: CharacterVisual
var _attach: BoneAttachment3D
var _centre: Node3D
var _roots: Array[Vector3] = []  # in the head attachment's space
var _wind := Vector3.ZERO
var _seg: Array[float] = []
var _length := 1.0  # current fraction of full strand length
var _puffs: MultiMeshInstance3D
var _puffs_pos: Array[Vector3] = []
var _puffs_vel: Array[Vector3] = []
var _puffs_age: Array[float] = []  # 0 just out .. 1 gone
var _puffs_scale: Array[float] = []
enum Puff { LOOSE, EMBER, PLUME, BUBBLE }
var _puffs_kind := PackedInt32Array()
var _flare := PackedFloat32Array()
var _flare_wait := PackedFloat32Array()
## Purple puffs popped off the hair so far (for tests).
var flares_popped := 0
## How much of his head there is (0..1): his hair's as big as it (VoidBuds).
var grown := 1.0
## How far his hair stands on end (0..1, from the visual's `hair_on_end`).
var on_end := 0.0
var _next_puff := 0
var _last_xform := Transform3D()
var _has_last := false
var _pending_delta := 0.0
var _shake_left := 0.0
var _scratching := false
## How limp the hair is now (0..1).
var droop := 0.0
var _drooping := false
var _scratch_debt := 0.0
var _jolt := 0.0
var _to_bone := Basis()  # character frame -> head bone frame
## Puffs let off by fidgets (scratching, sneezing) so far (for tests).
var fidget_puffs := 0
var _puff_debt := 0.0
var _time := 0.0
var _flow_time := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_motor = get_parent() as CharacterMotor
	if _motor == null:
		push_warning("VoidHead must be a child of a CharacterMotor")
		return
	_motor.visual_changed.connect(_apply)
	_motor.motion.connect(_on_motion)
	if _motor.visual:
		_apply(_motor.visual)


func _apply(visual: CharacterVisual) -> void:
	if is_instance_valid(_attach):
		var old := _attach.get_parent() as Skeleton3D
		if old and old.skeleton_updated.is_connected(_after_pose):
			old.skeleton_updated.disconnect(_after_pose)
		_attach.queue_free()
	if is_instance_valid(hair):
		hair.queue_free()
	if is_instance_valid(_puffs):
		_puffs.queue_free()
	_attach = null
	_visual = visual
	_has_last = false
	strands.clear()
	if visual == null:
		return
	var body := visual.find_child("Body", true, false) as MeshInstance3D
	var skel := body.get_parent() as Skeleton3D if body else null
	var head_bone := skel.find_bone("head") if skel else -1
	# The ball rides "skull" (at its centre: a ball joint) where the rig has one.
	var ball_bone := skel.find_bone("skull") if skel else -1
	if ball_bone < 0:
		ball_bone = head_bone
	if head_bone < 0 or body.mesh.get_surface_count() <= maxi(head_surface, eye_surface):
		return  # not a body this knows how to dress
	# Head and body are the void (the body too, owner's pick), each keeping the
	# pixel outline WorldCurve gives his own materials, turned purple: the void
	# bits are outlined purple, what he wears (collar, coat) keeps the usual
	# dark outline. The rim glow of the void lights the edges of his limbs, so
	# an arm still shows in front of his body.
	var world_curve := get_node_or_null(^"/root/WorldCurve")
	for i in [head_surface, body_surface]:
		var own := body.get_surface_override_material(i)
		if own == null:
			own = body.mesh.surface_get_material(i)
		if world_curve and own is BaseMaterial3D:
			own = world_curve.curved(own, true)
		var mat := ShaderMaterial.new()
		mat.shader = HEAD_SHADER
		mat.next_pass = _purple(own.next_pass if own else null)
		body.set_surface_override_material(i, mat)
	var eyes := ShaderMaterial.new()
	eyes.shader = HEAD_SHADER
	var through := ShaderMaterial.new()  # his own smoke never puts them out
	through.shader = EYES_THROUGH_SHADER
	eyes.next_pass = through
	_eyes = [eyes, through]
	_round_head = [through]
	for m in _eyes:
		m.set_shader_parameter("core", eye_color)
	eyes.set_shader_parameter("rim", 0.0)
	body.set_surface_override_material(eye_surface, eyes)
	add_to_group(LightingRig.NIGHT_GROUP)
	var lighting := get_tree().get_first_node_in_group(LightingRig.GROUP) as LightingRig
	set_night(lighting.night if lighting else 0.0)

	_attach = BoneAttachment3D.new()
	_attach.name = "VoidHead"
	_attach.bone_name = skel.get_bone_name(ball_bone)
	skel.add_child(_attach)
	_centre = Node3D.new()
	_centre.position = Vector3(0, head_centre - _bone_rise(skel, head_bone, ball_bone), 0)
	_attach.add_child(_centre)
	# BoneAttachment updates first. Read the finished pose, including
	# balance and follow-through, before the skeleton restores its base pose.
	skel.skeleton_updated.connect(_after_pose)

	# Root directions are laid out in the character's own frame (up, back =
	# +Z, his right = +X, as the visual faces -Z), then moved into the head
	# bone's rest frame so they turn with his head.
	var to_bone := skel.get_bone_global_rest(head_bone).basis.inverse() * (skel.global_basis.inverse() * visual.global_basis).orthonormalized()
	_to_bone = to_bone
	_roots.clear()
	_seg.clear()
	for s in STRANDS:
		var down := deg_to_rad(s[0])
		var round := deg_to_rad(s[1])
		var dir := Vector3(sin(down) * sin(round), cos(down), sin(down) * cos(round))
		_roots.append(to_bone * dir)
		_seg.append(s[2] / (POINTS - 1))

	hair = MultiMeshInstance3D.new()
	hair.name = "SmokeHair"
	hair.top_level = true
	hair.multimesh = _puff_multimesh(STRANDS.size() * wisps_per_strand)
	hair.custom_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	hair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hair.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(hair)

	# Loose smoke (flung off by shakes): a pool of puffs
	# simulated here, drawn in world space.
	_puffs = MultiMeshInstance3D.new()
	_puffs.name = "LooseSmoke"
	_puffs.top_level = true
	_puffs.multimesh = _puff_multimesh(SHED_POOL)
	_puffs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puffs.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # simulated per frame
	_puffs.custom_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	add_child(_puffs)
	_puffs_pos.resize(SHED_POOL)
	_puffs_vel.resize(SHED_POOL)
	_puffs_scale.resize(SHED_POOL)
	_puffs_age.resize(SHED_POOL)
	_puffs_kind.resize(SHED_POOL)
	_puffs_kind.fill(Puff.LOOSE)
	_puffs_age.fill(1.0)


## Called by the LightingRig: 0 by day (his eyes plain cream) .. 1 at night.
func set_night(amount: float) -> void:
	for m in _eyes:
		m.set_shader_parameter("energy", lerpf(1.0, eye_glow, amount))


func _on_motion(event: StringName) -> void:
	match event:
		&"shake_off":
			_shake_left = shake_time
		&"scratch_start":
			_scratching = true
		&"scratch_end":
			_scratching = false
		&"droop_start":
			_drooping = true
		&"droop_end":
			_drooping = false
		&"sneeze":
			_sneeze()
		&"tantrum_seethe":
			_seething = true
			_seethe_time = 0.0
		&"tantrum_blow":
			_seething = false
			_plume_left = plume_time
			_jolt = 0.8


## A direction in the character's own frame (+X his right, +Y up, -Z ahead),
## as the head is turned right now, in world space.
func _head_dir(dir: Vector3) -> Vector3:
	return (_attach.global_basis * (_to_bone * dir)).normalized()


func _sneeze() -> void:
	if not is_instance_valid(_attach):
		return
	_jolt = 0.5
	var ahead := _head_dir(Vector3(0, 0.25, -1))
	var mouth := _centre.global_position + ahead * head_radius * 1.05
	# Strung out from big and slow at his face to small and fast at the front.
	for i in sneeze_puffs:
		var front := float(i) / maxi(1, sneeze_puffs - 1)
		var spread := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.7, 0.9), _rng.randf_range(-1, 1)) * lerpf(0.42, 0.22, front)
		_add_puff(mouth, (ahead + spread).normalized() * lerpf(sneeze_speed.x, sneeze_speed.y, front), lerpf(0.95, 0.5, front) * _rng.randf_range(0.8, 1.2))
		fidget_puffs += 1


## How far the hair is swept toward `dir`, from upright: the mean angle of
## the strands (root to tip), in degrees.
func sweep_degrees(dir: Vector3) -> float:
	var sum := 0.0
	for pts in strands:
		var d := pts[POINTS - 1] - pts[0]
		sum += rad_to_deg(atan2(d.dot(dir), d.y))
	return sum / maxf(1.0, strands.size())


func _process(delta: float) -> void:
	_pending_delta = delta


func _after_pose() -> void:
	# Animation seeks can publish several poses in one frame.
	var delta := _pending_delta
	_pending_delta = 0.0
	if not is_instance_valid(_attach) or delta <= 0.0:
		return
	delta = minf(delta, 1.0 / 20.0)
	_time += delta
	var xform := _centre.global_transform
	var ball := Vector4(xform.origin.x, xform.origin.y, xform.origin.z, head_radius)
	for m: ShaderMaterial in _round_head:
		m.set_shader_parameter("head", ball)
	var jumped := _has_last and xform.origin.distance_to(_last_xform.origin) > 1.0
	if strands.is_empty() or jumped:
		_reset_strands(xform)
	if _motor.ragdoll and _motor.ragdoll.limp:  # knocked down: whatever he was at is over
		_shake_left = 0.0
		_plume_left = 0.0
		_seething = false
	var shaking := _shake_left > 0.0
	_shake_left = maxf(0.0, _shake_left - delta)
	var agitation := sin(PI * clampf(_shake_left / shake_time, 0.0, 1.0)) if shaking else 0.0
	_jolt = maxf(0.0, _jolt - delta)
	agitation = maxf(agitation, _jolt * 1.6)
	var grumpy_val = _visual.get(&"grumpy") if _visual else null
	var grump := smoothstep(0.0, 1.0, float(grumpy_val)) if grumpy_val != null else 0.0
	agitation = maxf(agitation, grump_agitation * grump)
	var channel = _visual.get(&"channel") if _visual else null
	if channel != null:
		agitation = maxf(agitation, channel_agitation * smoothstep(0.0, 1.0, float(channel)))
	var stand = _visual.get(&"hair_on_end") if _visual else null
	droop = move_toward(droop, 1.0 if _drooping else 0.0, delta / droop_time)
	on_end = move_toward(on_end, clampf(float(stand), 0.0, 1.0) if stand != null else 0.0, delta / on_end_time)
	if grump > 0.0 and not _seething and _plume_left <= 0.0:
		# Simmering: bubbles off the top and sides of his skull, rising away.
		_simmer_debt += simmer_puffs_per_second * grump * delta
		while _simmer_debt >= 1.0:
			_simmer_debt -= 1.0
			var dir := _head_dir(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.2, 1.0), _rng.randf_range(-1, 1)))
			_add_puff(xform.origin + dir * head_radius * 1.02, dir * 0.3 + Vector3.UP * 0.25, _rng.randf_range(bubble_size.x, bubble_size.y), Puff.BUBBLE)
			simmer_puffs += 1
	if _scratching:
		# Off-gassing from under his right fist, wherever it's scratching.
		_scratch_debt += scratch_puffs_per_second * delta
		var fist := _visual.get_attachment(CharacterVisual.ATTACH_HAND_R)
		var under := (fist.global_position - xform.origin).normalized() if fist else _head_dir(Vector3.RIGHT)
		while _scratch_debt >= 1.0:
			_scratch_debt -= 1.0
			# Away past his fist and up, so it doesn't swallow the hand.
			var away := Vector3(under.x, 0, under.z) + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * 0.4
			_add_puff(xform.origin + under * head_radius * 1.02, away * _rng.randf_range(1.5, 3.5) + Vector3.UP * _rng.randf_range(1.0, 3.0), _rng.randf_range(0.2, 0.42))
			fidget_puffs += 1
	if _seething:
		# Bubbling out of his face (wherever his shaking head has it), more
		# and more as the pressure builds; they rise up over his head. From his
		# cheeks up round his brow: black on black, it would only hide his glare.
		_seethe_time += delta
		_seething = _seethe_time < 1.5  # (in case the tantrum is cut short)
		var build := clampf(_seethe_time / 0.9, 0.0, 1.0)
		_bubble_debt += lerpf(bubble_puffs_per_second.x, bubble_puffs_per_second.y, build) * delta
		while _bubble_debt >= 1.0:
			_bubble_debt -= 1.0
			var side := _rng.randf_range(-1.0, 1.0)
			var dir := _head_dir(Vector3(side, lerpf(0.75, -0.1, absf(side)) + _rng.randf_range(0.0, 0.25), -0.8))
			_add_puff(xform.origin + dir * head_radius * 1.02, dir * 0.35 + Vector3.UP * 0.3, _rng.randf_range(bubble_size.x, bubble_size.y), Puff.BUBBLE)
			bubble_puffs += 1
	if _plume_left > 0.0:
		# Strongest at first, tailing off; out of the crown, whichever way his head is.
		var k := _plume_left / plume_time
		_plume_left = maxf(0.0, _plume_left - delta)
		_plume_debt += plume_puffs_per_second * (0.35 + 0.65 * k) * delta
		var crown := _head_dir(Vector3.UP)
		while _plume_debt >= 1.0:
			_plume_debt -= 1.0
			var spread := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * 0.22
			var at := xform.origin + (crown + spread).normalized() * head_radius * 0.9
			var up := (Vector3.UP * 0.75 + crown * 0.25 + spread).normalized()
			_add_puff(at, up * plume_speed * _rng.randf_range(0.65, 1.0) * (0.6 + 0.4 * k), plume_size * _rng.randf_range(0.7, 1.2), Puff.PLUME)
			plume_puffs += 1
	_simulate(xform, delta, agitation)
	_update_flares(xform, delta, agitation)
	_draw_wisps(delta, agitation)

	if shaking and _has_last:
		var swing := (xform.basis * _last_xform.basis.inverse()).get_rotation_quaternion().get_angle() / delta
		_puff_debt += shake_puffs_per_second * clampf(inverse_lerp(shake_swing * 0.3, shake_swing, swing), 0.0, 1.0) * delta
		while _puff_debt >= 1.0:
			_puff_debt -= 1.0
			_fling(xform, delta)
	_update_puffs(delta)
	_last_xform = xform
	_has_last = true


func _root(xform: Transform3D, k: int) -> Vector3:
	# A little inside the head, so each strand grows out of its surface.
	return xform.origin + (_attach.global_basis * _roots[k]).normalized() * head_radius * grown * 0.85


func _reset_strands(xform: Transform3D) -> void:
	strands.clear()
	_wind = Vector3.ZERO
	_length = rest_length
	for k in _roots.size():
		var root := _root(xform, k)
		var out := (root - xform.origin).normalized()
		var pts := PackedVector3Array()
		for i in POINTS:
			pts.append(root + (out + Vector3.UP).normalized() * _seg[k] * _length * i)
		strands.append(pts)
	_prev = strands.duplicate()
	_last_body = _motor.global_position if _motor else xform.origin


## Each strand: the root rides the head; each point after it heads for a
## direction set by the smoke's rise, its bloom out from the head, a slight
## comb toward the back, a wandering sway and the wind of his own movement
## (his smoothed speed, so the hair sweeps back further the faster he goes).
## Points follow their target with a lag that grows toward the tip, so the
## hair flows, trails through turns and whips about when he shakes.
func _simulate(xform: Transform3D, delta: float, agitation: float) -> void:
	if _has_last:
		var v := (xform.origin - _last_xform.origin) / delta
		_wind = _wind.lerp(-v.limit_length(8.0), 1.0 - exp(-wind_rate * delta))
	var back := (_visual.global_basis.z * Vector3(1, 0, 1)).normalized()
	# Drag grows with the square of speed (scaled to match `air_drag` at walking pace).
	var wind := _wind * air_drag * maxf(1.0, _wind.length() / drag_ref_speed)
	var base_pull := Vector3.UP * lerpf(buoyancy, -droop_weight, droop) + back * back_lean + wind
	var t := clampf(_wind.length() / full_length_speed, 0.0, 1.0)
	var grow := maxf(maxf(1.0 - (1.0 - t) * (1.0 - t), clampf(agitation, 0.0, 1.0)), on_end)
	_length = lerpf(_length, lerpf(rest_length, 1.0, grow), 1.0 - exp(-length_rate * delta))
	var centre := xform.origin
	var min_r := head_radius * grown * 1.02
	# His body's travel carries the hair whole, so how far it sweeps back
	# comes from the wind (his speed), not from catching up.
	var body := _motor.global_position if _motor else centre
	var body_moved := body - _last_body
	_last_body = body
	var keep := exp(-hair_damping * delta)
	var follow_scale := (1.0 + agitation) * (1.0 + 4.0 * on_end)
	for k in strands.size():
		var pts := strands[k]
		var prev := _prev[k]
		for i in POINTS:
			pts[i] += body_moved
			prev[i] += body_moved
		# The head's own motion: the root goes with it, the rest only partly
		# (less toward the tip) and catches up with momentum.
		var root := _root(xform, k)
		var head_moved := root - pts[0]
		pts[0] = root
		var phase := float(k) * 1.7
		var seg_len := _seg[k] * _length * grown
		var bristle_base := (pts[0] - centre).normalized() * on_end_spread + Vector3.UP * (1.0 - on_end_spread) if on_end > 0.0 else Vector3.ZERO
		for i in range(1, POINTS):
			var s := float(i) / (POINTS - 1)
			var carried := head_moved * lerpf(1.0, head_carry_tip, s)
			var momentum := (pts[i] - prev[i]) * keep
			prev[i] = pts[i] + carried
			pts[i] += carried + momentum
			var out := pts[i - 1] - centre
			var pull := base_pull + out.normalized() * bloom / maxf(1.0, out.length() / head_radius)
			var w := (sway + 3.0 * agitation) * s
			pull += Vector3(sin(_time * 2.1 + phase + s * 3.0), 0.0, cos(_time * 1.7 + phase * 1.3 + s * 2.0)) * w
			if on_end > 0.0:
				# Bristling: stiff, straight out and up, crackling.
				var bristle := bristle_base + Vector3(sin(_time * 41.0 + phase * 3.1 + s * 5.0), 0.0, cos(_time * 37.0 + phase * 2.3)) * on_end_crackle * s
				pull = pull.normalized().lerp(bristle.normalized(), on_end)
			var target := pts[i - 1] + pull.normalized() * seg_len
			var follow := lerpf(root_follow, tip_follow, s) * follow_scale
			pts[i] = pts[i].lerp(target, 1.0 - exp(-follow * delta))
			pts[i] = pts[i - 1] + (pts[i] - pts[i - 1]).normalized() * seg_len
			var from_centre := pts[i] - centre
			if from_centre.length() < min_r:
				pts[i] = centre + from_centre.normalized() * min_r
		strands[k] = pts
		_prev[k] = prev


## A pool of camera-facing blobs of smoke (0.22 m across before scaling): the
## black, its rim and its share of the world-outline prohibition.
func _puff_multimesh(count: int) -> MultiMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	var mat := ShaderMaterial.new()
	mat.shader = PUFF_SHADER
	mat.set_shader_parameter("core", smoke_color)
	_round_head.append(mat)
	var rim := ShaderMaterial.new()
	rim.shader = PUFF_RIM_SHADER
	rim.set_shader_parameter("color", smoke_rim)
	var mask := ShaderMaterial.new()  # keeps the world outline out of the smoke
	mask.shader = PUFF_MASK_SHADER
	mask.render_priority = -128
	for m: ShaderMaterial in [mat, rim, mask]:
		m.set_shader_parameter("rim_pixels", smoke_rim_pixels)
	mat.next_pass = rim
	rim.next_pass = mask
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true  # see void_ink.gdshaderinc
	mm.mesh = quad
	mm.instance_count = count
	mm.visible_instance_count = 0
	return mm


## A blob's instance transform: `size` across, drawn out along `axis`.
func _blob(pos: Vector3, size: float, axis: Vector3) -> Transform3D:
	return Transform3D(Vector3.RIGHT * size, axis, Vector3.BACK * size, pos)


## The smoke: each strand carries a stream of puffs from root to tip, evenly
## staggered, drifting a little as they go. They swell over the first third,
## then dwindle away, so the strand itself never shows.
func _draw_wisps(delta: float, agitation: float) -> void:
	var mm := hair.multimesh
	_flow_time += delta * wisp_flow * (1.0 + 1.5 * agitation) * (1.0 - 0.5 * droop)
	var shown := 0
	for k in strands.size():
		var pts := strands[k]
		var seed := fmod(float(k) * 0.618, 1.0)
		var size_k := wisp_size * lerpf(0.8, 1.15, seed) / 0.22 * grown
		for j in wisps_per_strand:
			var u := fposmod(_flow_time + (float(j) + seed) / wisps_per_strand, 1.0)
			var x := u * (POINTS - 1)
			var i := mini(int(x), POINTS - 2)
			var ph := float(k) * 7.1 + float(j) * 3.3
			var drift := Vector3(sin(_time * 1.3 + ph), 0.5 * sin(_time * 1.7 + ph * 2.0), cos(_time * 1.1 + ph * 3.0)) * wisp_drift * u
			var pos := pts[i].lerp(pts[i + 1], x - i) + drift
			var grow := lerpf(0.5, 1.0, u / 0.3) if u < 0.3 else lerpf(1.0, 0.15, (u - 0.3) / 0.7)
			mm.set_instance_transform(shown, _blob(pos, size_k * grow, (pts[i + 1] - pts[i]).normalized() * wisp_stretch))
			var lit := _flare[k] * smoothstep(0.15, 0.6, u) if k < _flare.size() else 0.0
			mm.set_instance_custom_data(shown, Color(lit, u, 0.0, fmod(seed + j * 0.37, 1.0)))
			shown += 1
	mm.visible_instance_count = shown


## Each strand in turn: calm for a while, its rim flaring, then popping
## blobs out of his skull at its root (see `flare_gap`).
func _update_flares(xform: Transform3D, delta: float, agitation: float) -> void:
	if _flare.size() != strands.size():
		_flare.resize(strands.size())
		_flare.fill(0.0)
		_flare_wait.resize(strands.size())
		for k in strands.size():
			_flare_wait[k] = _rng.randf_range(0.0, flare_gap.y)
	for k in strands.size():
		if _flare_wait[k] > 0.0:
			_flare_wait[k] -= delta * (1.0 + 2.0 * agitation)
			continue
		_flare[k] += delta / maxf(flare_charge, 0.01)
		if _flare[k] < 1.0:
			continue
		var pts := strands[k]
		for n in flare_puffs:
			# Out of the skull at the strand's root, a pixel at first (see
			# void_ink.gdshaderinc), drifting out through the smoke as it swells.
			var jitter := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 1), _rng.randf_range(-1, 1)) * 0.35
			var out := ((pts[0] - xform.origin).normalized() + jitter * 0.4).normalized()
			var at := xform.origin + out * head_radius * 1.02
			_add_puff(at, (out * 0.75 + Vector3.UP * 0.45 + jitter * 0.5) * flare_speed * _rng.randf_range(0.7, 1.2), _rng.randf_range(0.3, 0.5), Puff.EMBER)
			flares_popped += 1
		_flare[k] = 0.0
		_flare_wait[k] = _rng.randf_range(flare_gap.x, flare_gap.y)


## A burst of `count` puffs of smoke from `at`, every way (mostly along `toward`
## if given), at up to `speed` (m/s), each about `size` across.
func burst(at: Vector3, count: int, speed: float, size: float, toward := Vector3.ZERO) -> void:
	for i in count:
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 1), _rng.randf_range(-1, 1)).normalized()
		_add_puff(at, (dir + toward * 1.5).normalized() * speed * _rng.randf_range(0.5, 1.0), size * _rng.randf_range(0.7, 1.3))


## Smoke left hanging from `from` to `to`, full puffs about `size` big, one
## every `gap` metres, up to `spread` metres out from the line between (a
## trail laid a bit each frame).
func trail(from: Vector3, to: Vector3, gap: float, size: float, spread: float) -> void:
	for i in maxi(roundi(from.distance_to(to) / gap), 1):
		var out := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized()
		_add_puff(from.lerp(to, _rng.randf()) + out * spread * _rng.randf_range(0.5, 1.0), out * 0.5 + (to - from).normalized() * 0.8, size * _rng.randf_range(0.6, 1.3), Puff.LOOSE, 0.12)


func _add_puff(pos: Vector3, vel: Vector3, scale: float, kind := Puff.LOOSE, age := 0.0) -> void:
	_puffs_kind[_next_puff] = kind
	_puffs_pos[_next_puff] = pos
	_puffs_vel[_next_puff] = vel.limit_length(5.0)
	_puffs_age[_next_puff] = age
	_puffs_scale[_next_puff] = scale
	_next_puff = (_next_puff + 1) % SHED_POOL


## Throw one puff off a random point on the top, sides or back of his head,
## moving as that point of the swinging head does, plus a little outward.
func _fling(xform: Transform3D, delta: float) -> void:
	var dir := (_to_bone * Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.1, 1), _rng.randf_range(0, 1))).normalized()
	var local := dir * head_radius
	var now := xform * local
	var vel := (now - _last_xform * local) / delta * fling + xform.basis * dir * 0.4
	_add_puff(now, vel, shake_puff_size * _rng.randf_range(0.7, 1.3))
	puffs_flung += 1


func _update_puffs(delta: float) -> void:
	var mm := _puffs.multimesh
	var lives: Array[float] = [puff_life, flare_life, plume_life, bubble_life]
	var drags: Array[float] = [puff_drag, flare_drag, plume_drag, bubble_drag]
	var rises: Array[float] = [puff_rise, flare_rise, puff_rise, bubble_rise]
	var shown := 0
	for i in SHED_POOL:
		if _puffs_age[i] >= 1.0:
			continue
		var kind := _puffs_kind[i]
		_puffs_age[i] += delta / lives[kind]
		if _puffs_age[i] >= 1.0:
			continue
		var seed := fmod(i * 0.618, 1.0)
		var curl := Vector3(sin(_time * 3.0 + seed * 40.0), 0.0, cos(_time * 2.6 + seed * 60.0)) * puff_curl
		var vel := _puffs_vel[i] * exp(-drags[kind] * delta) + (curl + Vector3.UP * rises[kind]) * delta
		_puffs_vel[i] = vel
		_puffs_pos[i] += vel * delta
		# Its full size: the shader sizes it by its age (see void_ink.gdshaderinc).
		var axis := vel.normalized() * (1.0 + puff_stretch * vel.length())
		mm.set_instance_transform(shown, _blob(_puffs_pos[i], _puffs_scale[i] * 1.25, axis))
		mm.set_instance_custom_data(shown, Color(1.0 if kind == Puff.EMBER else 0.0, _puffs_age[i], 1.0, seed))
		shown += 1
	mm.visible_instance_count = shown


## His own purple outline, to go over a darker one.
func outline_over() -> Material:
	var body := _attach.get_parent().get_node(^"Body") as MeshInstance3D if _attach else null
	var own := body.get_surface_override_material(body_surface) if body else null
	var over := own.next_pass.duplicate() as ShaderMaterial if own and own.next_pass is ShaderMaterial else null
	if over:
		over.set_shader_parameter("push_back", 0.05)
	return over


## A copy of an outline pass in his outline colour (or null).
func _purple(outline: Material) -> Material:
	if not outline is ShaderMaterial:
		return outline
	var o := outline.duplicate() as ShaderMaterial
	o.set_shader_parameter("color", outline_color)
	return o


## How far up the head bone `ball` starts (0 when it's the head itself).
static func _bone_rise(skel: Skeleton3D, head: int, ball: int) -> float:
	if ball == head:
		return 0.0
	return (skel.get_bone_global_rest(ball).origin - skel.get_bone_global_rest(head).origin).length()
