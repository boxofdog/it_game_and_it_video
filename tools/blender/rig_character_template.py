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

def leg_height(thigh, knee):
    """Vertical hip-to-ankle span for a leg (degrees from straight down)."""
    return THIGH_LEN * math.cos(math.radians(thigh)) + SHIN_LEN * math.cos(math.radians(thigh + knee))

def ankle_z(thigh, knee):
    return THIGH_LEN * math.sin(math.radians(thigh)) + SHIN_LEN * math.sin(math.radians(thigh + knee))

def planted_thigh(front, back, s, knee):
    """Thigh angle that moves a planted ankle at an even speed from the
    front (contact) angle to the back (push-off) angle."""
    target = lerp(ankle_z(front, 0), ankle_z(back, 0), s)
    lo, hi = min(front, back) - 30, max(front, back) + 30
    for _ in range(40):
        mid = (lo + hi) / 2
        if ankle_z(mid, knee) < target:
            lo = mid
        else:
            hi = mid
    return (lo + hi) / 2

def leg_ik(z, span):
    """Thigh and knee angles that put the ankle `z` ahead/behind and `span` below the hip."""
    reach = THIGH_LEN + SHIN_LEN - 1e-4
    d = min(math.hypot(z, span), reach)
    c = (d * d - THIGH_LEN ** 2 - SHIN_LEN ** 2) / (2 * THIGH_LEN * SHIN_LEN)
    knee = math.acos(max(-1.0, min(1.0, c)))
    thigh = math.atan2(z, span) - math.atan2(SHIN_LEN * math.sin(knee), THIGH_LEN + SHIN_LEN * math.cos(knee))
    return math.degrees(thigh), math.degrees(knee)

def locomotion(name, frames, duty, leg_fn, upper_fn, flight=0.0, swing_lift=None):
    """leg_fn(p) -> (thigh, knee, foot, planted) for a leg at phase p (0 = contact).
    The right leg runs half a cycle behind the left. With swing_lift, a swinging
    foot follows an arc (lift-off spot to contact spot, `swing_lift` m above the
    floor at its peak) solved by IK, instead of leg_fn's swing angles."""
    new_action(name, frames)
    rest_span = THIGH_LEN + SHIN_LEN
    for f in range(frames + 1):
        p = (f % frames) / frames
        phases = {"L": p, "R": (p + 0.5) % 1.0}
        legs = {side: leg_fn(ph) for side, ph in phases.items()}
        planted = [leg_height(t, k) for (t, k, _, on) in legs.values() if on]
        if planted:
            drop = min(planted) - rest_span
        else:  # airborne: arc from take-off height to landing height
            q = ((p % 0.5) - duty) / (0.5 - duty)
            takeoff = leg_height(*leg_fn(duty - 1e-4)[:2]) - rest_span
            landing = leg_height(*leg_fn(0.0)[:2]) - rest_span
            drop = lerp(takeoff, landing, q) + flight * math.sin(math.pi * q)
        if swing_lift is not None:
            off_t, off_k = leg_fn(duty - 1e-4)[:2]
            on_t, on_k = leg_fn(0.0)[:2]
            for side, (thigh, knee, foot, on) in list(legs.items()):
                if on:
                    continue
                s = (phases[side] - duty) / (1 - duty)
                z = lerp(ankle_z(off_t, off_k), ankle_z(on_t, on_k), smooth(s))
                span = rest_span + drop - swing_lift * math.sin(math.pi * s)
                thigh, knee = leg_ik(z, span)
                legs[side] = (thigh, knee, foot, on)
        # A swinging foot must clear the floor. Use the knee angle nearest the
        # intended one that does. (With the thigh forward, a little extra knee
        # can lengthen the leg, so search both ways rather than only bending.)
        for side, (thigh, knee, foot, on) in list(legs.items()):
            if not on and leg_height(thigh, knee) > rest_span + drop - 0.003:
                ok = [k / 2 for k in range(0, 281) if leg_height(thigh, k / 2) <= rest_span + drop - 0.003]
                if ok:
                    knee = min(ok, key=lambda k: abs(k - knee))
                legs[side] = (thigh, knee, foot, on)
        rots, offs, stretch = upper_fn(p)
        for side, (thigh, knee, foot, _) in legs.items():
            rots[f"thigh.{side}"] = [(X, thigh)]
            rots[f"shin.{side}"] = [(X, knee)]
            rots[f"foot.{side}"] = [(X, foot)]
        offs["hips"] = (offs.get("hips", (0, 0, 0))[0], 0, drop + offs.get("hips", (0, 0, 0))[2])
        pose(f, rots, offs, stretch)

# Walk: a bouncy stride. Long reach, and each foot is planted only 42% of the
# cycle, so there is a little lift between steps. Less time planted means a
# longer cycle for the same speed: fewer, springier steps.
WALK_DUTY = 0.42
def walk_leg(p):
    if p < WALK_DUTY:
        s = p / WALK_DUTY
        knee = 12 * math.sin(math.pi * s)
        thigh = planted_thigh(-46, 46, s, knee)
        return thigh, knee, -(thigh + knee), True
    s = (p - WALK_DUTY) / (1 - WALK_DUTY)
    thigh = lerp(46, -46, smooth(s))
    knee = 60 * math.sin(math.pi * s) ** 0.8
    return thigh, knee, -(thigh + knee) * 0.35 + 15 * (1 - s), False

def bounce(p, lag):
    """Twice-per-cycle bounce, lagging behind the hips by `lag` (0..1)."""
    return math.cos((p - lag) * math.tau * 2)

def walk_upper(p):
    s = cyc(p)              # +1 when the left leg is forward
    a = cyc(p - 0.06)       # arms trail slightly
    side = math.sin(p * math.tau)
    # The pelvis only bobs (so planted feet stay put); sway and twist live in
    # the chest and shoulders.
    rots = {
        "chest": [(X, 4 + 2 * bounce(p, 0.08)), (Z, 9 * s), (Y, -3 * side)],
        "head": [(X, -3 + 4 * bounce(p, 0.16)), (Z, -4 * s)],
        "upper_arm.L": [(X, 32 * a), (Y, 8 + 4 * bounce(p, 0.1))], "upper_arm.R": [(X, -32 * a), (Y, -8 - 4 * bounce(p, 0.1))],
        "forearm.L": [(X, -(16 + 18 * max(0, -a)))], "forearm.R": [(X, -(16 + 18 * max(0, a)))],
    }
    # Squash on landing, stretch at the top, a beat behind the hips.
    return rots, {}, {"chest": 1 + 0.035 * -bounce(p, 0.06)}

# Jog: planted 25% per foot (lots of hang time), a short airborne bounce, lean, bent pumping arms.
RUN_DUTY = 0.25
def run_leg(p):
    if p < RUN_DUTY:
        s = p / RUN_DUTY
        knee = 20 * math.sin(math.pi * s)
        thigh = planted_thigh(-46, 54, s, knee)
        return thigh, knee, -(thigh + knee), True
    s = (p - RUN_DUTY) / (1 - RUN_DUTY)
    thigh = lerp(54, -58, smooth(min(s / 0.75, 1))) if s < 0.75 else lerp(-58, -46, smooth((s - 0.75) / 0.25))
    knee = 100 * math.sin(math.pi * min(s / 0.9, 1)) ** 0.7
    return thigh, knee, 25 * math.sin(math.pi * s), False

def run_upper(p):
    s = cyc(p)
    a = cyc(p - 0.04)
    side = math.sin(p * math.tau)
    rots = {
        "chest": [(X, 14 + 3 * bounce(p, 0.08)), (Z, 12 * s), (Y, -3 * side)],
        "head": [(X, -11 + 5 * bounce(p, 0.16)), (Z, -5 * s)],
        "upper_arm.L": [(X, 36 * a), (Y, 16)], "upper_arm.R": [(X, -36 * a), (Y, -16)],
        "forearm.L": [(X, -(82 + 16 * a))], "forearm.R": [(X, -(82 - 16 * a))],
        "hand.L": [(X, -10)], "hand.R": [(X, -10)],
    }
    return rots, {}, {"chest": 1 + 0.05 * -bounce(p, 0.06)}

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

locomotion("walk", 30, WALK_DUTY, walk_leg, walk_upper, flight=0.03, swing_lift=0.06)
locomotion("run", 24, RUN_DUTY, run_leg, run_upper, flight=0.07)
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
