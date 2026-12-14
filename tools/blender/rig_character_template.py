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
scene.render.fps = 24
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
for side, sx in (("L", 1), ("R", -1)):
    m = lambda v: Vector((v.x * sx, v.y, v.z))
    wrist = hand_c - arm_dir * hand_r
    bone(f"upper_arm.{side}", m(shoulder), m(wrist), "chest")
    bone(f"hand.{side}", m(wrist), m(hand_c + arm_dir * hand_r), f"upper_arm.{side}", True)
    knee_z = crotch * 0.5
    bone(f"thigh.{side}", (leg_x * sx, 0, crotch - 0.04 * S), (leg_x * sx, 0, knee_z), "hips")
    bone(f"shin.{side}", (leg_x * sx, 0, knee_z), (leg_x * sx, 0, 0.0), f"thigh.{side}", True)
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
# Rotations are given in world terms (the character faces -Y), converted into
# each bone's local space. Positive X rotation swings a hanging limb backward.
X, Z = Vector((1, 0, 0)), Vector((0, 0, 1))
rig.animation_data_create()
for pb in rig.pose.bones:
    pb.rotation_mode = 'QUATERNION'

def pose(frame, rots=None, offsets=None):
    for name, (axis, deg) in (rots or {}).items():
        pb = rig.pose.bones[name]
        rest = pb.bone.matrix_local.to_3x3()
        q = (rest.inverted() @ Quaternion(axis, math.radians(deg)).to_matrix() @ rest).to_quaternion()
        pb.rotation_quaternion = q
        pb.keyframe_insert("rotation_quaternion", frame=frame)
    for name, off in (offsets or {}).items():
        pb = rig.pose.bones[name]
        pb.location = pb.bone.matrix_local.to_3x3().inverted() @ Vector(off)
        pb.keyframe_insert("location", frame=frame)

def reset():
    for pb in rig.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)

def new_action(name, length):
    reset()
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    act.use_frame_range = True
    act.frame_start, act.frame_end = 0, length
    rig.animation_data.action = act
    return act

def gait(name, length, swing, knee, arm, bob, lean):
    new_action(name, length)
    h = length / 2
    for f in range(0, length + 1, length // 4):
        phase = (f % length) / length  # 0 .. 1
        s = math.cos(phase * math.tau)          # +1 left leg forward
        lift_l = max(0.0, math.sin(phase * math.tau))   # left knee bends while swinging forward
        lift_r = max(0.0, -math.sin(phase * math.tau))
        up = abs(math.sin(phase * math.tau * 2 + math.pi / 2))
        pose(f, {
            "thigh.L": (X, -swing * s), "thigh.R": (X, swing * s),
            "shin.L": (X, knee * lift_l), "shin.R": (X, knee * lift_r),
            "upper_arm.L": (X, arm * s), "upper_arm.R": (X, -arm * s),
            "chest": (Z, 5 * s), "hips": (X, lean),
            "head": (X, -lean * 0.6),
        }, {"hips": (0, 0, bob * up)})

new_action("idle", 48)
for f, t in ((0, 0), (12, 1), (24, 0), (36, -1), (48, 0)):
    pose(f, {"head": (X, 2 * t), "upper_arm.L": (Z, -3 * t), "upper_arm.R": (Z, -3 * t), "chest": (X, -1.5 * abs(t))},
         {"hips": (0, 0, -0.008 * abs(t))})
gait("walk", 12, swing=28, knee=30, arm=22, bob=0.025, lean=4)
gait("run", 8, swing=45, knee=60, arm=40, bob=0.05, lean=12)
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
