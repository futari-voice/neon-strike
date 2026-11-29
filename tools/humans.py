"""リアルよりのキャラ（丸みのある体・ひじ・ひざ・顔）を作って FBX にする。
パーツ（関節で回る）:
  Bot_Body（体）─ Bot_Head（頭）/ Bot_ArmL・R（うで）─ Bot_ForeArmL・R（ひじから先＋手）
  Bot_LegL・R（ふともも）─ Bot_ShinL・R（ひざから下＋くつ）
マテリアル名：Bot_team = チーム色 / Bot_glow = チームの光 / C_xxx = キャラ自身の色
使い方:  python3 tools/humans.py <出力フォルダ>
"""
import bpy, bmesh, math, os, sys, random
from mathutils import Vector

OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith(".py") else "game/assets/chars"
os.makedirs(OUT, exist_ok=True)
TAU = math.tau

COL = {
    "Bot_team": ((0.1, 0.3, 1.0), 0.0, 0.6, None),
    "Bot_glow": ((0.2, 0.6, 1.0), 0.0, 0.3, (0.2, 0.7, 1.0)),
    "C_skinA": ((0.8, 0.55, 0.42), 0.0, 0.55, None),
    "C_skinB": ((0.6, 0.4, 0.28), 0.0, 0.55, None),
    "C_skinC": ((0.33, 0.21, 0.14), 0.0, 0.55, None),
    "C_skinD": ((0.86, 0.64, 0.52), 0.0, 0.55, None),
    "C_eyeW": ((0.85, 0.85, 0.83), 0.0, 0.2, None),
    "C_iris": ((0.05, 0.035, 0.025), 0.0, 0.1, None),
    "C_mouth": ((0.42, 0.18, 0.16), 0.0, 0.6, None),
    "C_hairBlack": ((0.025, 0.022, 0.022), 0.0, 0.45, None),
    "C_hairBrown": ((0.2, 0.1, 0.045), 0.0, 0.45, None),
    "C_hairPink": ((0.85, 0.3, 0.55), 0.0, 0.45, None),
    "C_hairSilver": ((0.55, 0.57, 0.62), 0.1, 0.4, None),
    "C_jeans": ((0.1, 0.14, 0.26), 0.0, 0.8, None),
    "C_navy": ((0.05, 0.06, 0.11), 0.0, 0.7, None),
    "C_black": ((0.025, 0.025, 0.03), 0.0, 0.6, None),
    "C_suit": ((0.03, 0.03, 0.04), 0.0, 0.45, None),
    "C_gloss": ((0.015, 0.015, 0.02), 0.5, 0.12, None),
    "C_white": ((0.82, 0.83, 0.85), 0.0, 0.6, None),
    "C_olive": ((0.18, 0.2, 0.1), 0.0, 0.8, None),
    "C_oliveD": ((0.1, 0.12, 0.06), 0.0, 0.8, None),
    "C_khaki": ((0.5, 0.41, 0.26), 0.0, 0.8, None),
    "C_gray": ((0.3, 0.31, 0.33), 0.2, 0.55, None),
    "C_suitW": ((0.8, 0.82, 0.84), 0.0, 0.5, None),
    "C_sole": ((0.06, 0.06, 0.065), 0.0, 0.7, None),
    "C_visor": ((0.015, 0.025, 0.05), 0.7, 0.06, None),
    "C_armor": ((0.08, 0.085, 0.095), 0.7, 0.35, None),
    "C_metal": ((0.45, 0.47, 0.5), 0.9, 0.3, None),
}
MATS = {}


def mat(name):
    if name in MATS:
        return MATS[name]
    c, metal, rough, emit = COL[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 6.0
    MATS[name] = m
    return m


# ---------------------------------------------------------------- 形の部品
class Part:
    def __init__(self, name, pivot, parent=None):
        self.name = name
        self.pivot = Vector(pivot)          # 世界の位置
        self.parent = parent
        self.bm = bmesh.new()
        self.mats = []
        self.subsurf = 1

    def mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def loft(self, rings, mats, axis="z", n=14, caps=(True, True)):
        """rings: (t, rx, ry, ox, oy)。t は軸の位置。mats: 1つ or 区間ごとのリスト"""
        if isinstance(mats, str):
            mats = [mats] * (len(rings) - 1)
        vr = []
        for r in rings:
            t, rx, ry = r[0], r[1], r[2]
            ox = r[3] if len(r) > 3 else 0.0
            oy = r[4] if len(r) > 4 else 0.0
            ring = []
            for i in range(n):
                a = TAU * i / n
                u, v = ox + rx * math.cos(a), oy + ry * math.sin(a)
                co = {"z": (u, v, t), "y": (u, t, v), "x": (t, u, v)}[axis]
                ring.append(self.bm.verts.new(Vector(co) - self.pivot))
            vr.append(ring)
        for k in range(len(vr) - 1):
            idx = self.mi(mats[k])
            for i in range(n):
                f = self.bm.faces.new([vr[k][i], vr[k][(i + 1) % n], vr[k + 1][(i + 1) % n], vr[k + 1][i]])
                f.material_index = idx
        for end, ring, m in ((0, vr[0], mats[0]), (1, vr[-1], mats[-1])):
            if not caps[end]:
                continue
            r = rings[0] if end == 0 else rings[-1]
            ox = r[3] if len(r) > 3 else 0.0
            oy = r[4] if len(r) > 4 else 0.0
            co = {"z": (ox, oy, r[0]), "y": (ox, r[0], oy), "x": (r[0], ox, oy)}[axis]
            c = self.bm.verts.new(Vector(co) - self.pivot)
            idx = self.mi(m)
            for i in range(n):
                f = self.bm.faces.new([ring[i], ring[(i + 1) % n], c] if end == 1 else [ring[(i + 1) % n], ring[i], c])
                f.material_index = idx
        return self

    def ball(self, center, radii, m, seg=12):
        g = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=max(6, seg // 2), radius=1.0)
        vs = g["verts"]
        bmesh.ops.scale(self.bm, vec=Vector(radii), verts=vs)
        bmesh.ops.translate(self.bm, vec=Vector(center) - self.pivot, verts=vs)
        idx = self.mi(m)
        for f in {f for v in vs for f in v.link_faces}:
            f.material_index = idx
        return self

    def box(self, center, size, m, rot_z=0.0):
        g = bmesh.ops.create_cube(self.bm, size=1.0)
        vs = g["verts"]
        bmesh.ops.scale(self.bm, vec=Vector(size), verts=vs)
        if rot_z:
            bmesh.ops.rotate(self.bm, verts=vs, cent=Vector((0, 0, 0)), matrix=__import__("mathutils").Matrix.Rotation(rot_z, 3, "Z"))
        bmesh.ops.translate(self.bm, vec=Vector(center) - self.pivot, verts=vs)
        idx = self.mi(m)
        for f in {f for v in vs for f in v.link_faces}:
            f.material_index = idx
        return self

    def cone(self, base, tip, r, m):
        # base から tip にのびる とんがり（とがった髪など）
        base, tip = Vector(base), Vector(tip)
        d = tip - base
        g = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=6, radius1=r, radius2=0.0, depth=d.length)
        vs = g["verts"]
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        bmesh.ops.rotate(self.bm, verts=vs, cent=Vector((0, 0, 0)), matrix=q.to_matrix())
        bmesh.ops.translate(self.bm, vec=(base + tip) * 0.5 - self.pivot, verts=vs)
        idx = self.mi(m)
        for f in {f for v in vs for f in v.link_faces}:
            f.material_index = idx
        return self


def build(parts, root):
    objs = {}
    for p in parts:
        bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
        me = bpy.data.meshes.new(p.name)
        p.bm.to_mesh(me)
        p.bm.free()
        for m in p.mats:
            me.materials.append(mat(m))
        for poly in me.polygons:
            poly.use_smooth = True
        o = bpy.data.objects.new(p.name, me)
        bpy.context.scene.collection.objects.link(o)
        # FBX では入れ子の親子がずれるので、ぜんぶ root の子にする（ゲームの中でつなぎ直す）
        o.parent = root
        o.location = p.pivot
        if p.subsurf:
            s = o.modifiers.new("Sub", "SUBSURF")
            s.levels = p.subsurf
            s.render_levels = p.subsurf
        objs[p.name] = o
    return objs


parts_by_name = {}


# ---------------------------------------------------------------- 体
class Human:
    def __init__(self, female=False, bulk=1.0):
        self.f = female
        self.k = bulk
        k = bulk
        self.hip = 0.95
        self.lx = 0.09 if female else 0.095
        self.sx = 0.185 if female else 0.205
        self.sz = 1.39 if female else 1.41
        self.body = Part("Bot_Body", (0, 0, self.hip))
        self.head = Part("Bot_Head", (0, 0, 1.48), "Bot_Body")
        self.arm = [Part("Bot_ArmL", (self.sx * k, 0, self.sz), "Bot_Body"), Part("Bot_ArmR", (-self.sx * k, 0, self.sz), "Bot_Body")]
        self.fore = [Part("Bot_ForeArmL", (self.sx * k, 0, self.sz - 0.29), "Bot_ArmL"), Part("Bot_ForeArmR", (-self.sx * k, 0, self.sz - 0.29), "Bot_ArmR")]
        self.leg = [Part("Bot_LegL", (self.lx, 0, self.hip)), Part("Bot_LegR", (-self.lx, 0, self.hip))]
        self.shin = [Part("Bot_ShinL", (self.lx, 0, self.hip - 0.45), "Bot_LegL"), Part("Bot_ShinR", (-self.lx, 0, self.hip - 0.45), "Bot_LegR")]

    def parts(self):
        return [self.body, self.head] + self.arm + self.fore + self.leg + self.shin

    # 体（服）
    def torso(self, top, bottom=None):
        k = self.k
        bottom = bottom or top
        if self.f:
            rings = [(0.92, 0.15, 0.1), (0.98, 0.178, 0.115), (1.08, 0.163, 0.105), (1.16, 0.133, 0.09),
                     (1.25, 0.153, 0.11, 0, 0.012), (1.32, 0.163, 0.113, 0, 0.01), (1.39, 0.178, 0.1), (1.45, 0.12, 0.075), (1.49, 0.07, 0.06)]
        else:
            rings = [(0.92, 0.15, 0.1), (0.98, 0.17, 0.11), (1.08, 0.165, 0.105), (1.16, 0.155, 0.1),
                     (1.26, 0.18, 0.115, 0, 0.01), (1.35, 0.2, 0.12, 0, 0.005), (1.42, 0.2, 0.105), (1.47, 0.13, 0.08), (1.5, 0.075, 0.065)]
        rings = [(r[0], r[1] * k, r[2] * k) + tuple(r[3:]) for r in rings]
        mats = [bottom, bottom] + [top] * (len(rings) - 3)
        self.body.loft(rings, mats, n=16)
        return self

    def neck(self, skin):
        self.body.loft([(1.43, 0.066, 0.062), (1.5, 0.06, 0.058, 0, 0.005), (1.56, 0.056, 0.056, 0, 0.01)], skin, n=12)
        return self

    def face(self, skin, brow="C_hairBlack", eyes=True):
        h = self.head
        h.loft([(1.515, 0.03, 0.035, 0, 0.03), (1.545, 0.06, 0.07, 0, 0.02), (1.58, 0.075, 0.09, 0, 0.01), (1.63, 0.085, 0.1),
                (1.68, 0.09, 0.105, 0, -0.005), (1.73, 0.088, 0.1, 0, -0.01), (1.77, 0.074, 0.085, 0, -0.012), (1.8, 0.035, 0.04, 0, -0.01)],
               skin, n=16)
        # 鼻・耳
        h.loft([(0.085, 0.014, 0.022, 0, 1.645), (0.108, 0.012, 0.015, 0, 1.636), (0.118, 0.006, 0.007, 0, 1.633)], skin, axis="y", n=8)
        for s in (1, -1):
            h.ball((s * 0.09, -0.005, 1.66), (0.012, 0.02, 0.028), skin, 8)
        if eyes:
            for s in (1, -1):
                h.ball((s * 0.034, 0.083, 1.675), (0.016, 0.012, 0.012), "C_eyeW", 10)
                h.ball((s * 0.034, 0.093, 1.675), (0.009, 0.004, 0.009), "C_iris", 8)
                h.box((s * 0.036, 0.098, 1.698), (0.032, 0.008, 0.007), brow)
            h.box((0, 0.094, 1.598), (0.03, 0.006, 0.005), "C_mouth")
        return self

    # うで：sleeve（そで）/ cuff（そで口）/ hand（手）/ short（半そで）
    def arms(self, sleeve, hand, cuff=None, short=False, upper_bulk=1.0):
        k = self.k * upper_bulk
        w = 0.9 if self.f else 1.0
        for i in range(2):
            a, fo = self.arm[i], self.fore[i]
            x = a.pivot.x
            z = self.sz
            a.ball((x, 0, z - 0.01), (0.065 * k * w, 0.065 * k * w, 0.06 * k), sleeve, 12)
            ar = [(z + 0.02, 0.05 * k * w, 0.05 * k * w), (z, 0.057 * k * w, 0.057 * k * w), (z - 0.1, 0.057 * k * w, 0.055 * k * w),
                  (z - 0.2, 0.048 * k * w, 0.047 * k * w), (z - 0.29, 0.042 * k * w, 0.042 * k * w)]
            ar = [(r[0], r[1], r[2], x, 0) for r in ar]
            if short:
                a.loft(ar, [sleeve, sleeve, hand, hand], n=12)
            else:
                a.loft(ar, sleeve, n=12)
            ez = z - 0.29
            fr = [(ez + 0.02, 0.042 * w * k, 0.042 * w * k), (ez, 0.044 * w * k, 0.044 * w * k), (ez - 0.07, 0.046 * w * k, 0.044 * w * k),
                  (ez - 0.17, 0.036 * w * k, 0.033 * w * k), (ez - 0.235, 0.031 * w * k, 0.028 * w * k)]
            fr = [(r[0], r[1], r[2], x, 0) for r in fr]
            fm = [hand] * 4 if short else [sleeve, sleeve, sleeve, cuff or sleeve]
            fo.loft(fr, fm, n=12)
            # 手（手のひらは体のほうを向く：よこにうすい）
            fo.loft([(ez - 0.235, 0.022, 0.03, x, 0), (ez - 0.265, 0.02, 0.043, x, 0.004), (ez - 0.31, 0.019, 0.046, x, 0.006),
                     (ez - 0.35, 0.016, 0.04, x, 0.006), (ez - 0.37, 0.011, 0.024, x, 0.004)], hand, n=10)
            fo.loft([(ez - 0.255, 0.012, 0.012, x - math.copysign(0.012, x), 0.04), (ez - 0.29, 0.011, 0.011, x - math.copysign(0.014, x), 0.055),
                     (ez - 0.31, 0.008, 0.008, x - math.copysign(0.014, x), 0.06)], hand, n=8)
        return self

    def legs(self, pants, lower=None, shoe="C_white", sole="C_sole", boot=False, knee_skin=None):
        k = self.k
        w = 0.93 if self.f else 1.0
        lower = lower or pants
        for i in range(2):
            l, s = self.leg[i], self.shin[i]
            x = l.pivot.x
            h = self.hip
            l.ball((x, 0, h - 0.01), (0.085 * k * w, 0.09 * k, 0.08 * k), pants, 12)
            l.loft([(h + 0.02, 0.08 * k * w, 0.085 * k, x, 0), (h, 0.086 * k * w, 0.09 * k, x, 0), (h - 0.12, 0.082 * k * w, 0.086 * k, x, 0.004),
                    (h - 0.3, 0.066 * k * w, 0.068 * k, x, 0.004), (h - 0.45, 0.053 * k * w, 0.056 * k, x, 0)], pants, n=12)
            kz = h - 0.45
            s.ball((x, 0.004, kz), (0.055 * k * w, 0.058 * k, 0.05 * k), knee_skin or lower, 10)
            sr = [(kz + 0.02, 0.05 * k * w, 0.054 * k, x, 0), (kz, 0.053 * k * w, 0.057 * k, x, 0), (kz - 0.1, 0.055 * k * w, 0.06 * k, x, -0.01),
                  (kz - 0.25, 0.042 * k * w, 0.044 * k, x, -0.004), (kz - 0.36, 0.033 * k * w, 0.034 * k, x, 0), (kz - 0.4, 0.031 * k * w, 0.033 * k, x, 0)]
            sm = [lower] * 5
            if boot:
                sm = [lower, lower, shoe, shoe, shoe]
            s.loft(sr, sm, n=12)
            # くつ（かかと→つま先）
            fz = kz - 0.455
            s.loft([(-0.065, 0.045 * w, 0.045, x, fz + 0.005), (-0.025, 0.05 * w, 0.05, x, fz), (0.06, 0.05 * w, 0.036, x, fz - 0.012),
                    (0.14, 0.045 * w, 0.027, x, fz - 0.02), (0.185, 0.03 * w, 0.017, x, fz - 0.024)], shoe, axis="y", n=12)
            s.loft([(-0.07, 0.048 * w, 0.012, x, fz - 0.035), (0.0, 0.054 * w, 0.013, x, fz - 0.037), (0.15, 0.048 * w, 0.012, x, fz - 0.037),
                    (0.195, 0.03 * w, 0.01, x, fz - 0.036)], sole, axis="y", n=12)
        return self

    # ---- かみがた
    def hair(self, style, c, tie="Bot_team"):
        h = self.head
        h.ball((0, -0.018, 1.705), (0.1, 0.112, 0.105), c, 16)
        h.ball((0, 0.08, 1.738), (0.08, 0.03, 0.028), c, 10)        # まえがみ
        if style == "spiky":
            random.seed(3)
            for i in range(11):
                a = random.uniform(0, TAU)
                rr = random.uniform(0.02, 0.07)
                base = Vector((math.cos(a) * rr, math.sin(a) * rr - 0.02, 1.78))
                tip = base + Vector((math.cos(a) * 0.03, math.sin(a) * 0.03 - 0.03, 0.07))
                h.cone(base, tip, 0.03, c)
        elif style == "ponytail":
            h.loft([(1.73, 0.035, 0.035, 0, -0.11), (1.66, 0.042, 0.04, 0, -0.135), (1.55, 0.036, 0.03, 0, -0.14), (1.44, 0.015, 0.015, 0, -0.125)], c, n=10)
            h.ball((0, -0.118, 1.72), (0.03, 0.03, 0.018), tie, 8)
        elif style == "long":
            h.loft([(1.72, 0.1, 0.05, 0, -0.07), (1.6, 0.112, 0.045, 0, -0.09), (1.45, 0.112, 0.035, 0, -0.1), (1.3, 0.09, 0.02, 0, -0.1)], c, n=12)
            for s in (1, -1):
                h.loft([(1.71, 0.022, 0.04, s * 0.092, 0.0), (1.6, 0.022, 0.045, s * 0.095, -0.005), (1.48, 0.015, 0.03, s * 0.1, -0.02)], c, n=8)
        elif style == "twintails":
            for s in (1, -1):
                h.loft([(1.75, 0.03, 0.03, s * 0.1, -0.03), (1.66, 0.045, 0.042, s * 0.13, -0.045), (1.52, 0.04, 0.036, s * 0.14, -0.05),
                        (1.38, 0.012, 0.012, s * 0.13, -0.04)], c, n=10)
                h.ball((s * 0.1, -0.03, 1.755), (0.026, 0.026, 0.02), tie, 8)
        elif style == "bob":
            for s in (1, -1):
                h.loft([(1.73, 0.025, 0.07, s * 0.092, -0.01), (1.64, 0.028, 0.075, s * 0.097, -0.012), (1.57, 0.022, 0.06, s * 0.098, -0.01)], c, n=10)
            h.loft([(1.73, 0.09, 0.03, 0, -0.09), (1.63, 0.1, 0.032, 0, -0.1), (1.56, 0.09, 0.025, 0, -0.095)], c, n=10)
        return self


def save(char_id, parts):
    global parts_by_name
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    parts_by_name = {p.name: p for p in parts}
    root = bpy.data.objects.new("Char_" + char_id, None)
    bpy.context.scene.collection.objects.link(root)
    build(parts, root)
    path = os.path.join(OUT, f"{char_id}.fbx")
    with bpy.context.temp_override(scene=bpy.context.scene, view_layer=bpy.context.scene.view_layers[0]):
        for o in bpy.context.scene.objects:
            o.select_set(True)
        bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH", "EMPTY"},
                                 use_mesh_modifiers=True, mesh_smooth_type="FACE", add_leaf_bones=False,
                                 bake_space_transform=True, axis_forward="-Z", axis_up="Y")
    print("saved", path)


# ---------------------------------------------------------------- キャラ
def hayato():
    b = Human()
    b.torso("Bot_team", "C_jeans").neck("C_skinA").face("C_skinA").hair("spiky", "C_hairBlack")
    b.arms("Bot_team", "C_skinA", cuff="C_navy").legs("C_jeans", shoe="C_white")
    bd = b.body
    bd.ball((0, -0.11, 1.45), (0.13, 0.07, 0.08), "Bot_team", 12)          # フード
    bd.ball((0, 0.105, 1.07), (0.11, 0.022, 0.05), "C_navy", 10)           # ポケット
    for s in (1, -1):
        bd.loft([(1.4, 0.006, 0.006, s * 0.04, 0.12), (1.28, 0.006, 0.006, s * 0.045, 0.125)], "C_white", n=6)
    bd.loft([(0.99, 0.175, 0.115), (0.95, 0.172, 0.113)], "C_navy", n=16, caps=(False, False))
    return b.parts()


def aoi():
    b = Human(female=True)
    b.torso("Bot_team", "C_navy").neck("C_skinD").face("C_skinD", brow="C_hairBrown").hair("ponytail", "C_hairBrown")
    b.arms("Bot_team", "C_skinD", cuff="C_white").legs("C_navy", shoe="C_white", sole="Bot_team")
    bd = b.body
    bd.ball((0, 0.1, 1.28), (0.055, 0.018, 0.12), "C_white", 10)           # Tシャツ
    bd.loft([(1.0, 0.17, 0.112), (0.92, 0.2, 0.14), (0.83, 0.225, 0.165)], "C_navy", n=16, caps=(False, False))   # スカート
    return b.parts()


def soldier():
    b = Human()
    b.torso("C_olive").neck("C_skinC").face("C_skinC")
    b.arms("C_olive", "C_skinC", cuff="C_oliveD").legs("C_olive", lower="C_oliveD", shoe="C_black", boot=True)
    bd = b.body
    bd.loft([(1.1, 0.185, 0.125), (1.2, 0.18, 0.125, 0, 0.005), (1.3, 0.195, 0.13, 0, 0.01), (1.4, 0.205, 0.12), (1.44, 0.17, 0.1)], "Bot_team", n=16)
    for xx in (-0.07, 0.0, 0.07):
        bd.box((xx, 0.135, 1.16), (0.055, 0.03, 0.07), "C_oliveD")
    bd.loft([(0.99, 0.172, 0.113), (0.95, 0.17, 0.112)], "C_black", n=16, caps=(False, False))
    h = b.head
    h.ball((0, -0.005, 1.715), (0.118, 0.13, 0.105), "C_olive", 16)       # ヘルメット
    h.loft([(1.69, 0.12, 0.132, 0, -0.005), (1.676, 0.118, 0.13, 0, -0.005)], "C_oliveD", n=16, caps=(False, False))
    h.loft([(1.745, 0.117, 0.129, 0, -0.005), (1.758, 0.112, 0.124, 0, -0.005)], "Bot_team", n=16, caps=(False, False))
    h.box((0, 0.112, 1.77), (0.15, 0.03, 0.035), "C_visor")
    h.box((0, 0.118, 1.752), (0.15, 0.01, 0.005), "Bot_glow")
    return b.parts()


def agent():
    b = Human(female=True)
    b.torso("C_suit").neck("C_skinA").face("C_skinA").hair("long", "C_hairBlack")
    b.arms("C_suit", "C_skinA", cuff="C_white").legs("C_suit", shoe="C_gloss", sole="C_gloss")
    bd = b.body
    bd.ball((0, 0.1, 1.33), (0.04, 0.016, 0.09), "C_white", 10)
    bd.box((0, 0.112, 1.3), (0.022, 0.012, 0.16), "Bot_team")              # ネクタイ
    for s in (1, -1):
        bd.box((s * 0.06, 0.106, 1.28), (0.025, 0.01, 0.22), "Bot_team", s * 0.25)  # えり
    b.head.box((0, 0.1, 1.678), (0.12, 0.012, 0.024), "C_gloss")           # サングラス
    b.head.ball((0.095, 0.0, 1.655), (0.008, 0.012, 0.012), "Bot_glow", 6)
    for a in b.arm:
        a.loft([(b.sz - 0.08, 0.06, 0.06, a.pivot.x, 0), (b.sz - 0.14, 0.058, 0.058, a.pivot.x, 0)], "Bot_team", n=12, caps=(False, False))
    return b.parts()


def street():
    b = Human()
    b.torso("Bot_team", "C_khaki").neck("C_skinB").face("C_skinB").hair("short", "C_hairBlack")
    b.arms("Bot_team", "C_skinB", short=True).legs("C_khaki", lower="C_skinB", shoe="Bot_team", sole="C_white", boot=True)
    h = b.head
    h.ball((0, -0.01, 1.74), (0.102, 0.112, 0.075), "C_black", 14)        # キャップ
    h.box((0, -0.15, 1.705), (0.12, 0.09, 0.012), "C_black")
    for s in (1, -1):
        h.loft([(s * 0.085, 0.036, 0.036, 1.665, 0.0), (s * 0.115, 0.034, 0.034, 1.665, 0.0)], "C_gray", axis="x", n=12)
        h.loft([(s * 0.116, 0.024, 0.024, 1.665, 0.0), (s * 0.12, 0.02, 0.02, 1.665, 0.0)], "Bot_glow", axis="x", n=10)
    for i in range(9):
        a = math.pi * i / 8
        h.box((math.cos(a) * 0.112, 0.0, 1.665 + math.sin(a) * 0.15), (0.03, 0.022, 0.03), "C_gray")
    return b.parts()


def twintail():
    b = Human(female=True)
    b.torso("C_black").neck("C_skinD").face("C_skinD", brow="C_hairPink").hair("twintails", "C_hairPink")
    b.arms("Bot_team", "C_skinD", cuff="C_white").legs("C_black", shoe="Bot_team", sole="C_black", boot=True)
    bd = b.body
    bd.loft([(1.22, 0.17, 0.122, 0, 0.01), (1.32, 0.175, 0.125, 0, 0.01), (1.4, 0.185, 0.108), (1.45, 0.13, 0.08)], "Bot_team", n=16, caps=(False, True))
    bd.loft([(1.0, 0.17, 0.112), (0.92, 0.205, 0.145), (0.84, 0.23, 0.17)], ["C_white", "C_white"], n=16, caps=(False, False))
    bd.loft([(0.845, 0.232, 0.172), (0.83, 0.235, 0.175)], "Bot_team", n=16, caps=(False, False))
    return b.parts()


def ninja():
    b = Human()
    b.torso("C_navy").neck("C_navy").face("C_skinB", brow="C_navy")
    b.arms("C_navy", "C_skinB", cuff="C_gray").legs("C_navy", shoe="C_black", sole="C_black")
    h = b.head
    h.loft([(1.51, 0.04, 0.045, 0, 0.03), (1.545, 0.066, 0.077, 0, 0.022), (1.6, 0.083, 0.1, 0, 0.012), (1.655, 0.094, 0.11, 0, 0.004)], "C_navy", n=16, caps=(True, False))
    h.ball((0, -0.012, 1.715), (0.1, 0.115, 0.105), "C_navy", 16)
    h.loft([(1.715, 0.101, 0.116, 0, -0.012), (1.74, 0.099, 0.113, 0, -0.012)], "Bot_team", n=16, caps=(False, False))
    h.loft([(1.73, 0.02, 0.008, 0.03, -0.12), (1.58, 0.022, 0.006, 0.05, -0.14)], "Bot_team", n=6)
    bd = b.body
    bd.loft([(0.99, 0.178, 0.117), (0.95, 0.176, 0.115)], "Bot_team", n=16, caps=(False, False))
    bd.box((0.1, -0.14, 1.25), (0.03, 0.03, 0.5), "C_gray", 0.4)            # 刀
    return b.parts()


def cyber():
    b = Human(female=True)
    b.torso("C_suit").neck("C_suit").face("C_skinB", brow="C_hairSilver").hair("bob", "C_hairSilver")
    b.arms("C_suit", "C_skinB").legs("C_suit", shoe="C_gray", sole="C_black", boot=True)
    bd = b.body
    for s in (1, -1):
        bd.ball((s * 0.16, 0.0, 1.43), (0.075, 0.08, 0.04), "Bot_team", 10)
        bd.loft([(1.38, 0.006, 0.006, s * 0.12, 0.1), (1.0, 0.006, 0.006, s * 0.13, 0.105)], "Bot_glow", n=6)
    b.head.box((0, 0.102, 1.678), (0.16, 0.016, 0.026), "C_visor")
    b.head.box((0, 0.11, 1.678), (0.15, 0.006, 0.006), "Bot_glow")
    for i, l in enumerate(b.leg):
        l.loft([(0.9, 0.005, 0.005, l.pivot.x * 1.85, 0.0), (0.55, 0.005, 0.005, l.pivot.x * 1.6, 0.0)], "Bot_glow", n=6)
    return b.parts()


def astro():
    b = Human(bulk=1.15)
    b.torso("C_suitW").neck("C_suitW")
    b.arms("C_suitW", "C_gray", cuff="Bot_team").legs("C_suitW", shoe="C_gray", sole="C_black", boot=True)
    h = b.head
    h.ball((0, 0.0, 1.665), (0.155, 0.16, 0.155), "C_suitW", 18)          # ヘルメット
    h.ball((0, 0.075, 1.67), (0.12, 0.1, 0.1), "C_visor", 16)
    h.loft([(1.575, 0.1, 0.006, 0, 0.13), (1.575, 0.1, 0.006, 0, 0.131)], "Bot_glow", axis="y", n=8)
    bd = b.body
    bd.loft([(1.05, 0.14, 0.07, 0, -0.2), (1.2, 0.15, 0.075, 0, -0.21), (1.4, 0.14, 0.07, 0, -0.2)], "C_gray", n=12)   # せなかのタンク
    for s in (1, -1):
        bd.loft([(1.1, 0.015, 0.015, s * 0.07, -0.285), (1.35, 0.015, 0.015, s * 0.07, -0.285)], "Bot_glow", n=6)
    bd.box((0.08, 0.14, 1.32), (0.08, 0.01, 0.06), "Bot_team")
    for a in b.arm:
        a.loft([(b.sz - 0.03, 0.072, 0.072, a.pivot.x, 0), (b.sz - 0.1, 0.07, 0.07, a.pivot.x, 0)], "Bot_team", n=12, caps=(False, False))
    return b.parts()


def robot():
    b = Human(bulk=1.05)
    b.torso("C_armor").neck("C_metal")
    b.arms("C_armor", "C_metal", cuff="Bot_team").legs("C_armor", lower="C_armor", shoe="C_metal", sole="C_black", boot=True, knee_skin="C_metal")
    bd = b.body
    bd.loft([(1.2, 0.15, 0.06, 0, 0.07), (1.3, 0.17, 0.065, 0, 0.075), (1.4, 0.16, 0.05, 0, 0.07)], "Bot_team", n=14)   # 胸のプレート
    bd.loft([(1.12, 0.012, 0.012, 0, 0.11), (1.03, 0.012, 0.012, 0, 0.11)], "Bot_glow", n=6)
    h = b.head
    h.loft([(1.52, 0.06, 0.07), (1.56, 0.085, 0.1), (1.66, 0.095, 0.11), (1.76, 0.09, 0.1), (1.8, 0.05, 0.06)], "C_armor", n=14)
    h.loft([(1.655, 0.09, 0.012, 0, 0.1), (1.7, 0.09, 0.012, 0, 0.1)], "Bot_glow", n=14)
    for s in (1, -1):
        h.ball((s * 0.098, 0.0, 1.66), (0.02, 0.04, 0.04), "C_metal", 8)
    return b.parts()


CHARS = {"hayato": hayato, "aoi": aoi, "soldier": soldier, "agent": agent, "street": street,
         "twintail": twintail, "ninja": ninja, "cyber": cyber, "astro": astro, "robot": robot}
only = [a for a in sys.argv if a.startswith("--only=")]
for k, f in CHARS.items():
    if only and k not in only[0][7:].split(","):
        continue
    save(k, f())
print("ALL DONE")
