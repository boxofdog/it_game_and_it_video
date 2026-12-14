"""Build the player stand-in from the owner's turnaround sketch: a big round
head (dark void face, glowing tall-oval eyes), a soft bean body with a real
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
HEAD_R = 0.27                   # head is ~45% of the height
HEAD_Z = HEIGHT - HEAD_R        # head centre
HIP_Z = 0.22                    # hip joints (legs are ~1/6 of the height)
ANKLE = 0.03                    # ankle height: the peg tip is below it
LEG_X = 0.072
SHOULDER = Vector((0.10, 0, 0.60))
ARM_ANGLE = math.radians(17)    # arms hang out from the body
ARM_LEN = 0.29
FIST_R = 0.05
ARM_DIR = Vector((math.sin(ARM_ANGLE), 0, -math.cos(ARM_ANGLE)))
WRIST = SHOULDER + ARM_DIR * ARM_LEN
THIGH_LEN = SHIN_LEN = (HIP_Z - ANKLE) / 2

# --- mesh helpers ----------------------------------------------------------------
def lathe(rings, segments=24):
    """Closed surface through elliptical rings [(z, rx, ry, cx)], bottom to top,
    with a pole below the first ring and above the last."""
    bm = bmesh.new()
    loops = []
    for z, rx, ry, cx in rings:
        loops.append([bm.verts.new((cx + rx * math.cos(a), ry * math.sin(a), z))
                      for a in (i * math.tau / segments for i in range(segments))])
    for lo, hi in zip(loops, loops[1:]):
        for i in range(segments):
            bm.faces.new((lo[i], lo[(i + 1) % segments], hi[(i + 1) % segments], hi[i]))
    for ring, z, flip in ((loops[0], rings[0][0] - 0.012, True), (loops[-1], rings[-1][0] + 0.012, False)):
        pole = bm.verts.new((rings[0][3] if flip else rings[-1][3], 0, z))
        for i in range(segments):
            vs = (ring[(i + 1) % segments], ring[i], pole) if flip else (ring[i], ring[(i + 1) % segments], pole)
            bm.faces.new(vs)
    return bm

def tube(start, direction, length, radius, segments=12, steps=8):
    """A capped tube from `start` along `direction`."""
    rings = [(-length * i / steps, radius, radius, 0) for i in range(steps + 1)][::-1]
    bm = lathe(rings, segments)
    rot = Vector((0, 0, -1)).rotation_difference(direction).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=Matrix.Translation(start) @ rot @ Matrix.Translation((0, 0, 0)), verts=bm.verts)
    # The lathe ran from -length up to 0 along +Z; flip so it runs down the arm.
    return bm

def sphere(center, radii, segments=24, rings=12):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(center) @ Matrix.Diagonal((*radii, 1)), verts=bm.verts)
    return bm

parts = []  # (name, bmesh, material, weight_fn(vertex co) -> {bone: weight})

def smooth01(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)

def blend(a, b, t):
    w = smooth01(t)
    return {a: 1 - w, b: w} if 0 < w < 1 else ({b: 1.0} if w >= 1 else {a: 1.0})

# Body: nearly straight-sided, widening gently from the shoulders to the hips.
body_rings = [(z, rx, ry, 0) for z, rx, ry in (
    (0.19, 0.105, 0.08), (0.22, 0.142, 0.103), (0.28, 0.15, 0.108), (0.36, 0.147, 0.106),
    (0.44, 0.139, 0.101), (0.52, 0.128, 0.095), (0.58, 0.117, 0.088), (0.63, 0.10, 0.076),
    (0.67, 0.07, 0.055))]
parts.append(("body", lathe(body_rings), "clay", lambda co: blend("hips", "chest", (co.z - 0.36) / 0.14)))

# Peg legs: tapering to a point, starting inside the body.
for side, sx in (("L", 1), ("R", -1)):
    leg_rings = [(z, r, r, sx * LEG_X) for z, r in (
        (0.012, 0.010), (0.035, 0.026), (0.07, 0.043), (0.12, 0.058), (0.18, 0.067), (0.25, 0.069))]
    def leg_w(co, side=side):
        if co.z < ANKLE + 0.012:
            return blend(f"shin.{side}", f"foot.{side}", (ANKLE + 0.012 - co.z) / 0.012)
        return blend(f"thigh.{side}", f"shin.{side}", (HIP_Z - 0.05 - co.z) / (HIP_Z - 0.05 - ANKLE - 0.03))
    parts.append((f"leg.{side}", lathe(leg_rings), "clay", leg_w))

# Noodle arms and ball fists.
for side, sx in (("L", 1), ("R", -1)):
    m = Vector((sx, 1, 1))
    start = SHOULDER * m
    direction = ARM_DIR * m
    def arm_w(co, side=side, start=start, direction=direction):
        s = (co - start).dot(direction) / ARM_LEN
        return blend(f"upper_arm.{side}", f"forearm.{side}", (s - 0.25) / 0.5)
    parts.append((f"arm.{side}", tube(start, direction, ARM_LEN + 0.01, 0.024), "clay", arm_w))
    fist = (WRIST + ARM_DIR * (FIST_R * 0.8)) * m
    parts.append((f"fist.{side}", sphere(fist, (FIST_R,) * 3, 16, 8), "clay", lambda co, side=side: {f"hand.{side}": 1.0}))

# Head (a void) and eyes: tall ovals, glowing.
parts.append(("head", sphere(Vector((0, 0, HEAD_Z)), (HEAD_R,) * 3, 32, 16), "void", lambda co: {"head": 1.0}))
for sx in (1, -1):
    ex, ez = 0.085 * sx, HEAD_Z + 0.02
    ey = -math.sqrt(HEAD_R ** 2 - ex ** 2 - (ez - HEAD_Z) ** 2) + 0.012
    eye = sphere(Vector((ex, ey, ez)), (0.034, 0.02, 0.068), 16, 8)
    parts.append((f"eye.{'L' if sx > 0 else 'R'}", eye, "eye", lambda co: {"head": 1.0}))

# --- materials -------------------------------------------------------------------
def material(name, color, emission=None, rough=0.9):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1)
        bsdf.inputs["Emission Strength"].default_value = 1.0
    return mat
MATS = {
    "clay": material("Clay (placeholder)", (0.40, 0.31, 0.23)),  # linear; about #A89482
    "void": material("Void", (0.012, 0.011, 0.016)),
    "eye": material("Eye glow", (0.9, 0.88, 0.8), emission=(0.9, 0.88, 0.8)),
}

# --- one mesh, weights per part ---------------------------------------------------
mesh = bpy.data.meshes.new("Body")
body = bpy.data.objects.new("Body", mesh)
coll.objects.link(body)
for mat in MATS.values():
    mesh.materials.append(mat)
mat_index = {k: i for i, k in enumerate(MATS)}
bm_all = bmesh.new()
weights = []
for name, bm, mat, wfn in parts:
    offset = len(bm_all.verts)
    vmap = {}
    for v in bm.verts:
        vmap[v] = bm_all.verts.new(v.co)
        weights.append(wfn(v.co))
    for f in bm.faces:
        nf = bm_all.faces.new([vmap[v] for v in f.verts])
        nf.material_index = mat_index[mat]
        nf.smooth = True
    bm.free()
bm_all.normal_update()
bmesh.ops.recalc_face_normals(bm_all, faces=bm_all.faces)
bm_all.to_mesh(mesh)
bm_all.free()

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

for name in [b.name for b in arm_data.bones]:
    body.vertex_groups.new(name=name)
for i, w in enumerate(weights):
    for bname, value in w.items():
        if value > 1e-4:
            body.vertex_groups[bname].add([i], value, 'REPLACE')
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
