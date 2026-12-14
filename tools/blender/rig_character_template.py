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
# He has no neck, so the collar is a small stiff ring tucked up under the head
# ball like a clerical collar under the chin: a dark band with the white tab at
# the front. Its top edge sits inside the ball; it rides with the head (the
# bottom edge a little with the chest) so it stays tucked as the head moves.
COLLAR_LOW, COLLAR_HIGH, COLLAR_SEGS = 0.585, 0.655, 16  # metres up
COLLAR_R = (0.135, 0.115)                              # half-width, half-depth
COLLAR_Y = -0.02                                       # centre, a touch forward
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
for ring, (z, grow) in enumerate(((COLLAR_LOW, 1.0), (COLLAR_HIGH, 1.06))):
    for k in range(COLLAR_SEGS):
        a = (k + 0.5) / COLLAR_SEGS * math.tau - math.pi / 2  # a face centred on the front (-Y)
        verts.append((COLLAR_R[0] * grow * math.cos(a), COLLAR_Y + COLLAR_R[1] * grow * math.sin(a), z))
for k in range(COLLAR_SEGS):
    n = (k + 1) % COLLAR_SEGS
    faces.append((k, n, COLLAR_SEGS + n, COLLAR_SEGS + k))
cme.from_pydata(verts, [], faces)
cme.materials.append(collar_mat("Char_Collar", (0.018, 0.016, 0.02, 1)))
cme.materials.append(collar_mat("Char_CollarTab", (0.93, 0.92, 0.88, 1)))
for p in cme.polygons:
    p.material_index = 1 if p.center.y < COLLAR_Y - COLLAR_R[1] * 0.95 else 0  # the front face is the tab
cme.shade_smooth()
collar = bpy.data.objects.new("Collar", cme)
coll.objects.link(collar)
for name in [b.name for b in arm_data.bones]:
    collar.vertex_groups.new(name=name)
for v in cme.vertices:
    t = 0.75 if v.index < COLLAR_SEGS else 1.0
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

# --- idle fidgets (owner's list) ---------------------------------------------------
# Hand-keyed: each clip is a set of tracks (frame, value) eased between keys,
# laid over a rest pose matching idle. The game adds head/arm follow-through on
# top, so the wobbles come for free. Arms: `fwd` raises forward, `out` raises
# sideways, `swing` brings a raised arm round to the front, `bend` bends the
# elbow forward, `fold` turns the forearm in toward his middle, `up` bends the
# forearm up/out in the arm's own sideways plane (for waving), `hand` tips the
# fist, `twist` turns it. Feet stay planted by IK unless a clip lifts them.
def track(keys, f):
    if not isinstance(keys, list):
        return keys
    if f <= keys[0][0]:
        return keys[0][1]
    for (f0, a), (f1, b) in zip(keys, keys[1:]):
        if f <= f1:
            return lerp(a, b, smooth01((f - f0) / (f1 - f0)))
    return keys[-1][1]

def env(f, a, b, c, d):
    return smooth01((f - a) / (b - a)) * (1 - smooth01((f - c) / (d - c)))

REST = dict(pelvis_x=0.0, pelvis_y=0.0, pelvis_z=0.0, drop=0.0, shift_x=0.0, shift_y=0.0,
            chest_x=0.0, chest_y=0.0, chest_z=0.0, head_x=0.0, head_y=0.0, head_z=0.0, stretch=1.0,
            sit=0.0, feet_in=1.0, hop=0.0)
ARM_REST = dict(fwd=0.0, out=-2.0, swing=0.0, bend=6.0, fold=0.0, up=0.0, hand=0.0, twist=0.0)

def fidget_pose(f, p, arms):
    p = {**REST, **p}
    pelvis = (Quaternion(Z, math.radians(p["pelvis_z"])) @ Quaternion(Y, math.radians(p["pelvis_y"]))
              @ Quaternion(X, math.radians(p["pelvis_x"])))
    # Sitting: hips down near the floor, legs out in front (as sit_pose).
    sit = p["sit"]
    shift = Vector((p["shift_x"], p["shift_y"] + 0.04 * sit, -p["drop"] - (HIP.z - 0.05) * sit + p["hop"]))
    rots = {
        "hips": pelvis,
        "chest": [(X, p["chest_x"]), (Y, p["chest_y"]), (Z, p["chest_z"])],
        "head": [(X, p["head_x"]), (Y, p["head_y"]), (Z, p["head_z"])],
    }
    for side, sx in (("L", 1), ("R", -1)):
        a = {**ARM_REST, **arms.get(side, {})}
        rots[f"upper_arm.{side}"] = [(Z, -sx * a["swing"]), (X, -a["fwd"]), (Y, -sx * a["out"])]
        rots[f"forearm.{side}"] = [(Z, -sx * a["fold"]), (X, -a["bend"]), (Y, -sx * a["up"])]
        rots[f"hand.{side}"] = [(X, -a["hand"]), (Z, sx * a["twist"])]
    out = -L_SIT * 0.95 * sit * (1 - (p["feet_in"] if sit < 1 else 0.0)) if sit > 0 else 0.0
    legs(rots, pelvis, shift, {"L": (out, p["hop"] + 0.02 * sit, -25 * sit),
                               "R": (out, p["hop"] + 0.02 * sit, -25 * sit)})
    pose(f, rots, {"hips": tuple(shift)}, {"chest": p["stretch"]})

def fidget(name, frames, body, arms):
    """`body` and each `arms[side]` map a parameter to a value or to keys
    [(frame, value)]; callables take the frame and return extra offsets."""
    new_action(name, frames)
    for f in range(frames + 1):
        def sample(spec):
            out = {}
            for k, v in spec.items():
                if k == "extra":
                    continue
                out[k] = track(v, f)
            for k, v in (spec.get("extra", lambda f: {})(f)).items():
                out[k] = out.get(k, (REST | ARM_REST).get(k, 0.0)) + v
            return out
        fidget_pose(f, sample(body), {side: sample(spec) for side, spec in arms.items()})

# Scratches his head: right hand up to the side of the head ball, head tilting
# into it, a quick scratch, then down. (The game off-gasses void meanwhile.)
scratch = lambda f: math.sin(math.tau * f / 5) * env(f, 12, 15, 40, 44)
fidget("fidget_scratch", 58,
       {"head_y": [(0, 0), (12, -14), (44, -14), (56, 0)], "head_x": [(0, 0), (12, 8), (44, 8), (56, 0)],
        "chest_y": [(0, 0), (12, 5), (44, 5), (56, 0)],
        "extra": lambda f: {"head_y": -3 * scratch(f)}},
       {"R": {"out": [(0, -2), (12, 80), (44, 80), (56, -2)], "swing": [(0, 0), (12, 30), (44, 30), (56, 0)],
              "up": [(0, 0), (12, 68), (44, 68), (56, 0)], "bend": [(0, 6), (12, 6), (44, 6), (56, 6)],
              "hand": [(0, 0), (12, 25), (44, 25), (56, 0)],
              "extra": lambda f: {"up": 10 * scratch(f), "hand": 18 * scratch(f)}}})

# Sneezes: "ah... ah..." (head tipping back, chest filling, arms lifting a
# little), "CHOO!" (snapping forward and down, squashing), then a little
# head shake. The game blasts void out of his face on the choo (frame 26).
sneeze_shake = lambda f: 8 * math.sin(math.tau * (f - 38) / 7) * env(f, 38, 40, 48, 54)
fidget("fidget_sneeze", 58,
       {"head_x": [(0, 0), (9, -12), (13, -7), (23, -22), (26, 18), (31, 15), (40, 3), (56, 0)],
        "chest_x": [(0, 0), (9, -5), (13, -3), (23, -10), (26, 10), (31, 8), (42, 1), (56, 0)],
        "pelvis_x": [(0, 0), (23, -3), (26, 4), (32, 3), (44, 0)],
        "stretch": [(0, 1.0), (9, 1.03), (13, 1.01), (23, 1.06), (26, 0.9), (30, 0.94), (40, 1.0)],
        "drop": [(0, 0), (23, 0), (26, 0.02), (32, 0.015), (42, 0)],
        "extra": lambda f: {"head_z": sneeze_shake(f)}},
       {side: {"fwd": [(0, 0), (23, -8), (26, 30), (31, 26), (44, 0)],
               "out": [(0, -2), (23, 12), (26, -8), (34, -2)],
               "bend": [(0, 6), (23, 10), (26, 45), (31, 40), (46, 6)]} for side in ("L", "R")})

# Looks at his hand: brings the left fist up in front of his face and turns it
# this way and that, then holds it out at arm's length, tipped up, to admire
# his nails.
turn = lambda f: math.sin(math.tau * (f - 14) / 16) * env(f, 12, 16, 36, 40)
fidget("fidget_hand", 84,
       {"head_x": [(0, 0), (12, 18), (40, 16), (50, 2), (70, 2), (82, 0)],
        "head_z": [(0, 0), (12, 14), (40, 14), (50, 18), (70, 18), (82, 0)],
        "head_y": [(0, 0), (40, 0), (50, 9), (70, 9), (82, 0)],
        "extra": lambda f: {"head_y": 7 * turn(f)}},
       {"L": {"fwd": [(0, 0), (12, 55), (40, 55), (50, 72), (70, 72), (82, 0)],
              "out": [(0, -2), (12, 6), (40, 6), (50, 22), (70, 22), (82, -2)],
              "bend": [(0, 6), (12, 80), (40, 80), (50, 12), (70, 12), (82, 6)],
              "hand": [(0, 0), (12, 0), (40, 0), (50, -35), (70, -35), (82, 0)],
              "extra": lambda f: {"twist": 45 * turn(f)}}})

# Wipes his hands on his belly: both fists in to his tummy, rubbing up and
# down out of step, looking down at them, then a little flick out.
rub = lambda f, ph: math.sin(math.tau * (f - 10) / 9 + ph) * env(f, 8, 12, 42, 46)
fidget("fidget_wipe", 62,
       {"head_x": [(0, 0), (10, 14), (44, 14), (54, 0)], "chest_x": [(0, 0), (10, 6), (44, 6), (54, 0)]},
       {side: {"fwd": [(0, 0), (10, 22), (44, 22), (50, 10), (60, 0)],
               "out": [(0, -2), (10, -6), (44, -6), (50, 18), (54, 18), (60, -2)],
               "bend": [(0, 6), (10, 58), (44, 58), (50, 12), (60, 6)],
               "fold": [(0, 0), (10, 40), (44, 40), (50, 0)],
               "extra": (lambda ph: lambda f: {"fwd": 9 * rub(f, ph), "bend": 6 * rub(f, ph)})(0.0 if side == "L" else math.pi)}
        for side in ("L", "R")})

# Shifts his weight left and right twice, the planted knee taking it, arms
# swinging along a beat behind and the head tipping against it.
shift_w = lambda f, lag=0.0: math.sin(math.tau * 2 * (f - lag) / 80) * env(f, 0, 10, 70, 80)
fidget("fidget_sway", 80,
       {"extra": lambda f: {"shift_x": 0.025 * shift_w(f), "pelvis_y": 6 * shift_w(f),
                            "chest_y": -4 * shift_w(f, 3), "head_y": -5 * shift_w(f, 6), "head_z": 3 * shift_w(f, 8)}},
       {side: {"extra": (lambda sx: lambda f: {"out": sx * 12 * shift_w(f, 7) + 4 * abs(shift_w(f, 7)),
                                               "fwd": 6 * shift_w(f, 7) * sx})(1 if side == "L" else -1)}
        for side in ("L", "R")})

# Crouches and stands up, stretching his legs: down into a squat, arms out
# front for balance, a little bounce, then up into a big stretch.
fidget("fidget_crouch", 66,
       {"drop": [(0, 0), (16, 0.07), (21, 0.06), (26, 0.07), (40, 0), (46, -0.005), (56, 0)],
        "pelvis_x": [(0, 0), (16, 15), (26, 15), (40, 0)],
        "chest_x": [(0, 0), (16, 14), (26, 14), (40, -6), (48, -6), (58, 0)],
        "head_x": [(0, 0), (16, -14), (26, -14), (40, -12), (48, -12), (58, 0)],
        "stretch": [(0, 1.0), (16, 0.95), (26, 0.95), (40, 1.03), (44, 1.06), (50, 1.04), (58, 1.0)]},
       {side: {"fwd": [(0, 0), (16, 45), (26, 45), (40, -12), (48, -12), (58, 0)],
               "out": [(0, -2), (16, 10), (26, 10), (40, 30), (48, 30), (58, -2)],
               "bend": [(0, 6), (16, 20), (26, 20), (40, 4), (58, 6)]} for side in ("L", "R")})

# Sits down on his bottom: knees go, feet slide out, arms back to catch himself,
# plop (a squash). Then sits: hands on the ground beside his hips, looking
# about, feet waggling. Getting up: he curls forward, tucks his feet in under
# him, plants a hand on the ground and pushes himself up.
SIT_ARMS = {"fwd": -24.0, "out": 26.0, "bend": 8.0, "hand": -20.0}
fidget("sit_down", 24,
       {"sit": [(0, 0), (16, 1.0)], "feet_in": 0.0, "pelvis_x": [(0, 0), (12, -12), (16, -26), (20, -22)],
        "chest_x": [(0, 0), (10, 10), (16, 4), (19, 8), (24, 6)], "head_x": [(0, 0), (16, 4), (19, 10), (24, 4)],
        "stretch": [(0, 1.0), (15, 1.0), (17, 0.9), (21, 1.0)]},
       {side: {k: [(0, ARM_REST.get(k, 0.0)), (10, v * 1.3), (16, v), (24, v)] for k, v in SIT_ARMS.items()}
        for side in ("L", "R")})
look = lambda f: math.sin(math.tau * f / 90)
fidget("sit_idle", 90,
       {"sit": 1.0, "feet_in": 0.0, "pelvis_x": -22.0, "chest_x": 6.0,
        "extra": lambda f: {"head_z": 22 * look(f), "head_x": 4 + 4 * math.sin(math.tau * f / 45),
                            "head_y": 4 * math.sin(math.tau * f / 90 - 0.7),
                            "stretch": 0.015 * math.sin(math.tau * f / 45)}},
       {side: dict(SIT_ARMS) for side in ("L", "R")})
fidget("sit_up", 36,
       {"sit": [(0, 1.0), (10, 1.0), (24, 0.25), (32, 0.0)], "feet_in": [(0, 0.0), (10, 1.0)],
        "pelvis_x": [(0, -22), (10, 18), (18, 18), (26, 10), (32, 2), (36, 0)],
        "chest_x": [(0, 6), (10, 16), (20, 12), (30, 0), (36, 0)],
        "head_x": [(0, 4), (10, 8), (22, 2), (30, -6), (36, 0)],
        "head_y": [(0, 0), (10, -8), (24, -8), (34, 0)],
        "chest_y": [(0, 0), (10, -6), (24, -6), (34, 0)],
        "stretch": [(0, 1.0), (10, 0.94), (26, 1.04), (32, 1.0)]},
       {"R": {"fwd": [(0, -24), (8, 20), (12, 40), (20, 30), (28, 8), (36, 0)],
              "out": [(0, 26), (8, 34), (12, 30), (22, 24), (30, 4), (36, -2)],
              "bend": [(0, 8), (12, 2), (22, 2), (36, 6)], "hand": [(0, -20), (12, -40), (22, -40), (36, 0)]},
        "L": {"fwd": [(0, -24), (10, 18), (24, 10), (36, 0)], "out": [(0, 26), (10, 14), (36, -2)],
              "bend": [(0, 8), (10, 30), (36, 6)], "hand": [(0, -20), (12, 0)]}})

# Waving at the camera after a long wait (the game turns him to face it):
# he looks up and waves; then waves emphatically, bouncing; then both arms,
# hopping, trying to get your attention.
def waving(f, a, b, period):
    return math.sin(math.tau * (f - a) / period) * env(f, a, a + 4, b - 4, b)
fidget("wave", 54,
       {"head_x": [(0, 0), (8, -14), (46, -14), (54, 0)], "head_y": [(0, 0), (10, 5), (44, 5), (54, 0)],
        "chest_y": [(0, 0), (10, 3), (44, 3), (54, 0)],
        "extra": lambda f: {"head_y": 2 * waving(f, 10, 44, 12)}},
       {"R": {"out": [(0, -2), (10, 75), (44, 75), (54, -2)], "swing": [(0, 0), (10, 20), (44, 20), (54, 0)],
              "up": [(0, 0), (10, 55), (44, 55), (54, 0)], "bend": [(0, 6), (10, 6), (44, 6), (54, 6)],
              "extra": lambda f: {"up": 22 * waving(f, 10, 44, 12), "hand": 12 * waving(f, 10, 44, 12)}}})
bounce = lambda f, a, b, period: abs(math.sin(math.pi * (f - a) / period)) * env(f, a, a + 4, b - 4, b)
fidget("wave_big", 60,
       {"head_x": [(0, -8), (6, -16), (52, -16), (60, 0)],
        "extra": lambda f: {"drop": 0.014 * bounce(f, 6, 52, 9), "chest_y": 6 * waving(f, 6, 52, 18),
                            "head_y": 7 * waving(f, 6, 52, 18), "head_z": 4 * waving(f, 6, 52, 9),
                            "stretch": -0.04 * bounce(f, 6, 52, 9)}},
       {"R": {"out": [(0, -2), (6, 85), (52, 85), (60, -2)], "swing": [(0, 0), (6, 20), (52, 20), (60, 0)],
              "up": [(0, 0), (6, 50), (52, 50), (60, 0)],
              "extra": lambda f: {"up": 30 * waving(f, 6, 52, 9), "hand": 16 * waving(f, 6, 52, 9)}},
        "L": {"out": [(0, -2), (6, 16), (52, 16), (60, -2)],
              "extra": lambda f: {"out": 8 * waving(f, 6, 52, 18), "fwd": 6 * waving(f, 6, 52, 9)}}})
fidget("wave_both", 72,
       {"head_x": [(0, -8), (6, -18), (64, -18), (72, 0)],
        "extra": lambda f: {"hop": 0.03 * bounce(f, 6, 64, 12), "stretch": 0.04 * bounce(f, 6, 64, 12) - 0.02,
                            "head_y": 6 * waving(f, 6, 64, 24), "chest_y": -4 * waving(f, 6, 64, 24)}},
       {side: {"out": [(0, -2), (6, 82), (64, 82), (72, -2)], "swing": [(0, 0), (6, 18), (64, 18), (72, 0)],
               "up": [(0, 0), (6, 48), (64, 48), (72, 0)],
               "extra": (lambda ph: lambda f: {"up": 28 * math.sin(math.tau * (f - 6) / 10 + ph) * env(f, 6, 10, 60, 64)})(
                   0.0 if side == "L" else math.pi)}
        for side in ("L", "R")})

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
