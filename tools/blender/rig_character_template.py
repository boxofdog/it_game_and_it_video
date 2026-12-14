"""Auto-rig the owner's character template (the "Body" mesh in the Rig_Ready
collection): scale to 1.2 m, build the conventional armature, bone-heat
weights, attach_face/attach_back empties, placeholder idle/walk/run, then save a
rigged .blend and export a .glb. See assets/models/README.md.

Re-running overwrites hand edits made to the rigged file. Needs Blender 5.x:
  blender --background --python tools/blender/rig_character_template.py -- \
      <source.blend> <out.blend> <out.glb>
(or the `bpy` Python module: python rig_character_template.py -- ...)"""
import bpy, sys, math
from mathutils import Vector, Quaternion, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT_BLEND, OUT_GLB = args
S = 0.5  # 2.4 m tall -> 1.2 m (assets/models/README.md)

bpy.ops.wm.open_mainfile(filepath=SRC)
scene = bpy.context.scene
scene.render.fps = 30  # matches Godot's import sampling (animation/fps)
body = bpy.data.objects["Body"]
root = bpy.data.objects["Root"]
rig_coll = bpy.data.collections["Rig_Ready"]

# --- scale to project size (template parts follow their Root empty) ---------
for o in (body, root):
    o.location *= S
    o.scale *= S
bpy.ops.object.select_all(action='DESELECT')
body.hide_set(False)
body.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
bpy.context.view_layer.update()

def world_verts(name):
    o = bpy.data.objects[name]
    return [o.matrix_world @ v.co for v in o.data.vertices]

def bbox(name):
    ws = world_verts(name)
    return Vector([min(w[i] for w in ws) for i in range(3)]), Vector([max(w[i] for w in ws) for i in range(3)])

# Joint positions from the (scaled) template blockout parts.
torso_min, torso_max = bbox("Torso")
head_min, head_max = bbox("Head")
leg_min, leg_max = bbox("Leg.L")
hand_min, hand_max = bbox("Hand.L")
arm_verts = world_verts("Arm.L")
shoulder = max(arm_verts, key=lambda v: v.z)
shoulder = Vector((min(v.x for v in arm_verts), 0, shoulder.z))
hand_c = (hand_min + hand_max) / 2
hand_r = (hand_max.x - hand_min.x) / 2
arm_dir = (hand_c - shoulder).normalized()
leg_x = (leg_min.x + leg_max.x) / 2
crotch = leg_max.z - 0.02 * S
neck = head_min.z + 0.03 * S
print("joints: neck %.3f crotch %.3f shoulder %s hand %s leg_x %.3f" % (neck, crotch, tuple(shoulder), tuple(hand_c), leg_x))

# --- armature ----------------------------------------------------------------
arm_data = bpy.data.armatures.new("Rig")
rig = bpy.data.objects.new("Rig", arm_data)
rig_coll.objects.link(rig)
rig.show_in_front = True
bpy.ops.object.select_all(action='DESELECT')
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
eb = arm_data.edit_bones

def bone(name, head, tail, parent=None, connect=False):
    b = eb.new(name)
    b.head, b.tail = Vector(head), Vector(tail)
    if parent:
        b.parent = eb[parent]
        b.use_connect = connect
    return b

chest_z = crotch + (neck - crotch) * 0.45
bone("hips", (0, 0, crotch), (0, 0, chest_z))
bone("chest", (0, 0, chest_z), (0, 0, neck), "hips", True)
bone("head", (0, 0, neck), (0, 0, head_max.z), "chest", True)
ANKLE = 0.05 * S * 2  # ankle height above the floor (feet are the leg tips)
hip_z = crotch - 0.04 * S
knee_z = (hip_z + ANKLE) / 2
for side, sx in (("L", 1), ("R", -1)):
    m = lambda v: Vector((v.x * sx, v.y, v.z))
    wrist = hand_c - arm_dir * hand_r
    elbow = (shoulder + wrist) / 2
    bone(f"upper_arm.{side}", m(shoulder), m(elbow), "chest")
    bone(f"forearm.{side}", m(elbow), m(wrist), f"upper_arm.{side}", True)
    bone(f"hand.{side}", m(wrist), m(hand_c + arm_dir * hand_r), f"forearm.{side}", True)
    bone(f"thigh.{side}", (leg_x * sx, 0, hip_z), (leg_x * sx, 0, knee_z), "hips")
    bone(f"shin.{side}", (leg_x * sx, 0, knee_z), (leg_x * sx, 0, ANKLE), f"thigh.{side}", True)
    bone(f"foot.{side}", (leg_x * sx, 0, ANKLE), (leg_x * sx, -0.06 * S * 2, 0.0), f"shin.{side}", True)
THIGH_LEN = hip_z - knee_z
SHIN_LEN = knee_z - ANKLE
for b in eb:
    b.roll = 0.0
bpy.ops.object.mode_set(mode='OBJECT')

# --- skin: automatic (bone heat) weights --------------------------------------
bpy.ops.object.select_all(action='DESELECT')
body.select_set(True)
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.parent_set(type='ARMATURE_AUTO')
unweighted = [v.index for v in body.data.vertices if sum(g.weight for g in v.groups) < 1e-4]
print("vertex groups:", sorted(g.name for g in body.vertex_groups), "unweighted verts:", len(unweighted))
if unweighted:
    raise SystemExit("automatic weights failed for %d vertices" % len(unweighted))

# --- attachment empties not given by bones (face, back) ------------------------
def empty(name, parent_bone, world_pos):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'ARROWS'
    e.empty_display_size = 0.08
    rig_coll.objects.link(e)
    e.parent = rig
    e.parent_type = 'BONE'
    e.parent_bone = parent_bone
    bpy.context.view_layer.update()
    e.matrix_world = Matrix.Translation(world_pos)
    return e
head_c = (head_min + head_max) / 2
face = empty("attach_face", "head", Vector((0, head_min.y, head_c.z)))
back = empty("attach_back", "chest", Vector((0, torso_max.y, (crotch + neck) / 2)))

# --- placeholder material ------------------------------------------------------
mat = bpy.data.materials.new("Clay (placeholder)")
mat.diffuse_color = (0.40, 0.31, 0.23, 1)  # linear; about #A89482 on screen
bsdf = mat.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Base Color"].default_value = mat.diffuse_color
bsdf.inputs["Roughness"].default_value = 0.9
body.data.materials.clear()
body.data.materials.append(mat)

# --- placeholder animations ----------------------------------------------------
# Rotations are given in world terms (the character faces -Y) and converted
# into each bone's local space, so an axis follows the parent bone's pose.
# Positive X swings a hanging limb backward and tips an upright bone forward.
# Every frame is keyed. While a foot is planted, the hips are moved so the
# ankle stays exactly at floor height. The game measures that planted stride
# to sync cadence to speed (scripts/characters/glb_character_visual.gd).
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
rig.animation_data_create()
for pb in rig.pose.bones:
    pb.rotation_mode = 'QUATERNION'

def pose(frame, rots, offsets, stretch=None):
    for name, parts in rots.items():
        q = Quaternion()
        if isinstance(parts, Quaternion):
            q = parts
        else:
            for axis, deg in parts:
                q = q @ Quaternion(axis, math.radians(deg))
        pb = rig.pose.bones[name]
        rest = pb.bone.matrix_local.to_3x3()
        pb.rotation_quaternion = (rest.inverted() @ q.to_matrix() @ rest).to_quaternion()
        pb.keyframe_insert("rotation_quaternion", frame=frame)
    for name, off in offsets.items():
        pb = rig.pose.bones[name]
        pb.location = pb.bone.matrix_local.to_3x3().inverted() @ Vector(off)
        pb.keyframe_insert("location", frame=frame)
    for name, k in (stretch or {}).items():
        pb = rig.pose.bones[name]
        pb.scale = (1 / math.sqrt(k), k, 1 / math.sqrt(k))
        pb.keyframe_insert("scale", frame=frame)

def reset():
    for pb in rig.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)

def new_action(name, length):
    reset()
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    act.use_frame_range = True
    act.frame_start, act.frame_end = 0, length
    rig.animation_data.action = act
    return act

lerp = lambda a, b, t: a + (b - a) * t
smooth = lambda t: t * t * (3 - 2 * t)
cyc = lambda p: math.cos(p * math.tau)

def leg_ik(z, span):
    """Thigh and knee angles (degrees) that put the ankle `z` behind the hip
    (negative = ahead) and `span` below it."""
    reach = THIGH_LEN + SHIN_LEN - 1e-4
    d = min(math.hypot(z, span), reach)
    c = (d * d - THIGH_LEN ** 2 - SHIN_LEN ** 2) / (2 * THIGH_LEN * SHIN_LEN)
    knee = math.acos(max(-1.0, min(1.0, c)))
    thigh = math.atan2(z, span) - math.atan2(SHIN_LEN * math.sin(knee), THIGH_LEN + SHIN_LEN * math.cos(knee))
    return math.degrees(thigh), math.degrees(knee)

def hermite(a, b, ma, mb, s):
    return ((2 * s**3 - 3 * s**2 + 1) * a + (s**3 - 2 * s**2 + s) * ma
            + (-2 * s**3 + 3 * s**2) * b + (s**3 - s**2) * mb)

def locomotion(name, frames, duty, reach, low, bob, lift, upper_fn, toe=12.0, kick=1.0,
               twist=0.0, hike=0.0, sway=0.0, tilt=0.0):
    """An IK gait. The pelvis follows its own smooth motion: a bob (`low` x leg
    length above the ankles at each foot contact, `bob` m higher mid-step), a
    `twist` (degrees; the forward leg's hip leads), a `hike` (degrees; the
    planted side's hip rises), a `sway` (m, over the planted foot) and a
    forward `tilt`. The chest counters the twist and hike. Each foot is planted
    for `duty` of the cycle, sliding back at an even speed from `reach` x leg
    length ahead of the hip to the same distance behind, then swings forward on
    an arc `lift` m high (`kick` < 1 brings its peak earlier: the heel flicks
    up behind before the knee drives forward). Legs are solved in 3D from wherever the pelvis puts
    each hip joint, so planted feet stay put and flat. The right leg runs half
    a cycle behind the left."""
    new_action(name, frames)
    L = THIGH_LEN + SHIN_LEN
    R = reach * L
    swing_tangent = 0.3 * 2 * R * (1 - duty) / duty  # foot eases out of / into the planted slide
    hips_head = rig.data.bones["hips"].head_local
    for f in range(frames + 1):
        p = (f % frames) / frames
        span = low * L + bob * (1 - math.cos(p * math.tau * 2)) / 2
        yaw = -twist * math.cos(p * math.tau)     # left leg forward at p = 0
        roll = -hike * math.sin(p * math.tau)     # left planted for the first half
        shift = Vector((sway * math.sin(p * math.tau), 0, span - L))
        pelvis = Quaternion(Z, math.radians(yaw)) @ Quaternion(Y, math.radians(roll)) @ Quaternion(X, math.radians(tilt))
        rots, offs, stretch = upper_fn(p)
        rots["hips"] = pelvis
        rots["chest"] = [(X, -tilt), (Y, -0.8 * roll), (Z, -yaw)] + rots.get("chest", [])
        for side, q in (("L", p), ("R", (p + 0.5) % 1.0)):
            if q < duty:
                z, height, toes = lerp(-R, R, q / duty), 0.0, 0.0
            else:
                t = (q - duty) / (1 - duty)
                z = hermite(R, -R, swing_tangent, swing_tangent, t)
                height = lift * math.sin(math.pi * t ** kick)
                toes = toe * math.sin(math.pi * t)
            thigh_bone = rig.data.bones[f"thigh.{side}"]
            hip = hips_head + shift + pelvis @ (thigh_bone.head_local - hips_head)
            ankle = Vector((thigh_bone.head_local.x, z, ANKLE + height))
            v = pelvis.inverted() @ (ankle - hip)      # hip -> ankle, pelvis frame
            sag, knee = leg_ik(v.y, math.hypot(v.x, v.z))
            spread = math.degrees(math.atan2(-v.x, -v.z))
            q_thigh = Quaternion(Y, math.radians(spread)) @ Quaternion(X, math.radians(sag))
            q_shin = Quaternion(X, math.radians(knee))
            rots[f"thigh.{side}"] = q_thigh
            rots[f"shin.{side}"] = q_shin
            # Foot level in the world (plus toe droop while swinging).
            rots[f"foot.{side}"] = (pelvis @ q_thigh @ q_shin).inverted() @ Quaternion(X, math.radians(toes))
        offs["hips"] = (shift.x + offs.get("hips", (0, 0, 0))[0], 0, shift.z)
        pose(f, rots, offs, stretch)

def bounce(p, lag):
    """Twice-per-cycle wave, +1 at the pelvis's low point, `lag` (0..1) behind it."""
    return math.cos((p - lag) * math.tau * 2)

# Jog arms: elbows bent and tucked in by the belly. Rotations are given for the
# left arm; the right mirrors them (opposite phase, mirrored Y/Z).
def jog_arms(rots, a, swing, tuck, bend, pump, inward):
    """a = +1 when the left arm is back. swing: shoulder swing (deg); tuck:
    upper arm in toward the body; bend: elbow; pump: extra elbow bend as the
    arm comes forward; inward: forearm angled toward the midline."""
    for side, sx, ph in (("L", 1, a), ("R", -1, -a)):
        rots[f"upper_arm.{side}"] = [(X, swing * ph), (Y, sx * tuck)]
        rots[f"forearm.{side}"] = [(Z, -sx * inward), (X, -(bend + pump * max(0.0, -ph)))]
        rots[f"hand.{side}"] = [(X, -8)]

# Walk: a little jog. Planted 36% per foot (a float between steps), leaning
# in, elbows tucked, a small heel flick.
def walk_upper(p):
    s = cyc(p)              # +1 when the left leg is forward
    rots = {
        "chest": [(X, 11 + 1.5 * bounce(p, 0.08)), (Z, 5 * s)],
        "head": [(X, -8 + 2.5 * bounce(p, 0.16)), (Z, -3 * s)],
    }
    jog_arms(rots, cyc(p - 0.06), swing=24, tuck=20, bend=78, pump=14, inward=22)
    # Squash a touch as the body lands, stretch as it rises.
    return rots, {}, {"chest": 1 + 0.02 * -bounce(p, 0.06)}

# Sprint: a high-kick run. Planted 24% per foot, a strong lean, heels kicking
# up behind, big pumping arms driving the hands up as they come forward.
def run_upper(p):
    s = cyc(p)
    rots = {
        "chest": [(X, 20 + 2 * bounce(p, 0.08)), (Z, 7 * s)],
        "head": [(X, -14 + 3 * bounce(p, 0.16)), (Z, -4 * s)],
    }
    jog_arms(rots, cyc(p - 0.04), swing=50, tuck=14, bend=72, pump=30, inward=14)
    return rots, {}, {"chest": 1 + 0.03 * -bounce(p, 0.06)}

# Idle: breathing, a slow weight shift, relaxed elbows, the head lagging behind.
new_action("idle", 90)
for f in range(0, 91, 3):
    p = f / 90
    b = math.sin(p * math.tau)
    pose(f, {
        "chest": [(X, -1.6 * b)],
        "head": [(X, 1.8 * math.sin(p * math.tau - 0.7)), (Z, 3 * math.sin(p * math.tau * 0.5))],
        "hips": [(Y, 1.5 * b)],
        "upper_arm.L": [(Y, 5 + 2 * b)], "upper_arm.R": [(Y, -5 - 2 * b)],
        "forearm.L": [(X, -10 - 3 * b)], "forearm.R": [(X, -10 - 3 * b)],
    }, {"hips": (0.006 * b, 0, -0.004 * (1 - math.cos(p * math.tau)) / 2)})

locomotion("walk", 30, duty=0.36, reach=0.62, low=0.77, bob=0.025, lift=0.055, upper_fn=walk_upper,
           kick=0.85, twist=8, hike=5, sway=0.010, tilt=7)
locomotion("run", 24, duty=0.24, reach=0.72, low=0.68, bob=0.035, lift=0.12, upper_fn=run_upper,
           toe=30.0, kick=0.6, twist=12, hike=4, sway=0.005, tilt=12)
rig.animation_data.action = None
reset()

bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

# --- export -------------------------------------------------------------------
bpy.ops.object.select_all(action='DESELECT')
for o in (body, rig, face, back):
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=True, export_yup=True,
                          export_apply=True, export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_def_bones=False, export_force_sampling=True)
print("exported", OUT_GLB, [a.name for a in bpy.data.actions])
