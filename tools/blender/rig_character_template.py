"""Auto-rig the owner's character template (the "Body" mesh in the Rig_Ready
collection): scale to 1.2 m, build the conventional armature, bone-heat
weights and attach_face/attach_back empties, then save a rigged .blend and
export a .glb. tools/blender/retarget_ual.py then adds idle/walk/run.
See assets/models/README.md.

Re-running overwrites hand edits made to the rigged file. Needs Blender 5.x:
  blender --background --python tools/blender/rig_character_template.py -- \
      <source.blend> <out.blend> <out.glb>
(or the `bpy` Python module: python rig_character_template.py -- ...)"""
import bpy, sys
from mathutils import Vector, Matrix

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

# Animations come from tools/blender/retarget_ual.py, run on this output.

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
