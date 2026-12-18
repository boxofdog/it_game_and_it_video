class_name SubjugationChannel
extends RefCounted
## The Imp's side of subjugating a villager. He conducts it with his powers for
## the whole of the villager's be_subjugated clip. He shoves it off with one
## arm, leaning into it, and holds it there, arm out, until it rises. He lifts
## it with that arm alone for `LEAD` seconds, then the other arm joins as he
## straightens up, both steady. Once its neck snaps he strains,
## shaking. His hair stands on end. When its head snaps back, so does his.
## As it sinks everything follows it down (head forward, arms lowering,
## shaking and hair settling), so he's back to neutral before it lands. In
## its last moments coming down he grins and claps, and carries on a little
## after it lands (see GlbCharacterVisual.clap_hz).
##
## The cues come from the clip itself (its hips and head tracks), so retiming
## the clip moves the Imp with it.

## The villager's head counts as snapped back once it tips this far (degrees).
const SNAP_DEGREES := 30.0
## The hips count as off the ground at this height (metres).
const OFF_GROUND := 0.02
## It counts as pinned at the top from this share of its peak height on.
const PINNED := 0.99
## He lifts with the shoving arm alone for this long after it leaves the
## ground, then the other arm joins over `JOIN` seconds.
const LEAD := 0.25
const JOIN := 0.3
## Sinking, he's back to neutral by the time it's this share of its peak up.
const NEUTRAL_AT := 0.1
## Coming down after its neck snapped, below this share of its height he
## starts celebrating: grinning and clapping, on past the landing.
const CLAP_AT := 0.35

var imp: CharacterMotor
var villager: CharacterMotor
var rise_at := 0.0       # seconds into the clip the hips leave the ground
var snap_at := INF       # ...the head snaps back
var peak := 0.0          # metres the hips rise at most
var _peaked := false
var clapping := false
var done := false
var _was_frozen := false
var _hips := -1
var _hips_rest := 0.0
var _chest := -1
var _skeleton: Skeleton3D


func _init(by: CharacterMotor, who: CharacterMotor) -> void:
	imp = by
	villager = who
	_skeleton = who.visual.find_children("*", "Skeleton3D", true, false)[0] if who.visual else null
	if _skeleton:
		_hips = _skeleton.find_bone("hips")
		_chest = _skeleton.find_bone("chest")
		if _hips >= 0:
			_hips_rest = _skeleton.get_bone_rest(_hips).origin.y
	_read_cues()
	_was_frozen = imp.frozen
	imp.frozen = true
	imp.velocity = Vector3(0.0, imp.velocity.y, 0.0)


## Find when it rises, how high and when the head snaps back, from the clip.
func _read_cues() -> void:
	var v := villager.visual
	var ap: AnimationPlayer = v.animation_player if v else null
	if ap == null or _skeleton == null or not v.clips.has(&"be_subjugated"):
		return
	var anim := ap.get_animation(v.clips[&"be_subjugated"])
	var head := _skeleton.find_bone("head")
	var hips_track := -1
	var head_track := -1
	for i in anim.get_track_count():
		var bone := str(anim.track_get_path(i).get_concatenated_subnames())
		if bone == "hips" and anim.track_get_type(i) == Animation.TYPE_POSITION_3D:
			hips_track = i
		elif bone == "head" and anim.track_get_type(i) == Animation.TYPE_ROTATION_3D:
			head_track = i
	var head_rest := _skeleton.get_bone_rest(head).basis.get_rotation_quaternion() if head >= 0 else Quaternion.IDENTITY
	rise_at = INF
	var t := 0.0
	while t <= anim.length:
		if hips_track >= 0:
			var up := anim.position_track_interpolate(hips_track, t).y - _hips_rest
			# Later convulsions kick the hips higher than the actual lift.
			if snap_at == INF:
				peak = maxf(peak, up)
			if up > OFF_GROUND and rise_at == INF:
				rise_at = t
		if head_track >= 0 and rise_at != INF and snap_at == INF:
			var q := head_rest.inverse() * anim.rotation_track_interpolate(head_track, t)
			if rad_to_deg(wrapf(2.0 * atan2(q.x, q.w), -PI, PI)) < -SNAP_DEGREES:  # X- tips it back
				snap_at = t
		t += 1.0 / 60.0
	if rise_at == INF:
		rise_at = 0.5


## How high the villager is now, as a share of its peak (0..1).
func lift() -> float:
	if _skeleton == null or _hips < 0 or peak <= OFF_GROUND:
		return 0.0
	return clampf((_skeleton.get_bone_global_pose(_hips).origin.y - _hips_rest) / peak, 0.0, 1.0)


## Pose the Imp `t` seconds into the clip. False once he's let go.
func drive(t: float, delta: float) -> bool:
	if done:
		return false
	var v := imp.visual
	if v == null or not is_instance_valid(villager):
		finish()
		return false
	var up := lift()
	_peaked = _peaked or up > PINNED  # pinned: he strains from here to the end
	# Aim at the villager's chest, facing it.
	var at := villager.global_position + Vector3.UP * 0.6
	if _chest >= 0:
		at = _skeleton.global_transform * _skeleton.get_bone_global_pose(_chest).origin
	v.channel_target = at
	var to := at - imp.global_position
	if Vector2(to.x, to.z).length() > 0.05:
		imp.facing_yaw = rotate_toward(imp.facing_yaw, atan2(-to.x, -to.z), deg_to_rad(720.0) * delta)
	# Everything follows it down once it has peaked: back to neutral as it lands.
	var hold := smoothstep(NEUTRAL_AT, 1.0, up) if _peaked else 1.0
	v.set(&"channel_hold", hold)
	v.set(&"channel_push", 1.0 - smoothstep(rise_at + LEAD, rise_at + LEAD + JOIN, t))
	v.set(&"channel_lift", up)
	# He looks up through the lift, pitches forward with the spin and rebounds
	# as the rotation brakes. Both use the same compression envelope.
	var spin := villager.visual.blinker.spin_smear
	v.set(&"channel_recoil", hold * (1.0 - 0.65 * spin) if t >= snap_at else 0.20 * up)
	v.set(&"hair_on_end", hold)
	v.set(&"channel_strain", hold if _peaked and t >= snap_at else 0.0)  # tapering off as it sinks
	clapping = clapping or (_peaked and t >= snap_at and up < CLAP_AT)
	v.set(&"celebrate", 1.0 if clapping else 0.0)
	return true


## Let go, and he's free to move. A hold that ends with it down has already
## eased him back to neutral; one cut short (`released` mid-air) rebounds.
func finish(released := false) -> void:
	if done:
		return
	done = true
	var v := imp.visual if is_instance_valid(imp) else null
	if v:
		v.channel_target = null
		v.set(&"channel_push", 0.0)
		v.set(&"channel_lift", -1.0)
		v.set(&"channel_recoil", 0.0)
		v.set(&"hair_on_end", 0.0)
		v.set(&"channel_strain", 1.0)
		v.set(&"channel_hold", 1.0)
		v.set(&"celebrate", 0.0)
		if clapping and released:
			v.set(&"celebrate_left", v.get(&"clap_after"))  # it's down: keep clapping a moment
		if released and _peaked and lift() > NEUTRAL_AT:
			v.motion_event(&"release")  # cut off mid-air: the arms fly up
	if is_instance_valid(imp):
		imp.frozen = _was_frozen
