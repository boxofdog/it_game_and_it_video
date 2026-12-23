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
import bpy, bmesh, sys, math, random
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
# --- shaping (owner request: a soft belly and bum, same cute bean) -----------------
# Gentle, smooth bumps on the full-detail mesh before it's decimated, so the
# source file stays as made. Set a size to 0 to undo it. The belly and bum get
# their own jiggle bones below (soft, they wobble and squash in game).
BELLY = 0.040     # how far the tummy rounds out in front (m)
BUM = 0.055       # how far the bum rounds out behind (m)
# Each is one wide dome, flat-topped rather than peaked, so the low-poly mesh
# lands on a few broad facets instead of a cone: centre height, half-width and
# half-height (m).
BELLY_C, BELLY_W, BELLY_H = 0.30, 0.14, 0.12
BUM_C, BUM_W, BUM_H = 0.225, 0.13, 0.08

def dome(x, z, cz, hw, hh):
    """1 over the middle of a wide oval, easing smoothly to 0 at its rim."""
    r = math.sqrt((x / hw) ** 2 + ((z - cz) / hh) ** 2)
    t = max(0.0, min(1.0, (1.0 - r) / 0.75))
    return t * t * (3 - 2 * t)
_body_mats = [i for i, m in enumerate(me.materials) if m.name.startswith("Char_Body")]
_bodyv = set()
for p in me.polygons:
    if p.material_index in _body_mats:
        _bodyv.update(p.vertices)
for v in me.vertices:
    if v.index not in _bodyv:
        continue
    c = v.co
    sx = 1.0 if c.x >= 0 else -1.0
    front, back = max(0.0, -v.normal.y), max(0.0, v.normal.y)
    c.y -= BELLY * dome(c.x, c.z, BELLY_C, BELLY_W, BELLY_H) * front ** 0.6
    bum = dome(c.x, c.z, BUM_C, BUM_W, BUM_H)
    c.y += BUM * bum * back ** 0.6
    c.x += sx * BUM * 0.2 * bum * back
me.update()

# --- joints (metres; the character faces -Y) ---------------------------------------
# Measured on the source mesh: the head is a ball on a body with no neck; the
# legs part below the crotch; short arms curve out and down to ball fists.
HEIGHT = 1.2
HEAD_BOTTOM = 0.62
EYES_C = 0.91      # the head ball's centre, which the eye pills sit 0.29 m out from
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
# The spine, in three so it curls rather than folds: the lower back, the
# midsection and the chest (traps and shoulders, where the arms hang). A clip's
# "chest" move is shared down them in SPINE_SPLIT, so it bends through a curve
# about the same middle (0.37 m) the old single hinge used.
SPINE = (("lower_back", 0.27), ("midsection", 0.37), ("chest", 0.47))
SPINE_SPLIT = {"lower_back": 0.3, "midsection": 0.4, "chest": 0.3}
ARM_BLEND = 0.08  # how far (as a fraction of the arm) each arm joint blends either side
# The arms are limbs, not props: rubber-hose noodles that keep their thickness
# however they bend. The elbow bend ("forearm" in clips) is shared down a short
# chain so it curves along the arm instead of kinking in one place.
FOREARM = ("forearm", "forearm_mid", "forearm_end")
FOREARM_SPLIT = {"forearm": 0.34, "forearm_mid": 0.33, "forearm_end": 0.33}
ELBOW_MAX = 110.0  # the most a clip may bend an elbow (degrees, over the whole chain)
ELBOW_SEEN = [0.0, 0]  # largest bend asked for, and how many keys were capped
def arm_points(m):
    """Shoulder, elbow, the forearm chain's joints and the wrist (one side)."""
    pts = [SHOULDER * m, ELBOW * m]
    for k in (1, 2):
        pts.append((ELBOW + (WRIST - ELBOW) * (k / 3)) * m)
    return pts + [WRIST * m]

def smooth01(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)

def seg_dist(p, a, b):
    """Distance from p to segment ab, and how far along it (0..1)."""
    ab = b - a
    s = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * s)).length, s

def arm_dist(co):
    """Distance to the nearer arm's bone line, and how far along it (0 at the
    shoulder, 1 at the wrist)."""
    sx = 1 if co.x >= 0 else -1
    pts = arm_points(Vector((sx, 1, 1)))
    lens = [(pts[k + 1] - pts[k]).length for k in range(len(pts) - 1)]
    best, along, run = 9.0, 0.0, 0.0
    for k, ln in enumerate(lens):
        d, t = seg_dist(co, pts[k], pts[k + 1])
        if d < best:
            best, along = d, (run + t * ln) / sum(lens)
        run += ln
    return best, along

# Keep a full-detail copy of the head ball and eyes (before decimating) for
# the villager skull: a file to sculpt animal heads on (saved at the end).
skull_me = me.copy()
skull_me.name = "Head"
skull_me.use_fake_user = True

# --- ball-jointed arms (owner request) ---------------------------------------------
# The shoulder is the torso's top corner (owner-marked). Each arm becomes a
# round tube on a ball joint there, so it swivels whole and never folds:
#  - the free arm (below the armpit) is cut off square across its axis;
#  - the stub above the cut, fused down the torso's side (the "shoulder
#    slope"), is taken away and the torso's side patched flat to its corner;
#  - the arm's open end is carried on as a straight tube up into the torso
#    to the joint, ending in a ball of the arm's own radius round it, so
#    whatever way it swivels the arm leaves the torso through the same round
#    socket: nothing rigid and square ever sticks out.
# Measured on the full-detail mesh (x>0 side; the arm runs down and out at
# about 30 deg off vertical, parting from the torso's side at z 0.505).
JOINT = Vector((0.13, 0.0, 0.56))       # the ball's centre, at the torso's top corner
ARM_CUT = Vector((0.175, 0.0, 0.475))   # where the free arm is cut, on its axis
SOCKET_X = 0.117                         # the torso's flat side, where the stub comes off
ARMPIT_Z = 0.505
ARM_TUBE_RINGS = 2
ARM_BALL_RINGS = 3
bm = bmesh.new()
bm.from_mesh(me)
body_mat_ids = [i for i, m_ in enumerate(me.materials) if m_.name.startswith("Char_Body")]
def axis_dist(co, sx):
    """Distance from the arm's axis line (through the cut and the joint)."""
    m = Vector((sx, 1, 1))
    a, u = ARM_CUT * m, (JOINT * m - ARM_CUT * m).normalized()
    d = co - a
    return (d - u * d.dot(u)).length, d.dot(u)  # (off the axis, up it from the cut)
def body_faces_near(sx, test):
    return [f for f in bm.faces if f.material_index in body_mat_ids and any(test(v.co) for v in f.verts)]
def geom(faces):
    return list({g for f in faces for g in (f, *f.edges, *f.verts)})
for sx in (1, -1):
    m = Vector((sx, 1, 1))
    u = (JOINT * m - ARM_CUT * m).normalized()
    # square across the free arm
    bmesh.ops.bisect_plane(bm, geom=geom(body_faces_near(sx, lambda co: sx * co.x > 0.1 and axis_dist(co, sx)[0] < 0.09
                                                          and abs(axis_dist(co, sx)[1]) < 0.06)),
                           plane_co=ARM_CUT * m, plane_no=u)
    # down the torso's side, and level at the armpit, round the stub
    bmesh.ops.bisect_plane(bm, geom=geom(body_faces_near(sx, lambda co: co.z > ARMPIT_Z - 0.03 and sx * co.x > SOCKET_X)),
                           plane_co=(sx * SOCKET_X, 0, 0), plane_no=(1, 0, 0))
    bmesh.ops.bisect_plane(bm, geom=geom(body_faces_near(sx, lambda co: SOCKET_X - 1e-4 < sx * co.x < SOCKET_X + 0.05
                                                          and abs(co.z - ARMPIT_Z) < 0.04)),
                           plane_co=(0, 0, ARMPIT_Z), plane_no=(0, 0, 1))
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
def classify(f):
    """'arm' (the free arm and fist), 'stub' (goes) or None (the body)."""
    if f.material_index not in body_mat_ids:
        return None
    c = f.calc_center_median()
    sx = 1 if c.x >= 0 else -1
    if sx * c.x < SOCKET_X - 1e-4 or c.z < 0.2:
        return None
    off, up = axis_dist(c, sx)
    if (c - FIST * Vector((sx, 1, 1))).length < FIST_R + 0.03:
        return "arm"
    clear = sx * c.x > 0.135  # below the armpit the arm hangs clear of the torso's side
    if up < 0 and clear and arm_dist(c)[0] < 0.055:
        return "arm"
    if up >= 0 and (c.z > ARMPIT_Z or (clear and off < 0.06)):
        return "stub"
    return None
kind = {f: classify(f) for f in bm.faces}
def parts(faces):
    left, out = set(faces), []
    while left:
        st = [left.pop()]
        part = set(st)
        while st:
            f = st.pop()
            for e in f.edges:
                for g in e.link_faces:
                    if g in left:
                        left.discard(g)
                        part.add(g)
                        st.append(g)
        out.append(part)
    return out
# Tidy: small pockets go with what surrounds them.
for name in ("arm", "stub"):
    for part in parts([f for f in bm.faces if kind[f] == name]):
        if len(part) < 30:
            for f in part:
                kind[f] = None
for part in parts([f for f in bm.faces if kind[f] is None and f.material_index in body_mat_ids]):
    if len(part) < 30:
        nb = [kind[g] for f in part for e in f.edges for g in e.link_faces if g not in part]
        for f in part:
            kind[f] = max(set(nb), key=nb.count) if nb else None
bmesh.ops.delete(bm, geom=[f for f in bm.faces if kind.get(f) == "stub"], context='FACES')
arm_faces = {f for f in bm.faces if kind.get(f) == "arm"}
seam = [e for e in bm.edges if len(e.link_faces) == 2 and sum(f in arm_faces for f in e.link_faces) == 1]
bmesh.ops.split_edges(bm, edges=seam)
bm.verts.ensure_lookup_table()
def island(start):
    seen, todo = {start}, [start]
    while todo:
        v = todo.pop()
        for e in v.link_edges:
            o = e.other_vert(v)
            if o not in seen:
                seen.add(o)
                todo.append(o)
    return seen
ARM_ISLAND = {}
keep = bm.faces.layers.int.new("ball_joint")  # the arms' tubes and balls: left out of decimation
for side, sx in (("L", 1), ("R", -1)):
    m = Vector((sx, 1, 1))
    arm = island(min(bm.verts, key=lambda v: (v.co - FIST * m).length))
    ring = [e for e in bm.edges if e.is_boundary and e.verts[0] in arm]
    rv = list({v for e in ring for v in e.verts})
    c0 = sum((v.co for v in rv), Vector()) / len(rv)
    j = JOINT * m
    j.y = c0.y
    u = (j - c0).normalized()
    def at(v, k):
        """Ring k: up the tube to the joint, then round the ball to its pole."""
        o = v.co - c0
        o -= u * o.dot(u)  # square to the axis
        if k <= ARM_TUBE_RINGS:
            return c0 + (j - c0) * (k / ARM_TUBE_RINGS) + o
        t = math.radians(90 * (k - ARM_TUBE_RINGS) / ARM_BALL_RINGS)
        return j + o * math.cos(t) + u * o.length * math.sin(t)
    n = ARM_TUBE_RINGS + ARM_BALL_RINGS
    rings = {v: [v] + [bm.verts.new(at(v, k)) for k in range(1, n)] for v in rv}
    r = sum((v.co - c0 - u * (v.co - c0).dot(u)).length for v in rv) / len(rv)
    pole = bm.verts.new(j + u * r)
    for e in ring:
        a, b = e.verts
        lp = next(l for l in e.link_faces[0].loops if l.edge == e)
        if lp.vert is a:  # keep the arm's winding
            a, b = b, a
        new = [bm.faces.new((rings[a][k], rings[b][k], rings[b][k + 1], rings[a][k + 1])) for k in range(n - 1)]
        new.append(bm.faces.new((rings[a][-1], rings[b][-1], pole)))
        for f in new:
            f.material_index, f.smooth = body_mat_ids[0], True
            f[keep] = 1
    print("arm %s: cut ring %d verts, radius %.3f, tube %.3f to the joint" % (side, len(rv), r, (j - c0).length))
# Patch the torso's sides where the stubs came off.
holes = [e for e in bm.edges if e.is_boundary and e.link_faces[0].material_index in body_mat_ids]
filled = bmesh.ops.holes_fill(bm, edges=holes, sides=0)
filled = bmesh.ops.triangulate(bm, faces=filled["faces"], quad_method='BEAUTY', ngon_method='BEAUTY')
for f in filled["faces"]:
    f.material_index, f.smooth = body_mat_ids[0], True
print("arm seams %d, socket patches %d, open edges left %d" % (len(seam), len(filled["faces"]),
      sum(e.is_boundary for e in bm.edges)))
bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f.material_index in body_mat_ids])
bm.to_mesh(me)
bm.free()
me.update()

# Low-poly: the game's toon look lights each triangle flat (owner's choice),
# so keep few, big facets. Normals stay smooth for the outline pass. The arms
# are decimated on their own, more gently (ARM_POLY), so they keep enough
# rings to bend with, and so are the eye pills (EYE_POLY): the face keys bend
# them into arches and slits, and a pill of a dozen big triangles can't bend
# (its long edges cut straight across the hollow under a smiling eye).
# Everything else is decimated exactly as before.
LOW_POLY = 0.1  # (with the arms done separately this lands on the same head, eyes and body facets as 0.08 overall did)
ARM_POLY = 0.3
EYE_POLY = 0.4
eye_mat_ids = {i for i, m in enumerate(me.materials) if m.name.startswith("Char_Eyes")}
bpy.ops.object.mode_set(mode='EDIT')
for ratio, part in ((LOW_POLY, "rest"), (ARM_POLY, "arm"), (EYE_POLY, "eye")):
    bm = bmesh.from_edit_mesh(me)
    arm_vs = set()
    for sx in (1, -1):  # the arms are their own pieces now: flood from each fist
        fist = FIST * Vector((sx, 1, 1))
        arm_vs |= island(min(bm.verts, key=lambda v: (v.co - fist).length))
    keep = bm.faces.layers.int.get("ball_joint")
    for f in bm.faces:
        kind = "eye" if f.material_index in eye_mat_ids else "arm" if f.verts[0] in arm_vs else "rest"
        f.select = kind == part and not f[keep]
    bmesh.update_edit_mesh(me)
    bpy.ops.mesh.decimate(ratio=ratio)
bpy.ops.mesh.select_all(action='DESELECT')
bpy.ops.object.mode_set(mode='OBJECT')
me.attributes.remove(me.attributes["ball_joint"])
print("scale %.4f, verts %d, faces %d" % (S, len(me.vertices), len(me.polygons)))

# Which vertices are arm (each arm is now its own island).
_nb = [[] for _ in me.vertices]
for e in me.edges:
    a, b = e.vertices
    _nb[a].append(b)
    _nb[b].append(a)
for side, sx in (("L", 1), ("R", -1)):
    fist = FIST * Vector((sx, 1, 1))
    start = min(range(len(me.vertices)), key=lambda i: (me.vertices[i].co - fist).length)
    seen, todo = {start}, [start]
    while todo:
        i = todo.pop()
        for j in _nb[i]:
            if j not in seen:
                seen.add(j)
                todo.append(j)
    ARM_ISLAND[side] = seen
print("ball-jointed arms: %d + %d verts" % (len(ARM_ISLAND["L"]), len(ARM_ISLAND["R"])))

# --- skin weights by position ------------------------------------------------------
head_mat = [i for i, m in enumerate(me.materials) if m.name.startswith("Char_Head")]
eye_mat = [i for i, m in enumerate(me.materials) if m.name.startswith("Char_Eyes")]
on_body, eye_verts = set(), set()
for p in me.polygons:
    if p.material_index not in head_mat + eye_mat:
        on_body.update(p.vertices)
    elif p.material_index in eye_mat:
        eye_verts.update(p.vertices)

def weights(i, co):
    if i in eye_verts:
        return {"eyes": 1.0}  # separate pills on the ball: they can roam over it
    if i not in on_body:
        return {"skull": 1.0}  # the head ball (on its ball joint)
    w = {}
    def mix(into, f):
        for k in w:
            w[k] *= 1 - f
        for k, v in into.items():
            w[k] = w.get(k, 0.0) + v * f
    w["hips"] = 1.0
    for name, z in SPINE:  # each joint blends over 10 cm, so the back curves smoothly
        mix({name: 1.0}, smooth01((co.z - z + 0.05) / 0.10))
    mix({"head": 1.0}, smooth01((co.z - 0.56) / 0.08))  # the body's top runs into the head
    side, sx = ("L", 1) if co.x >= 0 else ("R", -1)
    m = Vector((sx, 1, 1))
    # Legs: everything below the crotch, blending into the hips above it;
    # at the back they start lower, leaving the bum to the hips (one piece).
    back = smooth01(co.y / 0.04)
    leg_top = 0.22 + (0.155 - 0.22) * back
    leg_f = smooth01((leg_top - co.z) / (0.08 - 0.03 * back))
    if leg_f > 0:
        k = smooth01((KNEE.z + 0.04 - co.z) / 0.08)
        f = smooth01((ANKLE + 0.02 - co.z) / 0.03)
        mix({f"thigh.{side}": 1 - k, f"shin.{side}": k * (1 - f), f"foot.{side}": k * f}, leg_f)
    # Soft tummy and bum: their own jiggle bones, fading out softly all round.
    # One piece each: the bum rides its bone whole, not the thighs.
    mix({"belly": 1.0}, 0.85 * dome(co.x, co.z, BELLY_C, BELLY_W * 1.1, BELLY_H * 1.1) * smooth01((-co.y - 0.01) / 0.05))
    mix({"bum": 1.0}, 0.95 * dome(co.x, co.z, BUM_C, BUM_W * 1.1, BUM_H * 1.15) * smooth01((co.y - 0.0) / 0.04))
    # Arms: near the bone line shoulder -> elbow -> forearm chain -> wrist,
    # outside the body. Each joint blends over a short stretch either side, so
    # every segment keeps its thickness and the arm curves through the chain.
    d, along = arm_dist(co)
    out = smooth01((abs(co.x) - 0.12) / 0.07)
    arm_f = (1 - smooth01((d - 0.05) / 0.04)) * out
    # Ball-jointed: an arm's island rides the arm bones alone; the body none of them.
    on_arm_island = i in ARM_ISLAND[side]
    arm_f = 1.0 if on_arm_island else 0.0
    if arm_f > 0:
        pts = arm_points(m)
        lens = [(pts[k + 1] - pts[k]).length for k in range(len(pts) - 1)]
        names = [f"upper_arm.{side}"] + [f"{b}.{side}" for b in FOREARM]
        joints, run = [], 0.0
        for ln in lens[:-1]:
            run += ln
            joints.append(run / sum(lens))  # elbow, mid, end (fractions along)
        aw = {names[0]: 1.0}
        for k, j in enumerate(joints):
            f = smooth01((along - j + ARM_BLEND) / (2 * ARM_BLEND))
            for key in aw:
                aw[key] *= 1 - f
            aw[names[k + 1]] = f
        mix(aw, arm_f)
    hand_f = 1 - smooth01(((co - FIST * m).length - FIST_R) / 0.03)
    if hand_f > 0 and on_arm_island:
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
bone("hips", (0, 0, HIP.z), (0, 0, SPINE[0][1]))
for k, (name, z) in enumerate(SPINE):
    top = SPINE[k + 1][1] if k + 1 < len(SPINE) else HEAD_BOTTOM
    bone(name, (0, 0, z), (0, 0, top), SPINE[k - 1][0] if k else "hips", True)
bone("head", (0, 0, HEAD_BOTTOM), (0, 0, HEIGHT), "chest", True)
# The ball itself rides a "skull" bone at its centre, on top of "head" (which
# is the neck: clips nod and crane it, and the body's top tucked inside the
# ball follows it). Turning the skull spins the ball about its own centre, a
# ball joint: its surface stays put, so it cocks and twists as far as the game
# likes without opening a gap or pulling the chest (clips leave it be, but for the flop).
bone("skull", (0, 0, EYES_C), (0, 0, HEIGHT), "head")
# The eyes turn about the ball's centre, so they slide over its surface
# wherever he looks (the game aims them; clips leave them be).
bone("eyes", (0, 0, EYES_C), (0, 0, EYES_C + 0.1), "skull")
# Jiggle bones (soft belly and bum), pointing up; the game springs them about
# and clips may squash them (scaling about the bone's head).
bone("belly", (0, -0.04, BELLY_C), (0, -0.04, BELLY_C + 0.08), "lower_back")
bone("bum", (0, 0.04, 0.16), (0, 0.04, 0.24), "hips")
for side, sx in (("L", 1), ("R", -1)):
    m = Vector((sx, 1, 1))
    bone(f"upper_arm.{side}", JOINT * m, ELBOW * m, "chest")  # swivels on the ball joint
    pts = arm_points(m)
    for k, b in enumerate(FOREARM):
        bone(f"{b}.{side}", pts[k + 1], pts[k + 2], f"{FOREARM[k - 1] if k else 'upper_arm'}.{side}", True)
    bone(f"hand.{side}", WRIST * m, (FIST + (FIST - WRIST)) * m, f"{FOREARM[-1]}.{side}", True)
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
                k = "head" if k == "skull" else k  # the body blends into the neck, never the spinning ball
                acc[k] = acc.get(k, 0.0) + 0.5 * v / len(nbrs[i])
        nxt.append(acc)
    w = nxt
for i, wi in enumerate(w):
    top = sorted(wi.items(), key=lambda kv: -kv[1])[:4]  # glTF (and the game) skin with 4 bones a vertex
    total = sum(v for _, v in top) or 1.0
    wi = {k: v / total for k, v in top}
    for bname, value in wi.items():
        if value > 1e-4:
            body.vertex_groups[bname].add([i], value, 'REPLACE')
body.parent = rig
body.modifiers.new("Armature", 'ARMATURE').object = rig

# --- the ball joint ---------------------------------------------------------------
# The head ball shares its bottom ring with the body's little neck stub. For the
# ball to spin on the skull, rip it off there (the stub keeps the ring, riding
# the neck) and close the ball's underside with a cap on the sphere, so turning
# it shows only more ball, never a hole or a stretched funnel. The whole ball,
# cap and all, rides the skull. Done once the face keys are made (the rip
# renumbers the ball's vertices); the cap's pole sits still in every key.
def ball_joint(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    deform = bm.verts.layers.deform.verify()
    groups = {g.name: g.index for g in body.vertex_groups}
    ball = [f for f in bm.faces if f.material_index in head_mat]
    shared = {v for f in ball for v in f.verts if any(g.material_index not in head_mat + eye_mat for g in v.link_faces)}
    if not shared:
        bm.free()
        return 0
    bmesh.ops.split(bm, geom=ball, use_only_faces=False)
    ball = [f for f in bm.faces if f.material_index in head_mat]
    ball_verts = {v for f in ball for v in f.verts}
    for v in ball_verts:
        v[deform].clear()
        v[deform][groups["skull"]] = 1.0
    rim = [e for e in bm.edges if e.is_boundary and all(v in ball_verts for v in e.verts)]
    centre = Vector((0, 0, EYES_C))
    radius = sum((v.co - centre).length for v in ball_verts) / len(ball_verts)
    made = bmesh.ops.holes_fill(bm, edges=rim, sides=0)["faces"]
    poked = bmesh.ops.poke(bm, faces=made)
    for f in poked["faces"]:
        f.material_index = head_mat[0]
        f.smooth = True
    for v in poked["verts"]:  # the pole, on the sphere straight under the centre
        v.co = centre + (v.co - centre).normalized() * radius
        v[deform].clear()
        v[deform][groups["skull"]] = 1.0
        for key in bm.verts.layers.shape.values():
            v[key] = v.co
    bmesh.ops.recalc_face_normals(bm, faces=ball + poked["faces"])
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    return len(rim)

# --- blinking -----------------------------------------------------------------------
# A shape key named "blink" (eyes shut) on any mesh is blinked by the game
# (GlbCharacterVisual), so animal heads only need their own "blink" key. Here
# each eye pill squashes down to a slit a little below its middle, staying on
# the head ball (each vertex keeps its distance from the ball's centre).
BLINK_SLIT = 0.08  # how much of the pill's height is left when shut
BLINK_DROP = 0.2   # where the slit sits, as a fraction of the half-height below the middle
body.shape_key_add(name="Basis", from_mix=False)
blink = body.shape_key_add(name="blink", from_mix=False)
islands, todo = [], set(eye_verts)
while todo:  # each pill is its own island of the eye mesh
    stack, isl = [todo.pop()], set()
    while stack:
        i = stack.pop()
        isl.add(i)
        for j in nbrs[i]:
            if j in todo:
                todo.discard(j)
                stack.append(j)
    islands.append(isl)
ball = Vector((0, 0, EYES_C))
for isl in islands:
    c = sum((me.vertices[i].co for i in isl), Vector()) / len(isl)
    n = (c - ball).normalized()
    up = (Vector((0, 0, 1)) - n * n.z).normalized()  # the pill's own up, along the ball
    half = max(abs((me.vertices[i].co - c).dot(up)) for i in isl)
    for i in isl:
        v = me.vertices[i].co
        u = (v - c).dot(up)
        shut = v - up * u + up * (u * BLINK_SLIT - BLINK_DROP * half)
        blink.data[i].co = ball + (shut - ball).normalized() * (v - ball).length
blink.value = 0.0  # open by default (the game drives it)
print("blink: %d eye pills" % len(islands))
# A shape key "scowl" (angry eyes, owner request): the top of each pill is
# pressed down into a lid slanting toward his nose (the bottom stays put), so
# the eyes glare. The game drives it (Blinker.scowl) for the tantrum.
SCOWL_OUTER = 0.55   # the lid's height at the outer edge (fraction of the half-height above the middle)
SCOWL_INNER = -0.35  # and at the inner edge, by the nose
def slanted_lids(name, outer, inner):
    """A shape key pressing the top of each pill down into a slanting lid."""
    key = body.shape_key_add(name=name, from_mix=False)
    for isl in islands:
        c = sum((me.vertices[i].co for i in isl), Vector()) / len(isl)
        n = (c - ball).normalized()
        up = (Vector((0, 0, 1)) - n * n.z).normalized()
        inward = n.cross(up)
        if inward.dot(Vector((-c.x, 0, 0))) < 0:
            inward = -inward  # pointing toward his nose
        half = max(abs((me.vertices[i].co - c).dot(up)) for i in isl)
        wide = max(abs((me.vertices[i].co - c).dot(inward)) for i in isl)
        for i in isl:
            v = me.vertices[i].co
            u = (v - c).dot(up)
            s_ = (v - c).dot(inward) / wide  # -1 outer .. 1 inner
            lid = half * (outer + (inner - outer) * (s_ + 1) / 2)
            u2 = -half + (u + half) * (lid + half) / (2 * half)
            moved = v + up * (u2 - u)
            key.data[i].co = ball + (moved - ball).normalized() * (v - ball).length
    key.value = 0.0
slanted_lids("scowl", SCOWL_OUTER, SCOWL_INNER)
# A shape key "sad" (owner approved): the scowl's slant the other way, lids drooping
# at the outer corners. The game drives it (Blinker.sad) when nobody waves back.
SAD_OUTER = -0.25
SAD_INNER = 0.85
slanted_lids("sad", SAD_OUTER, SAD_INNER)
# A shape key "cheery" (smiling eyes, a "smize"; owner request): each pill
# becomes an arch (^ ^): a band of even thickness bent over the eye's middle,
# with a clear hollow under it. It is laid out as the game camera sees the
# face (from VIEW_PITCH above) and then pressed onto the ball along the
# camera's line of sight, like a sticker: drawn on the ball's own curve, the
# outer end of each arch turns away from the camera and rises on screen,
# flattening the hollow. Every column of the pill (measured from the pill's
# own outline, so a reshaped or denser eye still works) is laid along the arch
# at the same thickness, so no part of it thins below a couple of screen
# pixels and shimmers between pixel rows (tests/test_face_keys.gd measures it
# through the game camera). The eye widens so the hollow has pixels to show,
# and slides out a little so the two arches stay apart. The game drives it
# (Blinker.cheery).
VIEW_PITCH = 25.0    # degrees the game camera looks down (IsoCamera.pitch_degrees)
CHEERY_TOP = 0.95    # the arch's top mid-pill (fraction of the half-height above the middle)
CHEERY_BAND = 0.6    # the band's thickness (fraction of the half-height)
CHEERY_DROP = 0.8    # how far the arch falls from its middle to its ends (fraction of the half-height)
CHEERY_WIDEN = 1.75  # how much wider the eye gets
CHEERY_OUT = 0.35    # how far it slides away from the nose (fraction of the pill's half-width)
_p = math.radians(VIEW_PITCH)
view_right = Vector((1, 0, 0))
view_up = Vector((0, math.sin(_p), math.cos(_p)))  # screen up: further back shows higher
toward_cam = Vector((0, -math.cos(_p), math.sin(_p)))  # he faces -Y
cheery = body.shape_key_add(name="cheery", from_mix=False)
for isl in islands:
    c = sum((me.vertices[i].co for i in isl), Vector()) / len(isl)
    out_ = 1.0 if c.x > 0 else -1.0  # away from the nose, on screen
    # The pill as the camera sees it: (across, up) on screen, across +1 away from the nose.
    flat = {i: ((me.vertices[i].co - c).dot(view_right) * out_, (me.vertices[i].co - c).dot(view_up)) for i in isl}
    half = max(abs(f[1]) for f in flat.values())
    wide = max(abs(f[0]) for f in flat.values())
    # Its outline: the edges, crossed by a vertical line to find its bottom and
    # top at any point across it (exact for any vertex count: the game's eyes
    # are a ring of a dozen or so).
    rims = [(flat[e.vertices[0]], flat[e.vertices[1]]) for e in me.edges if e.vertices[0] in isl and e.vertices[1] in isl]
    def extent(x):  # the pill's (bottom, top) on screen at x across it
        x = min(0.999 * wide, max(-0.999 * wide, x))
        hits = [a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]) for a, b in rims if (a[0] - x) * (b[0] - x) <= 0 and a[0] != b[0]]
        return (min(hits), max(hits)) if hits else (0.0, 0.0)
    shell = max((me.vertices[i].co - ball).length for i in isl)  # the pill's front-most height
    for i in isl:
        x, u = flat[i]
        lo, hi = extent(x)
        t = (u - lo) / (hi - lo) if hi - lo > 1e-6 else 0.5  # 0 bottom .. 1 top of its column
        t = min(1.0, max(0.0, t))
        s_ = x / wide
        mid = half * (CHEERY_TOP - CHEERY_BAND / 2 - CHEERY_DROP * s_ * s_)  # the arch's centre line
        u2 = mid + (t - 0.5) * CHEERY_BAND * half
        x2 = x * CHEERY_WIDEN + CHEERY_OUT * wide
        # On screen at (x2, u2): along the line of sight onto the shell, its near side.
        o = c + view_right * (x2 * out_) + view_up * u2 - ball
        b_ = o.dot(toward_cam)
        k = -b_ + math.sqrt(max(0.0, b_ * b_ - (o.dot(o) - shell * shell)))
        cheery.data[i].co = ball + o + toward_cam * k
cheery.value = 0.0
# A shape key "annoyed" (owner request): the top of each pill is pressed flat,
# a level lid across it as if the brow were furrowed (the scowl slants instead);
# below the lid the eye keeps its shape. The game drives it (Blinker.annoyed).
ANNOYED_LID = 0.15  # the lid's height (fraction of the half-height above the middle)
annoyed = body.shape_key_add(name="annoyed", from_mix=False)
for isl in islands:
    c = sum((me.vertices[i].co for i in isl), Vector()) / len(isl)
    n = (c - ball).normalized()
    up = (Vector((0, 0, 1)) - n * n.z).normalized()
    half = max(abs((me.vertices[i].co - c).dot(up)) for i in isl)
    for i in isl:
        v = me.vertices[i].co
        u = (v - c).dot(up)
        moved = v + up * (min(u, ANNOYED_LID * half) - u)
        annoyed.data[i].co = ball + (moved - ball).normalized() * (v - ball).length
annoyed.value = 0.0
# A shape key "squint_r" (owner request): his right eye only, squeezed as he
# rubs that cheek with his fist (fidget_scratch). The fist shoves the lower lid
# up, most at the outer edge where it presses, and the upper lid comes down to
# meet it. The game drives it with the clip (Blinker.squint_r).
SQUINT_TOP = 0.35     # the upper lid's height (fraction of the half-height above the middle)
SQUINT_OUTER = -0.1   # the lower lid's, at the outer edge
SQUINT_INNER = -0.4   # and by the nose
squint_r = body.shape_key_add(name="squint_r", from_mix=False)
for isl in islands:
    c = sum((me.vertices[i].co for i in isl), Vector()) / len(isl)
    if c.x > 0:
        continue  # his left eye
    n = (c - ball).normalized()
    up = (Vector((0, 0, 1)) - n * n.z).normalized()
    inward = up.cross(n)
    if inward.x < 0:
        inward = -inward  # pointing toward his nose
    half = max(abs((me.vertices[i].co - c).dot(up)) for i in isl)
    wide = max(abs((me.vertices[i].co - c).dot(inward)) for i in isl)
    for i in isl:
        v = me.vertices[i].co
        u = (v - c).dot(up)
        low = SQUINT_OUTER + (SQUINT_INNER - SQUINT_OUTER) * ((v - c).dot(inward) / wide + 1) / 2
        moved = v + up * (min(max(u, low * half), SQUINT_TOP * half) - u)
        squint_r.data[i].co = ball + (moved - ball).normalized() * (v - ball).length
squint_r.value = 0.0
# A shape key "subjugated" (owner request): mindless and derpy. Each eye
# becomes a perfect circle, stark pure white with a purple outline, drifted far
# apart toward the sides of the head. The circles are their own disks (added
# after the ball joint, below), hidden inside the head until this key grows
# them out; the dark pill shrinks and sinks under the head out of sight.
# Each circle is a true circle on the head ball (a round cap about its centre),
# so it's round on the model from any side and only foreshortens evenly as the
# head turns. (Laid out flat as the camera sees it, the far side stretched
# round the ball into a teardrop.) The centres are placed as the camera sees
# the face, drifted apart on screen, then back onto the head.
SUB_APART = 1.5      # how far each eye drifts from the nose (fraction of the pill's half-width)
SUB_EYE_R = 0.62     # the white circle's radius (fraction of the pill's half-height)
SUB_RING = 0.55      # the purple outline's width (fraction of the white radius)
SUB_SEGS = 24
# A shape key "sub_wince" (owner request): one eye (its left) twitches
# half-closed from the bottom, a lower lid rising to `SUB_WINCE` of the way up
# the white (0 = its middle), the purple outline following it up. It only
# moves the subjugated disks, on top of the "subjugated" key; the game
# (Blinker.wince) flicks it now and then.
SUB_WINCE = 0.0
# A shape key "sub_blink": both subjugated eyes shut, the white flattened to
# nothing along its middle and the purple outline squeezed to a slit
# `SUB_SHUT` of its width above and below it (the Blinker blinks with it while
# the eyes are subjugated).
SUB_SHUT = 0.3
SUB_WHITE = (1.0, 1.0, 1.0, 1)
SUB_WHITE_GLOW = 12.0  # past the game's tonemapper (AgX), so it reads stark pure white
def srgb(c):
    """A colour as the game gives it (sRGB) in Blender's linear terms."""
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c[:3]) + (1,)
SUB_PURPLE = srgb((0.46, 0.2, 0.66))  # the Imp's purple (VoidHead's outline)
def on_shell(o, shell):
    """`o` (from the ball's centre) moved along the line of sight onto the
    sphere of radius `shell`."""
    b_ = o.dot(toward_cam)
    k = -b_ + math.sqrt(max(0.0, b_ * b_ - (o.dot(o) - shell * shell)))
    return ball + o + toward_cam * k
# A shape key "wide" (owner approved): eyes popped wide open ("hey! over here!"). Each
# pill grows into a big round-ended oval about its own middle, as the camera
# sees it, sliding out a little so the two stay apart. The game drives it
# (Blinker.wide) while he waves harder.
WIDE_ACROSS = 1.6   # how much wider the eye gets
WIDE_TALL = 1.22    # and taller
WIDE_OUT = 0.3      # how far it slides away from the nose (fraction of the pill's half-width)
wide_key = body.shape_key_add(name="wide", from_mix=False)
for isl in islands:
    c = sum((me.vertices[i].co for i in isl), Vector()) / len(isl)
    out_ = 1.0 if c.x > 0 else -1.0  # away from the nose
    half_w = max(abs((me.vertices[i].co - c).dot(view_right)) for i in isl)
    shell = max((me.vertices[i].co - ball).length for i in isl)
    for i in isl:
        d = me.vertices[i].co - c
        o = c + view_right * (d.dot(view_right) * WIDE_ACROSS + WIDE_OUT * half_w * out_) + view_up * (d.dot(view_up) * WIDE_TALL)
        wide_key.data[i].co = on_shell(o - ball, shell)
wide_key.value = 0.0
# At lock-up the pills slide intact along the sphere. Only the later
# spin swaps them for the blank eyes, trailing first in dark then purple.
splay = body.shape_key_add(name="splay", from_mix=False)
ring_trail = body.shape_key_add(name="spin_ring", from_mix=False)
splay.value = ring_trail.value = 0.0
sub_eyes = []  # (centre on screen from the ball's centre, white radius, shell) per eye
subjugated = body.shape_key_add(name="subjugated", from_mix=False)
for isl in islands:
    c = sum((me.vertices[i].co for i in isl), Vector()) / len(isl)
    out_ = 1.0 if c.x > 0 else -1.0
    half = max(abs((me.vertices[i].co - c).dot(view_up)) for i in isl)
    wide = max(abs((me.vertices[i].co - c).dot(view_right)) for i in isl)
    shell = max((me.vertices[i].co - ball).length for i in isl)
    o = c + view_right * (SUB_APART * wide * out_) - ball
    sub_eyes.append((o, SUB_EYE_R * half, shell))
    drift = (c - ball).rotation_difference(on_shell(o, shell) - ball)
    for i in isl:
        splay.data[i].co = ball + drift @ (me.vertices[i].co - ball)
    hide = ball + (on_shell(o, shell) - ball).normalized() * shell * 0.8  # under the head
    for i in isl:
        subjugated.data[i].co = hide + (me.vertices[i].co - c) * 0.1
        ring_trail.data[i].co = subjugated.data[i].co
subjugated.value = 0.0

# Spin smear. Drag the back of each eye along a latitude on the ball,
# tapering the trail. Keep the leading edge at the actual gaze direction.
smear = body.shape_key_add(name="spin_smear", from_mix=False)
for isl in islands:
    xs = [splay.data[i].co.x for i in isl]
    mid = sum(splay.data[i].co.z for i in isl) / len(isl)
    for i in isl:
        v = splay.data[i].co.copy()
        trail = (max(xs) - v.x) / (max(xs) - min(xs))
        v.z = mid + (v.z - mid) * (0.78 - 0.58 * trail)
        radial = (v - ball).normalized() * (splay.data[i].co - ball).length
        smear.data[i].co = ball + Quaternion(Vector((0, 0, 1)), -0.55 * trail) @ radial
smear.value = 0.0

print("ball joint: the ball's rim of %d edges ripped from the neck and capped" % ball_joint(me))

def sub_eye_mat(name, color, glow=1.0):
    """Flat colour, unlit: black base, all emission, `glow` strong."""
    m = bpy.data.materials.new(name)
    m.diffuse_color = color
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0, 0, 0, 1)
    bsdf.inputs["Roughness"].default_value = 1.0
    for name_ in ("Specular IOR Level", "Specular"):
        if name_ in bsdf.inputs:
            bsdf.inputs[name_].default_value = 0.0
    em = "Emission Color" if "Emission Color" in bsdf.inputs else "Emission"
    bsdf.inputs[em].default_value = color
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Strength"].default_value = glow
    return m
def sub_eye_disks(mesh):
    """The subjugated eyes' disks: an outline (purple) and in front of it the
    white, each a fan of SUB_SEGS on two rings, hidden small inside the head
    except in the "spin_ring" and "subjugated" keys."""
    mesh.materials.append(sub_eye_mat("Char_SubEyeRing", SUB_PURPLE))
    mesh.materials.append(sub_eye_mat("Char_SubEye", SUB_WHITE, SUB_WHITE_GLOW))
    ring_mat, white_mat = len(mesh.materials) - 2, len(mesh.materials) - 1
    bm = bmesh.new()
    bm.from_mesh(mesh)
    deform = bm.verts.layers.deform.verify()
    skull_g = {g.name: g.index for g in body.vertex_groups}["skull"]
    shapes = bm.verts.layers.shape
    made = 0
    for o, r, shell in sub_eyes:
        for mat, radius, lift in ((ring_mat, r * (1 + SUB_RING), 0.004), (white_mat, r, 0.008)):
            winces = o.x > 0  # its left eye
            cut = r * SUB_WINCE - (radius - r)  # the lid line (the outline sits that far below the white's)
            d = (on_shell(o, shell) - ball).normalized()  # the circle's centre, out from the ball
            t1 = view_up.cross(d).normalized()
            t2 = d.cross(t1)
            hide = ball + d * shell * 0.7
            rim = [(f, a) for f in (0.5, 1.0) for a in (k / SUB_SEGS * math.tau for k in range(SUB_SEGS))]
            vs = []
            for f, a in [(0.0, 0.0)] + rim:
                ang = radius * f / shell  # round the ball, the same angle every way
                out = d * math.cos(ang) + (t1 * math.cos(a) + t2 * math.sin(a)) * math.sin(ang)
                v = bm.verts.new(hide + (out - d) * shell * 0.05)
                v[deform][skull_g] = 1.0
                for key in shapes.values():
                    v[key] = v.co.copy()
                v[shapes["subjugated"]] = ball + out * (shell + lift)
                # Stretch the two concentric caps together around the ball.
                # Keep the leading edge round and trail the far edge.
                trail = 0.5 * (1 - f * math.cos(a))
                arc = Quaternion(Vector((0, 0, 1)), -0.38 * trail)
                v[shapes["spin_ring"]] = ball + (arc @ out) * (shell + 1.6 * lift)
                # Shut: everything above and below the slit comes onto it, round the ball.
                x_, u_ = shell * ang * math.cos(a), shell * ang * math.sin(a)
                slit = (radius - r) * SUB_SHUT
                u_ = max(-slit, min(slit, u_))
                ang2, a2 = math.hypot(x_, u_) / shell, math.atan2(u_, x_)
                shut = d * math.cos(ang2) + (t1 * math.cos(a2) + t2 * math.sin(a2)) * math.sin(ang2)
                v[shapes["sub_blink"]] = v.co + (ball + shut * (shell + lift) - v[shapes["subjugated"]])
                if winces:
                    # The lid: anything below the line comes up onto it, round the ball.
                    x_, u_ = shell * ang * math.cos(a), shell * ang * math.sin(a)
                    u_ = max(u_, cut)
                    ang2, a2 = math.hypot(x_, u_) / shell, math.atan2(u_, x_)
                    shut = d * math.cos(ang2) + (t1 * math.cos(a2) + t2 * math.sin(a2)) * math.sin(ang2)
                    v[shapes["sub_wince"]] = v.co + (ball + shut * (shell + lift) - v[shapes["subjugated"]])
                vs.append(v)
            inner, outer = vs[1:1 + SUB_SEGS], vs[1 + SUB_SEGS:]
            faces = []
            for k in range(SUB_SEGS):
                n = (k + 1) % SUB_SEGS
                faces.append(bm.faces.new((vs[0], inner[k], inner[n])))
                faces.append(bm.faces.new((inner[k], outer[k], outer[n], inner[n])))
            for f in faces:
                f.material_index = mat
                f.smooth = True
            # Face the camera (out of the head).
            f0 = faces[0]
            a_, b_, c_ = (v[shapes["subjugated"]] for v in f0.verts)
            if (b_ - a_).cross(c_ - a_).dot(toward_cam) < 0:
                bmesh.ops.reverse_faces(bm, faces=faces)
            made += 1
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    return made
body.shape_key_add(name="sub_wince", from_mix=False).value = 0.0
body.shape_key_add(name="sub_blink", from_mix=False).value = 0.0
print("subjugated eyes: %d disks" % sub_eye_disks(me))

# --- priest's collar (owner request) -------------------------------------------------
# He has no neck, so the collar is a small stiff ring tucked up under the head
# ball like a clerical collar under the chin: a dark band with the white tab at
# the front. Its top edge sits inside the ball; it rides with the head (the
# bottom edge a little with the chest) so it stays tucked as the head moves.
COLLAR_LOW, COLLAR_HIGH, COLLAR_SEGS = 0.585, 0.655, 16  # metres up
COLLAR_R = (0.135, 0.115)                              # half-width, half-depth
COLLAR_COLOR = (0.018, 0.016, 0.02, 1)  # the dark band (the coat matches it)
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
cme.materials.append(collar_mat("Char_Collar", COLLAR_COLOR))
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

# --- priest's coat (owner request; placeholder) --------------------------------------------
# A coat the colour of his collar, down to just below his waist, with sleeves to the wrist: his
# own body surface over that stretch, pushed out a little. It keeps the body's
# skin weights, so it moves with every clip exactly as he does.
COAT_HEM = 0.22     # metres up: the hem, just below his waist
COAT_GAP = 0.012    # how far it stands off his body
COAT_FLARE = 0.025  # how much further the skirt flares out at the hem (hiding the body's outline there)
COAT_FLARE_H = 0.07 # over how much height above the hem the flare grows
COAT_COLOR = COLLAR_COLOR  # the same as his collar (owner's pick)
def on_coat(co, below=0.0):
    sx = 1 if co.x >= 0 else -1
    clear_of_fist = (co - FIST * Vector((sx, 1, 1))).length > FIST_R + 0.012  # sleeves end at the wrist
    return co.z > COAT_HEM - below and clear_of_fist
coat_mesh = me.copy()
coat_mesh.name = "Coat"
coat = bpy.data.objects.new("Coat", coat_mesh)
coll.objects.link(coat)
if coat_mesh.shape_keys:
    coat.shape_key_clear()  # (the blink belongs to the eyes)
for g in body.vertex_groups:
    coat.vertex_groups.new(name=g.name)
bm = bmesh.new()
bm.from_mesh(coat_mesh)
body_mats = [i for i, m in enumerate(me.materials) if m.name.startswith("Char_Body")]
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index not in body_mats
                           or not all(on_coat(v.co, below=0.06) for v in f.verts)], context='FACES')
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
# A straight hem: cut level at COAT_HEM (not along the low-poly facets).
bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, COAT_HEM),
                       plane_no=(0, 0, 1), clear_inner=True)
bm.normal_update()
for v in bm.verts:
    out = Vector((v.normal.x, v.normal.y, 0))
    flare = 1 - smooth01((v.co.z - COAT_HEM) / COAT_FLARE_H)  # 1 at the hem, 0 higher up
    v.co += v.normal * COAT_GAP + (out.normalized() * COAT_FLARE * flare if out.length > 1e-4 else Vector())
for f in bm.faces:
    f.material_index = 0
bm.to_mesh(coat_mesh)
bm.free()
for v in coat_mesh.vertices:  # the hem cut blends weights: back to 4 bones a vertex
    top = sorted(((g.group, g.weight) for g in v.groups), key=lambda gw: -gw[1])[:4]
    total = sum(w for _, w in top) or 1.0
    for g in [g.group for g in v.groups]:
        coat.vertex_groups[g].remove([v.index])
    for g, w_ in top:
        coat.vertex_groups[g].add([v.index], w_ / total, 'REPLACE')
coat_mesh.materials.clear()
coat_mesh.materials.append(collar_mat("Char_Coat", COAT_COLOR))
coat.parent = rig
coat.modifiers.new("Armature", 'ARMATURE').object = rig
print("coat: %d verts, %d faces" % (len(coat_mesh.vertices), len(coat_mesh.polygons)))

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
face = empty("attach_face", "skull", Vector((0, -head_r, HEIGHT - head_r)))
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
        # "chest" means the whole back: shared down the spine (same rest
        # direction, so the shares add back up to the whole turn).
        # "chest_only" poses just the chest bone (the traps and shoulders).
        shares = SPINE_SPLIT.items() if name == "chest" else (("chest", 1.0),) if name == "chest_only" else ((name, 1.0),)
        if name.startswith("forearm."):  # the elbow bend, shared down the forearm chain
            shares = [(b + name[7:], f) for b, f in FOREARM_SPLIT.items()]
            bend = math.degrees(q.angle)
            ELBOW_SEEN[0] = max(ELBOW_SEEN[0], bend)
            if bend > ELBOW_MAX:  # a noodle curls; it never kinks back on itself
                q = Quaternion(q.axis, math.radians(ELBOW_MAX))
                ELBOW_SEEN[1] += 1
        for bname, f in shares:
            pb = rig.pose.bones[bname]
            rest = pb.bone.matrix_local.to_3x3()
            qf = Quaternion().slerp(q, f)
            pb.rotation_quaternion = (rest.inverted() @ qf.to_matrix() @ rest).to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=frame)
    for name, off in offsets.items():
        pb = rig.pose.bones[name]
        pb.location = pb.bone.matrix_local.to_3x3().inverted() @ Vector(off)
        pb.keyframe_insert("location", frame=frame)
    for name, k in (stretch or {}).items():
        for bname, f in (SPINE_SPLIT.items() if name == "chest" else ((name, 1.0),)):
            kf = k ** f  # scale is inherited, so the shares multiply back to k
            pb = rig.pose.bones[bname]
            pb.scale = (1 / math.sqrt(kf), kf, 1 / math.sqrt(kf))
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

# The lowest point of the skinned body and coat at frame f (world z; the floor
# is 0), leaving out the parts carried by any bone named in `but`.
def lowest_point(f, but=()):
    scene.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    low = 1e9
    for o in (body, coat):
        ev = o.evaluated_get(dg)
        m = ev.to_mesh()
        mw = ev.matrix_world
        skip = {g.index for g in o.vertex_groups if g.name in but}
        low = min(low, min((mw @ v.co).z for v in m.vertices
                           if not skip or max(v.groups, key=lambda g: g.weight).group not in skip))
        ev.to_mesh_clear()
    return low

# Each gait's pose at a phase, for clips that hand straight into one (the pivot).
GAIT_POSES = {}

def as_quat(parts_):
    """A rots entry (a Quaternion, or (axis, degrees) turns in order) as a Quaternion."""
    if isinstance(parts_, Quaternion):
        return parts_
    q = Quaternion()
    for axis, deg in parts_:
        q = q @ Quaternion(axis, math.radians(deg))
    return q

def mix_poses(a, b, t):
    """Blend two (rots, pelvis, shift, ankles, stretch) poses; the legs re-solve
    from the blended ankles, so planted feet blend where they stand."""
    rots = {k: as_quat(a[0].get(k, [])).slerp(as_quat(b[0].get(k, [])), t) for k in (set(a[0]) | set(b[0])) - {"hips"}}
    pad = lambda v: tuple(v) + (0.0,) * (4 - len(v))
    ankles = {side: tuple(lerp(x, y, t) for x, y in zip(pad(a[3][side]), pad(b[3][side]))) for side in a[3]}
    stretch = {k: lerp(a[4].get(k, 1.0), b[4].get(k, 1.0), t) for k in set(a[4]) | set(b[4])}
    return rots, a[1].slerp(b[1], t), a[2].lerp(b[2], t), ankles, stretch

def key_pose(f, p):
    rots, pelvis, shift, ankles, stretch = p
    rots = dict(rots, hips=pelvis)
    legs(rots, pelvis, shift, ankles)
    pose(f, rots, {"hips": tuple(shift)}, stretch)

def gait(name, frames, duty, reach, hop, lift, kick, upper_fn, twist, hike, sway, tilt, toe=20.0, catch=0.3, low_at=None,
         ground=False):
    """A hopping peg-step. Each foot is planted for `duty` of the cycle, sliding
    back at an even speed from `reach` x leg length ahead of the hip to the same
    distance behind, then swings forward on an arc `lift` m high (`kick` < 1
    flicks the tip up behind first; `catch` of the ground's speed is kept at
    lift-off and touchdown, so the foot eases on and off). The pelvis is lowest mid-step (or at
    phase `low_at` after each touchdown) and rises
    `hop` m between steps (a smooth wave), waddles (`hike` deg, the planted
    side up; `sway` m over the planted foot), twists with the forward leg
    (`twist` deg) and tilts forward (`tilt`). The chest counters the waddle and
    twist. The right leg runs half a cycle behind the left. With `ground`, each
    frame is checked against the floor (the skinned body and coat, so any
    outfit or leg shape) and the hips lifted just clear where it would sink, the
    legs re-solving so the planted foot stays put."""
    new_action(name, frames)
    L = THIGH_LEN + SHIN_LEN
    R = reach * L
    low_phase = duty / 2 if low_at is None else low_at
    wave = lambda p: (1 - math.cos(math.tau * 2 * (p - low_phase))) / 2  # 0 mid-step, 1 between
    # Lowest pelvis height that lets a planted leg still reach its foot.
    low = min(math.sqrt((0.99 * L) ** 2 - lerp(-R, R, q / duty) ** 2) - hop * wave(q)
              for q in (i * duty / 40 for i in range(41)))
    low = min(low, 0.96 * L)
    swing_tangent = catch * 2 * R * (1 - duty) / duty

    def frame_at(p):
        """The gait's pose at phase p: (rots, ankles, pelvis, shift, stretch)."""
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
        return rots, ankles, pelvis, shift, stretch

    def place(f, up):
        rots, ankles, pelvis, shift, stretch = frame_at((f % frames) / frames)
        shift = shift + Vector((0, 0, up))
        legs(rots, pelvis, shift, ankles)
        pose(f, rots, {"hips": (shift.x, 0, shift.z)}, stretch)

    GAIT_POSES[name] = frame_at
    need = [0.0] * frames  # how far each frame's hips must rise to clear the floor
    for f in range(frames + 1):
        place(f, 0.0)
        if ground and f < frames:
            for _ in range(3):
                under = lowest_point(f)
                if under >= -0.001:
                    break
                need[f] += -under
                place(f, need[f])
    if ground and max(need) > 0.0:
        # A lift frame by frame would put bumps in the hips (jitter): spread it
        # into a smooth curve round the cycle that never drops below the need
        # (the widest need nearby, then softened over a narrower span).
        # Both steps alike (the right leg is the left half a cycle on), so it
        # never reads as a limp.
        need = [max(need[f], need[(f + frames // 2) % frames]) for f in range(frames)]
        wide = [max(need[(f + k) % frames] for k in range(-4, 5)) for f in range(frames)]
        weights = [4 - abs(k) for k in range(-3, 4)]
        smooth = [sum(wide[(f + k) % frames] * w for k, w in zip(range(-3, 4), weights)) / sum(weights)
                  for f in range(frames)]
        for f in range(frames + 1):
            place(f, smooth[f % frames])
        print("%s: grounded, hips lifted %.3f..%.3f m" % (name, min(smooth), max(smooth)))
    GAIT_FRAME[name] = frame_at
    print("%s: pelvis %.3f..%.3f m below rest" % (name, L - low - hop, L - low))

GAIT_FRAME = {}  # gait name -> its pose at a phase (for clips that start mid-stride)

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

# Stomp walk: for a while after a tantrum he stomps about in a grump like a
# little kid, each step the tantrum's stomp (owner's brief): hefty and slow,
# the knee hauled up late and slammed down, his weight dropping onto it (the
# pelvis lowest just after each landing, a squash, his head nodding down) but
# never bouncing: the body stays low, rocking side to side (a grump, not a
# skip), and nothing of him dips through the floor;
# chin up glaring; arms held stiff, pointing down and a little behind, fists
# clenched, trembling with it and jolted back on every slam; a big waddle at
# under 2 steps a second (proposal).
def stomp_upper(p, w):
    s = math.sin(p * math.tau)
    x = (p % 0.5) * 2  # through each step, 0 = that foot slamming down
    hit = math.exp(-x / 0.16)  # the jolt, easing off over a few frames
    rots = {
        "chest": [(X, 4 + 8 * hit), (Y, 4 * s), (Z, 5 * cyc(p))],
        "head": [(X, -8 + 9 * hit), (Y, 3 * s), (Z, -5 * cyc(p))],
    }
    for side, sx, ph in (("L", 1, 0.0), ("R", -1, 0.5)):
        a = cyc(p - ph)
        tremble = math.sin(math.tau * (6 * p + ph * 1.5))  # six shakes a cycle (it loops)
        tremble2 = math.sin(math.tau * (6 * p + ph * 1.5 + 0.25))
        rots[f"upper_arm.{side}"] = [(X, 34 + 6 * a + 10 * hit + 5 * tremble), (Y, -sx * (9 + 6 * hit + 3 * tremble2))]
        rots[f"forearm.{side}"] = [(X, -12 - 8 * hit)]
        rots[f"hand.{side}"] = [(X, -18)]
    # A firm, small squash: much more and the spine pumps like a pogo (bouncy).
    return rots, {"chest": 1 - 0.025 * hit, "belly": 1 - 0.08 * hit, "bum": 1 - 0.06 * hit}

gait("stomp_walk", 32, duty=0.36, reach=0.7, hop=0.012, lift=0.18, kick=2.2, upper_fn=stomp_upper,
     twist=5, hike=7, sway=0.03, tilt=4, toe=24, catch=0.0, low_at=0.03, ground=True)

# Subjugated walk (owner's brief, revised): sagging a little (the game's goo
# springs make the spine floppy), the head tipped up a touch, arms dangling straight down from the
# shoulders and swinging loosely a beat behind, and labored steps: like the
# grumpy stomp's heavy, slow tread but without its slam. Each foot drags low
# and lifts late, the body sinks onto it after it lands and the back slumps a
# a little further with each step before hauling back up. The motor and pathing
# are unchanged; only the look is (the game plays it at the walking speed).
# (Owner: a floppy spine rather than a slump. The clips only sag a little;
# the game's goo springs (FollowThrough.goo) make the spine loose.)
SUB_BOW = 12    # how far the back sags over (degrees from upright)
SUB_TILT = 4    # of that, how far the pelvis tips forward
SUB_CRANE = 10  # the head tipped back to look ahead
def sub_upper(p, w, breath=0.0, chest_extra=0.0):
    """`chest_extra`: any pelvis tip the spine doesn't cancel (the walk's gait
    cancels it; standing, it adds), so the sag comes out the same either way."""
    s = math.sin(p * math.tau)
    x = (p % 0.5) * 2              # through each step, 0 = that foot landing
    slump = math.exp(-x / 0.25)    # sagging onto it, then hauling back up
    bow = SUB_BOW + 4 * slump + 2 * breath
    chest = [(X, bow - chest_extra), (Y, 3 * s), (Z, 3 * cyc(p))]
    rots = {
        "chest": chest,
        "head": [(X, -SUB_CRANE + 5 * slump - 2 * breath), (Y, 2 * s), (Z, -3 * cyc(p))],
    }
    for side, sx in (("L", 1), ("R", -1)):
        # Totally loose (owner): a slack hang from the shoulder, elbows soft;
        # the game's loose arm springs do all the swinging and flopping.
        rots[f"upper_arm.{side}"] = [(Y, sx * 22)]  # sagged in from the rest pose's A
        rots[f"forearm.{side}"] = [(X, -9)]
        rots[f"hand.{side}"] = [(X, -6)]
    return rots, {"chest": 1 - 0.02 * slump + 0.015 * breath, "belly": 1 - 0.04 * slump}

gait("subjugated_walk", 36, duty=0.4, reach=0.45, hop=0.01, lift=0.06, kick=1.6, upper_fn=sub_upper,
     twist=4, hike=6, sway=0.025, tilt=SUB_TILT, toe=10, catch=0.1, low_at=0.06, ground=True)

# Subjugated idle (proposal): the same sag standing still, so a subjugated
# villager (villagers only: the Imp is never subjugated) doesn't straighten up whenever it stops: slow, heavy breaths
# heaving the back, the head bobbing with them, arms hanging and barely swaying.
def sub_idle_pose(p):
    """The subjugated idle at `p` (0..1 through its loop), as a key_pose pose."""
    breath = math.sin(p * math.tau * 2)  # two breaths a loop
    rots, stretch = sub_upper(0.25, 0.5, breath, chest_extra=SUB_TILT)
    rots["chest"] = [(X, SUB_BOW - SUB_TILT + 2 * breath)]
    pelvis = Quaternion(X, math.radians(SUB_TILT))
    return (rots, pelvis, Vector((0.0, 0.0, -0.025 - 0.004 * breath)),
            {"L": (0.0, 0.0, 0.0), "R": (0.0, 0.0, 0.0)}, stretch)

new_action("subjugated_idle", 90)
for f in range(0, 91, 3):
    key_pose(f, sub_idle_pose(f / 90))

# Being subjugated (proposal; the villager only, the game plays it): a plain
# villager locks up as if bound, limbs clamped in, and rises into the air;
# arms and pegs snap out, crucified, and the head snaps back, twitching, then
# ever harder, the whole body shaking, until the head spins round and round on
# its ball joint (the skull: the one clip that turns it). Then it slumps over
# in the air and sinks to the ground in the subjugated idle's own first pose,
# so it hands straight on to it. Timings in frames (30 a second). The game's
# shove is over within "lock"; it then hangs there, held, for a set while
# before the rise (the Imp holds it with one arm out, then lifts).
BS = {"lock": 3, "rise": 24, "risen": 85, "snap": 91, "snapped": 94, "head": 99, "head_done": 102,
      "shake": 107, "spin": 210, "spun": 246, "slumped": 260, "landed": 306, "end": 312}
BS_LIFT = 0.75     # metres up at the top
BS_TURNS = 9       # full turns of the head
def bs_pose(kind, lift):
    rots = {}
    feet = {"L": (0.0, lift, 0.0, 0.0), "R": (0.0, lift, 0.0, 0.0)}
    for side, sx in (("L", 1), ("R", -1)):
        if kind == "rest":
            continue
        if kind == "lock":  # clamped to the sides, fists balled, pegs pressed together, toes pointing down once up
            rots[f"upper_arm.{side}"] = [(Y, sx * 20), (X, -4)]
            rots[f"forearm.{side}"] = [(X, -6)]
            rots[f"hand.{side}"] = [(X, -25)]
            feet[side] = (0.0, lift, -35 * min(1.0, lift / 0.2), -sx * 0.045)
        else:  # crucified: arms straight out level, hands splayed back, pegs spread
            rots[f"upper_arm.{side}"] = [(Y, -sx * 64)]
            rots[f"forearm.{side}"] = [(X, 2)]
            rots[f"hand.{side}"] = [(X, 15)]
            feet[side] = (0.0, lift, -35, sx * 0.07)
    if kind == "lock":
        rots["chest"] = [(X, 6)]
        rots["head"] = [(X, 9)]
    elif kind == "cross":
        rots["chest"] = [(X, -10)]
        rots["head"] = [(X, -50)]  # snapped back, staring up
    stretch = {"chest": 0.97} if kind == "lock" else {}
    return (rots, Quaternion(), Vector((0.0, 0.0, lift)), feet, stretch)
def bs_air(pose_, lift):
    """`pose_` lifted `lift` metres, its feet dangling (toes down) under it."""
    rots, pelvis, shift, feet, stretch = pose_
    feet = {k: (v[0], v[1] + lift, -35 * min(1.0, lift / 0.2) + v[2] * (1 - min(1.0, lift / 0.2)), (v[3] if len(v) > 3 else 0.0)) for k, v in feet.items()}
    return (rots, pelvis, shift + Vector((0.0, 0.0, lift)), feet, stretch)
def qmix(a, b, t):
    """Turn from `a` toward `b` by `t`, past it when t > 1 (an overshoot)."""
    if 0.0 <= t <= 1.0:
        return a.slerp(b, t)
    d = a.inverted() @ b
    if d.w < 0:
        d.negate()
    return a @ Quaternion(d.axis, d.angle * t) if d.angle > 1e-6 else a
def mix_over(a, b, t):
    """mix_poses that may overshoot (t a little past 1)."""
    if t <= 1.0:
        return mix_poses(a, b, max(0.0, t))
    rots = {k: qmix(as_quat(a[0].get(k, [])), as_quat(b[0].get(k, [])), t) for k in (set(a[0]) | set(b[0])) - {"hips"}}
    pad = lambda v: tuple(v) + (0.0,) * (4 - len(v))
    ankles = {side: tuple(lerp(x, y, t) for x, y in zip(pad(a[3][side]), pad(b[3][side]))) for side in a[3]}
    stretch = {k: lerp(a[4].get(k, 1.0), b[4].get(k, 1.0), t) for k in set(a[4]) | set(b[4])}
    return rots, qmix(a[1], b[1], t), a[2].lerp(b[2], t), ankles, stretch
def snap_ease(t):  # quick, overshooting a little and settling
    t = max(0.0, min(1.0, t))
    return 1 + 2.2 * (t - 1) ** 3 + 1.2 * (t - 1) ** 2
def span(f, a, b):
    return max(0.0, min(1.0, (f - a) / (b - a)))
# Long crooked holds punctuated by two-frame yanks. The head trails the
# initial shove, hits the restraint, then hangs sideways during the lift.
TWITCHES = [
    (1, (18, -14, 10)), (4, (-30, 30, -24)), (8, (22, 44, -14)),
    (35, (14, 58, 12)), (38, (21, 43, -11)), (68, (30, -36, 24)),
    (92, (19, -52, 12)), (99, (-16, 8, -10)),
    (111, (20, 54, -35)), (126, (-14, -46, 44)), (130, (4, -32, 27)),
    (145, (24, 60, 18)), (157, (-8, -57, -32)), (166, (28, 46, -46)),
    (173, (3, -61, 26)), (178, (-12, 49, 36)), (183, (19, -38, -24)),
    (187, (-9, 38, -42)), (191, (11, -54, 34)), (194, (6, 39, -26)),
    (197, (-16, -48, 25)), (200, (15, 52, -44)), (203, (-10, -59, 26)),
    (206, (9, 38, -40)),
]

def bs_pull(f, start, release):
    """A string goes taut in two frames, holds, then goes slack."""
    return span(f, start, start + 2) * (1 - smooth01(span(f, release, release + 5)))

def bs_strings(f, rots, feet):
    # Break the silhouette one joint at a time. Lift the ankle to fold
    # the knee through IK, keeping the short leg at its actual length.
    suspended = smooth01(span(f, 30, 55)) * (1 - smooth01(span(f, 246, 256)))
    for side, sign, pulls in (("L", 1, [(35, 40), (68, 76), (111, 121), (145, 155), (173, 177), (187, 189), (219, 230)]),
                              ("R", -1, [(50, 59), (84, 87), (126, 137), (157, 165), (181, 184), (194, 199), (233, 243)])):
        yank = max(bs_pull(f, a, b) for a, b in pulls)
        loose = suspended * (1 - smooth01(span(f, 87, 93)))
        arm = f"upper_arm.{side}"
        elbow = f"forearm.{side}"
        hand = f"hand.{side}"
        rots[arm] = as_quat(rots.get(arm, [])) @ Quaternion(Y, -sign * math.radians(20 * loose + 24 * yank))
        rots[elbow] = as_quat(rots.get(elbow, [])) @ Quaternion(X, math.radians(sign * (30 * loose + 68 * yank)))
        rots[hand] = as_quat(rots.get(hand, [])) @ Quaternion(Y, math.radians(sign * (42 * suspended - 86 * yank)))
        z, h, toe, lateral = feet[side]
        fold = (0.42 if sign > 0 else 0.12) * suspended + 0.64 * yank
        feet[side] = (z + sign * 0.055 * fold, h + 0.076 * fold, toe - 38 * fold,
                      lateral + sign * (0.045 * loose + 0.036 * yank))

def bs_skull(f):
    """The skull's turn at frame f (nod, cock, twist degrees): snapping
    between twitches (two frames each), the spin, then back upright."""
    at = (0.0, 0.0, 0.0)
    prev = at
    for when, aim in TWITCHES:
        if f < when:
            break
        prev, at = at, aim
        t = span(f, when, when + 2)
        at = tuple(lerp(a, b, t) for a, b in zip(prev, aim))
    if f >= BS["spin"]:
        last = TWITCHES[-1][1] if TWITCHES else (0.0, 0.0, 0.0)
        t = span(f, BS["spin"], BS["spun"])
        # Four-frame acceleration and brake. Constant speed in between
        # keeps consecutive samples distinct even at 30 fps.
        ramp = 4 / (BS["spun"] - BS["spin"])
        edge = min(t, 1 - t)
        distance = edge ** 2 / (2 * ramp) if edge < ramp else edge - ramp / 2
        progress = distance / (1 - ramp)
        spin = 360 * BS_TURNS * (progress if t <= 0.5 else 1 - progress)
        settle = 1 - smooth01(t * 5)  # the last twitch unwinds into the spin
        wob = 10 * math.sin(math.pi * t) * math.sin(f * 0.9)
        at = (last[0] * settle + wob, last[1] * settle, last[2] * settle + spin)
    return at
new_action("be_subjugated", BS["end"])
for f in range(0, BS["end"] + 1):
    lift = BS_LIFT * smooth01(span(f, BS["rise"], BS["risen"])) * (1 - smooth01(span(f, BS["slumped"], BS["landed"])))
    if f < BS["snap"]:
        p_ = mix_over(bs_pose("rest", 0.0), bs_pose("lock", 0.0), snap_ease(span(f, 0, BS["lock"])))
        p_ = bs_air(p_, lift)
    elif f < BS["spun"]:
        p_ = bs_air(mix_over(bs_pose("lock", 0.0), bs_pose("cross", 0.0), snap_ease(span(f, BS["snap"], BS["snapped"]))), lift)
        rots = dict(p_[0])
        head_t = snap_ease(span(f, BS["head"], BS["head_done"]))
        rots["head"] = qmix(Quaternion(X, math.radians(9)), Quaternion(X, math.radians(-50)), head_t)
        p_ = (rots,) + p_[1:]
    else:  # slumping over (in the air), then sinking down into the idle's first pose
        slump = smooth01(span(f, BS["spun"], BS["slumped"]))
        p_ = mix_poses(bs_pose("cross", 0.0), sub_idle_pose(0.0), slump)
        p_ = bs_air(p_, lift)
    rots, pelvis, shift, feet, stretch = p_
    rots = dict(rots)
    bs_strings(f, rots, feet)
    # The sternum takes the hit first. Catch hard, rebound, leave it hanging.
    whip = bs_pull(f, 0, 2) - 0.77 * bs_pull(f, 4, 7)
    wrench = bs_pull(f, 91, 94) - bs_pull(f, 99, 103)
    drop = bs_pull(f, 246, 249)
    rots["chest"] = as_quat(rots["chest"]) @ Quaternion(X, math.radians(-23 * whip - 13 * wrench + 25 * drop))
    rots["head"] = as_quat(rots["head"]) @ Quaternion(X, math.radians(38 * whip + 21 * drop))
    # Straighten the spin axis with a jerk so the eyes flash past the
    # camera. Flatten the ball across that axis without losing volume.
    spin = span(f, BS["spin"], BS["spun"])
    speed = min(1.0, min(spin, 1 - spin) * (BS["spun"] - BS["spin"]) / 4)
    upright = span(f, BS["spin"] - 3, BS["spin"]) * (1 - span(f, BS["spun"], BS["spun"] + 3))
    rots["head"] = rots["head"].slerp(Quaternion(X, math.radians(5)), upright)
    stretch["skull"] = 1 - 0.22 * speed
    # Trembling while bound, then shaking harder and harder (to the spin's end).
    tremble = 1.0 if f < BS["snap"] else 0.6
    shake = tremble + 14 * span(f, BS["shake"], BS["shake"] + 12) * (1 - 0.72 * speed)
    shake *= 1 - smooth01(span(f, BS["spun"] - 4, BS["spun"]))
    if f < BS["lock"] or f >= BS["spun"]:
        shake = 0.0
    n1, n2, n3 = math.sin(f * 2.1), math.sin(f * 2.9 + 1.3), math.sin(f * 1.7 + 2.6)
    if shake:
        rots["chest"] = as_quat(rots.get("chest", [])) @ Quaternion(Vector((n1, n2 * 0.6, n3)).normalized(), math.radians(shake))
        shift = shift + Vector((n2, n3, n1 * 0.5)) * 0.003 * shake
        for side in ("L", "R"):
            key = f"upper_arm.{side}"
            rots[key] = as_quat(rots.get(key, [])) @ Quaternion(Vector((n3, n1, n2)).normalized(), math.radians(1.45 * shake))
    nod, cock, twist = bs_skull(f)
    rots["skull"] = [(Z, twist), (Y, cock), (X, nod)]
    key_pose(f, (rots, pelvis, shift, feet, stretch))

# Creep: the gentlest stick tilt. Short, careful little steps, arms tucked up
# in front and hardly swinging, leaning in and peering ahead (proposal).
def creep_upper(p, w):
    s = math.sin(p * math.tau)
    rots = {
        "chest": [(X, 7), (Z, 2 * cyc(p))],
        "head": [(X, 6 + 2 * (1 - w)), (Y, 3 * s), (Z, -2 * cyc(p))],
    }
    for side, sx, ph in (("L", 1, 0.0), ("R", -1, 0.5)):
        a = cyc(p - ph)
        rots[f"upper_arm.{side}"] = [(X, -28 + 8 * a), (Y, sx * 8)]
        rots[f"forearm.{side}"] = [(X, -(48 + 6 * max(0.0, math.sin((p - ph - 0.1) * math.tau))))]
        rots[f"hand.{side}"] = [(X, -20)]
    return rots, {"chest": 1 + 0.02 * (w - 0.5)}

gait("creep", 18, duty=0.34, reach=0.34, hop=0.012, lift=0.035, kick=0.9, upper_fn=creep_upper,
     twist=4, hike=5, sway=0.008, tilt=4, toe=12, catch=0.4)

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
def brake_parts(brace, wob, shake=0.0):
    """The braking pose as (rots, pelvis, shift, ankles, stretch)."""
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
    return rots, pelvis, shift, {"L": (-0.05, 0.0, -18 * brace), "R": (0.01, 0.0, 0.0)}, {"chest": 1 - 0.06 * brace + 0.035 * wob}

def brake_pose(f, brace, wob, shake=0.0):
    key_pose(f, brake_parts(brace, wob, shake))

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
# It starts on the skid's pose and steps onto the peg over the first four frames (no
# cut from the skid; the foot lifts, not slides), and ends on the run's pose with the free foot touching
# down ahead (pivot_l: run phase 0.5, pivot_r: 0.0; the game picks the run up
# there), the peg lifting off behind: the first scramble step.
# pivot_l turns left (planted on the left peg); pivot_r mirrors it.
PIVOT_FRAMES = 16  # four frames onto the peg, eight planted, four pushing off
PIVOT_IN = 0.25   # of the clip spent stepping from the skid onto the peg
PIVOT_OUT = 0.75  # where handing into the run starts
def pivot_parts(t, s):
    plant, free = ("L", "R") if s > 0 else ("R", "L")
    e = smooth01(t)
    crouch = math.sin(math.pi * min(1.0, t * 1.4))
    kick = math.sin(math.pi * min(1.0, t * 1.25))
    roll = -s * 20 * kick  # tipped away from the planted peg
    pelvis = Quaternion(Z, math.radians(s * 14 * (1 - e))) @ Quaternion(Y, math.radians(roll)) @ Quaternion(X, math.radians(8 * crouch))
    shift = Vector((-s * (0.5 + 0.8 * kick) * HIP.x, 0.0, -0.035 * crouch - 0.01))
    rots = {
        "chest": [(X, 4 * crouch), (Y, -0.6 * roll), (Z, s * 16 * (1 - e))],
        "head": [(X, -4 * crouch), (Z, s * 32 * (1 - e) + s * 6 * math.sin(math.pi * t))],
    }
    for side, sx in (("L", 1), ("R", -1)):
        fling = math.sin(math.pi * min(1.0, t * 1.3))
        rots[f"upper_arm.{side}"] = [(X, -8 * fling - 6), (Y, -sx * (4 + 60 * fling))]
        rots[f"forearm.{side}"] = [(X, -(15 + 20 * fling))]
        rots[f"hand.{side}"] = [(X, -8 * fling)]
    ankles = {
        plant: (-HIP.y, 0.0, 0.0, -s * HIP.x),
        free: (lerp(0.04, -0.03, e), 0.12 * kick + 0.01, 30 * kick, -s * 0.19 * kick),
    }
    return rots, pelvis, shift, ankles, {"chest": 1 - 0.05 * crouch}

for clip, s in (("pivot_l", 1), ("pivot_r", -1)):
    new_action(clip, PIVOT_FRAMES)
    run_rots, run_ankles, run_pelvis, run_shift, run_stretch = GAIT_POSES["run"](0.5 if s > 0 else 0.0)
    run = (run_rots, run_pelvis, Vector((run_shift.x, 0.0, run_shift.z)), run_ankles, run_stretch)
    skid = brake_parts(1.0, 0.0)
    for f in range(PIVOT_FRAMES + 1):
        t = f / PIVOT_FRAMES
        p = mix_poses(skid, pivot_parts(t, s), smooth01(t / PIVOT_IN))
        p = mix_poses(p, run, smooth01((t - PIVOT_OUT) / (1 - PIVOT_OUT)))
        # Onto the peg with a little step (lifted, not slid along the ground).
        plant = "L" if s > 0 else "R"
        z, height, toes, x = p[3][plant]
        p[3][plant] = (z, height + 0.035 * math.sin(math.pi * min(1.0, t / PIVOT_IN)), toes, x)
        key_pose(f, p)

# Hairpin: a tight turn at speed, sharper than a bank can take but short of a
# full reversal. He loads onto the inside peg (under his middle, so it stays
# put while the game spins him), leaning into the turn with his head whipping
# round first; then an awkward little hop as he spins, the peg leaving the
# ground toes-down, the free leg tucked out to the side and his arms flailing
# (the outside one flung high); then he lands in a squash with a wobble
# outward and the free leg reaching ahead to run on.
# hairpin_l turns left (on the left peg); hairpin_r mirrors it.
HAIRPIN_FRAMES = 10  # 0.33 s, matching the motor's hairpin_time
HAIRPIN_HOP = 0.05    # how high the pelvis pops (m)
for clip, s in (("hairpin_l", 1), ("hairpin_r", -1)):
    new_action(clip, HAIRPIN_FRAMES)
    plant, free = ("L", "R") if s > 0 else ("R", "L")
    for f in range(HAIRPIN_FRAMES + 1):
        t = f / HAIRPIN_FRAMES
        e = smooth01(t)
        load = math.sin(math.pi * min(1.0, t / 0.35))          # crouch onto the peg
        hop = math.sin(math.pi * max(0.0, min(1.0, (t - 0.25) / 0.45)))  # up and down
        land = math.sin(math.pi * max(0.0, min(1.0, (t - 0.65) / 0.35)))  # squash on landing
        crouch = 0.9 * load * (1 - hop) + 0.7 * land
        tuck = math.sin(math.pi * min(1.0, t * 1.2))
        # Into the turn while loaded, flung a little outward by the landing.
        roll = s * (30 * load * (1 - 0.35 * hop) - 13 * land)
        pelvis = Quaternion(Z, math.radians(s * 16 * (1 - e))) @ Quaternion(Y, math.radians(roll)) @ Quaternion(X, math.radians(10 * crouch + 4 * hop))
        shift = Vector((-s * (0.5 + 0.9 * tuck) * HIP.x, 0.0, HAIRPIN_HOP * hop - 0.04 * crouch - 0.005))
        rots = {
            "hips": pelvis,
            "chest": [(X, 6 * crouch - 3 * hop), (Y, -0.2 * roll), (Z, s * 16 * (1 - e))],
            "head": [(X, -6 * crouch + 5 * hop), (Z, s * 32 * (1 - e) + s * 6 * math.sin(math.pi * t)), (Y, s * 8 * hop)],
        }
        for side, sx in (("L", 1), ("R", -1)):
            outside = (sx > 0) != (s > 0)  # the arm on the far side of the turn
            fling = math.sin(math.pi * min(1.0, t * 1.15))
            flap = math.sin(t * math.tau * 2.0) * hop
            raise_ = (100 if outside else 45) * fling + (16 if outside else -10) * flap
            rots[f"upper_arm.{side}"] = [(X, -10 * fling - (18 if outside else 0) * hop), (Y, -sx * (6 + raise_))]
            rots[f"forearm.{side}"] = [(X, -(18 + 22 * fling))]
            rots[f"hand.{side}"] = [(X, -10 * fling)]
        legs(rots, pelvis, shift, {
            # The peg: under his middle, leaving the ground toes-down at the top of the hop.
            plant: (0.0, 0.028 * hop, 25 * hop, -s * HIP.x),
            # The free leg: tucked up and out, then reaching ahead to land and run on.
            free: (lerp(0.05, -0.07, e), 0.16 * tuck * (1 - 0.6 * land) + 0.01, 45 * tuck, -s * 0.28 * tuck),
        })
        pose(f, rots, {"hips": tuple(shift)}, {"chest": 1 - 0.06 * crouch + 0.04 * hop})

# Butt slide: he's tripped going downhill too fast. Sat on the ground, legs
# stuck out in front, leaning back, arms up and waggling, head wobbling.
L_SIT = THIGH_LEN + SHIN_LEN
# Sitting on the ground: his soft bum down on the floor, squashed flat and
# spread; his body upright, hunched a touch forward so his belly folds over the
# tops of his thighs; his little legs straight out in front, flat, toes up.
SIT_TILT = -12.0   # hips lean back (degrees)
SIT_HUNCH = 16.0   # chest leans forward over the belly (degrees)
SIT_DROP = HIP.z - 0.045
SIT_SPLAY = 0.085  # how far each foot goes out sideways (m)
def sit_pose(f, sit, wag, flail=True, breathe=0.0):
    """`flail`: arms flung out waggling (the trip slide); otherwise hands
    resting on his thighs. `breathe` (-1..1) heaves his chest and belly."""
    pelvis = Quaternion(X, math.radians(SIT_TILT * sit + 2 * wag))
    shift = Vector((0, 0.025 * sit, -SIT_DROP * sit))
    rots = {
        "hips": pelvis,
        "chest": [(X, SIT_HUNCH * sit + 2 * wag - 1.5 * breathe)],
        "head": [(X, -12 * sit - 4 * wag + 1.5 * breathe), (Y, 4 * wag)],
    }
    for side, sx in (("L", 1), ("R", -1)):
        if flail:
            # Flung out to the sides and waggling (kept within what the skinning
            # takes cleanly: swinging them overhead tears the shoulders).
            rots[f"upper_arm.{side}"] = [(X, -25 * sit + sx * 12 * wag), (Y, -sx * (4 + 52 * sit + 6 * sx * wag))]
            rots[f"forearm.{side}"] = [(X, -(10 + 30 * sit + 10 * sx * wag))]
            rots[f"hand.{side}"] = [(X, -10 * sit)]
        else:
            # Hands resting on his thighs, either side of his tummy.
            rots[f"upper_arm.{side}"] = [(X, -24 * sit), (Y, sx * 22 * sit)]
            rots[f"forearm.{side}"] = [(X, -8 * sit), (Z, -sx * 8 * sit)]
            rots[f"hand.{side}"] = [(X, 25 * sit)]
    # A toddler's sit: legs in a V so his feet poke out either side of his tummy.
    feet = lambda sx: (-L_SIT * 0.9 * sit, 0.012 * sit + 0.012 * max(0.0, sx * wag), -65 * sit, sx * SIT_SPLAY * sit)
    legs(rots, pelvis, shift, {"L": feet(1), "R": feet(-1)})
    # The bum squashes on the floor; the belly sags forward and down onto his
    # thighs and squishes wider.
    pose(f, rots, {"hips": tuple(shift), "belly": (0, -0.018 * sit, -0.022 * sit), "bum": (0, 0.008 * sit, 0.006 * sit)},
         {"chest": 1 - 0.04 * sit + 0.012 * breathe, "bum": 1 - 0.4 * sit, "belly": 1 - 0.2 * sit + 0.03 * breathe})

# Sliding down a slope on his bottom after tripping: not a sit, but pressed
# back against the slope, lying along it (the game tilts him to the slope's
# grade, so this pose's ground is the slope). Reclined as far as his big head
# allows (much further and it hits the slope), bum squashed, legs together out
# in front with toes up, chin tucked to see where he's going, arms flailing.
SLIDE_TILT = -66.0
SLIDE_CHEST = -4.0
SLIDE_HEAD = 6.0
def slide_pose(f, wag):
    pelvis = Quaternion(X, math.radians(SLIDE_TILT + 3 * wag))
    shift = Vector((0, 0.03, -SIT_DROP))
    rots = {
        "hips": pelvis,
        "chest": [(X, SLIDE_CHEST + 2 * wag)],
        "head": [(X, SLIDE_HEAD - 5 * wag), (Y, 5 * wag)],
    }
    for side, sx in (("L", 1), ("R", -1)):
        rots[f"upper_arm.{side}"] = [(X, -25 + sx * 12 * wag), (Y, -sx * (56 + 6 * sx * wag))]
        rots[f"forearm.{side}"] = [(X, -(40 + 10 * sx * wag))]
        rots[f"hand.{side}"] = [(X, -10)]
    legs(rots, pelvis, shift, {
        "L": (-L_SIT * 0.95, 0.012 + 0.01 * max(0.0, wag), -40, 0.025),
        "R": (-L_SIT * 0.95, 0.012 + 0.01 * max(0.0, -wag), -40, -0.025),
    })
    pose(f, rots, {"hips": tuple(shift), "bum": (0, 0.01, 0.008)}, {"chest": 0.96, "bum": 0.58, "belly": 0.92})

new_action("sit_slide", 12)
for f in range(13):
    slide_pose(f, math.sin(f / 12 * math.tau))

# Sat calmly on the ground (looped): hands on his thighs, breathing, feet
# waggling now and then.
new_action("sit", 90)
for f in range(0, 91, 3):
    p = f / 90
    sit_pose(f, 1.0, 0.25 * math.sin(p * math.tau * 2) * max(0.0, math.sin(p * math.tau)), flail=False,
             breathe=math.sin(p * math.tau))

# Get up: popping up out of the slide while still moving fast. He folds up out
# of it, swinging his legs in from in front, then scurries a few quick little
# gather steps (shorter and quicker than his run) as he rises and leans into
# his stride; the last frame is the run's first, so it hands straight over.
# The planted feet move back at the run's own ground speed (the game plays the
# clip at his speed), so they don't skate. The body leads; his heavy head and
# noodle arms follow on springs, and he squashes tucking in, stretches pushing
# up and squashes again landing into the stride.
GATHER_START, GATHER_CYCLE = 4, 8      # frames: first gather step; two steps
GATHER_DUTY, GATHER_REACH = 0.14, 0.5  # foot planted for this much; reach x leg
GATHER_HOP, GATHER_LIFT = 0.025, 0.045
_GL = THIGH_LEN + SHIN_LEN
_GR = GATHER_REACH * _GL
_gwave = lambda q: (1 - math.cos(math.tau * 2 * (q - GATHER_DUTY / 2))) / 2
_GLOW = min(min(math.sqrt((0.99 * _GL) ** 2 - lerp(-_GR, _GR, q / GATHER_DUTY) ** 2) - GATHER_HOP * _gwave(q)
                for q in (i * GATHER_DUTY / 40 for i in range(41))), 0.96 * _GL)

def gather_ankle(q):
    """A run-style peg step, quicker and shorter: (behind, height, toes)."""
    q %= 1.0
    if q < GATHER_DUTY:
        return lerp(-_GR, _GR, q / GATHER_DUTY), 0.0, 0.0
    t = (q - GATHER_DUTY) / (1 - GATHER_DUTY)
    tangent = 0.7 * 2 * _GR * (1 - GATHER_DUTY) / GATHER_DUTY
    return hermite(_GR, -_GR, tangent, tangent, t), GATHER_LIFT * math.sin(math.pi * t ** 0.6), 20 * math.sin(math.pi * t)

def getup_pose(f, low, lean, feet_in, spine, arm_lag, stretch):
    p = (f - GATHER_START) / GATHER_CYCLE
    g_in = smooth01(f / (GATHER_START + 1))   # legs: slide pose -> gather steps
    pelvis = Quaternion(X, math.radians(lean))
    stand = _GLOW + GATHER_HOP * _gwave(p % 1.0) - _GL
    # Frame 0 matches the slide.
    shift = Vector((0, 0.03 * low * (1 - feet_in) + 0.02 * low * feet_in, lerp(stand, -SIT_DROP, low)))
    rots = {
        "hips": pelvis,
        # The back whips up after the hips, a segment at a time (see below).
        "lower_back": [(X, spine[0])],
        "midsection": [(X, spine[1])],
        "chest_only": [(X, spine[2])],
        "head": [(X, spine[3])],
    }
    pump = cyc(p) * g_in
    for side, sx in (("L", 1), ("R", -1)):
        rots[f"upper_arm.{side}"] = [(X, -40 * low * feet_in + sx * 24 * pump + arm_lag), (Y, -sx * (8 + 20 * low))]
        rots[f"forearm.{side}"] = [(X, -(30 + 10 * low) + 0.6 * arm_lag)]
    ankles = {}
    for side, q, sx in (("L", p, 1), ("R", p + 0.5, -1)):
        gz, gh, gt = gather_ankle(q)
        ankles[side] = (lerp(-L_SIT * 0.95, gz, g_in), lerp(0.012, gh, g_in), lerp(-40, gt, g_in), sx * 0.025 * (1 - g_in))
    legs(rots, pelvis, shift, ankles)
    # The squashed bum recovers as he gets up.
    soft = low * (1 - feet_in * 0.7)
    pose(f, rots, {"hips": tuple(shift), "bum": (0, 0.01 * soft, 0.008 * soft)},
         {"chest": stretch, "bum": 1 - 0.42 * soft, "belly": 1 - 0.08 * soft})

def spring(x, v, target, hz, damping, dt):
    w = math.tau * hz
    v += (w * w * (target - x) - 2 * damping * w * v) * dt
    return x + v * dt, v

GETUP_FRAMES = GATHER_START + 5 * GATHER_CYCLE  # ends on the run's first frame
# Body keys: (frame, low, lean, feet_in). Frame 0 matches the slide.
GETUP_KEYS = [(0, 1.0, SLIDE_TILT, 0.0), (6, 0.75, 22, 1.0), (11, 0.3, 14, 1.0),
              (15, 0.0, 9, 1.0), (GETUP_FRAMES, 0.0, 7, 1.0)]
def getup_body(t):
    for (f0, *a), (f1, *b) in zip(GETUP_KEYS, GETUP_KEYS[1:]):
        if t <= f1:
            u = smooth01((t - f0) / (f1 - f0))
            return [lerp(x, y, u) for x, y in zip(a, b)]
    return GETUP_KEYS[-1][1:]

new_action("get_up", GETUP_FRAMES)
# Follow-through: the hips pop up first and the back follows a segment at a
# time, each of lower back, midsection, chest and head a spring chasing the
# one below it (world pitch, degrees), so it unrolls up the spine, whips past
# into a forward nod and settles as he runs on. Slow and well damped, so the
# bend reads: one big whip, no bobbling. Each bend eases into a soft cap
# (tanh) so it stays a curl, never a fold, and never sticks at a limit.
WHIP = ((2.3, 0.45, 36), (2.0, 0.44, 38), (1.7, 0.42, 40), (1.35, 0.42, 52))  # hz, damping, cap
SUB = 8
dt = 1 / 30 / SUB
seg = None
seg_v = [0.0] * 4
arm = None
arm_v = 0.0
squash, squash_v = 1.0, 0.0
prev_z = None
for f in range(GETUP_FRAMES + 1):
    for k in range(SUB if f > 0 else 1):
        t = f - 1 + (k + 1) / SUB if f > 0 else 0.0
        low, lean, feet_in = getup_body(t)
        chest = SLIDE_CHEST * low * (1 - feet_in) + 8 * low * feet_in  # the back's own curl
        want = [chest * SPINE_SPLIT[b] for b in ("lower_back", "midsection", "chest")]
        want.append(SLIDE_HEAD * low * (1 - feet_in) - 10 * low * feet_in)
        z = -SIT_DROP * low                    # hips height
        if seg is None:
            seg = []
            acc = lean
            for d in want:
                acc += d
                seg.append(acc)
            arm, prev_z = seg[2], z
        parent = lean
        for j, (hz, damping, cap) in enumerate(WHIP):
            seg[j], seg_v[j] = spring(seg[j], seg_v[j], parent + want[j], hz, damping, dt)
            seg[j] = parent + cap * math.tanh((seg[j] - parent) / cap)
            parent = seg[j]
        arm, arm_v = spring(arm, arm_v, seg[2], 2.2, 0.25, dt)
        rise = (z - prev_z) / dt               # m/s up
        prev_z = z
        squash, squash_v = spring(squash, squash_v, 1 + 0.26 * rise - 0.07 * low * feet_in, 4.0, 0.35, dt)
    spine = [seg[0] - lean, seg[1] - seg[0], seg[2] - seg[1], seg[3] - seg[2]]
    arm_lag = max(-60.0, min(60.0, arm - seg[2]))
    getup_pose(f, low, lean, feet_in, spine, arm_lag, max(0.8, min(1.2, squash)))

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

# Settle: easing to a stop from a walk (letting go when not sprinting). Starts
# on the walk's stride with one foot just planted ahead (settle_l: the left,
# the walk at phase 0; settle_r: the right, phase 0.5). His weight rides over
# the planted foot as he slows, the back foot swings up and sets down beside
# it, he rocks forward onto his toes and back, and his arms swing forward and
# drop, swaying (the game's noodle springs add the wobble) (proposal).
SETTLE_FRAMES = 22
for clip, phase, s_plant, s_back in (("settle_l", 0.0, "L", "R"), ("settle_r", 0.5, "R", "L")):
    new_action(clip, SETTLE_FRAMES)
    rots0, ankles0, pelvis0, shift0, _ = GAIT_FRAME["walk"](phase)
    for f in range(SETTLE_FRAMES + 1):
        t = f / SETTLE_FRAMES
        e = smooth01(f / 7)                       # the stride closes over ~0.23 s
        land = smooth01((f - 5) / 3)              # back foot sets down
        rock = math.sin(min(1.0, max(0.0, (f - 3) / 16)) * math.tau) * math.exp(-max(0, f - 3) / 9)
        squash = math.sin(math.pi * min(1.0, max(0.0, (f - 5) / 6))) if f >= 5 else 0.0
        tilt = 6 * rock
        pelvis = Quaternion().slerp(pelvis0, 1 - e) @ Quaternion(X, math.radians(tilt))
        shift = shift0.lerp(Vector((0, 0, 0)), e) + Vector((0, 0.012 * rock, -0.012 * squash))
        a0 = ankles0[s_plant]
        b0 = ankles0[s_back]
        plant_z = lerp(a0[0], 0.0, e)             # he rides over it as he slows
        back_z = lerp(b0[0], 0.0, e)
        back_h = (1 - land) * max(b0[1], 0.03 * math.sin(math.pi * min(1.0, f / 6)))
        ankles = {s_plant: (plant_z, 0.0, -8 * max(0.0, rock)), s_back: (back_z, back_h, lerp(b0[2], 0.0, land))}
        swing = math.cos(min(1.0, f / 18) * math.pi * 2.5) * math.exp(-f / 7)
        rots = {
            "hips": pelvis,
            "chest": [(X, -tilt - 3 * rock), (Y, 0.0)],
            "head": [(X, 7 * rock - 3 * squash), (Y, 2 * swing)],
        }
        for side, sx in (("L", 1), ("R", -1)):
            fwd = -22 * swing - 6 * (1 - e)
            rots[f"upper_arm.{side}"] = [(X, fwd), (Y, sx * (3 + 3 * abs(swing)))]
            rots[f"forearm.{side}"] = [(X, -(10 + 12 * max(0.0, swing)))]
            rots[f"hand.{side}"] = [(X, -6 * swing)]
        # Blend the walk's own upper body out over the first frames.
        for name in ("upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "head"):
            if name in rots0 and f < 6:
                rots[name] = rots0[name] if f == 0 else rots[name]
        legs(rots, pelvis, shift, ankles)
        pose(f, rots, {"hips": tuple(shift)}, {"chest": 1 - 0.04 * squash + 0.02 * max(0.0, rock)})

# Turn step: turning round on the spot, the game turning him while his peg
# feet take half-steps round under him, left then right: each foot picks up
# (knee lifting, toe hanging) clear enough to read at the game's resolution,
# swings a touch out and lands back under him as his weight shifts onto the
# other, his body dipping a little as it lands. Arms swing out as he goes
# round (proposal). 0.33 s; the game turns him while a foot is up.
TURN_FRAMES = 10
TURN_LIFT = 0.08  # m each foot picks up
for_land = lambda t, at: math.exp(-((t - at) / 0.07) ** 2)  # landing dip pulse
new_action("turn_step", TURN_FRAMES)
for f in range(TURN_FRAMES + 1):
    t = f / TURN_FRAMES
    stepL = math.sin(math.pi * min(1.0, max(0.0, t / 0.48)))           # left foot up and down
    stepR = math.sin(math.pi * min(1.0, max(0.0, (t - 0.5) / 0.48)))   # then the right
    bob = math.sin(math.pi * t * 2)
    roll = 6 * (stepL - stepR)
    pelvis = Quaternion(Y, math.radians(roll)) @ Quaternion(X, math.radians(3))
    dip = for_land(t, 0.48) + for_land(t, 0.98)
    shift = Vector((0.016 * (stepR - stepL), 0, -0.008 + 0.01 * max(stepL, stepR) - 0.014 * dip))
    rots = {
        "hips": pelvis,
        "chest": [(X, -3), (Y, -0.7 * roll)],
        "head": [(X, -2 * bob), (Y, 0.0)],
    }
    for side, sx in (("L", 1), ("R", -1)):
        rots[f"upper_arm.{side}"] = [(X, -8), (Y, sx * (10 + 8 * math.sin(math.pi * t)))]
        rots[f"forearm.{side}"] = [(X, -14)]
    legs(rots, pelvis, shift, {
        "L": (-0.015 * stepL, TURN_LIFT * stepL, 22 * stepL, 0.022 * stepL),
        "R": (-0.015 * stepR, TURN_LIFT * stepR, 22 * stepR, -0.022 * stepR)})
    pose(f, rots, {"hips": tuple(shift)}, {"chest": 1 + 0.02 * bob})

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
            sit=0.0, feet_in=1.0, hop=0.0, jiggle=0.0)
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
    # jiggle: + squashes his belly and bum down (landing), - lifts them
    pose(f, rots, {"hips": tuple(shift)}, {"chest": p["stretch"], "belly": 1 - p["jiggle"], "bum": 1 - 0.8 * p["jiggle"]})

def fidget(name, frames, body, arms, slow=1.0):
    """`body` and each `arms[side]` map a parameter to a value or to keys
    [(frame, value)]; callables take the frame and return extra offsets.
    `slow` stretches the whole clip (he's in no hurry: he's waiting)."""
    total = round(frames * slow)
    new_action(name, total)
    for f_out in range(total + 1):
        f = f_out / slow
        def sample(spec):
            out = {}
            for k, v in spec.items():
                if k == "extra":
                    continue
                out[k] = track(v, f)
            for k, v in (spec.get("extra", lambda f: {})(f)).items():
                out[k] = out.get(k, (REST | ARM_REST).get(k, 0.0)) + v
            return out
        fidget_pose(f_out, sample(body), {side: sample(spec) for side, spec in arms.items()})

# Scratches his face: right fist up to his cheek, head leaning well into it, a
# good long lazy rub from jaw to cheek and back, then down. The arm is posed so
# that the fist sinks a couple of centimetres into the head ball all along the
# stroke: the game's HeadGuard rests it on the skin, so it never lifts off.
# (The game off-gasses void meanwhile: IdleFidgets' scratch events are frames 15
# and 70, times `slow`.)
scratch = lambda f: math.sin(math.tau * f / 7) * env(f, 12, 16, 66, 70)
hold = lambda v, rest=0.0: [(0, rest), (12, v), (70, v), (82, rest)]
fidget("fidget_scratch", 84,
       {"head_y": hold(-22), "head_x": hold(6), "chest_y": hold(5),
        "extra": lambda f: {"head_y": -3 * scratch(f)}},
       {"R": {"out": hold(70, -2), "swing": hold(63), "fwd": hold(-5), "up": hold(41), "fold": hold(-61),
              "bend": hold(3, 6), "hand": hold(20),
              "extra": lambda f: {k: v * scratch(f) for k, v in dict(
                  out=4.1, swing=-10.8, fwd=1.0, up=-27.8, fold=18.1, bend=6.1, hand=18).items()}}}, slow=1.5)

# Sneezes: a long "ah... ah... aaah..." (head tipping back, chest filling, arms
# lifting a little), a sharp "CHOO!" (snapping forward and down, squashing),
# then a dazed little head shake. The game blasts void out of his face on the
# choo (frame 52: IdleFidgets' sneeze event).
sneeze_shake = lambda f: 8 * math.sin(math.tau * (f - 66) / 10) * env(f, 66, 69, 82, 90)
fidget("fidget_sneeze", 104,
       {"head_x": [(0, 0), (14, -12), (22, -6), (34, -14), (42, -9), (49, -24), (52, 18), (58, 15), (72, 3), (100, 0)],
        "chest_x": [(0, 0), (14, -5), (22, -2), (34, -6), (42, -4), (49, -10), (52, 10), (58, 8), (74, 1), (100, 0)],
        "pelvis_x": [(0, 0), (49, -3), (52, 4), (60, 3), (78, 0)],
        "stretch": [(0, 1.0), (14, 1.03), (22, 1.01), (34, 1.04), (42, 1.02), (49, 1.06), (52, 0.9), (57, 0.94), (72, 1.0)],
        "drop": [(0, 0), (49, 0), (52, 0.02), (60, 0.015), (76, 0)],
        "extra": lambda f: {"head_z": sneeze_shake(f)}},
       {side: {"fwd": [(0, 0), (49, -8), (52, 30), (58, 26), (80, 0)],
               "out": [(0, -2), (49, 12), (52, -8), (64, -2)],
               "bend": [(0, 6), (49, 10), (52, 45), (58, 40), (82, 6)]} for side in ("L", "R")})

# Looks at his hand: brings the left fist up in front of his face and slowly
# turns it this way and that, then holds it out at arm's length, tipped up,
# admiring his nails for a good while, before letting it drop.
turn = lambda f: math.sin(math.tau * (f - 16) / 26) * env(f, 14, 20, 62, 68)
fidget("fidget_hand", 130,
       {"head_x": [(0, 0), (14, 18), (68, 16), (80, 2), (116, 2), (128, 0)],
        "head_z": [(0, 0), (14, 14), (68, 14), (80, 18), (116, 18), (128, 0)],
        "head_y": [(0, 0), (68, 0), (80, 9), (98, 6), (116, 9), (128, 0)],
        "extra": lambda f: {"head_y": 7 * turn(f)}},
       {"L": {"fwd": [(0, 0), (14, 55), (68, 55), (80, 72), (116, 72), (128, 0)],
              "out": [(0, -2), (14, 6), (68, 6), (80, 22), (116, 22), (128, -2)],
              "bend": [(0, 6), (14, 80), (68, 80), (80, 12), (116, 12), (128, 6)],
              "hand": [(0, 0), (14, 0), (68, 0), (80, -35), (96, -28), (116, -35), (128, 0)],
              "extra": lambda f: {"twist": 45 * turn(f)}}}, slow=1.3)

# Dusts himself off: looks down and brushes both hands down his front, chest to
# hips, both together: a firm stroke down, a lazy lift back up. Then a
# little flick of the hands out to the sides.
def brush(f, period, ph):
    u = (f / period + ph) % 1.0
    return 1 - smooth01(u / 0.4) if u < 0.4 else smooth01((u - 0.4) / 0.6)  # 1 high (chest), 0 low (hips)
def dust_arm(ph):
    def extra(f):
        e = env(f, 2, 14, 134, 144)
        v = brush(f - 14, 36, ph)
        target = {"fwd": lerp(6, 34, v), "bend": lerp(18, 84, v), "fold": lerp(12, 38, v), "hand": lerp(-10, 20, v)}
        return {k: e * (t - ARM_REST[k]) for k, t in target.items()}
    return extra
fidget("fidget_dust", 160,
       {"head_x": [(0, 0), (12, 16), (138, 16), (154, 0)], "chest_x": [(0, 0), (12, 7), (138, 7), (154, 0)],
        "extra": lambda f: {"chest_x": 4 * (1 - brush(f - 14, 36, 0.0)) * env(f, 12, 20, 126, 136),
                            "drop": 0.006 * (1 - brush(f - 14, 36, 0.0)) * env(f, 12, 20, 126, 136)}},
       {side: {"out": [(0, -2), (12, -4), (138, -4), (146, 18), (150, 18), (158, -2)],
               "hand": [(0, 0), (140, 0), (146, -25), (150, -25), (158, 0)],
               "extra": dust_arm(0.0)}
        for side in ("L", "R")})

# Picks something up off the ground and stuffs it in the pocket on his right hip:
# folds right down to it, up again, then three good shoves down his side, looking
# at what he's doing, and a pat. The game puts the thing in his fist and his
# pocket: Pocket's times (scripts/items/pocket.gd) are frames of this.
pocket_arm = [(24, 0), (30, 1), (35, 0), (38, 0.8), (43, 0), (46, 0.7), (51, 0), (54, 0.35), (57, 0), (64, 0)]  # fist drawn up his side
fidget("pocket", 66,
       {"pelvis_x": [(0, 0), (11, 48), (16, 46), (26, -3), (32, 0)], "chest_x": [(0, 0), (12, 42), (16, 42), (27, -4), (33, 5), (57, 5), (66, 0)],
        "head_x": [(0, 0), (5, 10), (12, -34), (16, -34), (27, 4), (33, 16), (55, 16), (66, 0)],
        "head_z": [(0, 0), (25, 0), (33, -30), (55, -30), (66, 0)], "head_y": [(0, 0), (25, 0), (33, -8), (55, -8), (66, 0)],
        "drop": [(0, 0), (11, 0.05), (16, 0.05), (25, 0), (32, 0), (35, 0.014), (38, 0), (43, 0.014), (46, 0), (51, 0.018), (56, 0)],
        "shift_y": [(0, 0), (11, 0.05), (16, 0.05), (26, 0)],
        "stretch": [(0, 1.0), (16, 1.0), (24, 1.03), (30, 1.0), (35, 0.97), (38, 1.01), (43, 0.97), (46, 1.01), (51, 0.96), (58, 1.0)],
        "chest_y": [(0, 0), (25, 0), (33, -5), (55, -5), (66, 0)]},
       {"R": {"fwd": [(0, 0), (12, 96), (16, 96), (26, 30), (31, 0)], "bend": [(0, 6), (12, 4), (16, 4), (25, 60), (31, 14), (66, 6)],
              "out": [(0, -2), (12, -6), (25, -6), (31, -14), (57, -14), (66, -2)],
              "extra": lambda f: {"bend": 90 * track(pocket_arm, f), "fwd": -34 * track(pocket_arm, f), "out": 10 * track(pocket_arm, f)}},
        "L": {"fwd": [(0, 0), (12, -10), (16, -10), (27, 6), (36, 0)], "out": [(0, -2), (12, 26), (16, 26), (28, 4), (36, 8), (55, 8), (66, -2)]}})

# Twists about like a little kid waiting: feet planted, his body swivelling
# side to side, his floppy straight arms flung round after it, front and back,
# a beat behind, with a little wobble.
twist = lambda f, lag=0.0: math.sin(math.tau * (f - lag) / 46) * env(f, 0, 16, 166, 184)
fidget("fidget_sway", 184,
       {"extra": lambda f: {"chest_z": 18 * twist(f, 2), "pelvis_z": 9 * twist(f), "shift_x": 0.008 * twist(f, 4),
                            "pelvis_y": 3 * twist(f, 6), "head_z": -8 * twist(f, 9), "head_y": 4 * twist(f, 11),
                            "drop": 0.006 * abs(twist(f, 6))}},
       {side: {"bend": 4.0,
               "extra": (lambda sx: lambda f: {"fwd": -sx * 50 * twist(f, 8),
                                               "out": 1 + 7 * abs(twist(f, 8)),
                                               "bend": 6 * abs(twist(f, 12)),
                                               "hand": -sx * 14 * twist(f, 12)})(1 if side == "L" else -1)}
        for side in ("L", "R")})

# Trying to get the player's attention after a long wait (the game turns him to
# face the camera): five separate idles in this order, a long gap between each
# (owner request), so every one starts and ends standing. A hopeful wave, a
# puzzled "hello?", an insistent wave, a fed-up stare, then both arms, frantic,
# and the letdown. His arms are short (owner: no stretching them), so they swing
# out wide to clear his big head. The game puts a face to each beat (CLIP_FACES
# in GlbCharacterVisual) and droops the Imp's hair in the slump
# (IdleFidgets.EVENTS): keep them in step.
def swaying(f, a, b, periods, lag=0.0):
    """A side-to-side wave between frames a and b whose beat eases from the
    first of `periods` (frames) to the last."""
    f = f - lag
    t = max(0.0, min(1.0, (f - a) / (b - a)))
    p0, p1 = periods
    turns = (b - a) * (t / p0 + (1 / p1 - 1 / p0) * t * t / 2)
    return math.sin(math.tau * turns) * env(f, a, a + 6, b - 8, b)

# Hopeful: a little dip to wind up, then the arm pops up past where it settles
# and he sways along with it, quick and cheerful, slowing as nobody answers.
hopeful = lambda f, lag=0.0: swaying(f, 17, 88, (19, 28), lag)
fidget("wave", 114,
       {"drop": [(0, 0), (8, 0.03), (13, 0), (100, 0)],
        "stretch": [(0, 1), (8, 0.9), (14, 1.07), (20, 1.0)],
        "head_x": [(0, 0), (8, 6), (15, -16), (88, -13), (108, 0)],
        "head_y": [(0, 0), (8, -7), (16, 10), (88, 7), (108, 0)],
        "chest_x": [(0, 0), (8, 5), (15, -3), (92, 0)],
        "chest_y": [(0, 0), (8, -8), (16, 5), (90, 2), (106, 0)],
        "extra": lambda f: {"chest_y": 8 * hopeful(f, -2), "pelvis_y": -3 * hopeful(f, -1), "shift_x": 0.012 * hopeful(f, -1),
                            "head_y": 6 * hopeful(f, 3), "chest_z": 4 * hopeful(f, 1),
                            "hop": 0.02 * env(f, 11, 14, 14, 18)}},
       {"R": {"out": [(0, -2), (8, -10), (15, 108), (19, 96), (88, 96), (97, 40), (106, -2)],
              "swing": [(0, 0), (15, 8), (88, 8), (100, 0)],
              "bend": [(0, 6), (8, 26), (15, 3), (88, 3), (98, 24), (110, 6)],
              "extra": lambda f: {"out": 23 * hopeful(f), "up": 10 * hopeful(f, 2), "hand": 16 * hopeful(f, 4)}},
        "L": {"out": [(0, -2), (8, 6), (16, 10), (90, 6), (104, -2)],
              "extra": lambda f: {"out": 5 * hopeful(f, 3)}}})

# "...hello?": he looks up, cocks his head at you, blinks, then leans in closer
# and cocks it further, and straightens up again.
fidget("wave_hello", 86,
       {"head_x": [(0, 0), (9, -10), (28, -10), (35, -17), (68, -17), (82, 0)],
        "head_y": [(0, 0), (4, -3), (12, 17), (18, 14), (28, 14), (35, 23), (40, 21), (66, 21), (80, 0)],
        "chest_x": [(0, 0), (12, 2), (28, 2), (36, 8), (66, 8), (80, 0)],
        "chest_y": [(0, 0), (12, 5), (66, 5), (80, 0)],
        "shift_x": [(0, 0), (12, 0.006), (66, 0.006), (80, 0)]}, {})

# Insistent: his head snaps up, eyes popping, and he bounces right off his toes
# with every swing, wilder as he goes.
BIG = (17, 92)
insistent = lambda f, lag=0.0: swaying(f, *BIG, (22, 16), lag) * lerp(0.75, 1.0, smooth01((f - BIG[0]) / 50))
def insistent_hop(f, lag=0.0):  # up at each end of the swing, landing as the arm crosses over
    return abs(insistent(f, lag)) ** 1.5
def insistent_land(f):
    return (1 - min(1.0, abs(insistent(f, 1)))) ** 4 * env(f, BIG[0] + 4, BIG[0] + 8, BIG[1] - 6, BIG[1])
fidget("wave_big", 118,
       {"drop": [(0, 0), (5, 0), (11, 0.04), (16, 0)],
        "stretch": [(0, 1), (5, 1.03), (11, 0.88), (16, 1.08), (21, 1.0), (92, 1.0), (101, 0.96), (112, 1.0)],
        "head_x": [(0, 0), (5, -4), (11, 6), (16, -20), (90, -16), (110, 0)],
        "head_y": [(0, 0), (11, -5), (16, 7), (88, 6), (108, 0)],
        "chest_x": [(0, 0), (5, -3), (11, 6), (16, -5), (92, 0)],
        "chest_y": [(0, 0), (11, -8), (16, 5), (90, 3), (106, 0)],
        "extra": lambda f: {"hop": 0.045 * insistent_hop(f), "jiggle": 0.14 * insistent_land(f) - 0.05 * insistent_hop(f),
                            "stretch": 0.05 * insistent_hop(f) - 0.07 * insistent_land(f),
                            "chest_y": 11 * insistent(f, -2), "pelvis_y": -5 * insistent(f, -1),
                            "chest_z": 6 * insistent(f, 1), "head_y": 9 * insistent(f, 3), "head_z": 6 * insistent(f, 4)}},
       {"R": {"out": [(0, -2), (11, -12), (17, 110), (21, 95), (90, 95), (100, 40), (109, -2)],
              "swing": [(0, 0), (17, 8), (90, 8), (102, 0)],
              "bend": [(0, 6), (11, 30), (17, 3), (90, 3), (101, 26), (114, 6)],
              "extra": lambda f: {"out": 25 * insistent(f), "up": 12 * insistent(f, 2), "hand": 26 * insistent(f, 4)}},
        "L": {"out": [(0, -2), (11, 4), (17, 34), (90, 30), (106, -2)],
              "extra": lambda f: {"out": 12 * insistent(f, 2), "fwd": 8 * insistent(f, 3)}}})

# Fed up: he sinks onto one hip and stares at you. The arm comes half up, one
# impatient flop of the fist, then another. A beat, and it drops.
flop = lambda f, at: env(f, at, at + 3, at + 4, at + 11)
fidget("wave_fed_up", 100,
       {"stretch": [(0, 1), (10, 0.96), (24, 0.98), (76, 0.98), (92, 1)],
        "head_x": [(0, 0), (10, -13), (78, -13), (94, 0)],
        "head_y": [(0, 0), (12, -7), (78, -7), (94, 0)],
        "chest_y": [(0, 0), (12, -7), (78, -7), (92, 0)],
        "shift_x": [(0, 0), (10, -0.014), (78, -0.014), (90, 0)],
        "pelvis_y": [(0, 0), (10, 4), (78, 4), (90, 0)]},
       {"R": {"out": [(0, -2), (12, -4), (24, 74), (74, 74), (86, -4), (94, -2)],
              "swing": [(12, 0), (24, 10), (74, 10), (86, 0)],
              "bend": [(0, 6), (12, 8), (24, 10), (74, 10), (84, 22), (96, 6)],
              "up": [(12, 0), (25, 52), (72, 52), (82, 0)],
              "extra": lambda f: {"up": -75 * (flop(f, 32) + flop(f, 46)), "hand": -40 * (flop(f, 34) + flop(f, 48))}}})

# Frantic, both arms (owner: as wiggly and jiggly as the rest of him): "OVER
# HERE!", flagging down a plane. Both arms wipe side to side together overhead,
# the forearms whipping round a beat behind and the fists flopping after them;
# he hops at each end of the swing and squashes landing (belly and bum too),
# leaning into each swing with his hips swaying the other way and his head
# tilting after it, late. It builds to one great jump with his eyes screwed
# shut, both arms flung straight up.
# Then the letdown: he lands, waits a breath with his arms still up, and it all
# goes out of him. Arms flop, he sags, head hanging. One last glance up at you,
# then he looks away.
FLAG = (10, 94)
JUMP = (94, 101, 109, 116)  # crouched, off the ground, at the top, landed
SAG, GLANCE, AWAY, FLAG_END = 134, 182, 212, 276
flag = lambda f, lag=0.0: swaying(f, *FLAG, (22, 15), lag) * lerp(0.7, 1.0, smooth01((f - FLAG[0]) / 45))
flopped = lambda f: math.sin(math.tau * (f - SAG) / 13) * env(f, SAG, SAG + 4, SAG + 8, SAG + 32)  # his dropped arms swinging out
def flag_body(f):
    up = abs(flag(f, 1)) ** 1.5  # off his toes at each end of the swing
    land = (1 - min(1.0, abs(flag(f, 3)))) ** 4 * env(f, FLAG[0] + 4, FLAG[0] + 8, FLAG[1] - 6, FLAG[1])
    air = max(0.0, 1 - ((f - JUMP[2]) / (JUMP[2] - JUMP[1] if f < JUMP[2] else JUMP[3] - JUMP[2])) ** 2)  # a thrown arc
    jump_land = env(f, JUMP[3] - 1, JUMP[3] + 2, JUMP[3] + 2, JUMP[3] + 11)
    return {"hop": 0.04 * up + 0.13 * air,
            "stretch": 0.05 * up - 0.07 * land + 0.1 * air - 0.14 * jump_land,
            "jiggle": 0.14 * land + 0.24 * jump_land - 0.08 * air,
            "drop": 0.03 * jump_land,
            "chest_y": 12 * flag(f, -1) + 2 * flopped(f), "pelvis_y": -5 * flag(f, -2), "shift_x": -0.012 * flag(f, -1),
            "chest_z": 6 * flag(f, 3), "chest_x": -5 * up - 6 * air + 7 * jump_land,
            "head_y": 9 * flag(f, 5), "head_z": 7 * flag(f, 7),
            "head_x": 6 * land - 8 * air + 8 * jump_land}
def flag_arm(sx):
    def extra(f):
        return {"out": sx * 26 * flag(f),       # both arms tip the same way: a wipe
                "up": sx * 18 * flag(f, 2),     # the forearm whips round after it
                "hand": sx * 30 * flag(f, 5),   # and the fist flops after that
                "fwd": 16 * flopped(f)}
    return {"out": [(0, -2), (7, -10), (13, 97), (92, 97), (JUMP[0] + 3, 40), (JUMP[1] + 3, 116), (JUMP[3], 108), (JUMP[3] + 6, 97),
                    (SAG - 8, 93), (SAG + 2, -4), (SAG + 14, -10), (AWAY + 34, -10), (FLAG_END - 4, -2)],
            "swing": [(0, 0), (9, 6), (JUMP[3], 6), (SAG, 0)],
            "bend": [(0, 6), (7, 30), (13, 4), (92, 4), (JUMP[0] + 3, 30), (JUMP[1] + 3, 2), (JUMP[3], 6), (SAG - 6, 26), (SAG + 4, 4), (AWAY + 34, 4), (FLAG_END - 4, 6)],
            "up": [(JUMP[1], 0), (SAG - 8, 10), (SAG, 0)],
            "fwd": [(SAG - 4, 0), (SAG + 12, 20), (GLANCE, 20), (GLANCE + 8, 12), (AWAY + 34, 12), (FLAG_END - 4, 0)],
            "extra": extra}
fidget("wave_both", FLAG_END,
       {"drop": [(0, 0), (7, 0.045), (12, 0), (90, 0), (JUMP[0] + 4, 0.045), (JUMP[1], 0), (SAG - 2, 0), (SAG + 14, 0.03),
                 (GLANCE, 0.03), (GLANCE + 8, 0.016), (AWAY + 34, 0.016), (FLAG_END, 0)],
        "stretch": [(0, 1), (7, 0.88), (12, 1.07), (17, 1), (90, 1), (JUMP[0] + 4, 0.86), (JUMP[1] + 2, 1.04), (JUMP[3], 1), (SAG - 8, 1.03),
                    (SAG + 6, 0.9), (SAG + 20, 0.93), (GLANCE, 0.93), (GLANCE + 8, 0.97), (AWAY + 34, 0.96), (FLAG_END, 1)],
        "head_x": [(0, 0), (7, 8), (13, -20), (90, -20), (JUMP[0] + 4, 6), (JUMP[1] + 2, -20), (JUMP[3] + 8, -14), (SAG - 6, -12),
                   (SAG + 12, 13), (SAG + 20, 5), (GLANCE - 2, 6), (GLANCE + 7, -15), (AWAY, -13), (AWAY + 12, 1), (AWAY + 34, 0), (FLAG_END, 0)],
        "head_y": [(GLANCE - 2, 0), (GLANCE + 8, 3), (AWAY, 3), (AWAY + 12, -4), (AWAY + 34, -4), (FLAG_END, 0)],
        "head_z": [(0, 0), (AWAY - 1, 0), (AWAY + 12, -30), (AWAY + 34, -27), (FLAG_END, 0)],
        "chest_x": [(0, 0), (SAG - 4, 0), (SAG + 14, 9), (GLANCE, 9), (GLANCE + 8, 7), (AWAY + 34, 7), (FLAG_END, 0)],
        "chest_z": [(0, 0), (AWAY, 0), (AWAY + 14, -10), (AWAY + 34, -9), (FLAG_END, 0)],
        "extra": flag_body},
       {side: flag_arm(1 if side == "L" else -1) for side in ("L", "R")})

# --- prone get-up and tantrum (owner request; proposal) ----------------------------
# The clip starts on the back. Keep the face-down entry and the point where
# steering can interrupt the catch in sync with Ragdoll (30 frames/s).
PRONE_ROLL_END = 34
PRONE_FRAMES = 90
PRONE_TRAIL = 36  # degrees the hand hangs back behind the arm he swings over
PRONE_KEYS = dict(
    roll=[(5, 180), (PRONE_ROLL_END, 0)],
    pitch=[(0, 80), (18, 82), (34, 80), (46, 81), (49, 77), (57, 62),
           (65, 12), (70, -13), (75, 5), (80, -3), (85, 1), (90, 0)],
    # The back's own bend, forward (+): he slaps down on his belly, presses his
    # chest up, rounds over as his hips lift, then unrolls and sways, each part
    # after the one below.
    curl=[(22, 0), (29, -10), (35, 0), (41, 1), (49, -14), (54, -9), (62, 27), (65, 25), (71, -15), (76, 13), (81, -6), (85, 2), (89, 0)],
    nod=[(23, 0), (30, -9), (37, 0), (43, 0), (49, -12), (57, -22), (63, 0)],
    stretch=[(0, 1), (42, 0.94), (49, 0.92), (60, 0.95), (66, 1.16),
             (71, 1.07), (75, 0.88), (80, 1.03), (84, 0.99), (90, 1)],
    fling=[(60, 0), (68, 1), (73, 1), (82, 0)],
    stand=[(57, 0), (65, 1)],
    sway=[(56, 0), (60, -0.018), (66, 0.02), (72, 0.014), (78, -0.006), (83, 0)],  # over whichever foot is down
    sink=[(65, 0), (68, 0.008), (72, 0.032), (78, 0.026), (82, 0), (85, 0.006), (89, 0)],  # knees give as he catches himself
)
# Frames his feet are off the ground on the way up, so neither ever slides:
# the left steps in under him, the right swings and stamps back down to catch him.
PRONE_STEP, PRONE_CATCH, PRONE_CLOSE = (56, 61), (62, 72), (78, 82)


def brace_arm(sx, chest, target):
    """Aim the curved arm at a planted fist. Bend the three elbow segments
    just enough to take up the slack, then swivel the ball shoulder."""
    mirror = Vector((sx, 1, 1))
    reach = chest.inverted() @ target - JOINT * mirror
    upper = (ELBOW - JOINT) * mirror
    segment = (WRIST - ELBOW) * mirror / len(FOREARM)
    hand = (FIST - WRIST) * mirror
    lo, hi = 0, ELBOW_MAX
    for _ in range(10):
        bend = (lo + hi) / 2
        ray = upper.copy()
        q = Quaternion()
        for share in FOREARM_SPLIT.values():
            q = q @ Quaternion(X, math.radians(-bend * share))
            ray += q @ segment
        ray += q @ hand
        if ray.length > reach.length:
            lo = bend
        else:
            hi = bend
    return ray.rotation_difference(reach), bend


def prone_pose(f, lift):
    k = {n: track(v, f) for n, v in PRONE_KEYS.items()}
    roll, pitch, fling, stand = k["roll"], k["pitch"], k["fling"], k["stand"]
    tuck = smooth01((f - PRONE_ROLL_END) / 12)
    wiggle = math.sin(math.tau * (f - 42) / 6) * env(f, 41, 43, 49, 52)
    # Lead with the shoulders, let the hips follow over the lower arm.
    twist = roll - track(PRONE_KEYS["roll"], f + 4)
    pelvis = (Quaternion(X, math.radians(pitch - 90)) @ Quaternion(Y, math.radians(roll))
              @ Quaternion(Z, math.radians(5 * wiggle)) @ Quaternion(X, math.radians(90)))
    across = track([(0, 0.09), (7, 0.09), (27, -0.055), (46, 0)], f)
    shift = Vector((across + 0.008 * wiggle + k["sway"], 0.04 * (1 - stand), lift * (1 - stand) - k["sink"]))
    lean = lambda at: track(PRONE_KEYS["pitch"], at) + track(PRONE_KEYS["curl"], at - 1)
    trail = 0.6 * (lean(f - 2.5) - lean(f)) if f >= 57 else 0  # his heavy head comes up last
    rots = {
        "hips": pelvis,
        "head": [(Z, 0.4 * twist), (X, k["nod"] + max(-30, min(30, trail)))],
    }
    for late, (name, share) in enumerate(SPINE_SPLIT.items()):
        name = "chest_only" if name == "chest" else name
        rots[name] = [(Z, twist * share), (X, track(PRONE_KEYS["curl"], f - late) * share)]
    # Solve the arms from the actual shoulder positions after the spine bends.
    pose(f, rots, {"hips": tuple(shift)}, {"chest": k["stretch"], "bum": 1 - 0.15 * (1 - stand) * (1 - tuck),
                                           "belly": 1 - 0.2 * (1 - stand)})
    scene.frame_set(f)
    bone = rig.pose.bones["chest"]
    chest = bone.matrix @ bone.bone.matrix_local.inverted()
    rots = {}
    mill = math.sin(math.tau * (f - 62) / 9)
    for side, sx in (("L", 1), ("R", -1)):
        # Spread, sweep the low arm out from underneath, then hold the
        # fists beside the ribs as the legs gather and the elbows extend.
        x = track([(0, -0.30), (8, -0.34), (29, 0.235)], f) if side == "L" else -0.235
        y = -0.285 + (0.155 * env(f, 10, 19, 21, 30) if side == "L" else 0)
        target = Vector((x, y, 0.053))
        if side == "R":
            # The upper arm pulls ahead of him as he turns over (owner request)...
            ahead = 0.08 * env(f, 3, 10, 19, 27)
            swing = chest @ Vector((-0.36, track([(0, 0.14), (9, 0.12), (24, -0.14)], f) - ahead, 0.48))
            target = swing.lerp(target, smooth01((f - 18) / 12))
        arm, bend = brace_arm(sx, chest, target)
        elbow = Quaternion(X, math.radians(-bend))
        if side == "R" and f < 29:
            # ...and the hand trails after it, whipping over to land last.
            mirror = Vector((sx, 1, 1))
            straight = (FIST - ELBOW) * mirror
            swung = ((FIST - JOINT) * mirror).rotation_difference(chest.inverted() @ target - JOINT * mirror)
            lag = (swung @ straight).normalized() + Vector((0, math.tan(math.radians(PRONE_TRAIL * smooth01((f - 6) / 7))), 0))
            down = smooth01((f - 19) / 10)
            elbow = straight.rotation_difference(swung.inverted() @ lag).slerp(elbow, down)
            arm = swung.slerp(arm, down)
        # Release into the windmill and the original stumbling catch.
        free = as_quat([(X, -32 * fling * mill * sx), (Y, -sx * lerp(6, 95 + 15 * mill, fling))])
        release = smooth01((f - (58 if side == "L" else 60)) / 8)  # one hand, then the other
        rots[f"upper_arm.{side}"] = arm.slerp(free, release)
        rots[f"forearm.{side}"] = elbow.slerp(Quaternion(X, -math.radians(lerp(8, 30 + 25 * abs(mill), fling))), release)
    ankles = {}
    for side, sx in (("L", 1), ("R", -1)):
        th = rig.data.bones[f"thigh.{side}"].head_local
        hip = HIP.z * Z + shift + pelvis @ (th - HIP.z * Z)
        # The upper leg crosses first, the other presses off a beat later.
        stride = 0.23 + 0.16 * env(f, 4, 14, 20, 31)
        direction = pelvis @ Vector((sx * stride, -0.32 * env(f, 9, 18, 21, 31) if sx < 0 else 0, -1)).normalized()
        lying = hip + direction * (L_LEG * 0.97)
        lie = (lying.y - th.y, max(0, lying.z - ANKLE), 70, lying.x - th.x)
        plant = [0.079, 0.0, 0.0, sx * 0.01]
        for (off, on), to, high in ((PRONE_STEP, 0.0, 0.035),) if side == "L" else ((PRONE_CATCH, 0.079, 0.05), (PRONE_CLOSE, 0.0, 0.035)):
            t = max(0.0, min(1.0, (f - off) / (on - off)))  # up before it travels, down after
            plant[0] = lerp(plant[0], to, smooth01(t))
            plant[1] += high * math.sin(math.pi * t)
            if (off, on) == PRONE_CATCH:  # forward and back again
                plant[0] -= 0.06 * math.sin(math.pi * t) ** 2
        lie = (lie[0], lie[1] + 0.04 * math.sin(math.pi * smooth01((f - 27) / 8)), *lie[2:])  # kicked up as he lands on his belly
        t = smooth01((f - (34 if sx < 0 else 38)) / 7)  # snapped in under him
        a = [lerp(u, v, t) for u, v in zip(lie, plant)]
        a[1] += 0.03 * math.sin(math.pi * t)
        ankles[side] = a
    legs(rots, pelvis, shift, ankles)
    pose(f, rots, {})

new_action("get_up_prone", PRONE_FRAMES)
lift = 0.0
PRONE_LIFT = []
for f in range(PRONE_FRAMES + 1):
    if f <= 62:
        # Let the hips sit back onto the heels as the weight comes off
        # the hands. Correct only for contact, so a planted fist can't
        # drag the whole character off its feet.
        lift = track([(0, -0.035), (18, -0.005), (34, -0.025), (44, 0.012),
                      (49, -0.005), (57, -0.056), (62, -0.087)], f)
        for _ in range(3):
            prone_pose(f, lift)
            lift -= min(0, lowest_point(f))
        PRONE_LIFT.append(lift)
    prone_pose(f, lift)
print("get_up_prone: hips lift by frame", ["%.3f" % l for l in PRONE_LIFT[::4]],
      "lowest after", ["%.3f" % lowest_point(f) for f in range(0, PRONE_FRAMES + 1, 6)])

# The flop (owner request), last of the idles: nobody came. He gathers himself,
# throws his arms and legs out like a starfish, teeters, topples straight back
# and lands flat, limbs bouncing, then lies there looking up, breathing
# (flop_lie, looped). Steered, he gets up with get_up_prone (Ragdoll.rise_from),
# so he may lie anyhow here. Keep FLOP_TOPPLE in step with Flop.TOPPLE.
FLOP_STAR, FLOP_TOPPLE, FLOP_LAND, FLOP_FRAMES = 11, 40, 51, 84  # off the ground, past saving, on his back
FLOP_LIE = 120
FLOP_KEYS = dict(
    pitch=[(0, 0), (9, 8), (14, -7), (20, -1), (31, -6), (35, -4), (FLOP_TOPPLE, -10)],
    rock=[(FLOP_LAND, 0), (FLOP_LAND + 3, -9), (FLOP_LAND + 9, 3), (FLOP_LAND + 14, 0)],
    spread=[(FLOP_STAR, 0), (FLOP_STAR + 5, 0.85)],
    kick=[(FLOP_LAND - 3, 0), (FLOP_LAND + 4, 46), (FLOP_LAND + 9, -55), (FLOP_LAND + 12, -40), (FLOP_LAND + 15, -55)],
    head_x=[(0, 0), (9, 14), (14, -18), (31, -14), (FLOP_TOPPLE, -20), (FLOP_LAND - 1, -8), (FLOP_LAND + 3, 20), (FLOP_LAND + 9, 6), (FLOP_LAND + 16, 14)],
    chest_x=[(0, 0), (9, 8), (14, -12), (FLOP_TOPPLE, -9), (FLOP_LAND, -5), (FLOP_LAND + 4, 4), (FLOP_LAND + 14, 0)],
    stretch=[(0, 1), (9, 0.88), (13, 1.13), (20, 1), (FLOP_TOPPLE, 1.03), (FLOP_LAND - 1, 1.07), (FLOP_LAND + 1, 0.86), (FLOP_LAND + 6, 1.05), (FLOP_LAND + 12, 0.98), (FLOP_FRAMES, 1)],
    out=[(0, -2), (9, -12), (14, 84), (20, 62), (FLOP_TOPPLE, 72), (FLOP_LAND, 60)],  # (his arms splay 33 degrees at rest)
    fwd=[(0, 0), (9, 30), (14, -8), (20, 0)],
    bend=[(0, 6), (9, 75), (14, 0), (20, 6)],
    fold=[(0, 0), (9, 35), (14, 0)],
)
# Lying flat (owner request): only his big head gives, sliding this far (metres)
# forward on his neck so his body can lie level; the rest of him keeps its shape.
FLOP_PITCH, FLOP_HEAD = -97, 0.14
FLOP_ARMS = [b + s for b in ("upper_arm", *FOREARM, "hand") for s in (".L", ".R")]


def arc(f, a, b):
    """A thrown arc from frame a to frame b (0 .. 1 .. 0)."""
    t = (f - a) / (b - a)
    return 4 * t * (1 - t) if 0 < t < 1 else 0.0


def flop_pose(f, at, lift, breath=0.0):
    """Key frame `f` as he is `at` frames into the flop, hips moved up by `lift`."""
    k = {n: track(v, at) for n, v in FLOP_KEYS.items()}
    fall = max(0.0, min(1.0, (at - FLOP_TOPPLE) / (FLOP_LAND - FLOP_TOPPLE)))
    pitch = lerp(k["pitch"], FLOP_PITCH, fall ** 2) + k["rock"]
    pelvis = Quaternion(X, math.radians(pitch))
    shift = Vector((0, 0.17 * math.sin(math.radians(-pitch)) if at > FLOP_STAR else 0, lift))
    thump = env(at, FLOP_LAND - 1, FLOP_LAND + 1, FLOP_LAND + 2, FLOP_LAND + 8)
    teeter = math.sin(math.tau * (at - 18) / 9) * env(at, 18, 24, FLOP_TOPPLE - 4, FLOP_TOPPLE + 3)  # arms wheeling to hold it
    down = smooth01((at - FLOP_LAND) / 3)
    pose(f, {"hips": pelvis, "chest": [(X, k["chest_x"])], "head": [(X, k["head_x"] + 1.5 * breath)]},
         {"hips": tuple(shift), "skull": (0, -FLOP_HEAD * down, 0)},
         {"chest": k["stretch"] * (1 + 0.02 * breath), "belly": 1 - 0.22 * thump + 0.05 * breath, "bum": 1 - 0.25 * thump})
    scene.frame_set(f)
    bone = rig.pose.bones["chest"]
    chest = bone.matrix @ bone.bone.matrix_local.inverted()
    rots, ankles = {}, {}
    out_ = smooth01((at - FLOP_STAR + 1) / 4)
    for side, sx in (("L", 1), ("R", -1)):
        # Flung out in the air; on the ground they lie straight out, fists on it.
        shoulder = chest @ (JOINT * Vector((sx, 1, 1)))
        floor = 0.06 + 0.07 * arc(at, FLOP_LAND + 2, FLOP_LAND + 9) + 0.02 * arc(at, FLOP_LAND + 9, FLOP_LAND + 13)
        drop = floor - shoulder.z
        out = math.sqrt(max(0.0, (FIST - JOINT).length_squared - drop * drop))
        arm, bend = brace_arm(sx, chest, shoulder + Vector((sx * out * 0.96, out * 0.28, drop)))
        free = as_quat([(X, -k["fwd"]), (Y, -sx * (k["out"] + 9 * teeter * sx))])
        rots[f"upper_arm.{side}"] = free.slerp(arm, down)
        rots[f"forearm.{side}"] = [(Z, -sx * k["fold"]), (X, -lerp(k["bend"], bend, down))]
        th = rig.data.bones[f"thigh.{side}"].head_local
        hip = HIP.z * Z + shift + pelvis @ (th - HIP.z * Z)
        leg = hip + pelvis @ Quaternion(X, math.radians(-k["kick"])) @ Vector((sx * k["spread"], 0, -1)).normalized() * (L_LEG * 0.98)
        straight = (leg.y - th.y, max(0, leg.z - ANKLE), pitch - k["kick"], leg.x - th.x)
        ankles[side] = [lerp(u, v, out_) for u, v in zip((0, 0, 0, 0), straight)]
    legs(rots, pelvis, shift, ankles)
    pose(f, rots, {})


def flop_grounded(f, at, breath=0.0):
    """flop_pose with his lowest point on the ground, or as high off it as his
    hop and bounces take him."""
    if at < FLOP_STAR:
        flop_pose(f, at, -0.045 * env(at, 0, 9, 9, FLOP_STAR))
        return
    high = 0.06 * arc(at, FLOP_STAR, 17) + 0.05 * arc(at, FLOP_LAND, FLOP_LAND + 6) + 0.012 * arc(at, FLOP_LAND + 6, FLOP_LAND + 10)
    lift = 0.0
    for _ in range(3):  # his planted legs reach for the ground, so it takes a few goes
        flop_pose(f, at, lift, breath)
        lift += high - lowest_point(f, FLOP_ARMS)  # (they're put on it)
    flop_pose(f, at, lift, breath)


def make_flop():
    new_action("flop", FLOP_FRAMES)
    for f in range(FLOP_FRAMES + 1):
        flop_grounded(f, f)
    new_action("flop_lie", FLOP_LIE)
    for f in range(0, FLOP_LIE + 1, 6):
        flop_grounded(f, FLOP_FRAMES, math.sin(math.tau * f / FLOP_LIE))


# Tantrum (the Imp's third tumble in a short while): he squares up, fists
# clenched, stomps twice, then stands rigid and shaking with his fists down at
# his sides as the pressure builds, shaking his head hard (the game bubbles
# smoke out of his face from TANTRUM_SEETHE), and blows (the game shoots void smoke out of
# his head at TANTRUM_BLOW and narrows his eyes), then sags back to normal.
TANTRUM_FRAMES = 96
TANTRUM_SEETHE = 36
TANTRUM_SMEAR = 0.45  # how much wider the head smears at the fastest of a shake
TANTRUM_BLOW = 64
def stomp(f, at):
    """Up-and-slam envelope for a stomp landing on frame `at`: (lift, impact)."""
    up = math.sin(math.pi * min(1, max(0, (f - (at - 7)) / 7))) if at - 7 <= f <= at else 0.0
    up = up ** 0.6 if f < at - 2 else up * 0.6
    hit = math.exp(-(f - at) / 2.5) if f >= at else 0.0
    return up, hit
new_action("tantrum", TANTRUM_FRAMES)
for f in range(TANTRUM_FRAMES + 1):
    clench = env(f, 0, 5, 84, 92)
    uL, hL = stomp(f, 16)
    uR, hR = stomp(f, 28)
    hit = hL + hR
    seethe = env(f, 32, 38, TANTRUM_BLOW, TANTRUM_BLOW + 2)  # rigid and shaking
    build = smooth01((f - 34) / (TANTRUM_BLOW - 34)) * (1 - smooth01((f - TANTRUM_BLOW) / 2))
    blow = env(f, TANTRUM_BLOW - 1, TANTRUM_BLOW + 1, TANTRUM_BLOW + 4, TANTRUM_BLOW + 14)
    sag = env(f, TANTRUM_BLOW + 6, TANTRUM_BLOW + 12, 84, 96)
    shake = math.sin(math.tau * f / 2.2) * seethe * (0.8 + 1.2 * build)
    shake2 = math.sin(math.tau * f / 3.1 + 1) * seethe * (0.8 + 1.2 * build)
    # A vigorous "no no no" head shake through the seethe, about 4 a second:
    # turning on his neck's axis (Z, up), left and right, no tilt. At the
    # fastest part of each swing the head smears: stretched sideways and thinned,
    # like a cartoon smear frame, snapping back round as it slows to turn.
    shaking = env(f, TANTRUM_SEETHE, TANTRUM_SEETHE + 3, TANTRUM_BLOW - 5, TANTRUM_BLOW)
    phase = math.tau * (f - TANTRUM_SEETHE) / 7
    nono = math.sin(phase) * shaking
    smear = shaking * max(0.0, abs(math.cos(phase)) - 0.35) / 0.65
    lean = 3 * env(f, 0, 6, 32, 40) - 7 * (uL + uR)
    pelvis = (Quaternion(Y, math.radians(5 * (uR - uL) + 1.5 * shake2)) @ Quaternion(Z, math.radians(2 * shake))
              @ Quaternion(X, math.radians(lean + 4 * seethe - 5 * blow + 6 * sag)))
    shift = Vector((0.012 * (uR - uL) + 0.004 * shake, 0, -0.02 * hit - 0.025 * clench * (1 - blow) - 0.02 * build + 0.03 * blow - 0.015 * sag))
    rots = {
        "hips": pelvis,
        # (his chin stays up, glaring at the camera: the high camera loses his
        # eyes if he glowers down)
        "chest": [(X, 3 * clench + 6 * hit + 2 * build - 14 * blow + 8 * sag), (Z, 3 * shake - 6 * nono), (Y, 2 * shake2)],
        "head": [(X, -7 * clench + 9 * hit - 4 * seethe - 12 * shaking - 22 * blow + 12 * sag), (Y, 3 * shake2 * (1 - shaking)), (Z, 2 * shake + 38 * nono)],
    }
    for side, sx in (("L", 1), ("R", -1)):
        stomping = 8 * (uL if sx > 0 else uR)
        # Clenched: fists pulled in tight at his sides, elbows bent; seething:
        # pushed down stiff and a little out, trembling; blowing: flung out.
        bend = lerp(6, 95, clench) * (1 - seethe) + 20 * seethe + 4 * shake * seethe
        rots[f"upper_arm.{side}"] = [(X, -lerp(0, 20, clench) * (1 - seethe) + 6 * seethe - stomping), (Y, -sx * (lerp(-2, 6, clench) + 22 * seethe + 50 * blow - 6 * sag + 3 * shake))]
        rots[f"forearm.{side}"] = [(X, -bend * (1 - blow) - 15 * blow)]
        rots[f"hand.{side}"] = [(X, -40 * clench * (1 - blow))]
    legs(rots, pelvis, shift, {"L": (-0.02 * uL, 0.095 * uL, 22 * uL, 0.02 * uL), "R": (-0.02 * uR, 0.095 * uR, 22 * uR, -0.02 * uR)})
    pose(f, rots, {"hips": tuple(shift), "belly": (0, 0, -0.01 * hit)},
         {"chest": 1 - 0.1 * hit - 0.06 * build + 0.14 * blow - 0.04 * sag + 0.012 * shake, "belly": 1 - 0.25 * hit, "bum": 1 - 0.2 * hit})
    # The smear (the head bone's own axes: X across, Y up its length, Z front to back).
    hb = rig.pose.bones["head"]
    wide = 1 + TANTRUM_SMEAR * smear
    hb.scale = (wide, 1 / math.sqrt(wide), 1 / math.sqrt(wide))
    hb.keyframe_insert("scale", frame=f)

def to_rest():
    rig.animation_data.action = None
    new_action("_rest", 0)
    bpy.data.actions.remove(bpy.data.actions["_rest"])

to_rest()
# Under the coat there's no body: it would only poke its purple void outline
# out round the coat's edges. Faces well inside the coat (clear of the hem and
# cuffs, so there's no gap to see through) are cut from his body; the villager
# gets the whole body back below. This is for the placeholder coat only: once
# outfits swap (VILL-03), each outfit should say which body regions it covers
# and the game hide those instead (assets/models/README.md).
CUT_UNDER_COAT = True
COAT_TUCK = 0.0  # how far inside the hem and cuffs the body is kept (the faces crossing them overlap enough)
# Finish all anatomy before the templates split. Only clothing may hide
# vertices on the player. Keep the single soft bone and its sit squash.
def round_seat(mesh, start):
    for v in mesh.vertices:
        excess = v.co.y - start
        if excess <= 0 or v.co.z >= 0.36:
            continue
        fade = 1 - smooth01((v.co.z - 0.30) / 0.06)
        fullness = 0.030 + 0.011 * smooth01((v.co.z - COAT_HEM) / 0.035)
        trim = fade * (excess - fullness * math.tanh(excess / fullness))
        v.co.y -= trim
        if mesh.shape_keys:
            for key in mesh.shape_keys.key_blocks:
                key.data[v.index].co.y -= trim
    mesh.update()

round_seat(me, 0.098)
full_body = me.copy()
def under_coat(co):
    if co.z <= COAT_HEM + COAT_TUCK:
        return False  # a band kept inside the hem
    sx = 1 if co.x >= 0 else -1
    if (co - FIST * Vector((sx, 1, 1))).length < FIST_R + 0.02:
        return False  # the fists, always
    d, along = arm_dist(co)
    if d < 0.07 and abs(co.x) > 0.15:  # in a sleeve: keep only a band inside the cuff
        return along < 1.0 - COAT_TUCK / (WRIST - SHOULDER).length
    return True
bpy.context.view_layer.objects.active = body
bpy.ops.object.mode_set(mode='EDIT')
bm = bmesh.from_edit_mesh(me)
hidden = [f for f in bm.faces if CUT_UNDER_COAT and f.material_index in body_mats and all(under_coat(v.co) for v in f.verts)]
bmesh.ops.delete(bm, geom=hidden, context='FACES')
bmesh.update_edit_mesh(me)
bpy.ops.object.mode_set(mode='OBJECT')
print("under the coat: %d body faces cut" % len(hidden))
round_seat(coat_mesh, 0.119)
make_flop()  # he lies on that seat, so only now it's its final shape
to_rest()
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

bpy.ops.object.select_all(action='DESELECT')
for o in (body, collar, coat, rig, face, back):
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=True, export_yup=True,
                          export_apply=True, export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_def_bones=False, export_force_sampling=True)
print("exported", OUT_GLB, [a.name for a in bpy.data.actions])

# --- villager template (owner request) -------------------------------------------------
# The same body, rig and clips with a plain orb head: blank and uncoloured,
# keeping the eyes (and their blink), no collar. The head ball and eyes are
# their own "Head" object (skinned to the head and eyes bones), ready to swap
# for an animal head. Saved beside this model: ../villager_template/.
import os
VILLAGER_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(OUT_GLB))), "villager_template")
VILLAGER_SKIN = (0.82, 0.8, 0.77, 1)   # plain, uncoloured clay
VILLAGER_EYES = (0.04, 0.035, 0.04, 1)  # dark eyes, to read on the plain head
os.makedirs(VILLAGER_DIR, exist_ok=True)
bpy.data.objects.remove(collar)
bpy.data.objects.remove(coat)  # the coat is the player's
old_body = body.data
body.data = full_body  # the whole body back (no coat)
bpy.data.meshes.remove(old_body)
full_body.name = "Body"
me = full_body
def plain(mat, color):
    mat.diffuse_color = color
    if mat.use_nodes and "Principled BSDF" in mat.node_tree.nodes:
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        for link in list(bsdf.inputs["Base Color"].links):
            mat.node_tree.links.remove(link)
        bsdf.inputs["Base Color"].default_value = color
for mat in me.materials:
    if not mat.name.startswith("Char_SubEye"):  # the subjugated eyes keep their colours
        plain(mat, VILLAGER_EYES if mat.name.startswith("Char_Eyes") else VILLAGER_SKIN)
bpy.ops.object.select_all(action='DESELECT')
bpy.context.view_layer.objects.active = body
body.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
bm = bmesh.from_edit_mesh(me)
for f in bm.faces:
    f.select = f.material_index in head_mat + eye_mat or me.materials[f.material_index].name.startswith("Char_SubEye")
bmesh.update_edit_mesh(me)
bpy.ops.mesh.separate(type='SELECTED')
bpy.ops.object.mode_set(mode='OBJECT')
head_obj = [o for o in bpy.context.selected_objects if o is not body][0]
head_obj.name = head_obj.data.name = "Head"
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(VILLAGER_DIR, "villager_template.blend"))
bpy.ops.object.select_all(action='DESELECT')
for o in (body, head_obj, rig, face, back):
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
VILLAGER_GLB = os.path.join(VILLAGER_DIR, "villager_template.glb")
bpy.ops.export_scene.gltf(filepath=VILLAGER_GLB, export_format='GLB', use_selection=True, export_yup=True,
                          export_apply=True, export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_def_bones=False, export_force_sampling=True)
print("exported", VILLAGER_GLB)

# --- villager skull (owner request) ------------------------------------------------------
# villager_skull.blend: the full-detail orb head and eye pills alone, to sculpt
# an animal head on, with the plain villager body beside it as a locked
# reference. Its origin is the neck (where heads mount); it sits where it
# sits on the body. Hand it back and the rig script's head step does the rest.
SKULL_BLEND = os.path.join(VILLAGER_DIR, "villager_skull.blend")
ref_me = body.data.copy()
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
for c in list(bpy.data.collections):
    bpy.data.collections.remove(c)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
bm = bmesh.new()
bm.from_mesh(skull_me)
keep_mats = set(head_mat + eye_mat)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index not in keep_mats], context='FACES')
bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, -HEAD_BOTTOM))
bm.to_mesh(skull_me)
bm.free()
skull_me.use_fake_user = False
skull_me.materials[eye_mat[0]].name = "Char_Eyes"
skull = bpy.data.objects.new("Head", skull_me)
skull.location = (0, 0, HEAD_BOTTOM)
scene.collection.objects.link(skull)
ref_coll = bpy.data.collections.new("Reference (locked)")
scene.collection.children.link(ref_coll)
ref = bpy.data.objects.new("Body_reference", ref_me)
ref_coll.objects.link(ref)
ref.hide_select = True
ref_coll.hide_select = True
bpy.context.view_layer.objects.active = skull
skull.select_set(True)
if os.path.exists(SKULL_BLEND):  # never overwrite the owner's sculpt
    print("skull: kept the existing", SKULL_BLEND)
else:
    bpy.ops.wm.save_as_mainfile(filepath=SKULL_BLEND)
print("skull: %d verts, %d faces -> %s" % (len(skull_me.vertices), len(skull_me.polygons), SKULL_BLEND))
print("elbow: largest bend %.0f deg, %d keys capped at %.0f" % (ELBOW_SEEN[0], ELBOW_SEEN[1], ELBOW_MAX))
