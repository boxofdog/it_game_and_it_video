"""Retarget clips from Quaternius' Universal Animation Library (CC0) onto the
owner's rigged character template, replacing its idle/walk/run.
See assets/models/README.md and assets/third_party/quaternius_ual/.

Run after rig_character_template.py (needs Blender 5.x or the bpy module):
  python retarget_ual.py -- <rigged.blend> <ual.glb> <out.blend> <out.glb>

How it maps a mannequin with long legs onto a stubby, big-headed body:
- Arms: each arm bone points the way its source bone points, so poses carry
  over despite proportions. Hips, chest (the top of the spine) and head turn
  as their source bones turn from rest.
- Hips: the source's hip motion, scaled by the leg-length ratio (vertical bob
  optionally damped).
- Legs: each ankle follows the source ankle's path, scaled by the leg-length
  ratio, solved by two-bone IK with the knee pointing where the source knee
  points, so planted feet stay planted. Feet copy the source foot's turn."""
import bpy, sys, math
from mathutils import Vector, Matrix

RIGGED, UAL, OUT_BLEND, OUT_GLB = sys.argv[sys.argv.index("--") + 1:]

# target clip <- (source clip, hip-bob gain, body-lean gain, head-lean gain).
# The source leans like a full-size athlete (jog ~19 deg, sprint ~33); with a
# big head out front that reads as toppling, so the clip's average forward
# lean is scaled down (its motion around that average is kept). The scene is
# set to 30 fps before import, so the importer already converts clips to 30 fps.
CLIPS = {
    "idle": ("Idle_Loop", 1.0, 1.0, 1.0),
    "walk": ("Jog_Fwd_Loop", 0.75, 0.4, 0.25),
    "run": ("Sprint_Loop", 0.85, 0.45, 0.3),
}
# Upper-body bones that copy the source bone's direction (target <- source).
AIM = {
    "hips": "DEF-hips", "chest": "DEF-spine.003", "head": "DEF-head",
    "upper_arm.L": "DEF-upper_arm.L", "forearm.L": "DEF-forearm.L", "hand.L": "DEF-hand.L",
    "upper_arm.R": "DEF-upper_arm.R", "forearm.R": "DEF-forearm.R", "hand.R": "DEF-hand.R",
}

bpy.ops.wm.open_mainfile(filepath=RIGGED)
scene = bpy.context.scene
scene.render.fps = 30  # before import: clips arrive at 30 fps
rig = bpy.data.objects["Rig"]
if rig.animation_data is None:
    rig.animation_data_create()
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=UAL)
imported = [o for o in bpy.data.objects if o not in before]
src = next(o for o in imported if o.type == 'ARMATURE')

def rest_world(arm, name):
    return arm.matrix_world @ arm.data.bones[name].matrix_local

def rest_dir(arm, name):
    b = arm.data.bones[name]
    return (arm.matrix_world.to_3x3() @ (b.tail_local - b.head_local)).normalized()

def pose_world(arm, name):
    return arm.matrix_world @ arm.pose.bones[name].matrix

def head_world(arm, name, posed=True):
    return arm.matrix_world @ (arm.pose.bones[name].head if posed else arm.data.bones[name].head_local)

# Leg-length ratio: hip joint to ankle, at rest.
src_leg = head_world(src, "DEF-thigh.L", False).z - head_world(src, "DEF-foot.L", False).z
tgt_leg = head_world(rig, "thigh.L", False).z - head_world(rig, "foot.L", False).z
K = tgt_leg / src_leg
THIGH = rig.data.bones["thigh.L"].length
SHIN = rig.data.bones["shin.L"].length
print("leg ratio %.3f" % K)

# Arms point where the source's arms point: rotate each arm bone's rest
# direction onto its source's first (the source rests in a T-pose; the
# template's arms hang 37 deg). Spine, head and feet copy only the turn from
# rest: their rest shapes differ by modelling (the source spine is curved), not
# by pose.
ARMS = [f"{b}.{side}" for b in ("upper_arm", "forearm", "hand") for side in "LR"]
ALIGN = {t: rest_dir(rig, t).rotation_difference(rest_dir(src, AIM[t])).to_matrix() if t in ARMS else Matrix.Identity(3)
         for t in AIM}
for side in "LR":
    ALIGN[f"foot.{side}"] = Matrix.Identity(3)

def turned(src_name, tgt_name):
    """World rotation for a target bone: the source bone's turn from rest,
    applied to the target bone's (direction-aligned) rest orientation."""
    turn = pose_world(src, src_name).to_3x3().normalized() @ rest_world(src, src_name).to_3x3().normalized().inverted()
    return turn @ ALIGN[tgt_name] @ rest_world(rig, tgt_name).to_3x3().normalized()

def aimed(tgt_name, direction):
    """World rotation for a target bone pointing along `direction`."""
    return rest_dir(rig, tgt_name).rotation_difference(direction).to_matrix() @ rest_world(rig, tgt_name).to_3x3().normalized()

def solve_leg(hip, ankle, pole):
    """Knee position for a two-bone leg from hip to ankle, bending toward pole."""
    d_vec = ankle - hip
    d = min(d_vec.length, THIGH + SHIN - 1e-4)
    u = d_vec.normalized()
    w = (pole - u * pole.dot(u))
    w = w.normalized() if w.length > 1e-6 else Vector((0, -1, 0))
    along = (THIGH ** 2 - SHIN ** 2 + d * d) / (2 * d)
    perp = math.sqrt(max(THIGH ** 2 - along ** 2, 0.0))
    return hip + u * along + w * perp

ORDER = ["hips", "chest", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R",
         "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]

def key_frame(frame, world, hips_loc):
    for name in ORDER:
        pb = rig.pose.bones[name]
        rest = pb.bone.matrix_local.to_3x3().normalized()
        if pb.parent:
            parent_rest = pb.parent.bone.matrix_local.to_3x3().normalized()
            base = world[pb.parent.name] @ parent_rest.inverted() @ rest
        else:
            base = rest
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = (base.inverted() @ world[name]).to_quaternion()
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.scale = (1, 1, 1)
        pb.keyframe_insert("scale", frame=frame)
    hp = rig.pose.bones["hips"]
    hp.location = hp.bone.matrix_local.to_3x3().normalized().inverted() @ hips_loc
    hp.keyframe_insert("location", frame=frame)
    for name in ORDER[1:]:  # only the hips move
        pb = rig.pose.bones[name]
        pb.location = (0, 0, 0)
        pb.keyframe_insert("location", frame=frame)

src_hips_rest = head_world(src, "DEF-hips", False)
for target, (clip, bob, lean_gain, head_gain) in CLIPS.items():
    action = bpy.data.actions[clip]
    src.animation_data.action = action
    f0, f1 = (int(round(v)) for v in action.frame_range)
    length = f1 - f0
    old = bpy.data.actions.get(target)
    if old:
        bpy.data.actions.remove(old)
    act = bpy.data.actions.new(target)
    act.use_fake_user = True
    act.use_frame_range = True
    act.frame_start, act.frame_end = 0, length
    rig.animation_data.action = act
    # Mean hip height over the clip, so the bob can be damped around it.
    # Mean hip height and mean forward lean (hips to neck, vs rest) too.
    def lean(posed=True):
        v = head_world(src, "DEF-neck", posed) - head_world(src, "DEF-hips", posed)
        return math.atan2(-v.y, v.z)  # + = forward (the character faces -Y)
    heights, leans = [], []
    for f in range(f0, f1):
        scene.frame_set(f)
        heights.append(head_world(src, "DEF-hips").z)
        leans.append(lean() - lean(False))
    mean_z = sum(heights) / len(heights)
    mean_lean = sum(leans) / len(leans)
    # Rotations about the world X axis (+ tips forward) that take back part of it.
    body_fix = Matrix.Rotation(-(1 - lean_gain) * mean_lean, 3, 'X')
    head_fix = Matrix.Rotation(-(1 - head_gain) * mean_lean, 3, 'X')
    print("%s: average lean %.0f deg, kept %.0f" % (clip, math.degrees(mean_lean), math.degrees(mean_lean) * lean_gain))
    for frame in range(length + 1):
        scene.frame_set(f0 + frame % length)
        world = {name: turned(s, name) for name, s in AIM.items()}
        for name in world:
            world[name] = (head_fix if name == "head" else body_fix) @ world[name]
        delta = head_world(src, "DEF-hips") - src_hips_rest
        delta.z = (mean_z - src_hips_rest.z) + (head_world(src, "DEF-hips").z - mean_z) * bob
        hips_loc = delta * K
        hips_head = rig.data.bones["hips"].head_local + hips_loc
        hips_rot = world["hips"] @ rest_world(rig, "hips").to_3x3().normalized().inverted()
        for side in "LR":
            s_hip, s_knee, s_ankle = (head_world(src, f"DEF-{b}.{side}") for b in ("thigh", "shin", "foot"))
            s_ankle_rest = head_world(src, f"DEF-foot.{side}", False)
            hip = hips_head + hips_rot @ (rig.data.bones[f"thigh.{side}"].head_local - rig.data.bones["hips"].head_local)
            ankle = rig.data.bones[f"foot.{side}"].head_local + (s_ankle - s_ankle_rest) * K
            u = (s_ankle - s_hip).normalized()
            pole = (s_knee - s_hip) - u * (s_knee - s_hip).dot(u)
            knee = solve_leg(hip, ankle, pole)
            world[f"thigh.{side}"] = aimed(f"thigh.{side}", knee - hip)
            world[f"shin.{side}"] = aimed(f"shin.{side}", ankle - knee)
            world[f"foot.{side}"] = turned(f"DEF-foot.{side}", f"foot.{side}")
        key_frame(frame, world, hips_loc)
    print("retargeted", clip, "->", target, length, "frames")

# Drop the imported library.
for o in imported:
    bpy.data.objects.remove(o, do_unlink=True)
for a in list(bpy.data.actions):
    if a.name not in CLIPS:
        bpy.data.actions.remove(a)
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.location = (0, 0, 0)
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)

bpy.ops.object.select_all(action='DESELECT')
for name in ("Body", "Rig", "attach_face", "attach_back"):
    bpy.data.objects[name].select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=True, export_yup=True,
                          export_apply=True, export_animations=True, export_animation_mode='ACTIONS',
                          export_skins=True, export_def_bones=False, export_force_sampling=True)
print("exported", OUT_GLB, [a.name for a in bpy.data.actions])
