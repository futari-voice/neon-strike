import bpy, os
bpy.ops.wm.read_factory_settings(use_empty=True)
exec(open('/home/claude/weapons_hq.py', encoding='utf-8').read())
build_all()
OUT = "/home/claude/game/assets"
scn = bpy.context.scene
vl = scn.view_layers[0]
for name in ("AR_Rifle", "Shotgun", "Sniper", "Knife"):
    r = bpy.data.objects[name]
    objs = [r] + list(r.children_recursive)
    for o in scn.objects: o.select_set(False, view_layer=vl)
    for o in objs: o.select_set(True, view_layer=vl)
    tris = sum(len(o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.loop_triangles) for o in objs if o.type == "MESH")
    bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, name + ".fbx"), use_selection=True, object_types={"MESH", "EMPTY"},
                             use_mesh_modifiers=True, mesh_smooth_type="FACE", add_leaf_bones=False,
                             bake_space_transform=True, axis_forward="-Z", axis_up="Y")
    print("saved", name, "tris", tris)
