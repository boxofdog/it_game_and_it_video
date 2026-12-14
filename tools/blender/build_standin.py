"""Build the player stand-in from the owner's turnaround sketch: a big round
head (dark void face, cream pill eyes), a soft bean body with a real
waist and hips, short peg legs tapering to points, thin noodle arms with ball
fists. Rigged with the shared bone names (assets/models/README.md) and
hand-animated: idle, a bouncy peg-step walk, a scurrying run.

It is a stand-in for the owner's finished Blender model, which can reuse its
animations. Needs Blender 5.x (or the `bpy` module):
  python build_standin.py -- <out.blend> <out.glb>"""
import bpy, bmesh, sys, math
from mathutils import Vector, Quaternion, Matrix

OUT_BLEND, OUT_GLB = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 30  # matches Godot's import sampling
coll = scene.collection

# --- proportions (metres; Z up, the character faces -Y) -----------------------
HEIGHT = 1.2
HEAD_R = 0.285                  # head is ~48% of the height
HEAD_Z = HEIGHT - HEAD_R        # head centre
HIP_Z = 0.22                    # hip joints (legs are ~1/6 of the height)
ANKLE = 0.03                    # ankle height: the peg tip is below it
LEG_X = 0.074
SHOULDER = Vector((0.088, 0, 0.585))
ARM_ANGLE = math.radians(35)    # short arms out from high shoulders, clear of the body
ARM_LEN = 0.19
FIST_R = 0.062
ARM_DIR = Vector((math.sin(ARM_ANGLE), 0, -math.cos(ARM_ANGLE)))
WRIST = SHOULDER + ARM_DIR * ARM_LEN
FIST = WRIST + ARM_DIR * (FIST_R * 0.7)
THIGH_LEN = SHIN_LEN = (HIP_Z - ANKLE) / 2

# --- mesh helpers ----------------------------------------------------------------
def lathe(rings, segments=24):
    """Closed surface through rings [(z, rx, ry_front, ry_back, cx)], bottom to
    top: half-ellipses, deeper toward the back (+Y) or front (-Y) as given, with
    a pole below the first ring and above the last."""
    bm = bmesh.new()
    loops = []
    for z, rx, ryf, ryb, cx in rings:
        ring = []
        for i in range(segments):
            a = i * math.tau / segments
            ring.append(bm.verts.new((cx + rx * math.cos(a), math.sin(a) * (ryb if math.sin(a) > 0 else ryf), z)))
        loops.append(ring)
    for lo, hi in zip(loops, loops[1:]):
        for i in range(segments):
            bm.faces.new((lo[i], lo[(i + 1) % segments], hi[(i + 1) % segments], hi[i]))
    for ring, z, cx, flip in ((loops[0], rings[0][0] - 0.01, rings[0][4], True), (loops[-1], rings[-1][0] + 0.01, rings[-1][4], False)):
        pole = bm.verts.new((cx, 0, z))
        for i in range(segments):
            bm.faces.new((ring[(i + 1) % segments], ring[i], pole) if flip else (ring[i], ring[(i + 1) % segments], pole))
    return bm

def tube(start, direction, radii, length, segments=16):
    """A capped tube from `start` along `direction`; radii from start to end."""
    n = len(radii) - 1
    bm = lathe([(-length * (n - i) / n, r, r, r, 0) for i, r in enumerate(reversed(radii))], segments)
    rot = Vector((0, 0, -1)).rotation_difference(direction).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(start) @ rot, verts=bm.verts)
    return bm

def sphere(center, radii, segments=24, rings=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ Matrix.Diagonal((*radii, 1)), verts=bm.verts)
    return bm

def smooth01(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)

def add(bm_into, bm):
    vmap = {v: bm_into.verts.new(v.co) for v in bm.verts}
    for f in bm.faces:
        bm_into.faces.new([vmap[v] for v in f.verts])
    bm.free()

# --- clay: body, legs, arms and fists fused into one surface ---------------------
clay_bm = bmesh.new()
# Body: no neck; the shoulders run straight up into the head, and the body
# widens gently to the hips, its sides running on down into the legs. From the
# side the lower back swoops in.
add(clay_bm, lathe([(z, rx, f, b, 0) for z, rx, f, b in (
    (0.22, 0.10, 0.07, 0.08), (0.26, 0.145, 0.095, 0.105), (0.32, 0.148, 0.10, 0.112),
    (0.40, 0.138, 0.098, 0.09), (0.48, 0.124, 0.094, 0.072), (0.55, 0.11, 0.089, 0.074),
    (0.61, 0.10, 0.085, 0.078), (0.66, 0.097, 0.082, 0.076), (0.72, 0.085, 0.072, 0.068))]))
# Legs: each half of the hips, splitting from a high, narrow V and tapering to
# a soft point.
for sx in (1, -1):
    add(clay_bm, lathe([(z, r, f, b, sx * LEG_X) for z, r, f, b in (
        (0.004, 0.006, 0.006, 0.006), (0.02, 0.022, 0.022, 0.024), (0.05, 0.04, 0.04, 0.045),
        (0.09, 0.054, 0.058, 0.065), (0.14, 0.064, 0.073, 0.08), (0.20, 0.07, 0.082, 0.092),
        (0.26, 0.074, 0.09, 0.10), (0.32, 0.074, 0.09, 0.10))]))
# Noodle arms, flaring into the shoulder, and ball fists.
for sx in (1, -1):
    m = Vector((sx, 1, 1))
    add(clay_bm, tube(SHOULDER * m, ARM_DIR * m, [0.04, 0.035, 0.033, 0.032, 0.031, 0.031], ARM_LEN))
    add(clay_bm, sphere(FIST * m, (FIST_R,) * 3, 16, 8))
clay_mesh = bpy.data.meshes.new("Clay")
clay_bm.to_mesh(clay_mesh)
clay_bm.free()
clay = bpy.data.objects.new("Body", clay_mesh)
coll.objects.link(clay)
bpy.context.view_layer.objects.active = clay
remesh = clay.modifiers.new("Fuse", 'REMESH')
remesh.mode, remesh.voxel_size, remesh.use_smooth_shade = 'VOXEL', 0.006, True
smooth = clay.modifiers.new("Fillet", 'SMOOTH')
smooth.factor, smooth.iterations = 0.6, 12
decimate = clay.modifiers.new("Lighten", 'DECIMATE')
decimate.ratio = 0.3
for mod in ("Fuse", "Fillet", "Lighten"):
    bpy.ops.object.modifier_apply(modifier=mod)
print("clay verts", len(clay_mesh.vertices))

def clay_weights(co):
    """Skin weights for a point of the fused clay surface: body (hips/chest by
    height), blending into peg legs below the seat, noodle arms out from the
    shoulders and fists at their ends."""
    w = {}
    def mix(into, f):
        for k in w:
            w[k] *= 1 - f
        for k, v in into.items():
            w[k] = w.get(k, 0.0) + v * f
    t = smooth01((co.z - 0.36) / 0.14)
    w.update({"hips": 1 - t, "chest": t})
    side, sx = ("L", 1) if co.x >= 0 else ("R", -1)
    # Legs, below the seat (not the crotch between them).
    leg_f = smooth01((0.27 - co.z) / 0.07) * smooth01(abs(co.x) / 0.03)
    if leg_f > 0:
        k = smooth01((HIP_Z - 0.05 - co.z) / 0.11)
        f = smooth01((ANKLE + 0.012 - co.z) / 0.012)
        mix({f"thigh.{side}": (1 - k), f"shin.{side}": k * (1 - f), f"foot.{side}": k * f}, leg_f)
    # Arms: near the arm's axis, past the shoulder.
    m = Vector((sx, 1, 1))
    start, direction = SHOULDER * m, ARM_DIR * m
    rel = co - start
    s = rel.dot(direction) / ARM_LEN
    d = (rel - direction * rel.dot(direction)).length
    arm_f = smooth01(s / 0.2) * (1 - smooth01((d - 0.045) / 0.03))
    if arm_f > 0 and s < 1.1:
        k = smooth01((s - 0.25) / 0.5)
        mix({f"upper_arm.{side}": 1 - k, f"forearm.{side}": k}, arm_f)
    hand_f = 1 - smooth01(((co - FIST * m).length - FIST_R) / 0.02)
    if hand_f > 0:
        mix({f"hand.{side}": 1.0}, hand_f)
    return w

# --- head (a void) and eyes: flat cream pills ----------------------------------
head_bm = bmesh.new()
add(head_bm, sphere(Vector((0, 0, HEAD_Z)), (HEAD_R,) * 3, 32, 16))
eye_faces_from = len(head_bm.faces)
for sx in (1, -1):
    ex, ez = 0.095 * sx, HEAD_Z - 0.02
    ey = -math.sqrt(HEAD_R ** 2 - ex ** 2 - (ez - HEAD_Z) ** 2) + 0.006
    eye = sphere(Vector((0, 0, 0)), (0.03, 0.012, 0.075), 16, 10)
    # Sit flush on the head: face along the surface normal there.
    normal = Vector((ex, ey, ez - HEAD_Z)).normalized()
    bmesh.ops.transform(eye, matrix=Matrix.Translation((ex, ey, ez)) @ Vector((0, -1, 0)).rotation_difference(normal).to_matrix().to_4x4(), verts=eye.verts)
    add(head_bm, eye)
head_bm.faces.ensure_lookup_table()
for i, f in enumerate(head_bm.faces):
    f.material_index = 1 if i >= eye_faces_from else 0
    f.smooth = True
head_mesh = bpy.data.meshes.new("Head")
head_bm.to_mesh(head_mesh)
head_bm.free()
head = bpy.data.objects.new("Head", head_mesh)
coll.objects.link(head)

# --- materials -------------------------------------------------------------------
def material(name, color, emission=None, rough=0.9):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Specular IOR Level"].default_value = 0.15  # matte, no shine
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1)
        bsdf.inputs["Emission Strength"].default_value = 0.3  # stays readable in shade
    return mat
# Soft and matte. Colours are linear: clay about #B8A391, void about #3B3433.
clay_mesh.materials.append(material("Clay (placeholder)", (0.47, 0.36, 0.28), rough=0.85))
head_mesh.materials.append(material("Void", (0.044, 0.036, 0.034), rough=1.0))
head_mesh.materials.append(material("Eye", (0.80, 0.72, 0.60), emission=(0.80, 0.72, 0.60), rough=1.0))

# --- armature (shared bone names) ------------------------------------------------
arm_data = bpy.data.armatures.new("Rig")
rig = bpy.data.objects.new("Rig", arm_data)
coll.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
eb = arm_data.edit_bones
def bone(name, head, tail, parent=None, connect=False):
    b = eb.new(name)
    b.head, b.tail = Vector(head), Vector(tail)
    b.roll = 0.0
    if parent:
        b.parent = eb[parent]
        b.use_connect = connect
    return b
bone("hips", (0, 0, HIP_Z), (0, 0, 0.42))
bone("chest", (0, 0, 0.42), (0, 0, HEAD_Z - HEAD_R), "hips", True)
bone("head", (0, 0, HEAD_Z - HEAD_R), (0, 0, HEIGHT), "chest", True)
for side, sx in (("L", 1), ("R", -1)):
    m = Vector((sx, 1, 1))
    elbow = SHOULDER + ARM_DIR * (ARM_LEN / 2)
    bone(f"upper_arm.{side}", SHOULDER * m, elbow * m, "chest")
    bone(f"forearm.{side}", elbow * m, WRIST * m, f"upper_arm.{side}", True)
    bone(f"hand.{side}", WRIST * m, (WRIST + ARM_DIR * FIST_R * 1.8) * m, f"forearm.{side}", True)
    knee = (sx * LEG_X, 0, ANKLE + SHIN_LEN)
    bone(f"thigh.{side}", (sx * LEG_X, 0, HIP_Z), knee, "hips")
    bone(f"shin.{side}", knee, (sx * LEG_X, 0, ANKLE), f"thigh.{side}", True)
    bone(f"foot.{side}", (sx * LEG_X, 0, ANKLE), (sx * LEG_X, -0.03, 0.0), f"shin.{side}", True)
bpy.ops.object.mode_set(mode='OBJECT')

for obj, weight_fn in ((clay, clay_weights), (head, lambda co: {"head": 1.0})):
    for name in [b.name for b in arm_data.bones]:
        obj.vertex_groups.new(name=name)
    for v in obj.data.vertices:
        for bname, value in weight_fn(v.co).items():
            if value > 1e-4:
                obj.vertex_groups[bname].add([v.index], value, 'REPLACE')
# One mesh: the clay and the head.
bpy.ops.object.select_all(action='DESELECT')
head.select_set(True)
clay.select_set(True)
bpy.context.view_layer.objects.active = clay
bpy.ops.object.join()
body = clay
body.parent = rig
body.modifiers.new("Armature", 'ARMATURE').object = rig

# Attachment empties not given by bones.
def empty(name, parent_bone, world_pos):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = 'ARROWS'
    e.empty_display_size = 0.08
    coll.objects.link(e)
    e.parent = rig
    e.parent_type = 'BONE'
    e.parent_bone = parent_bone
    bpy.context.view_layer.update()
    e.matrix_world = Matrix.Translation(world_pos)
    return e
face = empty("attach_face", "head", Vector((0, -HEAD_R, HEAD_Z)))
back = empty("attach_back", "chest", Vector((0, 0.12, 0.45)))

# --- animation -------------------------------------------------------------------
# Rotations are given in world terms (the character faces -Y) and converted
# into each bone's local space. Positive X swings a hanging limb backward and
# tips an upright bone forward. Legs are solved by IK from wherever the pelvis
# puts each hip joint, so planted feet stay put (the game measures that planted
# stride to sync cadence to speed).
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
rig.animation_data_create()
for pb in rig.pose.bones:
    pb.rotation_mode = 'QUATERNION'

def pose(frame, rots, offsets, stretch=None):
    for name, parts_ in rots.items():
        q = parts_ if isinstance(parts_, Quaternion) else Quaternion()
        if not isinstance(parts_, Quaternion):
            for axis, deg in parts_:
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

def new_action(name, length):
    for pb in rig.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    act.use_frame_range = True
    act.frame_start, act.frame_end = 0, length
    rig.animation_data.action = act

lerp = lambda a, b, t: a + (b - a) * t
cyc = lambda p: math.cos(p * math.tau)

def leg_ik(z, span):
    """Thigh and knee angles (degrees) putting the ankle `z` behind the hip
    (negative = ahead) and `span` below it."""
    d = min(math.hypot(z, span), THIGH_LEN + SHIN_LEN - 1e-4)
    c = (d * d - THIGH_LEN ** 2 - SHIN_LEN ** 2) / (2 * THIGH_LEN * SHIN_LEN)
    knee = math.acos(max(-1.0, min(1.0, c)))
    thigh = math.atan2(z, span) - math.atan2(SHIN_LEN * math.sin(knee), THIGH_LEN + SHIN_LEN * math.cos(knee))
    return math.degrees(thigh), math.degrees(knee)

def hermite(a, b, ma, mb, s):
    return ((2 * s**3 - 3 * s**2 + 1) * a + (s**3 - 2 * s**2 + s) * ma
            + (-2 * s**3 + 3 * s**2) * b + (s**3 - s**2) * mb)

def gait(name, frames, duty, reach, hop, lift, kick, upper_fn, twist, hike, sway, tilt, toe=20.0):
    """A hopping peg-step. Each foot is planted for `duty` of the cycle, sliding
    back at an even speed from `reach` x leg length ahead of the hip to the same
    distance behind, then swings forward on an arc `lift` m high (`kick` < 1
    flicks the tip up behind first). The pelvis is lowest mid-step and rises
    `hop` m between steps (a smooth wave), waddles (`hike` deg, the planted
    side up; `sway` m over the planted foot), twists with the forward leg
    (`twist` deg) and tilts forward (`tilt`). The chest counters the waddle and
    twist. The right leg runs half a cycle behind the left."""
    new_action(name, frames)
    L = THIGH_LEN + SHIN_LEN
    R = reach * L
    wave = lambda p: (1 - math.cos(math.tau * 2 * (p - duty / 2))) / 2  # 0 mid-step, 1 between
    # Lowest pelvis height that lets a planted leg still reach its foot.
    low = min(math.sqrt((0.99 * L) ** 2 - lerp(-R, R, q / duty) ** 2) - hop * wave(q)
              for q in (i * duty / 40 for i in range(41)))
    low = min(low, 0.96 * L)
    swing_tangent = 0.3 * 2 * R * (1 - duty) / duty
    hips_head = rig.data.bones["hips"].head_local
    for f in range(frames + 1):
        p = (f % frames) / frames
        span = low + hop * wave(p)
        yaw = -twist * cyc(p)                      # left leg forward at p = 0
        roll = -hike * math.sin(p * math.tau)      # left planted for the first half
        shift = Vector((sway * math.sin(p * math.tau), 0, span - L))
        pelvis = Quaternion(Z, math.radians(yaw)) @ Quaternion(Y, math.radians(roll)) @ Quaternion(X, math.radians(tilt))
        rots, stretch = upper_fn(p, wave(p))
        rots["hips"] = pelvis
        rots["chest"] = [(X, -tilt), (Y, -0.7 * roll), (Z, -yaw)] + rots.get("chest", [])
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
            v = pelvis.inverted() @ (ankle - hip)
            sag, knee = leg_ik(v.y, math.hypot(v.x, v.z))
            spread = math.degrees(math.atan2(-v.x, -v.z))
            q_thigh = Quaternion(Y, math.radians(spread)) @ Quaternion(X, math.radians(sag))
            q_shin = Quaternion(X, math.radians(knee))
            rots[f"thigh.{side}"] = q_thigh
            rots[f"shin.{side}"] = q_shin
            rots[f"foot.{side}"] = (pelvis @ q_thigh @ q_shin).inverted() @ Quaternion(X, math.radians(toes))
        pose(f, rots, {"hips": (shift.x, 0, shift.z)}, stretch)
    print("%s: pelvis %.3f..%.3f m below rest" % (name, L - low - hop, L - low))

def noodle_arms(rots, p, swing, lag, droop, out):
    """Pendulum arms from the shoulder; the forearm trails behind the swing so
    the arm curves like a noodle. Left arm swings back when the left leg is
    forward."""
    for side, sx, ph in (("L", 1, 0.0), ("R", -1, 0.5)):
        a = cyc(p - ph)
        trail = math.sin((p - ph - lag) * math.tau)  # + while swinging forward
        rots[f"upper_arm.{side}"] = [(X, swing * a), (Y, sx * out)]
        rots[f"forearm.{side}"] = [(X, -(droop + droop * 1.5 * max(0.0, trail)))]
        rots[f"hand.{side}"] = [(X, -6 * trail)]

def walk_upper(p, w):
    s = math.sin(p * math.tau)
    rots = {
        "chest": [(X, 2 + 2 * (1 - w)), (Z, 3 * cyc(p))],
        "head": [(X, -2 + 4 * (1 - w)), (Y, 4 * s), (Z, -3 * cyc(p))],  # nods on landing, wobbles side to side
    }
    noodle_arms(rots, p, swing=30, lag=0.1, droop=10, out=4)
    return rots, {"chest": 1 + 0.03 * (w - 0.5)}  # squash on landing, stretch on the hop

def run_upper(p, w):
    s = math.sin(p * math.tau)
    rots = {
        "chest": [(X, 6 + 2 * (1 - w)), (Z, 4 * cyc(p))],
        "head": [(X, -5 + 5 * (1 - w)), (Y, 3 * s), (Z, -4 * cyc(p))],
    }
    noodle_arms(rots, p, swing=50, lag=0.12, droop=16, out=10)
    return rots, {"chest": 1 + 0.04 * (w - 0.5)}

gait("walk", 24, duty=0.27, reach=0.6, hop=0.03, lift=0.06, kick=0.7, upper_fn=walk_upper,
     twist=8, hike=7, sway=0.012, tilt=2)
gait("run", 16, duty=0.2, reach=0.65, hop=0.045, lift=0.09, kick=0.6, upper_fn=run_upper,
     twist=10, hike=5, sway=0.008, tilt=7)

# Idle: breathing, a slow sway, the head tilting a beat behind, arms hanging loose.
new_action("idle", 90)
for f in range(0, 91, 3):
    p = f / 90
    b = math.sin(p * math.tau)
    rots = {
        "chest": [(Z, 1.5 * b)],
        "head": [(X, 2 * math.sin(p * math.tau - 0.8)), (Y, 4 * math.sin(p * math.tau - 0.6))],
        "upper_arm.L": [(X, 3 * b), (Y, 2)], "upper_arm.R": [(X, -3 * b), (Y, -2)],
        "forearm.L": [(X, -6 - 2 * b)], "forearm.R": [(X, -6 + 2 * b)],
    }
    pose(f, rots, {}, {"chest": 1 + 0.015 * math.sin(p * math.tau * 2)})

rig.animation_data.action = None
new_action("_rest", 0)
bpy.data.actions.remove(bpy.data.actions["_rest"])
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

bpy.ops.object.select_all(action='DESELECT')
for o in (body, rig, face, back):
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=True, export_yup=True,
                          export_apply=True, export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_def_bones=False, export_force_sampling=True)
print("exported", OUT_GLB, [a.name for a in bpy.data.actions])
