# -*- coding: utf-8 -*-
# 高クオリティ武器モデル（Blender 5.x / bpy）
# 横から見た形を切りぬいて厚みをつけ、穴・みぞはブーリアンで掘る。角はベベルで丸める。
import bpy, bmesh, math
from mathutils import Vector, Matrix

SCN = bpy.context.scene


# ------------------------------------------------------------ 材質
def principled(name, color, metal=0.0, rough=0.5, emit=None, strength=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m


M = {
    "metal": principled("W_metal", (0.045, 0.047, 0.05), 1.0, 0.33),
    "poly": principled("W_poly", (0.028, 0.029, 0.031), 0.0, 0.62),
    "accent": principled("W_accent", (0.33, 0.27, 0.19), 0.0, 0.55),
    "blade": principled("W_blade", (0.62, 0.64, 0.67), 1.0, 0.16),
    "glow": principled("W_glow", (0.0, 0.6, 0.7), 0.0, 0.3, emit=(0.0, 0.85, 1.0), strength=6),
    "rubber": principled("W_rubber", (0.012, 0.012, 0.013), 0.0, 0.92),
    "brass": principled("W_brass", (0.85, 0.58, 0.25), 1.0, 0.28),
    "dark": principled("W_dark", (0.006, 0.006, 0.007), 0.3, 0.5),
    "lens": principled("Weapon_Lens", (0.01, 0.04, 0.06), 0.0, 0.02),
    "shell": principled("Weapon_ShellRed", (0.55, 0.04, 0.03), 0.0, 0.35),
    "reddot": principled("W_reddot", (1.0, 0.05, 0.05), 0.0, 0.3, emit=(1.0, 0.05, 0.05), strength=20),
}


# ------------------------------------------------------------ 形づくりの道具
CUR = {"col": None, "root": None}


def begin(name, loc=(0, 0, 0)):
    col = bpy.data.collections.get("HQ_" + name)
    if col:
        for o in list(col.all_objects):
            bpy.data.objects.remove(o, do_unlink=True)
    else:
        col = bpy.data.collections.new("HQ_" + name)
        SCN.collection.children.link(col)
    root = bpy.data.objects.new(name, None)
    col.objects.link(root)
    root.location = loc
    root.empty_display_size = 0.1
    CUR["col"], CUR["root"] = col, root
    return root


def rounded(pts, r, seg=3):
    """多角形の角を丸める。r は数値か、点ごとのリスト"""
    out = []
    n = len(pts)
    for i in range(n):
        p0, p1, p2 = Vector(pts[i - 1]), Vector(pts[i]), Vector(pts[(i + 1) % n])
        rr = r[i] if isinstance(r, (list, tuple)) else r
        a, b = p0 - p1, p2 - p1
        la, lb = a.length, b.length
        if rr <= 0 or la < 1e-7 or lb < 1e-7:
            out.append((p1.x, p1.y))
            continue
        a.normalize()
        b.normalize()
        ang = a.angle(b)
        if ang < 1e-3 or abs(ang - math.pi) < 1e-3:
            out.append((p1.x, p1.y))
            continue
        d = min(rr / math.tan(ang / 2), la * 0.45, lb * 0.45)
        s, e = p1 + a * d, p1 + b * d
        for k in range(seg + 1):
            t = k / seg
            q = (1 - t) ** 2 * s + 2 * (1 - t) * t * p1 + t * t * e
            out.append((q.x, q.y))
    return out


def _finish(name, bm, mat, bevel, segs=2, loc=(0, 0, 0), rot=(0, 0, 0)):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    CUR["col"].objects.link(o)
    o.parent = CUR["root"]
    o.location = loc
    o.rotation_euler = rot
    me.materials.append(mat)
    o["bevel"] = (bevel, segs)
    return o


def _shade(o):
    me = o.data
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(32))
    bv, segs = o.get("bevel", (0, 0))
    segs = int(segs)
    if bv:
        m = o.modifiers.new("Bevel", "BEVEL")
        m.width = bv
        m.segments = segs
        m.limit_method = "ANGLE"
        m.angle_limit = math.radians(32)
        m.harden_normals = True
        m.miter_outer = "MITER_ARC"


def prism(name, pts, thick, mat, y=0.0, rnd=0.0, rseg=3, bevel=0.0012, segs=2):
    """横から見た形 (x,z) を Y方向に厚み thick でおし出す"""
    if rnd:
        pts = rounded(pts, rnd, rseg)
    bm = bmesh.new()
    f = [bm.verts.new((x, y + thick / 2, z)) for x, z in pts]
    b = [bm.verts.new((x, y - thick / 2, z)) for x, z in pts]
    n = len(pts)
    bm.faces.new(f)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((f[i], b[i], b[j], f[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _finish(name, bm, mat, bevel, segs)


def section(name, pts_yz, x0, x1, mat, rnd=0.0, rseg=3, bevel=0.001, segs=2):
    """正面から見た形 (y,z) を X方向（銃の前後）におし出す"""
    if rnd:
        pts_yz = rounded(pts_yz, rnd, rseg)
    bm = bmesh.new()
    a = [bm.verts.new((x0, y, z)) for y, z in pts_yz]
    b = [bm.verts.new((x1, y, z)) for y, z in pts_yz]
    n = len(pts_yz)
    bm.faces.new(a)
    bm.faces.new(list(reversed(b)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _finish(name, bm, mat, bevel, segs)


def rrect(w, h, cy=0.0, cz=0.0):
    return [(cy - w / 2, cz - h / 2), (cy + w / 2, cz - h / 2), (cy + w / 2, cz + h / 2), (cy - w / 2, cz + h / 2)]


def ngon(r, n, cz=0.0, cy=0.0, rot=0.0):
    return [(cy + r * math.cos(rot + 2 * math.pi * k / n), cz + r * math.sin(rot + 2 * math.pi * k / n)) for k in range(n)]


def tube(name, r, x0, x1, mat, z=0.0, y=0.0, verts=40, r1=None, bevel=0.0008, axis="X"):
    """筒。r=始まり側、r1=終わり側（円すいにできる）"""
    bm = bmesh.new()
    r1 = r if r1 is None else r1
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r, radius2=r1, depth=abs(x1 - x0))
    if axis == "X":
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "Y"), verts=bm.verts)
        loc = ((x0 + x1) / 2, y, z)
    elif axis == "Y":
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(-90), 3, "X"), verts=bm.verts)
        loc = (x0, (y + z) / 2 if False else y, z)
    else:
        loc = (x0, y, z)
    o = _finish(name, bm, mat, bevel, 2)
    if axis == "X":
        o.location = loc
    return o


def cyl_y(name, r, x, z, y0, y1, mat, verts=24, bevel=0.0006):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r, radius2=r, depth=abs(y1 - y0))
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(-90), 3, "X"), verts=bm.verts)
    return _finish(name, bm, mat, bevel, 2, loc=(x, (y0 + y1) / 2, z))


def cyl_z(name, r, x, y, z0, z1, mat, verts=24, bevel=0.0006, knurl=0):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r, radius2=r, depth=abs(z1 - z0))
    if knurl:
        for v in bm.verts:
            ang = math.atan2(v.co.y, v.co.x)
            k = 1.0 - 0.06 * (0.5 + 0.5 * math.cos(ang * knurl))
            v.co.x *= k
            v.co.y *= k
    return _finish(name, bm, mat, bevel, 2, loc=(x, y, (z0 + z1) / 2))


def sphere(name, r, loc, mat):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=r)
    o = _finish(name, bm, mat, 0, 0, loc=loc)
    return o


def box(name, x0, x1, y0, y1, z0, z1, mat, bevel=0.0006):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(x1 - x0, y1 - y0, z1 - z0), verts=bm.verts)
    return _finish(name, bm, mat, bevel, 2, loc=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))


def rail(name, x0, x1, z, mat, w=0.021):
    """ピカティニーレール（10mmごとの歯）"""
    bm = bmesh.new()

    def cube(xa, xb, ya, yb, za, zb):
        r = bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=(xb - xa, yb - ya, zb - za), verts=r["verts"])
        bmesh.ops.translate(bm, vec=((xa + xb) / 2, (ya + yb) / 2, (za + zb) / 2), verts=r["verts"])

    cube(x0, x1, -w * 0.38, w * 0.38, z, z + 0.004)
    n = int((x1 - x0) / 0.01)
    for i in range(n):
        xa = x0 + 0.002 + i * 0.01
        cube(xa, xa + 0.0052, -w / 2, w / 2, z + 0.0035, z + 0.0085)
    return _finish(name, bm, mat, 0.0005, 1)


def cut(target, cutters, dark=False):
    """target から cutters の形をけずる（ブーリアン）"""
    for c in cutters:
        if c.users_collection and c.users_collection[0] != SCN.collection:
            for uc in c.users_collection:
                uc.objects.unlink(c)
            SCN.collection.objects.link(c)
        c.parent = None
        c.data.materials.clear()
        c.data.materials.append(M["dark"] if dark else target.data.materials[0])
        m = target.modifiers.new("Cut", "BOOLEAN")
        m.object = c
        m.operation = "DIFFERENCE"
        try:
            m.material_mode = "TRANSFER"
        except Exception:
            pass
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(target.evaluated_get(dg))
    target.modifiers.clear()
    old = target.data
    target.data = me
    bpy.data.meshes.remove(old)
    for c in cutters:
        bpy.data.objects.remove(c, do_unlink=True)


def cutter_prism(pts, thick, y=0.0, rnd=0.0):
    o = prism("_cut", pts, thick, M["dark"], y=y, rnd=rnd, bevel=0)
    return o


def finish_all():
    for o in CUR["col"].objects:
        if o.type == "MESH":
            _shade(o)


def slot_pts(x, z, L, H, rseg=4):
    return rounded([(x - L / 2, z - H / 2), (x + L / 2, z - H / 2), (x + L / 2, z + H / 2), (x - L / 2, z + H / 2)], H / 2 - 1e-5, rseg)


def screw(name, x, z, ys, r=0.0032):
    for i, y in enumerate(ys):
        cyl_y(f"{name}{i}", r, x, z, y - 0.0012, y + 0.0012, M["metal"], verts=16, bevel=0.0004)


# ============================================================ アサルトライフル
def build_ar():
    begin("AR_Rifle")
    Z = 0.026  # 銃身の高さ
    # 上のレシーバー
    up = prism("AR_Upper", [(-0.13, 0.0), (0.17, 0.0), (0.17, 0.052), (-0.10, 0.052), (-0.13, 0.036)], 0.056, M["metal"], rnd=0.004)
    cut(up, [box("_c", 0.0, 0.058, -0.04, -0.022, 0.013, 0.032, M["dark"])], dark=True)  # 排莢口
    cut(up, [cutter_prism(slot_pts(-0.05, 0.026, 0.07, 0.012), 0.004, y=0.028)])  # 左の浅いみぞ
    # 下のレシーバー（マガジンの入り口つき）
    low = prism("AR_Lower", [(-0.125, 0.0), (0.12, 0.0), (0.12, -0.028), (0.113, -0.058), (0.034, -0.058),
                             (0.03, -0.03), (-0.085, -0.03), (-0.125, -0.024)], 0.054, M["metal"], rnd=0.004)
    cut(low, [box("_c", 0.045, 0.1, -0.02, 0.02, -0.07, -0.04, M["dark"])], dark=True)
    # グリップ（指のでこぼこつき）
    prism("AR_Grip", [(-0.04, -0.028), (-0.057, -0.098), (-0.063, -0.11), (-0.058, -0.121), (-0.063, -0.138),
                      (-0.074, -0.15), (-0.106, -0.15), (-0.111, -0.139), (-0.098, -0.09), (-0.088, -0.028)],
          0.034, M["poly"], rnd=0.006, bevel=0.004, segs=3)
    prism("AR_GripPanel", [(-0.052, -0.045), (-0.065, -0.098), (-0.07, -0.132), (-0.099, -0.136), (-0.094, -0.09), (-0.083, -0.045)],
          0.0362, M["rubber"], rnd=0.005, bevel=0.0015)
    # トリガーガード・トリガー
    tg = prism("AR_TriggerGuard", [(-0.06, -0.03), (0.004, -0.03), (0.004, -0.075), (-0.06, -0.075)], 0.012, M["metal"], rnd=0.01)
    cut(tg, [cutter_prism([(-0.05, -0.02), (-0.004, -0.02), (-0.004, -0.067), (-0.05, -0.067)], 0.05, rnd=0.008)])
    prism("AR_Trigger", [(-0.031, -0.028), (-0.025, -0.028), (-0.026, -0.045), (-0.031, -0.058), (-0.039, -0.064),
                         (-0.036, -0.055), (-0.033, -0.045)], 0.006, M["metal"], bevel=0.0008)
    # 曲がったマガジン
    fr, bk = [], []
    for i in range(10):
        s = i / 9
        z = -0.03 - s * 0.2
        fr.append((0.104 + 0.045 * s ** 1.6, z))
        bk.append((0.042 + 0.048 * s ** 1.6, z))
    prism("AR_Mag", fr + list(reversed(bk)), 0.026, M["accent"], rnd=0.003, bevel=0.0015)
    pf, pb = [], []
    for i in range(7):
        s = 0.25 + i / 6 * 0.6
        z = -0.03 - s * 0.2
        pf.append((0.104 + 0.045 * s ** 1.6 - 0.007, z))
        pb.append((0.042 + 0.048 * s ** 1.6 + 0.007, z))
    prism("AR_MagRib", pf + list(reversed(pb)), 0.0285, M["accent"], rnd=0.004, bevel=0.001)
    prism("AR_MagBase", [(0.086, -0.226), (0.156, -0.226), (0.159, -0.244), (0.083, -0.244)], 0.031, M["poly"], rnd=0.004, bevel=0.0015)
    # ハンドガード（8角形・M-LOKの穴つき）
    hg = section("AR_Handguard", ngon(0.0336, 8, cz=Z, rot=math.radians(22.5)), 0.17, 0.47, M["poly"], bevel=0.0015)
    cs = [cutter_prism(slot_pts(0.215 + i * 0.055, Z - 0.012, 0.032, 0.008), 0.1) for i in range(5)]
    cs += [box("_c", 0.2 + i * 0.055, 0.232 + i * 0.055, -0.004, 0.004, Z - 0.05, Z - 0.02, M["dark"]) for i in range(5)]
    cut(hg, cs, dark=True)
    cut(hg, [box("_c", 0.19, 0.45, 0.027, 0.04, Z + 0.006, Z + 0.011, M["dark"]),
             box("_c", 0.19, 0.45, -0.04, -0.027, Z + 0.006, Z + 0.011, M["dark"])], dark=True)
    box("AR_GlowL", 0.192, 0.448, 0.0285, 0.0300, Z + 0.0065, Z + 0.0105, M["glow"], bevel=0)
    box("AR_GlowR", 0.192, 0.448, -0.0300, -0.0285, Z + 0.0065, Z + 0.0105, M["glow"], bevel=0)
    section("AR_HGCap", ngon(0.0345, 8, cz=Z, rot=math.radians(22.5)), 0.465, 0.475, M["metal"], bevel=0.001)
    rail("AR_Rail", -0.1, 0.465, 0.052, M["metal"])
    # 銃身・ガスブロック・マズル
    tube("AR_Barrel", 0.0085, 0.47, 0.605, M["metal"], z=Z)
    section("AR_GasBlock", rrect(0.022, 0.026, cz=Z + 0.003), 0.478, 0.497, M["metal"], rnd=0.004)
    mz = section("AR_Muzzle", ngon(0.0135, 12, cz=Z), 0.6, 0.66, M["metal"], bevel=0.0012)
    cut(mz, [box("_c", 0.61 + i * 0.014, 0.618 + i * 0.014, -0.03, 0.03, Z - 0.004, Z + 0.03, M["dark"]) for i in range(3)]
        + [tube("_c", 0.005, 0.59, 0.67, M["dark"], z=Z)], dark=True)
    # ストック
    tube("AR_BufferTube", 0.0155, -0.31, -0.125, M["metal"], z=Z)
    st = prism("AR_Stock", [(-0.19, 0.046), (-0.345, 0.052), (-0.36, 0.042), (-0.362, -0.075), (-0.35, -0.086),
                            (-0.315, -0.086), (-0.26, -0.02), (-0.19, -0.008)], 0.044, M["poly"], rnd=0.008, bevel=0.003, segs=3)
    cut(st, [cutter_prism([(-0.28, 0.0), (-0.335, 0.0), (-0.338, -0.062), (-0.322, -0.062)], 0.1, rnd=0.006)])
    prism("AR_ButtPad", [(-0.36, 0.044), (-0.375, 0.046), (-0.377, -0.083), (-0.36, -0.088)], 0.048, M["rubber"], rnd=0.004, bevel=0.002)
    prism("AR_StockLever", [(-0.24, -0.012), (-0.2, -0.011), (-0.2, -0.018), (-0.24, -0.02)], 0.03, M["metal"], rnd=0.002)
    # チャージングハンドル・セレクター・ピン
    prism("AR_Charging", [(-0.158, 0.038), (-0.128, 0.038), (-0.128, 0.05), (-0.158, 0.05)], 0.07, M["metal"], rnd=0.003)
    for s, y in (("L", 0.0285), ("R", -0.0285)):
        prism("AR_Selector" + s, [(-0.07, -0.01), (-0.045, -0.006), (-0.045, -0.013), (-0.068, -0.016)], 0.003, M["metal"], y=y, rnd=0.002, bevel=0.0005)
    screw("AR_PinA", -0.112, -0.014, (0.0275, -0.0275))
    screw("AR_PinB", 0.108, -0.014, (0.0275, -0.0275))
    screw("AR_PinC", -0.038, -0.02, (0.0275, -0.0275), r=0.0025)
    screw("AR_PinD", -0.018, -0.02, (0.0275, -0.0275), r=0.0025)
    cyl_y("AR_MagRelease", 0.0045, 0.025, -0.02, -0.031, -0.026, M["metal"])
    # 折りたたみサイト
    prism("AR_RearSight", [(-0.098, 0.0605), (-0.07, 0.0605), (-0.071, 0.071), (-0.096, 0.075)], 0.02, M["metal"], rnd=0.002)
    prism("AR_FrontSight", [(0.428, 0.0605), (0.458, 0.0605), (0.456, 0.074), (0.432, 0.07)], 0.02, M["metal"], rnd=0.002)
    # ドットサイト
    prism("AR_DotBase", [(-0.026, 0.06), (0.056, 0.06), (0.05, 0.073), (-0.02, 0.073)], 0.03, M["metal"], rnd=0.003)
    hood = section("AR_DotHood", rrect(0.038, 0.042, cz=0.093), -0.018, 0.048, M["metal"], rnd=0.007, bevel=0.0015)
    cut(hood, [section("_c", rrect(0.03, 0.031, cz=0.0945), -0.03, 0.06, M["dark"], rnd=0.005)], dark=True)
    section("AR_DotRearBody", rrect(0.03, 0.02, cz=0.081), -0.02, 0.01, M["metal"], rnd=0.004)
    section("AR_DotLens", rrect(0.031, 0.032, cz=0.0945), 0.03, 0.033, M["lens"], rnd=0.005, bevel=0)
    sphere("AR_DotReticle", 0.0012, (0.031, 0, 0.0945), M["reddot"])
    cyl_y("AR_DotKnob", 0.006, 0.0, 0.09, -0.026, -0.019, M["metal"], verts=20)
    finish_all()


# ============================================================ ショットガン
def build_shotgun():
    begin("Shotgun")
    Z = 0.022
    rc = prism("SG_Receiver", [(-0.12, -0.04), (0.125, -0.04), (0.125, 0.04), (-0.06, 0.04), (-0.1, 0.03), (-0.12, 0.014)],
               0.05, M["metal"], rnd=0.006)
    cut(rc, [box("_c", 0.0, 0.07, -0.04, -0.019, 0.0, 0.026, M["dark"]),
             box("_c", 0.02, 0.1, -0.015, 0.015, -0.06, -0.03, M["dark"])], dark=True)
    cut(rc, [cutter_prism(rounded([(-0.08, -0.03), (0.1, -0.03), (0.1, 0.028), (-0.05, 0.028)], 0.008), 0.004, y=0.0255)])
    tube("SG_Barrel", 0.0115, 0.125, 0.64, M["metal"], z=Z)
    box("SG_Rib", 0.13, 0.632, -0.004, 0.004, Z + 0.0155, Z + 0.0185, M["metal"])
    for i in range(13):
        box(f"SG_RibPost{i}", 0.14 + i * 0.038, 0.146 + i * 0.038, -0.0025, 0.0025, Z + 0.009, Z + 0.016, M["metal"])
    sphere("SG_Bead", 0.0028, (0.628, 0, Z + 0.021), M["brass"])
    tube("SG_MagTube", 0.012, 0.125, 0.56, M["metal"], z=-0.016)
    tube("SG_MagCap", 0.0135, 0.56, 0.588, M["metal"], z=-0.016, verts=24, bevel=0.0012)
    section("SG_Clamp", rounded(rrect(0.028, 0.068, cz=0.003), 0.013), 0.535, 0.552, M["metal"])
    # ポンプ（すべり止めのギザギザ）
    section("SG_Pump", rounded(rrect(0.052, 0.05, cz=-0.016), 0.016), 0.22, 0.42, M["poly"], bevel=0.003)
    for i in range(8):
        x = 0.236 + i * 0.022
        section(f"SG_PumpRidge{i}", rounded(rrect(0.055, 0.053, cz=-0.016), 0.017), x, x + 0.008, M["poly"], bevel=0.0015)
    for s, y in (("L", 0.0185), ("R", -0.0185)):
        box("SG_ActionBar" + s, 0.12, 0.225, y - 0.0015, y + 0.0015, -0.025, -0.019, M["metal"])
    # トリガー
    tg = prism("SG_TriggerGuard", [(-0.07, -0.038), (0.0, -0.038), (0.0, -0.082), (-0.07, -0.082)], 0.012, M["metal"], rnd=0.01)
    cut(tg, [cutter_prism([(-0.06, -0.03), (-0.008, -0.03), (-0.008, -0.074), (-0.06, -0.074)], 0.05, rnd=0.008)])
    prism("SG_Trigger", [(-0.036, -0.038), (-0.03, -0.038), (-0.031, -0.054), (-0.036, -0.066), (-0.044, -0.071),
                         (-0.041, -0.063), (-0.038, -0.053)], 0.006, M["metal"], bevel=0.0008)
    # ストック（ピストルグリップつき）
    st = prism("SG_Stock", [(-0.12, 0.03), (-0.16, 0.026), (-0.44, 0.014), (-0.46, 0.018), (-0.466, -0.12), (-0.44, -0.126),
                            (-0.3, -0.088), (-0.215, -0.07), (-0.19, -0.13), (-0.165, -0.15), (-0.13, -0.15), (-0.12, -0.13),
                            (-0.1, -0.06), (-0.085, -0.04)], 0.042, M["poly"], rnd=0.01, bevel=0.004, segs=3)
    cut(st, [cutter_prism(slot_pts(-0.33, -0.035, 0.16, 0.014), 0.004, y=0.021),
             cutter_prism(slot_pts(-0.33, -0.035, 0.16, 0.014), 0.004, y=-0.021)], dark=True)
    prism("SG_GripPanel", [(-0.122, -0.07), (-0.13, -0.128), (-0.16, -0.142), (-0.183, -0.126), (-0.172, -0.078)],
          0.0445, M["rubber"], rnd=0.006, bevel=0.0015)
    prism("SG_Comb", [(-0.21, 0.022), (-0.41, 0.013), (-0.41, 0.03), (-0.23, 0.038)], 0.036, M["accent"], rnd=0.008, bevel=0.003, segs=3)
    prism("SG_ButtPad", [(-0.464, 0.018), (-0.49, 0.02), (-0.493, -0.123), (-0.466, -0.128)], 0.046, M["rubber"], rnd=0.006, bevel=0.002)
    cyl_z("SG_SlingStud", 0.004, -0.4, 0.0, -0.13, -0.112, M["metal"])
    # 弾ホルダー（左）
    prism("SG_SidePlate", [(-0.05, -0.028), (0.07, -0.028), (0.07, 0.028), (-0.05, 0.028)], 0.004, M["metal"], y=0.027, rnd=0.006)
    for i in range(4):
        x = -0.03 + i * 0.03
        cyl_z(f"SG_ShellHull{i}", 0.0095, x, 0.039, -0.012, 0.036, M["shell"], verts=24)
        cyl_z(f"SG_ShellBase{i}", 0.0099, x, 0.039, -0.024, -0.012, M["brass"], verts=24)
    # 照門
    rs = prism("SG_RearSight", [(-0.04, 0.04), (-0.02, 0.04), (-0.022, 0.058), (-0.038, 0.058)], 0.022, M["metal"], rnd=0.002)
    cut(rs, [tube("_c", 0.0035, -0.05, -0.01, M["dark"], z=0.051)], dark=True)
    screw("SG_Pin", -0.05, -0.02, (0.025, -0.025))
    screw("SG_Pin2", 0.08, -0.02, (0.025, -0.025))
    finish_all()


# ============================================================ スナイパー
def build_sniper():
    begin("Sniper")
    Z = 0.03
    ch = prism("SR_Chassis", [(-0.13, 0.012), (0.42, 0.012), (0.426, -0.024), (0.40, -0.04), (0.16, -0.04), (0.14, -0.03),
                              (0.09, -0.03), (0.085, -0.06), (0.02, -0.06), (0.015, -0.03), (-0.12, -0.03), (-0.13, -0.012)],
               0.064, M["accent"], rnd=0.005, bevel=0.002)
    cut(ch, [cutter_prism(slot_pts(0.21 + i * 0.052, -0.016, 0.04, 0.016), 0.1) for i in range(4)], dark=True)
    box("SR_GlowL", 0.17, 0.4, 0.0315, 0.0328, 0.0, 0.0035, M["glow"], bevel=0)
    box("SR_GlowR", 0.17, 0.4, -0.0328, -0.0315, 0.0, 0.0035, M["glow"], bevel=0)
    rc = tube("SR_Receiver", 0.019, -0.115, 0.165, M["metal"], z=Z, verts=48)
    cut(rc, [box("_c", 0.0, 0.075, -0.03, -0.01, Z - 0.006, Z + 0.016, M["dark"])], dark=True)
    rail("SR_Rail", -0.115, 0.2, 0.0475, M["metal"])
    tube("SR_BoltShroud", 0.0145, -0.155, -0.115, M["metal"], z=Z, verts=32, bevel=0.0015)
    arm = tube("SR_BoltArm", 0.0042, 0.0, 0.05, M["metal"], verts=16)
    arm.location = (-0.07, -0.042, Z - 0.004)
    arm.rotation_euler = (math.radians(20), 0, math.radians(-90))
    sphere("SR_BoltKnob", 0.011, (-0.07, -0.068, Z - 0.014), M["poly"])
    # 重い銃身（みぞ入り）とマズルブレーキ
    br = tube("SR_Barrel", 0.0135, 0.165, 0.78, M["metal"], z=Z, r1=0.011, verts=48)
    fl = []
    for k in range(6):
        a = math.radians(30 + k * 60)
        c = box("_c", 0.26, 0.64, -0.0022, 0.0022, -0.004, 0.004, M["metal"])
        c.location = (0.45, math.cos(a) * 0.0133, Z + math.sin(a) * 0.0133)
        c.rotation_euler = (a - math.pi / 2, 0, 0)
        fl.append(c)
    cut(br, fl)
    mb = section("SR_Brake", rounded(rrect(0.034, 0.03, cz=Z), 0.008), 0.775, 0.845, M["metal"], bevel=0.0015)
    cut(mb, [box("_c", 0.785 + i * 0.016, 0.795 + i * 0.016, -0.04, 0.04, Z - 0.01, Z + 0.01, M["dark"]) for i in range(3)]
        + [tube("_c", 0.0065, 0.77, 0.85, M["dark"], z=Z)], dark=True)
    # スコープ
    SZ = 0.098
    tube("SC_Tube", 0.015, -0.085, 0.175, M["metal"], z=SZ, verts=48)
    tube("SC_Bell", 0.015, 0.175, 0.225, M["metal"], z=SZ, r1=0.028, verts=48)
    tube("SC_Objective", 0.028, 0.225, 0.29, M["metal"], z=SZ, verts=48, bevel=0.0015)
    ob = tube("SC_ObjRing", 0.0295, 0.282, 0.292, M["metal"], z=SZ, verts=48)
    cut(ob, [tube("_c", 0.025, 0.27, 0.3, M["dark"], z=SZ)], dark=True)
    tube("SC_LensFront", 0.025, 0.28, 0.2815, M["lens"], z=SZ, verts=48, bevel=0)
    tube("SC_EyeCone", 0.021, -0.13, -0.085, M["metal"], z=SZ, r1=0.015, verts=48)
    tube("SC_Eyepiece", 0.0215, -0.175, -0.13, M["metal"], z=SZ, verts=48, bevel=0.0015)
    tube("SC_EyeRubber", 0.0225, -0.185, -0.172, M["rubber"], z=SZ, verts=48, bevel=0.002)
    tube("SC_LensRear", 0.019, -0.1865, -0.185, M["lens"], z=SZ, verts=48, bevel=0)
    section("SC_Saddle", rounded(rrect(0.036, 0.034, cz=SZ), 0.008), 0.02, 0.07, M["metal"])
    cyl_z("SC_TurretElev", 0.012, 0.045, 0.0, SZ + 0.015, SZ + 0.032, M["metal"], verts=40, knurl=20)
    cyl_z("SC_TurretElevCap", 0.0128, 0.045, 0.0, SZ + 0.03, SZ + 0.036, M["accent"], verts=40)
    tw = cyl_y("SC_TurretWind", 0.011, 0.045, SZ, -0.034, -0.017, M["metal"], verts=40)
    cyl_y("SC_Parallax", 0.0135, 0.045, SZ, 0.017, 0.031, M["metal"], verts=40)
    for x in (-0.045, 0.125):
        tube(f"SC_Ring{x}", 0.0195, x - 0.009, x + 0.009, M["metal"], z=SZ, verts=48, bevel=0.0012)
        box(f"SC_RingBase{x}", x - 0.009, x + 0.009, -0.014, 0.014, 0.056, SZ - 0.015, M["metal"])
        cyl_y(f"SC_RingScrew{x}", 0.004, x, 0.066, -0.019, -0.012, M["metal"], verts=12)
    # グリップ・トリガー・マガジン
    prism("SR_Grip", [(-0.03, -0.028), (-0.047, -0.098), (-0.053, -0.11), (-0.048, -0.121), (-0.053, -0.138),
                      (-0.064, -0.15), (-0.096, -0.15), (-0.101, -0.139), (-0.088, -0.09), (-0.078, -0.028)],
          0.034, M["poly"], rnd=0.006, bevel=0.004, segs=3)
    prism("SR_GripPanel", [(-0.042, -0.045), (-0.055, -0.098), (-0.06, -0.132), (-0.089, -0.136), (-0.084, -0.09), (-0.073, -0.045)],
          0.0362, M["rubber"], rnd=0.005, bevel=0.0015)
    tg = prism("SR_TriggerGuard", [(-0.05, -0.03), (0.012, -0.03), (0.012, -0.075), (-0.05, -0.075)], 0.012, M["accent"], rnd=0.01)
    cut(tg, [cutter_prism([(-0.04, -0.02), (0.004, -0.02), (0.004, -0.067), (-0.04, -0.067)], 0.05, rnd=0.008)])
    prism("SR_Trigger", [(-0.021, -0.028), (-0.015, -0.028), (-0.016, -0.045), (-0.021, -0.058), (-0.029, -0.064),
                         (-0.026, -0.055), (-0.023, -0.045)], 0.006, M["metal"], bevel=0.0008)
    prism("SR_Mag", [(0.022, -0.03), (0.084, -0.03), (0.086, -0.105), (0.02, -0.105)], 0.03, M["metal"], rnd=0.003)
    prism("SR_MagBase", [(0.018, -0.103), (0.088, -0.103), (0.088, -0.116), (0.018, -0.116)], 0.034, M["poly"], rnd=0.004)
    # スケルトンストック
    st = prism("SR_Stock", [(-0.12, 0.012), (-0.40, 0.03), (-0.47, 0.034), (-0.49, 0.028), (-0.495, -0.11), (-0.47, -0.12),
                            (-0.38, -0.12), (-0.26, -0.065), (-0.17, -0.035), (-0.12, -0.03)], 0.05, M["accent"], rnd=0.008, bevel=0.003, segs=3)
    cut(st, [cutter_prism([(-0.175, -0.006), (-0.27, -0.0), (-0.27, -0.052), (-0.2, -0.03)], 0.1, rnd=0.008),
             cutter_prism([(-0.30, -0.0), (-0.44, 0.009), (-0.44, -0.09), (-0.38, -0.095)], 0.1, rnd=0.01)])
    prism("SR_Cheek", [(-0.34, 0.028), (-0.21, 0.022), (-0.21, 0.048), (-0.33, 0.056)], 0.046, M["poly"], rnd=0.008, bevel=0.003)
    cyl_y("SR_CheekKnob", 0.008, -0.275, 0.012, 0.026, 0.036, M["metal"], verts=20)
    prism("SR_ButtPad", [(-0.494, 0.03), (-0.51, 0.032), (-0.512, -0.115), (-0.494, -0.122)], 0.054, M["rubber"], rnd=0.005, bevel=0.002)
    # バイポッド（たたんだ状態）
    box("SR_BipodMount", 0.385, 0.415, -0.016, 0.016, -0.05, -0.038, M["metal"])
    for s, y in (("L", 0.012), ("R", -0.012)):
        tube("SR_BipodLeg" + s, 0.005, 0.24, 0.41, M["metal"], z=-0.047, y=y, verts=16)
        sphere("SR_BipodFoot" + s, 0.0075, (0.238, y, -0.047), M["rubber"])
    screw("SR_Pin", -0.09, -0.015, (0.032, -0.032))
    screw("SR_Pin2", 0.12, -0.02, (0.032, -0.032))
    finish_all()


# ============================================================ ナイフ
def build_knife():
    begin("Knife")
    # 刃：みね（厚い）→ 刃先（うすい）にむけて形を作る
    N = 26
    L = 0.17
    bm = bmesh.new()
    rows = []
    for i in range(N):
        s = i / (N - 1)
        x = s * L
        zs = 0.016 if x < 0.105 else 0.016 - (x - 0.105) / (L - 0.105) * 0.012
        ze = -0.017 if x < 0.1 else -0.017 + ((x - 0.1) / (L - 0.1)) ** 1.8 * 0.021
        if i == N - 1:
            zs = ze = 0.004
        zg = ze + 0.42 * (zs - ze)
        ts = 0.0026 * (1 - s ** 6) + 0.0003
        te = 0.0003
        tg = ts
        rows.append([bm.verts.new((x, ts, zs)), bm.verts.new((x, tg, zg)), bm.verts.new((x, te, ze)),
                     bm.verts.new((x, -te, ze)), bm.verts.new((x, -tg, zg)), bm.verts.new((x, -ts, zs))])
    for i in range(N - 1):
        a, b = rows[i], rows[i + 1]
        for k in range(6):
            j = (k + 1) % 6
            try:
                bm.faces.new((a[k], b[k], b[j], a[j]))
            except ValueError:
                pass
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _finish("KN_Blade", bm, M["blade"], 0.0004, 1)
    box("KN_Fuller", 0.012, 0.09, -0.0031, 0.0031, 0.004, 0.0075, M["glow"], bevel=0)
    # つば・持ち手
    prism("KN_Guard", [(-0.008, 0.026), (0.004, 0.028), (0.004, -0.032), (-0.008, -0.03)], 0.02, M["metal"], rnd=0.004, bevel=0.0015)
    prism("KN_Handle", [(-0.008, 0.016), (-0.12, 0.014), (-0.124, -0.014), (-0.108, -0.02), (-0.096, -0.016), (-0.084, -0.021),
                        (-0.072, -0.017), (-0.06, -0.022), (-0.048, -0.018), (-0.036, -0.022), (-0.024, -0.019), (-0.008, -0.02)],
          0.024, M["poly"], rnd=0.004, bevel=0.006, segs=3)
    for s, y in (("L", 0.0122), ("R", -0.0122)):
        prism("KN_Panel" + s, [(-0.02, 0.008), (-0.105, 0.007), (-0.105, -0.008), (-0.02, -0.01)], 0.002, M["accent"], y=y, rnd=0.006, bevel=0.0006)
    pm = prism("KN_Pommel", [(-0.119, 0.016), (-0.14, 0.012), (-0.142, -0.012), (-0.119, -0.016)], 0.026, M["metal"], rnd=0.006, bevel=0.002)
    cut(pm, [cyl_y("_c", 0.004, -0.132, 0.0, -0.03, 0.03, M["dark"])], dark=True)
    screw("KN_Rivet", -0.04, 0.0, (0.0135, -0.0135), r=0.0028)
    screw("KN_Rivet2", -0.09, 0.0, (0.0135, -0.0135), r=0.0028)
    finish_all()


def build_all():
    build_ar()
    build_shotgun()
    build_sniper()
    build_knife()
