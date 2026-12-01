class_name Mats
extends RefCounted
## 材質（マテリアル）づくり：武器のスキン・ロボット兵のチーム色・マップ

static var _cache := {}


static func std(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


static func glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c * 0.5
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


static func surfaces(root: Node) -> Array:
	var out := []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			out.append([mi, i, String(mat.resource_name) if mat != null else ""])
	return out


# ---------------- 武器スキン ----------------
# 各スキン：名前・レア度（0ノーマル 1レア 2エピック 3レジェンド）・光の色・部位ごとの見た目
# 部位：metal（金属）poly（樹脂）accent（アクセント）blade（ナイフの刃）
# "std" = ふつうの材質 [色, 金属っぽさ, ざらざら]、それ以外 = もようシェーダーの設定
const SKIN_DEFS := {
	"Default": {"name": "ノーマル", "rarity": 0, "glow": Color(0.0, 0.85, 1.0),
		"metal": {"std": [Color(0.05, 0.052, 0.056), 1.0, 0.34]},
		"poly": {"std": [Color(0.028, 0.029, 0.031), 0.0, 0.62]},
		"accent": {"std": [Color(0.33, 0.27, 0.19), 0.0, 0.55]},
		"blade": {"std": [Color(0.62, 0.64, 0.67), 1.0, 0.16]}},
	"Woodland": {"name": "ウッドランド迷彩", "rarity": 1, "glow": Color(0.45, 1.0, 0.3),
		"metal": {"std": [Color(0.06, 0.065, 0.05), 1.0, 0.45]},
		"poly": {"pattern": 9, "color_a": Color(0.09, 0.11, 0.06), "color_b": Color(0.2, 0.17, 0.1), "color_c": Color(0.04, 0.05, 0.035), "color_d": Color(0.3, 0.27, 0.18), "metal": 0.0, "rough": 0.7, "scale": 7.0},
		"accent": {"pattern": 9, "color_a": Color(0.2, 0.17, 0.1), "color_b": Color(0.09, 0.11, 0.06), "color_c": Color(0.3, 0.27, 0.18), "color_d": Color(0.04, 0.05, 0.035), "metal": 0.0, "rough": 0.7, "scale": 7.0},
		"blade": {"std": [Color(0.3, 0.3, 0.28), 1.0, 0.4]}},
	"Digital": {"name": "デジタル迷彩", "rarity": 1, "glow": Color(0.2, 0.7, 1.0),
		"metal": {"std": [Color(0.05, 0.06, 0.075), 1.0, 0.4]},
		"poly": {"pattern": 4, "color_a": Color(0.12, 0.16, 0.22), "color_b": Color(0.05, 0.07, 0.1), "color_c": Color(0.28, 0.33, 0.4), "color_d": Color(0.02, 0.025, 0.03), "metal": 0.0, "rough": 0.6, "scale": 70.0},
		"accent": {"pattern": 4, "color_a": Color(0.28, 0.33, 0.4), "color_b": Color(0.12, 0.16, 0.22), "color_c": Color(0.05, 0.07, 0.1), "color_d": Color(0.5, 0.55, 0.6), "metal": 0.0, "rough": 0.6, "scale": 70.0},
		"blade": {"std": [Color(0.4, 0.45, 0.5), 1.0, 0.25]}},
	"Carbon": {"name": "カーボンレッド", "rarity": 1, "glow": Color(1.0, 0.1, 0.1),
		"metal": {"std": [Color(0.03, 0.03, 0.032), 1.0, 0.15]},
		"poly": {"pattern": 5, "color_a": Color(0.008, 0.008, 0.01), "color_b": Color(0.09, 0.09, 0.1), "metal": 0.25, "rough": 0.22, "scale": 120.0},
		"accent": {"std": [Color(0.65, 0.02, 0.03), 0.6, 0.22]},
		"blade": {"std": [Color(0.04, 0.04, 0.045), 1.0, 0.12]}},
	"Neon": {"name": "ネオンパルス", "rarity": 2, "glow": Color(1.0, 0.1, 0.7),
		"metal": {"pattern": 1, "color_a": Color(0.01, 0.01, 0.015), "color_b": Color(0.05, 0.03, 0.08), "glow_color": Color(0.0, 0.9, 1.0), "glow_color2": Color(1.0, 0.1, 0.7), "glow_energy": 3.0, "metal": 0.8, "rough": 0.18, "scale": 45.0},
		"poly": {"pattern": 1, "color_a": Color(0.012, 0.01, 0.02), "color_b": Color(0.04, 0.02, 0.06), "glow_color": Color(1.0, 0.1, 0.7), "glow_color2": Color(0.0, 0.9, 1.0), "glow_energy": 3.0, "metal": 0.0, "rough": 0.25, "scale": 38.0},
		"accent": {"std": [Color(0.6, 0.02, 0.4), 0.6, 0.25]},
		"blade": {"pattern": 1, "color_a": Color(0.02, 0.02, 0.03), "color_b": Color(0.05, 0.05, 0.08), "glow_color": Color(0.0, 0.9, 1.0), "glow_color2": Color(1.0, 0.1, 0.7), "glow_energy": 3.0, "metal": 1.0, "rough": 0.12, "scale": 60.0}},
	"Ice": {"name": "アイスクリスタル", "rarity": 2, "glow": Color(0.55, 0.9, 1.0),
		"metal": {"pattern": 3, "color_a": Color(0.45, 0.65, 0.85), "color_b": Color(0.72, 0.86, 0.97), "color_c": Color(0.95, 0.98, 1.0), "glow_color": Color(0.7, 0.95, 1.0), "glow_energy": 0.7, "metal": 0.6, "rough": 0.22, "scale": 16.0},
		"poly": {"pattern": 3, "color_a": Color(0.3, 0.5, 0.75), "color_b": Color(0.65, 0.8, 0.95), "color_c": Color(0.95, 0.98, 1.0), "glow_color": Color(0.7, 0.95, 1.0), "glow_energy": 0.7, "metal": 0.1, "rough": 0.3, "scale": 16.0},
		"accent": {"std": [Color(0.3, 0.6, 1.0), 0.3, 0.15]},
		"blade": {"pattern": 3, "color_a": Color(0.55, 0.75, 0.95), "color_b": Color(0.8, 0.92, 1.0), "color_c": Color(1.0, 1.0, 1.0), "glow_color": Color(0.7, 0.95, 1.0), "glow_energy": 0.7, "metal": 0.9, "rough": 0.08, "scale": 30.0}},
	"Gold": {"name": "ゴールドドラゴン", "rarity": 3, "glow": Color(1.0, 0.55, 0.1),
		"metal": {"pattern": 2, "color_a": Color(1.0, 0.72, 0.3), "color_b": Color(0.22, 0.12, 0.03), "glow_color": Color(1.0, 0.05, 0.05), "glow_energy": 4.0, "metal": 1.0, "rough": 0.2, "scale": 55.0},
		"poly": {"std": [Color(0.02, 0.015, 0.012), 0.0, 0.3]},
		"accent": {"pattern": 2, "color_a": Color(1.0, 0.75, 0.35), "color_b": Color(0.2, 0.1, 0.02), "glow_color": Color(1.0, 0.05, 0.05), "glow_energy": 4.0, "metal": 1.0, "rough": 0.22, "scale": 55.0},
		"blade": {"pattern": 2, "color_a": Color(1.0, 0.78, 0.4), "color_b": Color(0.3, 0.17, 0.05), "glow_color": Color(1.0, 0.05, 0.05), "glow_energy": 4.0, "metal": 1.0, "rough": 0.15, "scale": 90.0}},
	"Lava": {"name": "マグマ", "rarity": 3, "glow": Color(1.0, 0.35, 0.02),
		"metal": {"pattern": 7, "color_a": Color(0.02, 0.015, 0.015), "color_b": Color(0.08, 0.05, 0.04), "glow_color": Color(1.0, 0.25, 0.02), "glow_color2": Color(1.0, 0.85, 0.3), "glow_energy": 2.2, "metal": 0.2, "rough": 0.8, "scale": 22.0},
		"poly": {"pattern": 7, "color_a": Color(0.015, 0.012, 0.012), "color_b": Color(0.06, 0.04, 0.035), "glow_color": Color(1.0, 0.2, 0.02), "glow_color2": Color(1.0, 0.8, 0.25), "glow_energy": 2.2, "metal": 0.0, "rough": 0.85, "scale": 18.0},
		"accent": {"std": [Color(0.25, 0.03, 0.01), 0.3, 0.5]},
		"blade": {"pattern": 7, "color_a": Color(0.03, 0.02, 0.02), "color_b": Color(0.1, 0.06, 0.05), "glow_color": Color(1.0, 0.25, 0.02), "glow_color2": Color(1.0, 0.85, 0.3), "glow_energy": 4.0, "metal": 0.6, "rough": 0.5, "scale": 40.0}},
	"Galaxy": {"name": "ギャラクシー", "rarity": 3, "glow": Color(0.7, 0.4, 1.0),
		"metal": {"pattern": 6, "color_a": Color(0.02, 0.01, 0.06), "color_b": Color(0.28, 0.05, 0.45), "color_c": Color(0.05, 0.45, 0.75), "glow_energy": 1.5, "metal": 0.4, "rough": 0.25, "scale": 9.0},
		"poly": {"pattern": 6, "color_a": Color(0.01, 0.005, 0.03), "color_b": Color(0.2, 0.03, 0.35), "color_c": Color(0.6, 0.1, 0.5), "glow_energy": 1.5, "metal": 0.0, "rough": 0.3, "scale": 9.0},
		"accent": {"pattern": 6, "color_a": Color(0.03, 0.02, 0.08), "color_b": Color(0.1, 0.3, 0.6), "color_c": Color(0.9, 0.5, 1.0), "glow_energy": 1.5, "metal": 0.3, "rough": 0.25, "scale": 9.0},
		"blade": {"pattern": 6, "color_a": Color(0.03, 0.02, 0.08), "color_b": Color(0.3, 0.1, 0.5), "color_c": Color(0.1, 0.5, 0.8), "glow_energy": 1.5, "metal": 0.8, "rough": 0.12, "scale": 14.0}},
	"Prism": {"name": "プリズム", "rarity": 3, "glow": Color(1.0, 1.0, 1.0),
		"metal": {"pattern": 8, "glow_energy": 0.8, "metal": 1.0, "rough": 0.15, "scale": 1.0},
		"poly": {"std": [Color(0.015, 0.015, 0.02), 0.2, 0.2]},
		"accent": {"pattern": 8, "glow_energy": 0.8, "metal": 1.0, "rough": 0.12, "scale": 1.0},
		"blade": {"pattern": 8, "glow_energy": 0.8, "metal": 1.0, "rough": 0.08, "scale": 1.0}},
}
const RARITY_NAMES := ["ノーマル", "レア", "エピック", "レジェンド"]
const RARITY_COLORS := [Color(0.75, 0.78, 0.82), Color(0.3, 0.6, 1.0), Color(0.75, 0.35, 1.0), Color(1.0, 0.78, 0.2)]

static var _detail := {}
static var _skin_shader: Shader


static func _detail_tex(kind: String) -> Texture2D:
	if _detail.has(kind):
		return _detail[kind]
	var t: Texture2D
	match kind:
		"metal_rough":
			var g := Gradient.new()
			g.set_color(0, Color(0.55, 0.55, 0.55))
			g.set_color(1, Color(1.0, 1.0, 1.0))
			t = _noise_tex(0.035, false, g)
		"metal_n":
			t = _noise_tex(0.12, true, null)
		"poly_n":
			var n := FastNoiseLite.new()
			n.frequency = 0.35
			n.noise_type = FastNoiseLite.TYPE_CELLULAR
			var nt := NoiseTexture2D.new()
			nt.noise = n
			nt.width = 256
			nt.height = 256
			nt.seamless = true
			nt.as_normal_map = true
			nt.bump_strength = 3.0
			t = nt
	_detail[kind] = t
	return t


static func _weapon_surface(m: StandardMaterial3D, slot: String) -> void:
	# 金属：すこしムラのある反射／樹脂：細かいザラザラ
	m.uv1_triplanar = true
	if m.metallic > 0.5:
		m.roughness_texture = _detail_tex("metal_rough")
		m.normal_enabled = true
		m.normal_texture = _detail_tex("metal_n")
		m.normal_scale = 0.08
		m.uv1_scale = Vector3(14, 14, 14)
	else:
		m.normal_enabled = true
		m.normal_texture = _detail_tex("poly_n")
		m.normal_scale = 0.35 if slot == "rubber" else 0.18
		m.uv1_scale = Vector3(30, 30, 30) if slot == "rubber" else Vector3(18, 18, 18)


static func skin_name(skin: String) -> String:
	return SKIN_DEFS.get(skin, SKIN_DEFS["Default"])["name"]


static func skin_mat(skin: String, slot: String) -> Material:
	var key := "skin/%s/%s" % [skin, slot]
	if _cache.has(key):
		return _cache[key]
	var d: Dictionary = SKIN_DEFS.get(skin, SKIN_DEFS["Default"])
	var m: Material
	if slot == "glow":
		m = glow(d["glow"], 5.0)
	elif slot == "lens":
		var lm := std(Color(0.1, 0.35, 0.45, 0.18), 0.0, 0.02)
		lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lm.metallic_specular = 1.0
		m = lm
	elif slot == "reddot":
		m = glow(Color(1.0, 0.05, 0.05), 12.0)
	elif slot == "shell":
		m = std(Color(0.55, 0.04, 0.03), 0.0, 0.35)
	elif slot == "brass":
		m = std(Color(0.85, 0.58, 0.25), 1.0, 0.28)
	elif slot == "dark":
		m = std(Color(0.006, 0.006, 0.007), 0.3, 0.5)
	elif slot == "rubber":
		var rm := std(Color(0.013, 0.013, 0.014), 0.0, 0.9)
		_weapon_surface(rm, "rubber")
		m = rm
	else:
		var sd: Dictionary = d.get(slot, SKIN_DEFS["Default"].get(slot, SKIN_DEFS["Default"]["metal"]))
		if sd.has("std"):
			var a: Array = sd["std"]
			var sm := std(a[0], a[1], a[2])
			_weapon_surface(sm, slot)
			m = sm
		else:
			if _skin_shader == null:
				_skin_shader = load("res://shaders/weapon_skin.gdshader")
			var shm := ShaderMaterial.new()
			shm.shader = _skin_shader
			for k in sd:
				shm.set_shader_parameter(k, sd[k])
			m = shm
	_cache[key] = m
	return m


static func slot_of(mat_name: String) -> String:
	if mat_name.begins_with("W_"):
		return mat_name.substr(2).get_slice(".", 0)
	if mat_name.begins_with("Weapon_Lens"):
		return "lens"
	if mat_name.begins_with("Weapon_Shell"):
		return "shell"
	for s in ["metal", "poly", "accent", "blade", "glow"]:
		if mat_name.contains("_" + s):
			return s
	return "metal"


static func apply_skin(root: Node, skin: String) -> void:
	for s in surfaces(root):
		s[0].set_surface_override_material(s[1], skin_mat(skin, slot_of(s[2])))


# ---------------- ロボット兵 ----------------
static func team_color(team: String) -> Color:
	return Color(0.15, 0.45, 1.0) if team == "blue" else Color(1.0, 0.2, 0.15)


static var _rim_shader: Shader


static func rim(c: Color, strength: float) -> ShaderMaterial:
	if _rim_shader == null:
		_rim_shader = Shader.new()
		_rim_shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec4 rim_color : source_color = vec4(1.0, 0.2, 0.1, 1.0);
uniform float strength = 1.5;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2);
	ALBEDO = rim_color.rgb * f * strength;
}"""
	var m := ShaderMaterial.new()
	m.shader = _rim_shader
	m.set_shader_parameter("rim_color", c)
	m.set_shader_parameter("strength", strength)
	return m


static func _team_mat(tc: Color, enemy: bool) -> StandardMaterial3D:
	# チームの色の服は少し光らせて、明るいマップでも てき・みかたがわかるように
	var m := std(tc * 0.75, 0.2, 0.4)
	m.emission_enabled = true
	m.emission = tc
	m.emission_energy_multiplier = 0.45 if enemy else 0.25
	return m


static func apply_bot(root: Node, team: String, enemy := false) -> void:
	var tc := team_color(team)
	var key := "bot/%s/%s" % [team, enemy]
	if not _cache.has(key):
		var r := rim(tc.lightened(0.2), 1.25 if enemy else 0.35)
		var set_rim := func(m: Material) -> Material:
			m.next_pass = r
			return m
		_cache[key] = {
			"team": set_rim.call(_team_mat(tc, enemy)),
			"glow": set_rim.call(glow(tc, 6.0)),
			"armor": set_rim.call(std(Color(0.07, 0.075, 0.08), 0.7, 0.35)),
			"joint": set_rim.call(std(Color(0.02, 0.02, 0.025), 0.5, 0.5)),
			"_rim": r,
		}
	var ms: Dictionary = _cache[key]
	for s in surfaces(root):
		var nm: String = s[2]
		var m: Material
		if not nm.begins_with("Bot_"):
			# キャラの服・はだ・かみの色はそのまま（チームの色の ふちの光だけたす）
			var key2 := "own/" + nm + "/" + str(s[0].mesh.get_instance_id()) + "/" + str(s[1])
			if not ms.has(key2):
				var orig: Material = s[0].mesh.surface_get_material(s[1])
				var dup: Material = orig.duplicate() if orig != null else std(Color(0.5, 0.5, 0.5), 0.0, 0.6)
				if dup is BaseMaterial3D:
					# Quaternius のモデルは つやが強めなので、少しおさえる
					(dup as BaseMaterial3D).roughness = maxf((dup as BaseMaterial3D).roughness, 0.62)
					(dup as BaseMaterial3D).metallic_specular = 0.35
				dup.next_pass = ms["_rim"]
				ms[key2] = dup
			m = ms[key2]
		elif nm.begins_with("Bot_team"):
			m = ms["team"]
		elif nm.begins_with("Bot_glow"):
			m = ms["glow"]
		elif nm.begins_with("Bot_joint"):
			m = ms["joint"]
		else:
			m = ms["armor"]
		s[0].set_surface_override_material(s[1], m)


# ---------------- マップ ----------------
static func spawn_fill(c: Color) -> StandardMaterial3D:
	# スタート地点：まぶしくないように、うすい色だけ（ふちの光る線は game.gd でつける）
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c.r, c.g, c.b, 0.05)
	return m


static func _noise_tex(freq: float, normal: bool, ramp: Gradient) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = normal
	t.bump_strength = 6.0
	if ramp != null:
		t.color_ramp = ramp
	return t


static func _wet_asphalt() -> StandardMaterial3D:
	var m := std(Color(0.035, 0.035, 0.042), 0.0, 1.0)
	var g := Gradient.new()
	g.set_offset(0, 0.42)
	g.set_color(0, Color(0.04, 0.04, 0.04))
	g.set_offset(1, 0.6)
	g.set_color(1, Color(0.75, 0.75, 0.75))
	m.roughness_texture = _noise_tex(0.012, false, g)
	m.normal_enabled = true
	m.normal_texture = _noise_tex(0.08, true, null)
	m.normal_scale = 0.25
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.05, 0.05, 0.05)
	return m


static func _concrete(c: Color, rough: float) -> StandardMaterial3D:
	var m := std(c, 0.0, rough)
	m.normal_enabled = true
	m.normal_texture = _noise_tex(0.06, true, null)
	m.normal_scale = 0.4
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.25, 0.25, 0.25)
	return m


static func map_mat(nm: String) -> Material:
	var key := "map/" + nm
	if _cache.has(key):
		return _cache[key]
	var m: Material
	if nm.begins_with("Map_WetAsphalt"):
		m = _wet_asphalt()
	elif nm.begins_with("Map_Concrete"):
		m = _concrete(Color(0.085, 0.085, 0.095), 0.85)
	elif nm.begins_with("Map_Sidewalk"):
		m = _concrete(Color(0.14, 0.14, 0.15), 0.7)
	elif nm.begins_with("Map_Paint"):
		m = std(Color(0.75, 0.75, 0.7), 0.0, 0.5)
	elif nm.begins_with("Map_WindowWarm"):
		m = glow(Color(1.0, 0.7, 0.35), 1.1)
	elif nm.begins_with("Map_WindowCool"):
		m = glow(Color(0.45, 0.7, 1.0), 1.1)
	elif nm.begins_with("Map_WindowDark"):
		m = std(Color(0.02, 0.03, 0.04), 0.3, 0.08)
	elif nm.begins_with("Map_NeonPink"):
		m = glow(Color(1.0, 0.1, 0.6), 4.5)
	elif nm.begins_with("Map_NeonCyan"):
		m = glow(Color(0.0, 0.9, 1.0), 4.5)
	elif nm.begins_with("Map_SpawnBlue"):
		m = spawn_fill(Color(0.1, 0.3, 1.0))
	elif nm.begins_with("Map_SpawnRed"):
		m = spawn_fill(Color(1.0, 0.1, 0.1))
	elif nm.begins_with("Map_CrateMetal"):
		m = std(Color(0.12, 0.17, 0.1), 0.6, 0.45)
	elif nm.begins_with("Map_Barrier"):
		m = _concrete(Color(0.3, 0.3, 0.28), 0.75)
	elif nm.begins_with("Map_Pole"):
		m = std(Color(0.05, 0.05, 0.055), 1.0, 0.4)
	elif nm.begins_with("Map_LampHead"):
		m = glow(Color(1.0, 0.75, 0.45), 3.5)
	else:
		m = std(Color(0.1, 0.1, 0.1), 0.0, 0.8)
	_cache[key] = m
	return m


static func apply_map(root: Node) -> void:
	for s in surfaces(root):
		s[0].set_surface_override_material(s[1], map_mat(s[2]))
