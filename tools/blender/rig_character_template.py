"""Rig and animate the owner's character model: scale it to 1.2 m, build the
shared armature (assets/models/README.md) at joints measured from the mesh,
skin it by position, add attach_face/attach_back empties and hand-made
animations (idle, a bouncy peg-step walk, a scurrying run), then save a
rigged .blend and export a .glb.

The source is the owner's file as made: "Body" (Char_Body / Char_Head
materials) with "Eyes" parented to it, facing -Y, Z up, 2.087 units tall.
Re-running overwrites hand edits made to the rigged file. Needs Blender 5.x
(or the `bpy` module):
  python rig_character_template.py -- <source.blend> <out.blend> <out.glb>
The rigged model is decimated to a low-poly copy (LOW_POLY) for the game's
faceted toon look; the source keeps full detail."""
import bpy, sys, math
from mathutils import Vector, Quaternion, Matrix

SRC, OUT_BLEND, OUT_GLB = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.open_mainfile(filepath=SRC)
scene = bpy.context.scene
scene.render.fps = 30  # matches Godot's import sampling
coll = bpy.data.collections["Character"]

# Drop the default scene props (cube, light, camera); keep the character.
for o in list(bpy.data.objects):
    if o.name not in ("Body", "Eyes"):
        bpy.data.objects.remove(o)

# --- one mesh, in project size ---------------------------------------------------
body, eyes = bpy.data.objects["Body"], bpy.data.objects["Eyes"]
for o in (body, eyes):
    o.data.transform(o.matrix_world)
for o in (eyes, body):
    o.parent = None
    o.matrix_world = Matrix.Identity(4)
bpy.ops.object.select_all(action='DESELECT')
eyes.select_set(True)
body.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
me = body.data
S = 1.2 / max(v.co.z for v in me.vertices)
me.transform(Matrix.Scale(S, 4))
# Low-poly: the game's toon look lights each triangle flat (owner's choice),
# so keep few, big facets. Normals stay smooth for the outline pass.
LOW_POLY = 0.08
lowpoly = body.modifiers.new("Low poly", 'DECIMATE')
lowpoly.ratio = LOW_POLY
bpy.ops.object.modifier_apply(modifier="Low poly")
print("scale %.4f, verts %d, faces %d" % (S, len(me.vertices), len(me.polygons)))

# --- joints (metres; the character faces -Y) ---------------------------------------
# Measured on the source mesh: the head is a ball on a body with no neck; the
# legs part below the crotch; short arms curve out and down to ball fists.
HEIGHT = 1.2
HEAD_BOTTOM = 0.62
CROTCH = 0.145
HIP = Vector((0.080, -0.02, 0.18))      # hip joint (left side)
ANKLE = 0.03
SHOULDER = Vector((0.18, 0, 0.53))
ELBOW = Vector((0.19, 0, 0.47))
FIST = Vector((0.282, 0, 0.331))
FIST_R = 0.08
WRIST = FIST + (ELBOW - FIST).normalized() * FIST_R * 0.9
KNEE = Vector((HIP.x, HIP.y, (HIP.z + ANKLE) / 2))
THIGH_LEN = HIP.z - KNEE.z
SHIN_LEN = KNEE.z - ANKLE
CHEST_Z = 0.36

def smooth01(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)

def seg_dist(p, a, b):
    """Distance from p to segment ab, and how far along it (0..1)."""
    ab = b - a
    s = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * s)).length, s

# --- skin weights by position ------------------------------------------------------
head_mat = [i for i, m in enumerate(me.materials) if m.name.startswith("Char_Head")]
eye_mat = [i for i, m in enumerate(me.materials) if m.name.startswith("Char_Eyes")]
on_body = set()
for p in me.polygons:
    if p.material_index not in head_mat + eye_mat:
        on_body.update(p.vertices)

def weights(i, co):
    if i not in on_body:
        return {"head": 1.0}  # the head ball and the eyes
    w = {}
    def mix(into, f):
        for k in w:
            w[k] *= 1 - f
        for k, v in into.items():
            w[k] = w.get(k, 0.0) + v * f
    t = smooth01((co.z - 0.30) / 0.14)
    w.update({"hips": 1 - t, "chest": t})
    mix({"head": 1.0}, smooth01((co.z - 0.56) / 0.08))  # the body's top runs into the head
    side, sx = ("L", 1) if co.x >= 0 else ("R", -1)
    m = Vector((sx, 1, 1))
    # Legs: everything below the crotch, blending into the hips above it.
    leg_f = smooth01((0.22 - co.z) / 0.08)
    if leg_f > 0:
        k = smooth01((KNEE.z + 0.04 - co.z) / 0.08)
        f = smooth01((ANKLE + 0.02 - co.z) / 0.03)
        mix({f"thigh.{side}": 1 - k, f"shin.{side}": k * (1 - f), f"foot.{side}": k * f}, leg_f)
    # Arms: near the curve shoulder -> elbow -> wrist, outside the body; the
    # elbow bend is spread along the arm.
    d1, s1 = seg_dist(co, SHOULDER * m, ELBOW * m)
    d2, s2 = seg_dist(co, ELBOW * m, WRIST * m)
    len1, len2 = (ELBOW - SHOULDER).length, (WRIST - ELBOW).length
    along = (s1 * len1 if d1 < d2 else len1 + s2 * len2) / (len1 + len2)
    out = smooth01((abs(co.x) - 0.12) / 0.07)
    arm_f = (1 - smooth01((min(d1, d2) - 0.05) / 0.04)) * out
    if arm_f > 0:
        k = smooth01((along - 0.25) / 0.5)
        mix({f"upper_arm.{side}": 1 - k, f"forearm.{side}": k}, arm_f)
    hand_f = 1 - smooth01(((co - FIST * m).length - FIST_R) / 0.03)
    if hand_f > 0:
        mix({f"hand.{side}": 1.0}, hand_f)
    return w

# --- armature (shared bone names) ---------------------------------------------------
arm_data = bpy.data.armatures.new("Rig")
rig = bpy.data.objects.new("Rig", arm_data)
coll.objects.link(rig)
rig.show_in_front = True
bpy.ops.object.select_all(action='DESELECT')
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
bone("hips", (0, 0, HIP.z), (0, 0, CHEST_Z))
bone("chest", (0, 0, CHEST_Z), (0, 0, HEAD_BOTTOM), "hips", True)
bone("head", (0, 0, HEAD_BOTTOM), (0, 0, HEIGHT), "chest", True)
for side, sx in (("L", 1), ("R", -1)):
    m = Vector((sx, 1, 1))
    bone(f"upper_arm.{side}", SHOULDER * m, ELBOW * m, "chest")
    bone(f"forearm.{side}", ELBOW * m, WRIST * m, f"upper_arm.{side}", True)
    bone(f"hand.{side}", WRIST * m, (FIST + (FIST - WRIST)) * m, f"forearm.{side}", True)
    bone(f"thigh.{side}", HIP * m, KNEE * m, "hips")
    bone(f"shin.{side}", KNEE * m, (sx * HIP.x, HIP.y, ANKLE), f"thigh.{side}", True)
    bone(f"foot.{side}", (sx * HIP.x, HIP.y, ANKLE), (sx * HIP.x, HIP.y - 0.03, 0.0), f"shin.{side}", True)
bpy.ops.object.mode_set(mode='OBJECT')

for name in [b.name for b in arm_data.bones]:
    body.vertex_groups.new(name=name)
w = [weights(v.index, v.co) for v in me.vertices]
# Soften the seams: average each body vertex's weights with its neighbours'.
nbrs = [[] for _ in me.vertices]
for e in me.edges:
    a, b = e.vertices
    nbrs[a].append(b)
    nbrs[b].append(a)
for _ in range(6):
    nxt = []
    for i, wi in enumerate(w):
        if i not in on_body or not nbrs[i]:
            nxt.append(wi)
            continue
        acc = {k: 0.5 * v for k, v in wi.items()}
        for j in nbrs[i]:
            for k, v in w[j].items():
                acc[k] = acc.get(k, 0.0) + 0.5 * v / len(nbrs[i])
        nxt.append(acc)
    w = nxt
for i, wi in enumerate(w):
    for bname, value in wi.items():
        if value > 1e-4:
            body.vertex_groups[bname].add([i], value, 'REPLACE')
body.parent = rig
body.modifiers.new("Armature", 'ARMATURE').object = rig

# --- priest's collar (owner request) -------------------------------------------------
# A charcoal band hugging the top of the body just under the head (he has no
# neck), with the white tab at the front. Shrink-wrapped onto the body so it
# follows the owner's shape, and skinned like the body at the same height so
# it bends with the head the way his top does.
COLLAR_LOW, COLLAR_HIGH, COLLAR_SEGS, COLLAR_GAP = 0.545, 0.615, 16, 0.012
def collar_mat(name, color):
    m = bpy.data.materials.new(name)
    m.diffuse_color = color
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = 1.0
    return m
cme = bpy.data.meshes.new("Collar")
verts, faces = [], []
for ring, z in enumerate((COLLAR_LOW, COLLAR_HIGH)):
    for k in range(COLLAR_SEGS):
        a = (k + 0.5) / COLLAR_SEGS * math.tau - math.pi / 2  # a face centred on the front (-Y)
        verts.append((0.3 * math.cos(a), 0.3 * math.sin(a), z))
for k in range(COLLAR_SEGS):
    n = (k + 1) % COLLAR_SEGS
    faces.append((k, n, COLLAR_SEGS + n, COLLAR_SEGS + k))
cme.from_pydata(verts, [], faces)
cme.materials.append(collar_mat("Char_Collar", (0.018, 0.016, 0.02, 1)))
cme.materials.append(collar_mat("Char_CollarTab", (0.93, 0.92, 0.88, 1)))
for p in cme.polygons:
    p.material_index = 1 if p.center.y < -0.29 else 0  # the front face is the tab
collar = bpy.data.objects.new("Collar", cme)
coll.objects.link(collar)
# Wrap onto a copy of just the body (not the head ball), then drop the copy.
torso = body.copy()
torso.data = body.data.copy()
torso.modifiers.clear()
coll.objects.link(torso)
bpy.context.view_layer.objects.active = torso
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='DESELECT')
bpy.ops.object.mode_set(mode='OBJECT')
for p in torso.data.polygons:
    p.select = p.material_index in head_mat + eye_mat
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.delete(type='FACE')
bpy.ops.object.mode_set(mode='OBJECT')
wrap = collar.modifiers.new("Wrap", 'SHRINKWRAP')
wrap.target = torso
wrap.wrap_method = 'NEAREST_SURFACEPOINT'
wrap.offset = COLLAR_GAP
bpy.context.view_layer.objects.active = collar
bpy.ops.object.modifier_apply(modifier="Wrap")
bpy.data.objects.remove(torso)
for v in cme.vertices:  # keep the rings level after the wrap
    v.co.z = COLLAR_LOW if v.index < COLLAR_SEGS else COLLAR_HIGH
for v in cme.vertices:  # the tab stands a little proud of the band
    if v.co.y < 0 and abs(v.co.x) < 0.04:
        v.co.y -= 0.006
cme.shade_smooth()
for name in [b.name for b in arm_data.bones]:
    collar.vertex_groups.new(name=name)
for v in cme.vertices:
    t = smooth01((v.co.z - 0.56) / 0.08)  # the same chest -> head blend as the body's top
    collar.vertex_groups["chest"].add([v.index], 1 - t, 'REPLACE')
    collar.vertex_groups["head"].add([v.index], t, 'REPLACE')
collar.parent = rig
collar.modifiers.new("Armature", 'ARMATURE').object = rig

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
head_r = (HEIGHT - HEAD_BOTTOM) / 2
face = empty("attach_face", "head", Vector((0, -head_r, HEIGHT - head_r)))
back = empty("attach_back", "chest", Vector((0, 0.13, 0.42)))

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

def legs(rots, pelvis, shift, ankles):
    """Pose both legs by IK. `ankles[side]` = (how far behind the rest ankle,
    height above it, foot tilt in degrees[, sideways offset]), with the pelvis
    turned by `pelvis` and moved by `shift` (world metres)."""
    hips_head = rig.data.bones["hips"].head_local
    for side, a in ankles.items():
        z, height, toes = a[:3]
        thigh_bone = rig.data.bones[f"thigh.{side}"]
        hip = hips_head + shift + pelvis @ (thigh_bone.head_local - hips_head)
        ankle = Vector((thigh_bone.head_local.x + (a[3] if len(a) > 3 else 0.0),
                        thigh_bone.head_local.y + z, ANKLE + height))
        v = pelvis.inverted() @ (ankle - hip)
        sag, knee = leg_ik(v.y, math.hypot(v.x, v.z))
        spread = math.degrees(math.atan2(-v.x, -v.z))
        q_thigh = Quaternion(Y, math.radians(spread)) @ Quaternion(X, math.radians(sag))
        q_shin = Quaternion(X, math.radians(knee))
        rots[f"thigh.{side}"] = q_thigh
        rots[f"shin.{side}"] = q_shin
        rots[f"foot.{side}"] = (pelvis @ q_thigh @ q_shin).inverted() @ Quaternion(X, math.radians(toes))

def gait(name, frames, duty, reach, hop, lift, kick, upper_fn, twist, hike, sway, tilt, toe=20.0, catch=0.3):
    """A hopping peg-step. Each foot is planted for `duty` of the cycle, sliding
    back at an even speed from `reach` x leg length ahead of the hip to the same
    distance behind, then swings forward on an arc `lift` m high (`kick` < 1
    flicks the tip up behind first; `catch` of the ground's speed is kept at
    lift-off and touchdown, so the foot eases on and off). The pelvis is lowest mid-step and rises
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
    swing_tangent = catch * 2 * R * (1 - duty) / duty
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
        ankles = {}
        for side, q in (("L", p), ("R", (p + 0.5) % 1.0)):
            if q < duty:
                z, height, toes = lerp(-R, R, q / duty), 0.0, 0.0
            else:
                t = (q - duty) / (1 - duty)
                z = hermite(R, -R, swing_tangent, swing_tangent, t)
                height = lift * math.sin(math.pi * t ** kick)
                toes = toe * math.sin(math.pi * t)
            ankles[side] = (z, height, toes)
        legs(rots, pelvis, shift, ankles)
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

# His legs are short, so each step is a little skip (a short contact, then a
# float) to cover ground at a calm cadence: natural speeds are close to the
# game's walk (2 m/s) and sprint (4 m/s) at about 4 and 6 steps a second.
gait("walk", 15, duty=0.2, reach=0.65, hop=0.03, lift=0.05, kick=0.7, upper_fn=walk_upper,
     twist=8, hike=7, sway=0.012, tilt=2)
gait("run", 11, duty=0.14, reach=0.68, hop=0.04, lift=0.07, kick=0.6, upper_fn=run_upper,
     twist=10, hike=5, sway=0.008, tilt=7, catch=0.7)

# Clamber: the steps are nearly as tall as his legs, so he bends right over
# and climbs them on all fours: high knees, hands reaching for the step ahead
# (right hand with the left foot), head up looking where he's going.
def clamber_upper(p, w):
    s = math.sin(p * math.tau)
    rots = {
        "chest": [(X, 42 + 4 * (1 - w)), (Z, 4 * cyc(p))],
        "head": [(X, -38), (Y, 4 * s)],
    }
    for side, sx, ph in (("L", 1, 0.5), ("R", -1, 0.0)):
        reach = cyc(p - ph)  # 1 = reaching up onto the step, -1 = pushing down
        lift = max(0.0, math.sin((p - ph) * math.tau))
        rots[f"upper_arm.{side}"] = [(X, -70 - 35 * reach + 10 * lift), (Y, sx * -10)]
        rots[f"forearm.{side}"] = [(X, -(20 + 30 * lift))]
        rots[f"hand.{side}"] = [(X, 25 - 20 * lift)]
    return rots, {"chest": 1 + 0.03 * (w - 0.5)}

gait("clamber", 24, duty=0.45, reach=0.35, hop=0.02, lift=0.1, kick=1.2, upper_fn=clamber_upper,
     twist=6, hike=6, sway=0.01, tilt=22, toe=10, catch=0.5)

# Braking. `brace` 1 = the skid pose: pelvis low and thrown back behind his
# feet, body tipped back, arms flung forward, head nodding on; the front peg
# digs in tip-up. `wob` is the settle after it: a slow, fading rock forward
# and back over planted feet (feet never move, so nothing slides).
L_LEG = THIGH_LEN + SHIN_LEN
def brake_pose(f, brace, wob, shake=0.0):
    tilt = -14 * brace + 5 * wob
    pelvis = Quaternion(Y, math.radians(shake)) @ Quaternion(X, math.radians(tilt))
    shift = Vector((0, 0.045 * brace - 0.012 * wob, -0.03 * brace + 0.004 * abs(wob)))
    rots = {
        "hips": pelvis,
        "chest": [(X, -tilt - 15 * brace + 4 * wob), (Y, -0.7 * shake)],
        "head": [(X, 8 * brace - 7 * wob), (Y, 1.5 * shake)],
    }
    for side, sx in (("L", 1), ("R", -1)):
        rots[f"upper_arm.{side}"] = [(X, -65 * brace + 18 * wob), (Y, sx * (6 + 14 * brace))]
        rots[f"forearm.{side}"] = [(X, -(12 + 22 * brace - 8 * wob))]
        rots[f"hand.{side}"] = [(X, -10 * brace)]
    legs(rots, pelvis, shift, {"L": (-0.05, 0.0, -18 * brace), "R": (0.01, 0.0, 0.0)})
    pose(f, rots, {"hips": tuple(shift)}, {"chest": 1 - 0.06 * brace + 0.035 * wob})

# Skid: held while sliding to a stop before a turnaround (a short loop with a
# little skid judder).
new_action("skid", 8)
for f in range(9):
    brake_pose(f, 1.0, 0.0, shake=1.5 * math.sin(f / 8 * math.tau * 2))

# Stop: the skid, then rocking upright and settling, head lagging behind.
# Kept gentler than the skid: a brief brace and a small rock, not a full sit-back.
STOP_FRAMES = 20
STOP_STRENGTH = 0.55
new_action("stop", STOP_FRAMES)
for f in range(STOP_FRAMES + 1):
    brace = 1 - smooth01((f - 2) / 7)
    t = max(0.0, f - 6)
    wob = math.sin(t / 12 * math.tau) * math.exp(-t / 5) if f < STOP_FRAMES else 0.0
    brake_pose(f, STOP_STRENGTH * brace, STOP_STRENGTH * wob)

# Pivot: turning round out of a skid on one peg. The inside foot steps under
# his middle (the turning axis) so it stays planted while the game spins him;
# the body hangs off it, crouched and leaning away from it, the free leg kicks
# out to the side as a counterweight, arms fling out and the head whips round first.
# pivot_l turns left (planted on the left peg); pivot_r mirrors it.
PIVOT_FRAMES = 9  # 0.3 s, matching the motor's pivot_time
for clip, s in (("pivot_l", 1), ("pivot_r", -1)):
    new_action(clip, PIVOT_FRAMES)
    plant, free = ("L", "R") if s > 0 else ("R", "L")
    for f in range(PIVOT_FRAMES + 1):
        t = f / PIVOT_FRAMES
        e = smooth01(t)
        crouch = math.sin(math.pi * min(1.0, t * 1.4))
        kick = math.sin(math.pi * min(1.0, t * 1.25))
        roll = -s * 20 * kick  # tipped away from the planted peg
        pelvis = Quaternion(Z, math.radians(s * 12 * (1 - e))) @ Quaternion(Y, math.radians(roll)) @ Quaternion(X, math.radians(8 * crouch))
        shift = Vector((-s * (0.5 + 0.8 * kick) * HIP.x, 0.0, -0.035 * crouch - 0.01))
        rots = {
            "hips": pelvis,
            "chest": [(X, 4 * crouch), (Y, -0.6 * roll), (Z, s * 14 * (1 - e))],
            "head": [(X, -4 * crouch), (Z, s * 26 * (1 - e) + s * 6 * math.sin(math.pi * t))],
        }
        for side, sx in (("L", 1), ("R", -1)):
            fling = math.sin(math.pi * min(1.0, t * 1.3))
            rots[f"upper_arm.{side}"] = [(X, -8 * fling - 6), (Y, -sx * (4 + 60 * fling))]
            rots[f"forearm.{side}"] = [(X, -(15 + 20 * fling))]
            rots[f"hand.{side}"] = [(X, -8 * fling)]
        legs(rots, pelvis, shift, {
            plant: (0.0, 0.0, 0.0, -s * HIP.x),
            free: (lerp(0.04, -0.03, e), 0.12 * kick + 0.01, 30 * kick, -s * 0.19 * kick),
        })
        pose(f, rots, {"hips": tuple(shift)}, {"chest": 1 - 0.05 * crouch})

# Butt slide: he's tripped going downhill too fast. Sat on the ground, legs
# stuck out in front, leaning back, arms up and waggling, head wobbling.
L_SIT = THIGH_LEN + SHIN_LEN
def sit_pose(f, sit, wag):
    pelvis = Quaternion(X, math.radians(-40 * sit + 3 * wag))
    shift = Vector((0, 0.04 * sit, -(HIP.z - 0.05) * sit))
    rots = {
        "hips": pelvis,
        "chest": [(X, 6 * sit + 3 * wag)],
        "head": [(X, 6 * sit - 6 * wag), (Y, 5 * wag)],
    }
    for side, sx in (("L", 1), ("R", -1)):
        # Flung out to the sides and waggling (kept within what the skinning
        # takes cleanly: swinging them overhead tears the shoulders).
        rots[f"upper_arm.{side}"] = [(X, -25 * sit + sx * 12 * wag), (Y, -sx * (4 + 52 * sit + 6 * sx * wag))]
        rots[f"forearm.{side}"] = [(X, -(10 + 30 * sit + 10 * sx * wag))]
        rots[f"hand.{side}"] = [(X, -10 * sit)]
    legs(rots, pelvis, shift, {
        "L": (-L_SIT * 0.95 * sit, 0.02 * sit, -25 * sit),
        "R": (-L_SIT * 0.95 * sit, 0.02 * sit, -25 * sit),
    })
    pose(f, rots, {"hips": tuple(shift)}, {"chest": 1 - 0.04 * sit})

new_action("sit_slide", 12)
for f in range(13):
    sit_pose(f, 1.0, math.sin(f / 12 * math.tau))

# Get up: the way you'd stand up from sitting while still moving. He pulls his
# feet in under himself, leans forward over them, and stands up into his stride.
# The body leads; his heavy head and noodle arms follow on springs (lagging,
# then overshooting and settling), and he squashes tucking in, stretches
# pushing up and squashes again landing into the stride.
def getup_pose(f, low, lean, feet_in, stride, head_lag, arm_lag, stretch):
    pelvis = Quaternion(X, math.radians(lean))
    shift = Vector((0, 0.04 * low * (1 - feet_in) + 0.02 * low * feet_in, -(HIP.z - 0.05) * low))
    rots = {
        "hips": pelvis,
        "chest": [(X, 8 * low * feet_in)],
        "head": [(X, -10 * low * feet_in + head_lag)],
    }
    for side, sx in (("L", 1), ("R", -1)):
        rots[f"upper_arm.{side}"] = [(X, -40 * low * feet_in + sx * 20 * stride + arm_lag), (Y, -sx * (8 + 20 * low))]
        rots[f"forearm.{side}"] = [(X, -(18 + 15 * low) + 0.6 * arm_lag)]
    out = -L_SIT * 0.95 * (1 - feet_in)
    legs(rots, pelvis, shift, {"L": (out - 0.04 * stride, 0.0, 0.0), "R": (out + 0.04 * stride, 0.02 * stride, 8 * stride)})
    pose(f, rots, {"hips": tuple(shift)}, {"chest": stretch})

def spring(x, v, target, hz, damping, dt):
    w = math.tau * hz
    v += (w * w * (target - x) - 2 * damping * w * v) * dt
    return x + v * dt, v

GETUP_FRAMES = 12
# Body keys: (frame, low, lean, feet_in, stride). Frame 0 matches the sit.
GETUP_KEYS = [(0, 1.0, -40, 0.0, 0.0), (3, 0.8, 24, 1.0, 0.0), (6, 0.25, 14, 1.0, 0.6),
              (9, 0.0, 7, 1.0, 1.0), (12, 0.0, 7, 1.0, 0.6)]
def getup_body(t):
    for (f0, *a), (f1, *b) in zip(GETUP_KEYS, GETUP_KEYS[1:]):
        if t <= f1:
            u = smooth01((t - f0) / (f1 - f0))
            return [lerp(x, y, u) for x, y in zip(a, b)]
    return GETUP_KEYS[-1][1:]

new_action("get_up", GETUP_FRAMES)
SUB = 8
dt = 1 / 30 / SUB
head = arm = None
head_v = arm_v = 0.0
squash, squash_v = 1.0, 0.0
prev_z = None
for f in range(GETUP_FRAMES + 1):
    for k in range(SUB if f > 0 else 1):
        t = f - 1 + (k + 1) / SUB if f > 0 else 0.0
        low, lean, feet_in, stride = getup_body(t)
        pitch = lean + 8 * low * feet_in       # how far the upper body tips forward
        z = -(HIP.z - 0.05) * low              # hips height
        if head is None:
            head, arm, prev_z = pitch, pitch, z
        head, head_v = spring(head, head_v, pitch, 2.6, 0.3, dt)
        arm, arm_v = spring(arm, arm_v, pitch, 2.2, 0.25, dt)
        rise = (z - prev_z) / dt               # m/s up
        prev_z = z
        squash, squash_v = spring(squash, squash_v, 1 + 0.18 * rise - 0.07 * low * feet_in, 4.0, 0.4, dt)
    head_lag = max(-35.0, min(35.0, head - pitch))
    arm_lag = max(-60.0, min(60.0, arm - pitch))
    getup_pose(f, low, lean, feet_in, stride, head_lag, arm_lag, max(0.85, min(1.15, squash)))

# Shake off: too much frantic back-and-forth. He scrunches up, shakes his head
# side to side like a dog shaking off water (body twisting against it, a
# shiver running through him, arms flapping), then relaxes with a stretch.
SHAKE_FRAMES = 36
new_action("shake_off", SHAKE_FRAMES)
for f in range(SHAKE_FRAMES + 1):
    hunch = smooth01(f / 4) * (1 - smooth01((f - 25) / 6))
    env = smooth01((f - 3) / 3) * (1 - smooth01((f - 20) / 8))
    osc = math.sin(math.tau * f / 5)            # ~6 shakes a second
    shiver = math.sin(math.tau * f / 2.5) * env  # faster, smaller, all over
    relief = math.sin(math.pi * min(1.0, max(0.0, (f - 26) / 10)))
    pelvis = Quaternion(Z, math.radians(5 * env * osc)) @ Quaternion(Y, math.radians(2.5 * shiver)) @ Quaternion(X, math.radians(6 * hunch))
    shift = Vector((0, 0, -0.02 * hunch))
    rots = {
        "hips": pelvis,
        "chest": [(X, 6 * hunch - 3 * relief), (Z, -12 * env * osc), (Y, -2.5 * shiver)],
        "head": [(X, 8 * hunch - 6 * relief), (Z, 38 * env * osc), (Y, 8 * env * math.sin(math.tau * f / 5 - 0.6))],
    }
    for side, sx in (("L", 1), ("R", -1)):
        flap = 0.5 + 0.5 * math.sin(math.tau * f / 5 + (0.0 if sx > 0 else 1.2))
        rots[f"upper_arm.{side}"] = [(X, -8 * hunch + 6 * env * osc), (Y, -sx * (6 + 30 * env * flap + 10 * relief))]
        rots[f"forearm.{side}"] = [(X, -(12 + 18 * env * flap))]
        rots[f"hand.{side}"] = [(X, -12 * env * flap)]
    legs(rots, pelvis, shift, {"L": (0.0, 0.0, 0.0), "R": (0.0, 0.0, 0.0)})
    pose(f, rots, {"hips": tuple(shift)}, {"chest": 1 - 0.07 * hunch + 0.05 * relief + 0.015 * shiver})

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
for o in (body, collar, rig, face, back):
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=True, export_yup=True,
                          export_apply=True, export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_def_bones=False, export_force_sampling=True)
print("exported", OUT_GLB, [a.name for a in bpy.data.actions])
