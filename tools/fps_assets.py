# -*- coding: utf-8 -*-
# 高性能FPS用アセット自動作成スクリプト（Blender 5.x 用）
# 作るもの：アサルトライフル / ショットガン / スナイパー / ナイフ
#           スキン4種（Neon・Gold・Ice・Camo）/ マップ「夜のネオン街」
# つかい方：Blenderの「Scripting」タブ → 「Open」でこのファイルを開く → ▶（Run Script）
# 何回動かしてもOK（前に作ったものを消してから作りなおします）

import bpy, bmesh, math
from mathutils import Matrix, Vector

# ------------------------------------------------------------
# 共通の道具
# ------------------------------------------------------------
def clear_collection(name):
    c = bpy.data.collections.get(name)
    if not c:
        return
    for o in list(c.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for ch in list(c.children_recursive):
        bpy.data.collections.remove(ch)
    bpy.data.collections.remove(c)


def new_collection(name, scene):
    clear_collection(name)
    c = bpy.data.collections.new(name)
    scene.collection.children.link(c)
    return c


def principled(name, color, metal=0.0, rough=0.5, emit=None, strength=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (400, 0)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m, b


def noise_ramp(m, b, scale, socket, stops, coord="Object", constant=False):
    """ノイズ模様を色や粗さにつなぐ（迷彩・水たまり用）"""
    nt = m.node_tree
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = scale
    nz.inputs["Detail"].default_value = 2.0
    cr = nt.nodes.new("ShaderNodeValToRGB")
    if constant:
        cr.color_ramp.interpolation = "CONSTANT"
    els = cr.color_ramp.elements
    els[0].position, els[0].color = stops[0]
    els[1].position, els[1].color = stops[1]
    for pos, col in stops[2:]:
        e = els.new(pos)
        e.color = col
    nt.links.new(tc.outputs[coord], nz.inputs["Vector"])
    nt.links.new(nz.outputs["Fac"], cr.inputs["Fac"])
    nt.links.new(cr.outputs["Color"], b.inputs[socket])


class Ctx:
    def __init__(self, col, root):
        self.col = col
        self.root = root


def new_root(name, col, loc):
    root = bpy.data.objects.new(name, None)
    col.objects.link(root)
    root.location = loc
    root.empty_display_size = 0.1
    return Ctx(col, root)


def _obj(name, bm, ctx, loc, rot, mat, bevel):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    ctx.col.objects.link(o)
    o.parent = ctx.root
    o.location = loc
    o.rotation_euler = rot
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    try:
        me.set_sharp_from_angle(angle=math.radians(30))
    except Exception:
        for p in me.polygons:
            p.use_smooth = False
    if bevel:
        bv = o.modifiers.new("Bevel", "BEVEL")
        bv.width = bevel
        bv.segments = 3
        bv.limit_method = "ANGLE"
        try:
            bv.harden_normals = True
        except Exception:
            pass
    return o


def box(name, size, loc, mat, ctx, rotY=0, bevel=0.003, rotX=0, rotZ=0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    rot = (math.radians(rotX), math.radians(rotY), math.radians(rotZ))
    return _obj(name, bm, ctx, loc, rot, mat, bevel)


def cyl(name, r, length, loc, mat, ctx, axis="X", verts=32, bevel=0.0015, r2=None):
    """r = -X（または下）側の半径、r2 = +X（または上）側の半径"""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts,
                          radius1=r, radius2=r if r2 is None else r2, depth=length)
    if axis == "X":
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "Y"), verts=bm.verts)
    elif axis == "Y":
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(-90), 3, "X"), verts=bm.verts)
    return _obj(name, bm, ctx, loc, (0, 0, 0), mat, bevel)


def prism(name, pts, thick, loc, mat, ctx, bevel=0.0008):
    """横から見た形（x,z の点）を、厚みthickでおし出す（ナイフの刃用）"""
    bm = bmesh.new()
    f = [bm.verts.new((x, thick / 2, z)) for x, z in pts]
    b = [bm.verts.new((x, -thick / 2, z)) for x, z in pts]
    n = len(pts)
    bm.faces.new(f)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((f[i], b[i], b[j], f[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj(name, bm, ctx, loc, (0, 0, 0), mat, bevel)


def label(text, loc, ctx, size=0.07):
    cu = bpy.data.curves.new("Label_" + text, type="FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    o = bpy.data.objects.new("Label_" + text, cu)
    ctx.col.objects.link(o)
    o.location = loc
    o.rotation_euler = (math.radians(90), 0, 0)
    o.data.materials.append(principled("Label_White", (0.9, 0.9, 0.9), 0, 0.5)[0])
    return o


# ------------------------------------------------------------
# スキン（武器の見た目セット）
# ------------------------------------------------------------
SKINS = {
    "Default": dict(metal=((0.06, 0.065, 0.07), 1.0, 0.32), poly=((0.025, 0.027, 0.03), 0.0, 0.55),
                    accent=((0.22, 0.24, 0.26), 0.6, 0.4), blade=((0.62, 0.64, 0.67), 1.0, 0.18),
                    glow=(0.0, 0.85, 1.0)),
    "Neon":    dict(metal=((0.02, 0.02, 0.025), 1.0, 0.2), poly=((0.01, 0.01, 0.015), 0.0, 0.25),
                    accent=((0.6, 0.02, 0.4), 0.3, 0.3), blade=((0.05, 0.05, 0.06), 1.0, 0.15),
                    glow=(1.0, 0.1, 0.7)),
    "Gold":    dict(metal=((1.0, 0.72, 0.3), 1.0, 0.22), poly=((0.03, 0.025, 0.02), 0.0, 0.45),
                    accent=((1.0, 0.72, 0.3), 1.0, 0.22), blade=((1.0, 0.78, 0.4), 1.0, 0.15),
                    glow=(1.0, 0.6, 0.15)),
    "Ice":     dict(metal=((0.75, 0.85, 0.95), 1.0, 0.25), poly=((0.85, 0.9, 0.95), 0.0, 0.35),
                    accent=((0.4, 0.7, 1.0), 0.2, 0.2), blade=((0.8, 0.9, 1.0), 1.0, 0.1),
                    glow=(0.5, 0.85, 1.0)),
    "Camo":    dict(metal=((0.08, 0.08, 0.07), 1.0, 0.4), poly="CAMO",
                    accent=((0.35, 0.3, 0.2), 0.0, 0.6), blade=((0.3, 0.3, 0.28), 1.0, 0.35),
                    glow=(0.4, 1.0, 0.3)),
}


def skin_mats(s):
    d = SKINS[s]
    out = {}
    for k in ("metal", "accent", "blade"):
        c, m, r = d[k]
        out[k] = principled(f"Skin_{s}_{k}", c, m, r)[0]
    if d["poly"] == "CAMO":
        m, b = principled(f"Skin_{s}_poly", (0.09, 0.11, 0.06), 0.0, 0.6)
        noise_ramp(m, b, 18.0, "Base Color",
                   [(0.0, (0.09, 0.11, 0.06, 1)), (0.45, (0.2, 0.17, 0.1, 1)), (0.58, (0.03, 0.04, 0.03, 1))],
                   constant=True)
        out["poly"] = m
    else:
        c, mt, r = d["poly"]
        out["poly"] = principled(f"Skin_{s}_poly", c, mt, r)[0]
    g = d["glow"]
    out["glow"] = principled(f"Skin_{s}_glow", tuple(x * 0.7 for x in g), 0, 0.3, emit=g, strength=6)[0]
    out["lens"] = principled("Weapon_Lens", (0.02, 0.1, 0.12), 0, 0.05)[0]
    out["shell"] = principled("Weapon_ShellRed", (0.6, 0.05, 0.04), 0, 0.4)[0]
    return out


# ------------------------------------------------------------
# 武器（長さはだいたい本物と同じメートル単位）
# ------------------------------------------------------------
def build_ar(ctx, M, p):
    box(p + "Receiver", (0.36, 0.06, 0.09), (0, 0, 0), M["metal"], ctx)
    box(p + "Rail", (0.34, 0.032, 0.014), (0.02, 0, 0.052), M["metal"], ctx, bevel=0.002)
    for i in range(14):
        box(f"{p}RailTooth{i}", (0.008, 0.036, 0.008), (-0.14 + i * 0.024, 0, 0.062), M["metal"], ctx, bevel=0.001)
    box(p + "Handguard", (0.27, 0.068, 0.072), (0.31, 0, 0.004), M["poly"], ctx)
    box(p + "GlowL", (0.2, 0.002, 0.008), (0.31, 0.0345, 0.012), M["glow"], ctx, bevel=0)
    box(p + "GlowR", (0.2, 0.002, 0.008), (0.31, -0.0345, 0.012), M["glow"], ctx, bevel=0)
    cyl(p + "Barrel", 0.012, 0.24, (0.56, 0, 0.01), M["metal"], ctx)
    cyl(p + "Muzzle", 0.019, 0.07, (0.70, 0, 0.01), M["metal"], ctx, verts=8, bevel=0.002)
    box(p + "StockTube", (0.12, 0.03, 0.03), (-0.24, 0, 0.01), M["metal"], ctx)
    box(p + "Stock", (0.16, 0.05, 0.08), (-0.34, 0, -0.01), M["poly"], ctx)
    box(p + "ButtPad", (0.02, 0.056, 0.13), (-0.43, 0, -0.02), M["accent"], ctx, bevel=0.005)
    box(p + "Grip", (0.045, 0.044, 0.12), (-0.085, 0, -0.095), M["poly"], ctx, rotY=-18, bevel=0.006)
    box(p + "Mag", (0.055, 0.034, 0.17), (0.075, 0, -0.12), M["accent"], ctx, rotY=12, bevel=0.004)
    box(p + "TriggerGuard", (0.07, 0.012, 0.006), (-0.025, 0, -0.075), M["metal"], ctx, bevel=0.001)
    box(p + "Trigger", (0.006, 0.006, 0.025), (-0.03, 0, -0.058), M["metal"], ctx, rotY=10, bevel=0.001)
    box(p + "OpticMount", (0.05, 0.03, 0.02), (0.02, 0, 0.075), M["metal"], ctx)
    cyl(p + "OpticBody", 0.022, 0.13, (0.02, 0, 0.098), M["metal"], ctx)
    cyl(p + "OpticFront", 0.026, 0.03, (0.095, 0, 0.098), M["metal"], ctx)
    cyl(p + "OpticLens", 0.023, 0.004, (0.111, 0, 0.098), M["lens"], ctx, bevel=0)


def build_shotgun(ctx, M, p):
    box(p + "Receiver", (0.24, 0.055, 0.08), (0, 0, 0), M["metal"], ctx)
    box(p + "GlowL", (0.16, 0.002, 0.006), (0, 0.0285, 0.01), M["glow"], ctx, bevel=0)
    box(p + "GlowR", (0.16, 0.002, 0.006), (0, -0.0285, 0.01), M["glow"], ctx, bevel=0)
    cyl(p + "Barrel", 0.015, 0.52, (0.38, 0, 0.02), M["metal"], ctx)
    cyl(p + "Bead", 0.003, 0.006, (0.635, 0, 0.037), M["glow"], ctx, axis="Z", verts=12, bevel=0)
    cyl(p + "TubeMag", 0.013, 0.44, (0.34, 0, -0.014), M["metal"], ctx)
    cyl(p + "TubeCap", 0.015, 0.02, (0.57, 0, -0.014), M["metal"], ctx)
    box(p + "Pump", (0.17, 0.062, 0.052), (0.29, 0, -0.012), M["poly"], ctx, bevel=0.008)
    for i in range(6):
        box(f"{p}PumpGroove{i}", (0.006, 0.064, 0.04), (0.23 + i * 0.024, 0, -0.012), M["accent"], ctx, bevel=0.001)
    box(p + "Stock", (0.32, 0.046, 0.075), (-0.27, 0, -0.035), M["poly"], ctx, rotY=7, bevel=0.008)
    box(p + "ButtPad", (0.022, 0.05, 0.11), (-0.435, 0, -0.055), M["accent"], ctx, rotY=7, bevel=0.005)
    box(p + "Grip", (0.045, 0.044, 0.11), (-0.09, 0, -0.08), M["poly"], ctx, rotY=-20, bevel=0.006)
    box(p + "TriggerGuard", (0.065, 0.012, 0.006), (-0.02, 0, -0.06), M["metal"], ctx, bevel=0.001)
    box(p + "Trigger", (0.006, 0.006, 0.022), (-0.025, 0, -0.047), M["metal"], ctx, rotY=10, bevel=0.001)
    box(p + "ShellHolder", (0.09, 0.004, 0.035), (-0.02, 0.0295, -0.005), M["accent"], ctx, bevel=0.001)
    for i in range(4):
        cyl(f"{p}Shell{i}", 0.009, 0.03, (-0.05 + i * 0.02, 0.036, -0.005), M["shell"], ctx, axis="Z", verts=16)


def build_sniper(ctx, M, p):
    box(p + "Receiver", (0.3, 0.06, 0.08), (0, 0, 0), M["metal"], ctx)
    box(p + "Handguard", (0.36, 0.07, 0.07), (0.33, 0, 0.0), M["poly"], ctx, bevel=0.006)
    box(p + "GlowL", (0.28, 0.002, 0.006), (0.33, 0.0355, 0.012), M["glow"], ctx, bevel=0)
    box(p + "GlowR", (0.28, 0.002, 0.006), (0.33, -0.0355, 0.012), M["glow"], ctx, bevel=0)
    cyl(p + "Barrel", 0.013, 0.6, (0.7, 0, 0.005), M["metal"], ctx)
    cyl(p + "Brake", 0.022, 0.09, (1.04, 0, 0.005), M["metal"], ctx, verts=8, bevel=0.002)
    for i in range(3):
        box(f"{p}BrakePort{i}", (0.008, 0.046, 0.012), (1.018 + i * 0.022, 0, 0.005), M["poly"], ctx, bevel=0)
    # スコープ
    box(p + "Rail", (0.3, 0.03, 0.014), (0.03, 0, 0.047), M["metal"], ctx, bevel=0.002)
    box(p + "Ring1", (0.025, 0.04, 0.05), (-0.04, 0, 0.078), M["metal"], ctx)
    box(p + "Ring2", (0.025, 0.04, 0.05), (0.1, 0, 0.078), M["metal"], ctx)
    cyl(p + "ScopeTube", 0.017, 0.27, (0.03, 0, 0.105), M["metal"], ctx)
    cyl(p + "ScopeBellFront", 0.017, 0.09, (0.2, 0, 0.105), M["metal"], ctx, r2=0.03)
    cyl(p + "ScopeCapFront", 0.03, 0.03, (0.26, 0, 0.105), M["metal"], ctx)
    cyl(p + "ScopeLensFront", 0.027, 0.004, (0.277, 0, 0.105), M["lens"], ctx, bevel=0)
    cyl(p + "ScopeBellRear", 0.024, 0.07, (-0.135, 0, 0.105), M["metal"], ctx, r2=0.017)
    cyl(p + "ScopeLensRear", 0.022, 0.004, (-0.172, 0, 0.105), M["lens"], ctx, bevel=0)
    cyl(p + "TurretTop", 0.012, 0.022, (0.03, 0, 0.13), M["accent"], ctx, axis="Z")
    cyl(p + "TurretSide", 0.012, 0.022, (0.03, 0.027, 0.105), M["accent"], ctx, axis="Y")
    # ボルト・マガジン・グリップ・ストック
    cyl(p + "BoltArm", 0.005, 0.05, (-0.06, 0.045, 0.02), M["metal"], ctx, axis="Y")
    cyl(p + "BoltKnob", 0.011, 0.02, (-0.06, 0.075, 0.02), M["accent"], ctx, axis="Y")
    box(p + "Mag", (0.07, 0.04, 0.07), (0.05, 0, -0.07), M["accent"], ctx, bevel=0.004)
    box(p + "Grip", (0.045, 0.044, 0.12), (-0.1, 0, -0.095), M["poly"], ctx, rotY=-18, bevel=0.006)
    box(p + "TriggerGuard", (0.07, 0.012, 0.006), (-0.04, 0, -0.07), M["metal"], ctx, bevel=0.001)
    box(p + "Stock", (0.34, 0.05, 0.09), (-0.33, 0, -0.015), M["poly"], ctx, bevel=0.008)
    box(p + "CheekRest", (0.14, 0.045, 0.03), (-0.3, 0, 0.045), M["accent"], ctx, bevel=0.006)
    box(p + "ButtPad", (0.022, 0.056, 0.13), (-0.51, 0, -0.02), M["accent"], ctx, bevel=0.005)
    cyl(p + "BipodL", 0.006, 0.2, (0.42, 0.02, -0.05), M["metal"], ctx, verts=12)
    cyl(p + "BipodR", 0.006, 0.2, (0.42, -0.02, -0.05), M["metal"], ctx, verts=12)


def build_knife(ctx, M, p):
    blade = [(0.0, 0.015), (0.12, 0.015), (0.175, 0.0), (0.19, -0.006), (0.16, -0.017), (0.0, -0.017)]
    prism(p + "Blade", blade, 0.004, (0, 0, 0), M["blade"], ctx)
    box(p + "BladeGlow", (0.1, 0.0045, 0.003), (0.07, 0, 0.005), M["glow"], ctx, bevel=0)
    box(p + "Guard", (0.012, 0.03, 0.05), (-0.006, 0, -0.001), M["metal"], ctx, bevel=0.002)
    box(p + "Handle", (0.11, 0.026, 0.032), (-0.067, 0, -0.001), M["poly"], ctx, bevel=0.008)
    for i in range(4):
        box(f"{p}Ring{i}", (0.004, 0.028, 0.034), (-0.03 - i * 0.022, 0, -0.001), M["accent"], ctx, bevel=0.001)
    box(p + "Pommel", (0.016, 0.028, 0.036), (-0.128, 0, -0.001), M["metal"], ctx, bevel=0.003)


# ------------------------------------------------------------
# 武器シーン（ぶき置き場）
# ------------------------------------------------------------
map_name = "Map_NeonCity"
ws = next((s for s in bpy.data.scenes if s.name != map_name), None) or bpy.data.scenes.new("Scene")
win = bpy.context.window
if win and win.scene.name == map_name:
    win.scene = ws

# 前に作ったものをけす
old = bpy.data.objects.get("Cube")
if old and old.type == "MESH" and len(old.data.vertices) == 8:
    bpy.data.objects.remove(old, do_unlink=True)
for n in ("Weapon_AR", "FPS_Weapons", "FPS_Skins"):
    clear_collection(n)

wcol = new_collection("FPS_Weapons", ws)
D = skin_mats("Default")
for name, fn, z in (("Sniper", build_sniper, 0.9), ("AR_Rifle", build_ar, 0.55),
                    ("Shotgun", build_shotgun, 0.2), ("Knife", build_knife, -0.1)):
    ctx = new_root(name, wcol, (0, 0, z))
    fn(ctx, D, name + "_")
    label(name, (0.25, -0.1, z - 0.2), ctx)

scol = new_collection("FPS_Skins", ws)
for name, z in (("Neon", 0.9), ("Gold", 0.6), ("Ice", 0.3), ("Camo", 0.0)):
    ctx = new_root("Skin_" + name, scol, (1.9, 0, z))
    build_ar(ctx, skin_mats(name), f"AR_{name}_")
    lb = label(name + " skin", (2.95, -0.1, z - 0.02), ctx, size=0.06)
    lb.data.align_x = "LEFT"

# 武器を見るためのライトとカメラ
for n in ("WS_KeyLight", "WS_RimLight"):
    o = bpy.data.objects.get(n)
    if o:
        bpy.data.objects.remove(o, do_unlink=True)
for n, loc, power, color in (("WS_KeyLight", (0.9, -2.5, 2.2), 400, (1, 0.97, 0.93)),
                             ("WS_RimLight", (1.0, 2.5, 1.5), 250, (0.6, 0.8, 1.0))):
    ld = bpy.data.lights.new(n, type="AREA")
    ld.energy = power
    ld.size = 2.0
    ld.color = color
    lo = bpy.data.objects.new(n, ld)
    wcol.objects.link(lo)
    lo.location = loc
    lo.rotation_euler = (Vector((0.9, 0, 0.4)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

wworld = bpy.data.worlds.get("WeaponStudio") or bpy.data.worlds.new("WeaponStudio")
wworld.use_nodes = True
wbg = wworld.node_tree.nodes.get("Background")
if wbg:
    wbg.inputs["Color"].default_value = (0.03, 0.035, 0.045, 1)
    wbg.inputs["Strength"].default_value = 1.0
ws.world = wworld

cam = ws.camera
if cam is None:
    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    ws.collection.objects.link(cam)
    ws.camera = cam
cam.location = (1.25, -4.0, 0.42)
cam.rotation_euler = (math.radians(90), 0, 0)
cam.data.type = "ORTHO"
cam.data.ortho_scale = 4.3

# ------------------------------------------------------------
# マップ「夜のネオン街」（5対5むけ・たて約90m×よこ約60m）
# ------------------------------------------------------------
clear_collection("Map_NeonCity_Objects")
old_scene = bpy.data.scenes.get(map_name)
if old_scene:
    bpy.data.scenes.remove(old_scene)
ms = bpy.data.scenes.new(map_name)
ms.render.engine = ws.render.engine
try:
    ms.eevee.use_raytracing = True
except Exception:
    pass
mcol = bpy.data.collections.new("Map_NeonCity_Objects")
ms.collection.children.link(mcol)
mctx = new_root("Map_Root", mcol, (0, 0, 0))

# 空（夜）
world = bpy.data.worlds.get("NeonNight") or bpy.data.worlds.new("NeonNight")
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
if bg:
    bg.inputs["Color"].default_value = (0.005, 0.007, 0.02, 1)
    bg.inputs["Strength"].default_value = 2.0
ms.world = world

# 材料
asph, asph_b = principled("Map_WetAsphalt", (0.02, 0.02, 0.025), 0, 0.3)
noise_ramp(asph, asph_b, 0.08, "Roughness", [(0.35, (0.04, 0.04, 0.04, 1)), (0.6, (0.6, 0.6, 0.6, 1))])
concrete = principled("Map_Concrete", (0.08, 0.08, 0.09), 0, 0.8)[0]
sidewalk = principled("Map_Sidewalk", (0.13, 0.13, 0.14), 0, 0.6)[0]
paint = principled("Map_Paint", (0.7, 0.7, 0.65), 0, 0.5)[0]
win_warm = principled("Map_WindowWarm", (0.3, 0.2, 0.1), 0, 0.3, emit=(1.0, 0.7, 0.35), strength=3)[0]
win_cool = principled("Map_WindowCool", (0.1, 0.2, 0.3), 0, 0.3, emit=(0.4, 0.7, 1.0), strength=3)[0]
win_dark = principled("Map_WindowDark", (0.02, 0.03, 0.04), 0.2, 0.1)[0]
neon_pink = principled("Map_NeonPink", (1, 0.1, 0.6), 0, 0.3, emit=(1, 0.1, 0.6), strength=12)[0]
neon_cyan = principled("Map_NeonCyan", (0, 0.9, 1), 0, 0.3, emit=(0, 0.9, 1), strength=12)[0]
spawn_blue = principled("Map_SpawnBlue", (0.02, 0.05, 0.15), 0, 0.4, emit=(0.1, 0.3, 1), strength=1.5)[0]
spawn_red = principled("Map_SpawnRed", (0.15, 0.02, 0.02), 0, 0.4, emit=(1, 0.1, 0.1), strength=1.5)[0]
crate_m = principled("Map_CrateMetal", (0.12, 0.17, 0.1), 0.6, 0.45)[0]
barrier_m = principled("Map_Barrier", (0.3, 0.3, 0.28), 0, 0.7)[0]
pole_m = principled("Map_Pole", (0.05, 0.05, 0.055), 1, 0.4)[0]
lamp_m = principled("Map_LampHead", (1, 0.8, 0.5), 0, 0.3, emit=(1, 0.75, 0.45), strength=20)[0]

# 地面・道路の線・歩道
box("Ground", (96, 64, 0.2), (0, 0, -0.1), asph, mctx, bevel=0)
for x in range(-30, 31, 6):
    box(f"LaneDash_{x}", (3, 0.15, 0.01), (x, 0, 0.005), paint, mctx, bevel=0)
box("SidewalkN", (90, 3, 0.15), (0, 22.5, 0.075), sidewalk, mctx, bevel=0.02)
box("SidewalkS", (90, 3, 0.15), (0, -22.5, 0.075), sidewalk, mctx, bevel=0.02)

# スタート地点（青チーム・赤チーム）
box("Spawn_Blue", (8, 20, 0.04), (-38, 0, 0.02), spawn_blue, mctx, bevel=0)
box("Spawn_Red", (8, 20, 0.04), (38, 0, 0.02), spawn_red, mctx, bevel=0)

# たてもの
bi = 0


def building(name, cx, cy, sx, sy, h, faces):
    """faces = 窓をつける面のリスト（'+y','-y','+x','-x'）"""
    global bi
    box(name, (sx, sy, h), (cx, cy, h / 2), concrete, mctx, bevel=0)
    rows = int((h - 2.5) // 3)
    for r in range(rows):
        z = 2.8 + r * 3
        k = (bi + r) % 3
        m = (win_warm, win_cool, win_dark)[k]
        for f in faces:
            if f in ("+y", "-y"):
                y = cy + (sy / 2 + 0.03) * (1 if f == "+y" else -1)
                box(f"{name}_Win{r}{f}", (sx * 0.8, 0.05, 0.7), (cx, y, z), m, mctx, bevel=0)
            else:
                x = cx + (sx / 2 + 0.03) * (1 if f == "+x" else -1)
                for s in (-1, 0, 1):
                    box(f"{name}_Win{r}{f}{s}", (0.05, sy * 0.25, 0.7), (x, cy + s * sy * 0.3, z), m, mctx, bevel=0)
    bi += 1


for i, (x, w, h) in enumerate([(-38, 12, 18), (-24, 14, 24), (-9, 12, 14), (5, 14, 28), (20, 12, 16), (35, 14, 22)]):
    building(f"BldgN{i}", x, 27, w, 6, h, ["-y"])
for i, (x, w, h) in enumerate([(-37, 14, 20), (-22, 12, 15), (-8, 14, 26), (7, 12, 18), (22, 14, 24), (37, 12, 14)]):
    building(f"BldgS{i}", x, -27, w, 6, h, ["+y"])
building("BldgW", -47, 0, 6, 48, 16, ["+x"])
building("BldgE", 47, 0, 6, 48, 16, ["-x"])
for i, (x, w, h) in enumerate([(-18, 16, 8), (0, 10, 12), (18, 16, 9)]):
    building(f"BlockN{i}", x, 7.5, w, 7, h, ["+y", "-y"])
for i, (x, w, h) in enumerate([(-18, 16, 10), (0, 10, 7), (18, 16, 8)]):
    building(f"BlockS{i}", x, -7.5, w, 7, h, ["+y", "-y"])

# ネオン看板
for n, size, loc, m in (("NeonSign1", (0.6, 0.2, 3.0), (-24, 23.8, 6), neon_pink),
                        ("NeonSign2", (4.0, 0.2, 0.8), (5, 23.8, 7), neon_cyan),
                        ("NeonSign3", (0.6, 0.2, 3.0), (-8, -23.8, 6), neon_cyan),
                        ("NeonSign4", (4.0, 0.2, 0.8), (22, -23.8, 5), neon_pink),
                        ("NeonSign5", (3.0, 0.15, 0.5), (0, 11.15, 4), neon_pink),
                        ("NeonSign6", (3.0, 0.15, 0.5), (0, -11.15, 4), neon_cyan)):
    box(n, size, loc, m, mctx, bevel=0)

# かくれる物（木箱・コンクリートのかべ）
for i, (x, y, rz, s, zb) in enumerate([(-26, -17, 0, 1.2, 0), (-26, -17, 15, 1.2, 1.2), (-12, 17, 0, 1.2, 0),
                                        (12, -17, 30, 1.2, 0), (26, 17, 0, 1.2, 0), (26, 17, 20, 1.2, 1.2),
                                        (-30, 1.5, 0, 1.2, 0), (30, -1.5, 0, 1.2, 0), (0, -19, 45, 1.2, 0),
                                        (0, 19, 45, 1.2, 0)]):
    box(f"Crate{i}", (s, s, s), (x, y, zb + s / 2), crate_m, mctx, rotZ=rz, bevel=0.04)
for i, (x, y, rz) in enumerate([(-20, 0, 90), (20, 0, 90), (-6, -2, 0), (6, 2, 0),
                                (-34, -14, 0), (34, 14, 0), (-34, 14, 0), (34, -14, 0)]):
    box(f"Barrier{i}", (2.4, 0.6, 1.0), (x, y, 0.5), barrier_m, mctx, rotZ=rz, bevel=0.05)

# 街灯
for x in (-30, -10, 10, 30):
    for side in (1, -1):
        y = 22 * side
        d = -side  # 道のほうへ
        cyl(f"LampPole_{x}_{side}", 0.08, 5.0, (x, y, 2.5), pole_m, mctx, axis="Z", verts=12, bevel=0)
        box(f"LampArm_{x}_{side}", (0.1, 1.3, 0.1), (x, y + d * 0.6, 5.0), pole_m, mctx, bevel=0)
        box(f"LampHead_{x}_{side}", (0.4, 0.6, 0.12), (x, y + d * 1.2, 4.95), lamp_m, mctx, bevel=0)
        ld = bpy.data.lights.new(f"LampLight_{x}_{side}", type="POINT")
        ld.energy = 900
        ld.color = (1.0, 0.75, 0.45)
        ld.shadow_soft_size = 0.3
        lo = bpy.data.objects.new(f"LampLight_{x}_{side}", ld)
        mcol.objects.link(lo)
        lo.location = (x, y + d * 1.2, 4.7)

# 月明かり
sd = bpy.data.lights.new("Moon", type="SUN")
sd.energy = 1.5
sd.color = (0.6, 0.7, 1.0)
so = bpy.data.objects.new("Moon", sd)
mcol.objects.link(so)
so.rotation_euler = (math.radians(50), math.radians(10), math.radians(-30))


def add_cam(name, loc, target, lens):
    c = bpy.data.objects.new(name, bpy.data.cameras.new(name))
    mcol.objects.link(c)
    c.location = loc
    c.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    c.data.lens = lens
    c.data.clip_end = 300
    return c


ms.camera = add_cam("Cam_Overview", (0, -40, 88), (0, 2, 0), 30)
add_cam("Cam_Player", (-36, 0, 1.7), (0, 0, 1.7), 24)

print("できた！ 武器:", len(wcol.all_objects), "スキン:", len(scol.all_objects), "マップ:", len(mcol.all_objects))
