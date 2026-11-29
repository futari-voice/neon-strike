import bpy, bmesh, os, math
from mathutils import Vector

OUT = "/home/claude/game/assets"
os.makedirs(OUT, exist_ok=True)
exec(open("/home/claude/fps_assets.py", encoding="utf-8").read())

ws = bpy.data.scenes["Scene"]

# ラベル（文字）はいらない
for o in list(bpy.data.objects):
    if o.type == "FONT":
        bpy.data.objects.remove(o, do_unlink=True)

# ---- ロボット兵（敵・味方）----
bcol = new_collection("FPS_Bot", ws)
bctx = new_root("Bot", bcol, (0, 0, 0))
armor = principled("Bot_armor", (0.05, 0.055, 0.06), 0.7, 0.35)[0]
team = principled("Bot_team", (0.1, 0.3, 1.0), 0.2, 0.4)[0]
glow = principled("Bot_glow", (0.2, 0.6, 1.0), 0, 0.3, emit=(0.2, 0.7, 1.0), strength=8)[0]
joint = principled("Bot_joint", (0.015, 0.015, 0.02), 0.5, 0.5)[0]


def part(name, size, pivot, offset, mat, bevel=0.02):
    """pivot = 回転の中心（関節）、offset = 中心からのずれ"""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(offset), verts=bm.verts)
    return _obj(name, bm, bctx, pivot, (0, 0, 0), mat, bevel)


body = part("Bot_Torso", (0.5, 0.3, 0.55), (0, 0, 0.95), (0, 0, 0.3), armor)
part("Bot_Chest", (0.42, 0.04, 0.3), (0, 0.16, 1.32), (0, 0, 0), team, 0.01)
part("Bot_Belt", (0.46, 0.28, 0.08), (0, 0, 0.95), (0, 0, 0.02), team, 0.01)
part("Bot_Pack", (0.36, 0.16, 0.4), (0, -0.22, 1.25), (0, 0, 0), joint)
part("Bot_PackGlow", (0.04, 0.17, 0.3), (0.12, -0.22, 1.25), (0, 0, 0), glow, 0)
part("Bot_Head", (0.28, 0.28, 0.28), (0, 0, 1.52), (0, 0, 0.16), armor, 0.04)
part("Bot_Visor", (0.24, 0.03, 0.07), (0, 0.145, 1.69), (0, 0, 0), glow, 0.005)
part("Bot_LegL", (0.17, 0.2, 0.9), (0.12, 0, 0.95), (0, 0, -0.45), joint)
part("Bot_LegR", (0.17, 0.2, 0.9), (-0.12, 0, 0.95), (0, 0, -0.45), joint)
part("Bot_ShinGuardL", (0.15, 0.05, 0.35), (0.12, 0.11, 0.3), (0, 0, 0), team, 0.01)
part("Bot_ShinGuardR", (0.15, 0.05, 0.35), (-0.12, 0.11, 0.3), (0, 0, 0), team, 0.01)
part("Bot_ArmL", (0.13, 0.15, 0.6), (0.33, 0, 1.45), (0, 0, -0.28), armor)
part("Bot_ArmR", (0.13, 0.15, 0.6), (-0.33, 0, 1.45), (0, 0, -0.28), armor)
part("Bot_ShoulderL", (0.18, 0.22, 0.12), (0.33, 0, 1.47), (0, 0, 0), team, 0.02)
part("Bot_ShoulderR", (0.18, 0.22, 0.12), (-0.33, 0, 1.47), (0, 0, 0), team, 0.02)

# ---- glb 書き出し ----
def export_glb(objs, path, scene):
    vl = scene.view_layers[0]
    with bpy.context.temp_override(scene=scene, view_layer=vl):
        for o in scene.objects:
            o.select_set(False, view_layer=vl)
        for o in objs:
            o.select_set(True, view_layer=vl)
        bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH", "EMPTY"},
                                 use_mesh_modifiers=True, mesh_smooth_type="FACE", add_leaf_bones=False,
                                 bake_space_transform=True, axis_forward="-Z", axis_up="Y")
    print("saved", os.path.basename(path))


def tree(r):
    return [r] + list(r.children_recursive)


for name in ("AR_Rifle", "Shotgun", "Sniper", "Knife", "Bot"):
    r = bpy.data.objects[name]
    old = r.location.copy()
    r.location = (0, 0, 0)
    export_glb(tree(r), os.path.join(OUT, f"{name}.fbx"), ws)
    r.location = old

mcol = bpy.data.collections["Map_NeonCity_Objects"]
ws.collection.children.link(mcol)
export_glb([o for o in tree(bpy.data.objects["Map_Root"]) if o.type in ("MESH", "EMPTY")],
           os.path.join(OUT, "Map_NeonCity.fbx"), ws)
ws.collection.children.unlink(mcol)
print("ALL DONE")
