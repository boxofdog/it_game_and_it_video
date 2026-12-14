"""Temporary (render-style trial): a low-poly, flat-shaded copy of a rigged
character, for the render style swapper (scripts/debug/render_style_swapper.gd).
  python make_lowpoly.py -- <rigged.blend> <out.glb> <ratio, e.g. 0.08>"""
import bpy, sys
src, out, ratio = sys.argv[sys.argv.index("--")+1:]
bpy.ops.wm.open_mainfile(filepath=src)
body = bpy.data.objects["Body"]
bpy.context.view_layer.objects.active = body
d = body.modifiers.new("Low", 'DECIMATE'); d.ratio = float(ratio)
while body.modifiers[0].name != "Low":
    bpy.ops.object.modifier_move_up(modifier="Low")
bpy.ops.object.modifier_apply(modifier="Low")
for p in body.data.polygons: p.use_smooth = False
print("faces", len(body.data.polygons))
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects: o.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_yup=True, export_apply=True,
    export_animations=True, export_animation_mode='ACTIONS', export_skins=True, export_def_bones=False, export_force_sampling=True)
