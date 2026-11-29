"""キャラスキン（人間・宇宙飛行士）をブロックで作って FBX にする。
うで・足は Bot_ArmL/R, Bot_LegL/R（関節で回る）。
マテリアル名：Bot_team = チーム色 / Bot_glow = チームの光 / C_xxx = キャラ自身の色
使い方:  python3 tools/characters.py  <出力フォルダ>
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector

OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith(".py") else "game/assets/chars"
os.makedirs(OUT, exist_ok=True)

# ---------------------------------------------------------------- 色
COL = {
    "Bot_team": ((0.1, 0.3, 1.0), 0.1, 0.5, None),
    "Bot_glow": ((0.2, 0.6, 1.0), 0.0, 0.3, (0.2, 0.7, 1.0)),
    "C_skinA": ((0.93, 0.68, 0.53), 0.0, 0.6, None),
    "C_skinB": ((0.72, 0.5, 0.36), 0.0, 0.6, None),
    "C_skinC": ((0.45, 0.29, 0.19), 0.0, 0.6, None),
    "C_skinD": ((0.98, 0.79, 0.66), 0.0, 0.6, None),
    "C_eye": ((0.03, 0.03, 0.04), 0.0, 0.3, None),
    "C_white": ((0.92, 0.93, 0.95), 0.0, 0.5, None),
    "C_mouth": ((0.45, 0.17, 0.15), 0.0, 0.6, None),
    "C_hairBlack": ((0.04, 0.035, 0.035), 0.0, 0.45, None),
    "C_hairBrown": ((0.28, 0.15, 0.07), 0.0, 0.45, None),
    "C_hairPink": ((0.95, 0.38, 0.65), 0.0, 0.45, None),
    "C_hairSilver": ((0.6, 0.63, 0.7), 0.0, 0.5, None),
    "C_visor": ((0.02, 0.03, 0.06), 0.6, 0.08, None),
    "C_jeans": ((0.12, 0.17, 0.3), 0.0, 0.7, None),
    "C_navy": ((0.06, 0.07, 0.13), 0.0, 0.6, None),
    "C_black": ((0.03, 0.03, 0.035), 0.0, 0.5, None),
    "C_suit": ((0.035, 0.035, 0.045), 0.0, 0.4, None),
    "C_gloss": ((0.02, 0.02, 0.025), 0.4, 0.15, None),
    "C_olive": ((0.2, 0.23, 0.12), 0.0, 0.75, None),
    "C_oliveD": ((0.12, 0.14, 0.07), 0.0, 0.75, None),
    "C_khaki": ((0.55, 0.45, 0.28), 0.0, 0.75, None),
    "C_gray": ((0.35, 0.36, 0.38), 0.0, 0.6, None),
    "C_suitW": ((0.86, 0.88, 0.9), 0.0, 0.45, None),
    "C_metal": ((0.55, 0.57, 0.6), 0.9, 0.3, None),
    "C_sole": ((0.08, 0.08, 0.09), 0.0, 0.6, None),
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
        b.inputs["Emission Strength"].default_value = 8.0
    MATS[name] = m
    return m


# ---------------------------------------------------------------- 形
class Part:
    def __init__(self, name, pivot):
        self.name = name
        self.pivot = Vector(pivot)
        self.boxes = []

    def box(self, size, center, m):
        self.boxes.append((Vector(size), Vector(center), m))
        return self


def build(part, root, col):
    bm = bmesh.new()
    names = []
    for size, center, m in part.boxes:
        if m not in names:
            names.append(m)
        geom = bmesh.ops.create_cube(bm, size=1.0)
        vs = geom["verts"]
        bmesh.ops.scale(bm, vec=size, verts=vs)
        bmesh.ops.translate(bm, vec=center - part.pivot, verts=vs)
        for f in {f for v in vs for f in v.link_faces}:
            f.material_index = names.index(m)
    me = bpy.data.meshes.new(part.name)
    bm.to_mesh(me)
    bm.free()
    for n in names:
        me.materials.append(mat(n))
    o = bpy.data.objects.new(part.name, me)
    col.objects.link(o)
    o.parent = root
    o.location = part.pivot
    bv = o.modifiers.new("Bevel", "BEVEL")
    bv.width = 0.008
    bv.segments = 2
    bv.limit_method = "ANGLE"
    return o


class Body:
    """ふつうの人の体。female=True で少し細め"""

    def __init__(self, female=False):
        self.f = female
        self.hip = 0.92
        self.lx = 0.1 if female else 0.11
        self.sx = 0.27 if female else 0.3
        self.sz = 1.41 if female else 1.43
        self.torso_w = 0.4 if female else 0.46
        self.arm_w = 0.11 if female else 0.13
        self.body = Part("Bot_Body", (0, 0, self.hip))
        self.legs = [Part("Bot_LegL", (self.lx, 0, self.hip)), Part("Bot_LegR", (-self.lx, 0, self.hip))]
        self.arms = [Part("Bot_ArmL", (self.sx, 0, self.sz)), Part("Bot_ArmR", (-self.sx, 0, self.sz))]

    # 足：上（ズボン）・下（すね）・くつ
    def legs_std(self, pants, lower=None, shoes="C_white", sole="C_sole", boot=False):
        w = 0.16 if self.f else 0.18
        for i, p in enumerate(self.legs):
            x = self.lx if i == 0 else -self.lx
            if lower is None:
                p.box((w, 0.2, 0.8), (x, 0, 0.52), pants)
            else:
                p.box((w, 0.2, 0.36), (x, 0, 0.74), pants)
                p.box((w - 0.01, 0.19, 0.46), (x, 0, 0.33), lower)
            h = 0.26 if boot else 0.1
            p.box((w + 0.03, 0.27, h), (x, 0.03, 0.04 + h / 2), shoes)
            p.box((w + 0.035, 0.28, 0.03), (x, 0.03, 0.015), sole)
        return self

    def torso(self, shirt, h=0.56):
        self.body.box((self.torso_w, 0.25, h), (0, 0, self.hip + h / 2), shirt)
        return self

    def arms_std(self, sleeve, hand, short=False, cuff=None):
        for i, p in enumerate(self.arms):
            x = self.sx if i == 0 else -self.sx
            if short:
                p.box((self.arm_w + 0.01, 0.16, 0.2), (x, 0, self.sz - 0.1), sleeve)
                p.box((self.arm_w, 0.14, 0.3), (x, 0, self.sz - 0.35), hand)
            else:
                p.box((self.arm_w, 0.15, 0.48), (x, 0, self.sz - 0.24), sleeve)
                if cuff:
                    p.box((self.arm_w + 0.012, 0.162, 0.05), (x, 0, self.sz - 0.45), cuff)
            p.box((self.arm_w - 0.01, 0.13, 0.11), (x, 0, self.sz - 0.535), hand)
        return self

    def head(self, skin, face=True, brow="C_hairBlack"):
        b = self.body
        b.box((0.12, 0.12, 0.07), (0, 0, 1.505), skin)
        b.box((0.3, 0.29, 0.3), (0, 0, 1.67), skin)
        if face:
            for s in (1, -1):
                b.box((0.05, 0.012, 0.065), (s * 0.065, 0.148, 1.675), "C_eye")
                b.box((0.017, 0.006, 0.02), (s * 0.055, 0.156, 1.69), "C_white")
                b.box((0.07, 0.012, 0.018), (s * 0.067, 0.149, 1.725), brow)
            b.box((0.07, 0.01, 0.015), (0, 0.149, 1.585), "C_mouth")
        return self

    def hair(self, style, c, tie="Bot_team"):
        b = self.body
        b.box((0.32, 0.31, 0.07), (0, 0, 1.845), c)          # 上
        b.box((0.32, 0.06, 0.22), (0, -0.16, 1.74), c)       # うしろ
        if style == "spiky":
            for s in (1, -1):
                b.box((0.03, 0.22, 0.12), (s * 0.16, -0.02, 1.77), c)
            b.box((0.3, 0.035, 0.06), (0, 0.155, 1.79), c)
            for p in [(-0.09, 0.06, 1.9), (0.0, -0.03, 1.91), (0.09, 0.04, 1.895), (-0.03, 0.1, 1.885), (0.06, -0.1, 1.89)]:
                b.box((0.09, 0.09, 0.07), p, c)
        elif style == "ponytail":
            for s in (1, -1):
                b.box((0.035, 0.24, 0.24), (s * 0.165, -0.02, 1.71), c)
            b.box((0.3, 0.04, 0.07), (0, 0.155, 1.795), c)
            b.box((0.1, 0.09, 0.36), (0, -0.215, 1.58), c)
            b.box((0.12, 0.1, 0.045), (0, -0.205, 1.77), tie)
        elif style == "long":
            for s in (1, -1):
                b.box((0.04, 0.22, 0.42), (s * 0.168, -0.03, 1.6), c)
            b.box((0.34, 0.07, 0.56), (0, -0.165, 1.55), c)
            b.box((0.14, 0.04, 0.07), (0.07, 0.155, 1.795), c)
            b.box((0.1, 0.04, 0.05), (-0.09, 0.155, 1.805), c)
        elif style == "twintails":
            for s in (1, -1):
                b.box((0.035, 0.22, 0.2), (s * 0.165, -0.02, 1.72), c)
                b.box((0.1, 0.1, 0.46), (s * 0.23, -0.06, 1.55), c)
                b.box((0.11, 0.11, 0.045), (s * 0.23, -0.06, 1.79), tie)
            b.box((0.3, 0.04, 0.07), (0, 0.155, 1.795), c)
        elif style == "bob":
            for s in (1, -1):
                b.box((0.04, 0.24, 0.32), (s * 0.168, -0.01, 1.67), c)
            b.box((0.34, 0.07, 0.34), (0, -0.165, 1.66), c)
            b.box((0.32, 0.04, 0.08), (0, 0.155, 1.79), c)
        elif style == "short":
            for s in (1, -1):
                b.box((0.03, 0.2, 0.1), (s * 0.16, -0.03, 1.77), c)
        return self


def export(name, parts_owner_extra=None):
    pass


def split_head(parts):
    # 首から上（頭・かみ・ぼうし・メガネなど）を Bot_Head に分ける（首を中心に回せるように）
    body = parts[0]
    head = Part("Bot_Head", (0, 0, 1.495))
    keep = []
    for bx in body.boxes:
        (head.boxes if bx[1].z >= 1.495 else keep).append(bx)
    body.boxes = keep
    return parts + [head]


def make(char_id, fn):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    col = bpy.context.scene.collection
    root = bpy.data.objects.new("Char_" + char_id, None)
    col.objects.link(root)
    parts = split_head(fn())
    for p in parts:
        build(p, root, col)
    path = os.path.join(OUT, f"{char_id}.fbx")
    with bpy.context.temp_override(scene=bpy.context.scene, view_layer=bpy.context.scene.view_layers[0]):
        for o in bpy.context.scene.objects:
            o.select_set(True)
        bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={"MESH", "EMPTY"},
                                 use_mesh_modifiers=True, mesh_smooth_type="FACE", add_leaf_bones=False,
                                 bake_space_transform=True, axis_forward="-Z", axis_up="Y")
    print("saved", path)


def parts(b):
    return [b.body] + b.legs + b.arms


# ---------------------------------------------------------------- キャラ
def hayato():
    # 男の子：チーム色のパーカー・ジーンズ・白いスニーカー・ツンツン黒髪
    b = Body()
    b.legs_std("C_jeans", shoes="C_white").torso("Bot_team").arms_std("Bot_team", "C_skinA", cuff="C_navy")
    b.head("C_skinA").hair("spiky", "C_hairBlack")
    bd = b.body
    bd.box((0.36, 0.1, 0.13), (0, -0.16, 1.48), "Bot_team")        # フード
    bd.box((0.26, 0.02, 0.14), (0, 0.13, 1.03), "C_navy")          # ポケット
    for s in (1, -1):
        bd.box((0.015, 0.015, 0.12), (s * 0.05, 0.135, 1.38), "C_white")  # ひも
    bd.box((0.47, 0.26, 0.05), (0, 0, 0.945), "C_navy")            # すそ
    return parts(b)


def aoi():
    # 女の子：チーム色のジャケット・白いTシャツ・ポニーテール
    b = Body(female=True)
    b.legs_std("C_navy", shoes="C_white", sole="Bot_team").torso("Bot_team").arms_std("Bot_team", "C_skinD", cuff="C_white")
    b.head("C_skinD", brow="C_hairBrown").hair("ponytail", "C_hairBrown")
    bd = b.body
    bd.box((0.16, 0.02, 0.5), (0, 0.126, 1.2), "C_white")           # 前あき（Tシャツ）
    bd.box((0.42, 0.27, 0.06), (0, 0, 0.95), "C_navy")             # ベルト
    bd.box((0.44, 0.28, 0.16), (0, 0, 0.86), "C_navy")             # スカート
    return parts(b)


def soldier():
    # 男：ソルジャー（迷彩服・チーム色のベスト・ヘルメット・ゴーグル）
    b = Body()
    b.legs_std("C_olive", lower="C_oliveD", shoes="C_black", boot=True).torso("C_olive").arms_std("C_olive", "C_skinC", cuff="C_oliveD")
    b.head("C_skinC")
    bd = b.body
    bd.box((0.5, 0.3, 0.36), (0, 0, 1.23), "Bot_team")             # ベスト
    for s in (-0.13, 0.0, 0.13):
        bd.box((0.1, 0.05, 0.1), (s, 0.165, 1.12), "C_oliveD")       # ポーチ
    bd.box((0.48, 0.29, 0.06), (0, 0, 0.96), "C_black")            # ベルト
    bd.box((0.36, 0.35, 0.16), (0, -0.005, 1.84), "C_olive")       # ヘルメット
    bd.box((0.38, 0.37, 0.04), (0, -0.005, 1.77), "C_oliveD")
    bd.box((0.37, 0.36, 0.03), (0, -0.005, 1.86), "Bot_team")      # しま
    bd.box((0.28, 0.04, 0.06), (0, 0.19, 1.875), "C_visor")        # ゴーグル
    bd.box((0.29, 0.03, 0.012), (0, 0.19, 1.843), "Bot_glow")
    return parts(b)


def agent():
    # 女：エージェント（黒いスーツ・チーム色のネクタイとうで章・サングラス・長い黒髪）
    b = Body(female=True)
    b.legs_std("C_suit", shoes="C_gloss", sole="C_gloss").torso("C_suit").arms_std("C_suit", "C_skinA", cuff="C_white")
    b.head("C_skinA").hair("long", "C_hairBlack")
    bd = b.body
    bd.box((0.14, 0.02, 0.3), (0, 0.126, 1.33), "C_white")          # シャツ
    bd.box((0.045, 0.025, 0.28), (0, 0.135, 1.31), "Bot_team")      # ネクタイ
    for s in (1, -1):
        bd.box((0.05, 0.02, 0.4), (s * 0.1, 0.128, 1.26), "Bot_team")  # えり
    bd.box((0.27, 0.025, 0.05), (0, 0.155, 1.685), "C_gloss")      # サングラス
    bd.box((0.02, 0.03, 0.03), (0.155, 0.0, 1.65), "Bot_glow")     # イヤホン
    for a in b.arms:
        a.box((b.arm_w + 0.014, 0.164, 0.07), (a.pivot.x, 0, b.sz - 0.12), "Bot_team")  # うで章
    return parts(b)


def street():
    # 男：ストリート（チーム色のTシャツ・半ズボン・うしろ向きキャップ・ヘッドホン）
    b = Body()
    b.legs_std("C_khaki", lower="C_skinB", shoes="Bot_team", sole="C_white", boot=True)
    b.torso("Bot_team").arms_std("Bot_team", "C_skinB", short=True)
    b.head("C_skinB").hair("short", "C_hairBlack")
    bd = b.body
    bd.box((0.47, 0.26, 0.06), (0, 0, 0.95), "C_black")
    bd.box((0.32, 0.31, 0.1), (0, 0, 1.86), "C_black")             # キャップ
    bd.box((0.24, 0.14, 0.025), (0, -0.21, 1.82), "C_black")       # つば（うしろ）
    bd.box((0.34, 0.06, 0.035), (0, 0.0, 1.93), "C_gray")          # ヘッドホンのバンド
    for s in (1, -1):
        bd.box((0.04, 0.1, 0.12), (s * 0.17, 0.0, 1.68), "C_gray")
        bd.box((0.015, 0.08, 0.09), (s * 0.192, 0.0, 1.68), "Bot_glow")
    return parts(b)


def twintail():
    # 女：ツインテール（チーム色の短いジャケット・ピンクの髪・ブーツ）
    b = Body(female=True)
    b.legs_std("C_black", shoes="Bot_team", sole="C_black", boot=True)
    b.torso("C_black").arms_std("Bot_team", "C_skinD", cuff="C_white")
    b.head("C_skinD", brow="C_hairPink").hair("twintails", "C_hairPink")
    bd = b.body
    bd.box((0.42, 0.27, 0.3), (0, 0, 1.33), "Bot_team")             # ジャケット
    bd.box((0.12, 0.02, 0.2), (0, 0.137, 1.36), "C_white")
    bd.box((0.44, 0.28, 0.14), (0, 0, 0.87), "C_white")             # スカート
    bd.box((0.445, 0.285, 0.03), (0, 0, 0.81), "Bot_team")
    return parts(b)


def ninja():
    # 男：ニンジャ（こい色の服・チーム色の帯とはちまき・ふくめん）
    b = Body()
    b.legs_std("C_navy", lower="C_navy", shoes="C_black", sole="C_black").torso("C_navy").arms_std("C_navy", "C_skinB", cuff="C_gray")
    b.head("C_skinB", brow="C_navy")
    bd = b.body
    bd.box((0.31, 0.3, 0.13), (0, 0.0, 1.585), "C_navy")            # ふくめん（下）
    bd.box((0.31, 0.3, 0.12), (0, 0.0, 1.78), "C_navy")             # ずきん（上）
    bd.box((0.32, 0.31, 0.04), (0, 0.0, 1.81), "Bot_team")          # はちまき
    bd.box((0.06, 0.03, 0.28), (0.05, -0.17, 1.66), "Bot_team")
    bd.box((0.06, 0.03, 0.22), (-0.03, -0.17, 1.69), "Bot_team")
    bd.box((0.48, 0.27, 0.08), (0, 0, 0.97), "Bot_team")            # 帯
    bd.box((0.1, 0.03, 0.2), (0.12, 0.145, 0.88), "Bot_team")
    for s in (1, -1):
        bd.box((0.24, 0.02, 0.5), (s * 0.05, 0.128, 1.22), "C_navy")  # えり
    bd.box((0.08, 0.02, 0.45), (0.12, -0.14, 1.25), "C_gray")       # 背中の刀
    return parts(b)


def cyber():
    # 女：サイバー（黒いボディスーツ・チームの光るライン・銀のボブ・光るバイザー）
    b = Body(female=True)
    b.legs_std("C_suit", shoes="C_gray", sole="C_black", boot=True).torso("C_suit").arms_std("C_suit", "C_skinB")
    b.head("C_skinB", brow="C_hairSilver").hair("bob", "C_hairSilver")
    bd = b.body
    for s in (1, -1):
        bd.box((0.02, 0.26, 0.5), (s * 0.2, 0, 1.2), "Bot_glow")       # 体のライン
        bd.box((0.13, 0.27, 0.08), (s * 0.15, 0, 1.44), "Bot_team")     # かた
    bd.box((0.3, 0.02, 0.03), (0, 0.127, 1.1), "Bot_glow")
    bd.box((0.32, 0.03, 0.05), (0, 0.158, 1.685), "C_visor")           # バイザー
    bd.box((0.33, 0.032, 0.01), (0, 0.159, 1.66), "Bot_glow")
    for i, p in enumerate(b.legs):
        x = b.lx if i == 0 else -b.lx
        p.box((0.02, 0.21, 0.6), (x + (0.08 if i == 0 else -0.08), 0, 0.55), "Bot_glow")
    for i, a in enumerate(b.arms):
        a.box((0.02, 0.16, 0.4), (a.pivot.x + (0.055 if i == 0 else -0.055), 0, b.sz - 0.25), "Bot_glow")
    return parts(b)


def astro():
    # 宇宙飛行士：白いスーツ・チーム色のワッペン・光るバイザーのヘルメット・せなかのタンク
    b = Body()
    b.legs_std("C_suitW", lower="C_suitW", shoes="C_gray", sole="C_black", boot=True)
    b.torso("C_suitW").arms_std("C_suitW", "C_gray", cuff="Bot_team")
    bd = b.body
    bd.box((0.12, 0.12, 0.07), (0, 0, 1.505), "C_suitW")
    bd.box((0.42, 0.4, 0.4), (0, 0, 1.69), "C_suitW")               # ヘルメット
    bd.box((0.32, 0.02, 0.22), (0, 0.205, 1.69), "C_visor")          # バイザー（黒いガラス）
    bd.box((0.3, 0.022, 0.015), (0, 0.206, 1.585), "Bot_glow")
    bd.box((0.36, 0.015, 0.26), (0, 0.199, 1.69), "C_gray")
    bd.box((0.36, 0.18, 0.46), (0, -0.21, 1.22), "C_gray")           # タンク
    for s in (1, -1):
        bd.box((0.04, 0.03, 0.3), (s * 0.1, -0.31, 1.22), "Bot_glow")
    bd.box((0.18, 0.02, 0.12), (0.1, 0.13, 1.33), "Bot_team")        # ワッペン
    bd.box((0.48, 0.27, 0.06), (0, 0, 0.95), "C_gray")
    for a in b.arms:
        a.box((b.arm_w + 0.014, 0.164, 0.1), (a.pivot.x, 0, b.sz - 0.08), "Bot_team")
    return parts(b)


CHARS = {"hayato": hayato, "aoi": aoi, "soldier": soldier, "agent": agent, "street": street,
         "twintail": twintail, "ninja": ninja, "cyber": cyber, "astro": astro}
for k, f in CHARS.items():
    make(k, f)
print("ALL DONE")
