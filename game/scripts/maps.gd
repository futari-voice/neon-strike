class_name Maps
## マップ：ネオンシティ（FBX）＋ ブロックで組み立てる3つのマップ
## どのマップも同じ広さ（よこ90m × たて50m）・同じスタート地点・3本の通り（北・まん中・南）

const LIST := ["city", "harbor", "snow", "ruins"]
const NAMES := {"city": "ネオンシティ", "harbor": "ナイトハーバー", "snow": "スノーベース", "ruins": "サンセット遺跡"}
const DESC := {"city": "夜のネオン街", "harbor": "夜の港・コンテナ", "snow": "雪の基地・雪がふる", "ruins": "夕やけの砂の遺跡"}

static var _mats := {}
static var rng := RandomNumberGenerator.new()


static func pick(id: String) -> String:
	return LIST.pick_random() if not id in LIST else id


# ============================================================ 部品
static func _noise(c: Color, amount: float, scale: float) -> NoiseTexture2D:
	var g := Gradient.new()
	g.set_color(0, c.darkened(amount))
	g.set_color(1, c.lightened(amount * 0.6))
	var n := FastNoiseLite.new()
	n.frequency = scale
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.noise = n
	t.width = 256
	t.height = 256
	t.seamless = true
	t.color_ramp = g
	return t


static func mat(key: String, c: Color, rough := 0.8, metal := 0.0, noise := 0.25, uv := 0.35) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE if noise > 0.0 else c
	if noise > 0.0:
		m.albedo_texture = _noise(c, noise, 0.04)
	m.roughness = rough
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * uv
	m.uv1_world_triplanar = true
	_mats[key] = m
	return m


static func ribbed(key: String, c: Color) -> StandardMaterial3D:
	# コンテナのでこぼこ（たてじま）
	if _mats.has(key):
		return _mats[key]
	var img := Image.create(32, 4, false, Image.FORMAT_RGB8)
	for x in 32:
		var k := 1.0 if (x / 4) % 2 == 0 else 0.72
		for y in 4:
			img.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * k))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.roughness = 0.55
	m.metallic = 0.35
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * 2.5
	_mats[key] = m
	return m


static func tex(key: String, name: String, tint: Color, uv := 0.3, metal := 0.0, normal := 1.0) -> StandardMaterial3D:
	# 作ったもよう（色・でこぼこ・ざらざら）をはる。tint で色をつける
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://textures/%s_a.png" % name)
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load("res://textures/%s_n.png" % name)
	m.normal_scale = normal
	m.roughness_texture = load("res://textures/%s_r.png" % name)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = 1.0
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv
	_mats[key] = m
	return m


static var _meshes := {}


static func bevel_mesh(size: Vector3) -> Mesh:
	# かどを少し けずった箱（光がかどに当たって本物っぽく見える）
	var key := str(size.snapped(Vector3.ONE * 0.01))
	if _meshes.has(key):
		return _meshes[key]
	var c := minf(0.06, minf(size.x, minf(size.y, size.z)) * 0.18)
	var h := size * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, d: Vector3, n: Vector3) -> void:
		var vs := [a, b, d]
		if (b - a).cross(d - a).dot(n) > 0.0:
			vs = [a, d, b]
		for v in vs:
			st.set_normal(n)
			st.set_uv(Vector2(v.x + v.z, v.y))
			st.add_vertex(v)
	for sx in [-1, 0, 1]:
		for sy in [-1, 0, 1]:
			for sz in [-1, 0, 1]:
				var sgn := [sx, sy, sz]
				var k := absi(sx) + absi(sy) + absi(sz)
				if k == 0:
					continue
				var n := Vector3(sx, sy, sz).normalized()
				var pts: Array = []
				var free: Array = []
				for ax in 3:
					if sgn[ax] == 0:
						free.append(ax)
				if k == 1:
					var a0: int = free[0]
					var a1: int = free[1]
					for q in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
						var v := Vector3.ZERO
						for ax in 3:
							v[ax] = sgn[ax] * h[ax]
						v[a0] = q[0] * (h[a0] - c)
						v[a1] = q[1] * (h[a1] - c)
						pts.append(v)
					tri.call(pts[0], pts[1], pts[2], n)
					tri.call(pts[0], pts[2], pts[3], n)
				elif k == 2:
					var a0: int = free[0]
					var fx: Array = []
					for ax in 3:
						if ax != a0:
							fx.append(ax)
					var f0: int = fx[0]
					var f1: int = fx[1]
					for e in [-1, 1]:
						for which in [0, 1]:
							var v := Vector3.ZERO
							v[a0] = e * (h[a0] - c)
							v[f0] = sgn[f0] * (h[f0] - (c if which == 1 else 0.0))
							v[f1] = sgn[f1] * (h[f1] - (c if which == 0 else 0.0))
							pts.append(v)
					tri.call(pts[0], pts[1], pts[3], n)
					tri.call(pts[0], pts[3], pts[2], n)
				else:
					for ax in 3:
						var v := Vector3.ZERO
						for bx in 3:
							v[bx] = sgn[bx] * (h[bx] - (0.0 if bx == ax else c))
						pts.append(v)
					tri.call(pts[0], pts[1], pts[2], n)
	st.generate_tangents()
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh


static func sandbags(g: Node, root: Node3D, center: Vector3, length: float, yaw: float, m: Material) -> void:
	# 土のう：ふくろを1つずつ（当たり判定は見えない箱）
	box(g, root, center + Vector3(0, 0.55, 0), Vector3(length, 1.1, 0.9), m, "cover", yaw).visible = false
	var bag := CapsuleMesh.new()
	bag.radius = 0.17
	bag.height = 0.62
	bag.radial_segments = 10
	bag.rings = 3
	var bs := Basis(Vector3.UP, yaw)
	var n := int(length / 0.56)
	for row in 3:
		var y := 0.13 + row * 0.24
		var cnt := n - (row % 2)
		for i in cnt:
			for dz in ([-0.2, 0.2] if row < 2 else [0.0]):
				var x := (i - (cnt - 1) * 0.5) * 0.56
				var mi := MeshInstance3D.new()
				mi.mesh = bag
				mi.material_override = m
				root.add_child(mi)
				mi.position = center + bs * Vector3(x, y, dz)
				mi.basis = bs * Basis(Vector3.FORWARD, PI / 2) * Basis.from_scale(Vector3(1.0, 1.0, 0.62)) * Basis(Vector3.UP, (i * 37 % 7) * 0.03)


static func glow(key: String, c: Color, e := 4.0) -> StandardMaterial3D:
	if not _mats.has(key):
		_mats[key] = Mats.glow(c, e)
	return _mats[key]


static func box(g: Node, root: Node3D, pos: Vector3, size: Vector3, m: Material, kind := "wall", yaw := 0.0) -> MeshInstance3D:
	# kind: wall（大きいもの）/ cover（かくれられるもの）/ solid（当たるだけ）/ deco（かざり）
	var mi := MeshInstance3D.new()
	if size.x >= 0.25 and size.y >= 0.25 and size.z >= 0.25 and size.x < 60.0:
		mi.mesh = bevel_mesh(size)
	else:
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
	mi.material_override = m
	root.add_child(mi)
	mi.position = pos
	mi.rotation.y = yaw
	if kind != "deco":
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		body.add_child(cs)
		mi.add_child(body)
	if kind == "wall" or kind == "cover":
		var ab: AABB = mi.global_transform * mi.get_aabb()
		g.map_rects.append(Rect2(ab.position.x, ab.position.z, ab.size.x, ab.size.z))
		var c := ab.get_center()
		var hx := ab.size.x * 0.5 + 0.9
		var hz := ab.size.z * 0.5 + 0.9
		if kind == "wall":
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					g.cover_points.append(Vector3(c.x + sx * hx, 0, c.z + sz * hz))
		else:
			for o in [Vector3(hx, 0, 0), Vector3(-hx, 0, 0), Vector3(0, 0, hz), Vector3(0, 0, -hz)]:
				g.cover_points.append(Vector3(c.x, 0, c.z) + o)
	return mi


static func cyl(g: Node, root: Node3D, pos: Vector3, r: float, h: float, m: Material, kind := "cover", r_top := -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r_top < 0.0 else r_top
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = m
	root.add_child(mi)
	mi.position = pos
	if kind != "deco":
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = r
		sh.height = h
		cs.shape = sh
		body.add_child(cs)
		mi.add_child(body)
	if kind == "cover":
		g.map_rects.append(Rect2(pos.x - r, pos.z - r, r * 2.0, r * 2.0))
		for o in [Vector3(r + 0.9, 0, 0), Vector3(-r - 0.9, 0, 0), Vector3(0, 0, r + 0.9), Vector3(0, 0, -r - 0.9)]:
			g.cover_points.append(Vector3(pos.x, 0, pos.z) + o)
	return mi


static func light(g: Node, pos: Vector3, c: Color, energy: float, rng: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.light_volumetric_fog_energy = 0.8
	l.shadow_enabled = shadow
	g.add_child(l)
	l.position = pos
	if shadow:
		g.lamp_lights.append(l)
	else:
		g.neon_lights.append(l)
	return l


static func _sky(g: Node, top: Color, hor: Color, ground: Color) -> void:
	var sm := g.env.sky.sky_material as ProceduralSkyMaterial
	sm.sky_top_color = top
	sm.sky_horizon_color = hor
	sm.ground_horizon_color = ground
	sm.ground_bottom_color = ground.darkened(0.6)


# ============================================================ 作る
static func build(g: Node, id: String) -> void:
	rng.seed = hash(id)
	var root := Node3D.new()
	root.name = "MapRoot"
	g.add_child(root)
	root.add_to_group("navsource")
	match id:
		"harbor":
			_harbor(g, root)
		"snow":
			_snow(g, root)
		_:
			_ruins(g, root)
	_bounds(g)
	_goal_points(g)


static func _ground(g: Node, root: Node3D, m: Material) -> void:
	box(g, root, Vector3(0, -0.5, 0), Vector3(120, 1.0, 80), m, "solid")


static func _bounds(g: Node) -> void:
	# 見えないかべ（マップの外に出ないように）
	for w in [[Vector3(0, 15, -24.4), Vector3(100, 30, 0.8)], [Vector3(0, 15, 24.4), Vector3(100, 30, 0.8)],
			[Vector3(-44.4, 15, 0), Vector3(0.8, 30, 60)], [Vector3(44.4, 15, 0), Vector3(0.8, 30, 60)]]:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[1]
		cs.shape = bs
		body.add_child(cs)
		body.position = w[0]
		g.add_child(body)
		body.add_to_group("navsource")
	for z in [-14.0, 14.0]:
		var rp := ReflectionProbe.new()
		rp.size = Vector3(90, 20, 28)
		rp.position = Vector3(0, 6, z)
		rp.box_projection = true
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.max_distance = 120.0
		g.add_child(rp)
		g.probes.append(rp)


static func _goal_points(g: Node) -> void:
	# ロボット兵の目的地：あいている場所を自動で
	for z in range(-20, 21, 4):
		for x in range(-38, 39, 4):
			var p := Vector3(x, 0, z)
			var ok := true
			for r in g.map_rects:
				if (r as Rect2).grow(1.2).has_point(Vector2(p.x, p.z)):
					ok = false
					break
			if ok:
				g.goal_points.append(p)


# ------------------------------------------------------------ ナイトハーバー（夜の港）
static func _harbor(g: Node, root: Node3D) -> void:
	_sky(g, Color(0.01, 0.015, 0.035), Color(0.1, 0.09, 0.14), Color(0.05, 0.05, 0.08))
	g.sun.light_color = Color(0.6, 0.7, 1.0)
	g.sun.light_energy = 0.7
	g.sun.rotation_degrees = Vector3(-42.0, 150.0, 0.0)
	g.env.fog_light_color = Color(0.06, 0.07, 0.1)
	g.env.fog_density = 0.006
	g.ambient_base = 2.5
	var ground := tex("h_ground", "asphalt", Color(0.85, 0.88, 0.95), 0.13)
	_ground(g, root, ground)
	# 地面の白線
	var line := mat("h_line", Color(0.85, 0.75, 0.25), 0.6, 0.0, 0.0)
	for z in [-14.0, -4.2, 4.2, 14.0]:
		box(g, root, Vector3(0, 0.005, z), Vector3(70, 0.01, 0.15), line, "deco")
	var cols := [Color(0.55, 0.1, 0.07), Color(0.06, 0.17, 0.42), Color(0.08, 0.32, 0.15), Color(0.78, 0.36, 0.06),
		Color(0.05, 0.36, 0.4), Color(0.68, 0.7, 0.72), Color(0.4, 0.08, 0.3)]
	var ci := 0
	# 北と南のコンテナの山（2〜3だん）
	for side in [-1.0, 1.0]:
		for seg in [[-21.5, [2, 3]], [0.0, [3, 2]], [21.5, [2, 2]]]:
			for row in 2:
				var z: float = side * (10.9 if row == 0 else 7.6)
				var hgt: int = seg[1][row]
				for lv in hgt:
					var c: Color = cols[ci % cols.size()]
					ci += 1
					var len := 12.2 if not (lv == hgt - 1 and row == 1 and seg[0] != 0.0) else 6.1
					var xo := 0.0 if len > 7.0 else (3.0 if side > 0 else -3.0)
					box(g, root, Vector3(seg[0] + xo, 1.3 + lv * 2.6, z), Vector3(len, 2.6, 2.44), tex("h_m%d" % (ci % cols.size()), "metal", c, 0.5, 0.35, 1.4), "wall" if lv == 0 else "solid")
	# まん中の通り：20フィートのコンテナ・木箱・ドラム缶
	box(g, root, Vector3(-20, 1.3, 2.0), Vector3(6.1, 2.6, 2.44), tex("h_m1", "metal", cols[1], 0.5, 0.35, 1.4), "cover")
	box(g, root, Vector3(20, 1.3, -2.0), Vector3(6.1, 2.6, 2.44), tex("h_m0", "metal", cols[0], 0.5, 0.35, 1.4), "cover")
	var crate := tex("h_crate", "wood", Color(1, 1, 1), 0.6)
	for p in [Vector3(-9, 0, -1.6), Vector3(9, 0, 1.6), Vector3(0, 0, 0), Vector3(-24, 0, -17), Vector3(24, 0, 17),
			Vector3(-6, 0, -18.5), Vector3(6, 0, 18.5), Vector3(-34, 0, -17.5), Vector3(34, 0, 17.5)]:
		box(g, root, p + Vector3(0, 0.7, 0), Vector3(1.4, 1.4, 1.4), crate, "cover")
		box(g, root, p + Vector3(0.6, 0.45, 1.2), Vector3(0.9, 0.9, 0.9), crate, "solid")
	var drum := mat("h_drum", Color(0.12, 0.3, 0.55), 0.5, 0.4, 0.1)
	for p in [Vector3(-31, 0, -6), Vector3(31, 0, 6), Vector3(-14, 0, 18), Vector3(14, 0, -18), Vector3(-2, 0, 21), Vector3(2, 0, -21)]:
		cyl(g, root, p + Vector3(0, 0.45, 0), 0.35, 0.9, drum, "cover")
		cyl(g, root, p + Vector3(0.75, 0.45, 0.2), 0.35, 0.9, drum, "solid")
	# 北と南の通り：リーファーコンテナ（1だん）
	box(g, root, Vector3(-14, 1.3, -19.5), Vector3(6.1, 2.6, 2.44), tex("h_m5", "metal", cols[5], 0.5, 0.35, 1.4), "cover")
	box(g, root, Vector3(14, 1.3, 19.5), Vector3(6.1, 2.6, 2.44), tex("h_m5", "metal", cols[5], 0.5, 0.35, 1.4), "cover")
	# 北の岸かべと海
	var quay := tex("h_quay", "concrete", Color(0.55, 0.55, 0.58), 0.4)
	box(g, root, Vector3(0, 0.15, -24.2), Vector3(100, 0.3, 0.6), quay, "deco")
	for x in range(-40, 41, 8):
		cyl(g, root, Vector3(x, 0.35, -23.7), 0.22, 0.7, mat("h_bollard", Color(0.15, 0.15, 0.16), 0.5, 0.6, 0.0), "deco")
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.01, 0.035, 0.06)
	water.roughness = 0.04
	water.metallic = 0.3
	box(g, root, Vector3(0, -1.2, -60), Vector3(200, 0.2, 70), water, "deco")
	# 大きなクレーン（海の上）
	var yel := tex("h_crane", "metal", Color(0.95, 0.65, 0.08), 0.35, 0.5, 0.6)
	for x in [-10.0, 10.0]:
		for z in [-29.0, -37.0]:
			box(g, root, Vector3(x, 12, z), Vector3(1.2, 24, 1.2), yel, "deco")
	box(g, root, Vector3(0, 24.5, -24), Vector3(2.4, 1.6, 44), yel, "deco")
	box(g, root, Vector3(-10, 24.5, -33), Vector3(1.0, 1.0, 10), yel, "deco")
	box(g, root, Vector3(10, 24.5, -33), Vector3(1.0, 1.0, 10), yel, "deco")
	box(g, root, Vector3(0, 23.5, -33), Vector3(22, 1.2, 1.2), yel, "deco")
	box(g, root, Vector3(0, 22.6, -8), Vector3(3, 2.2, 3), mat("h_cab", Color(0.2, 0.22, 0.25), 0.4, 0.3, 0.0), "deco")
	light(g, Vector3(0, 21.0, -8), Color(1.0, 0.85, 0.6), 4.0, 30.0, true)
	light(g, Vector3(0, 26.0, -44), Color(1.0, 0.1, 0.1), 3.0, 8.0, false)
	# 南の大きな倉庫
	var wh := tex("h_wh", "panel", Color(0.35, 0.37, 0.42), 0.2, 0.2)
	box(g, root, Vector3(0, 7, 30), Vector3(110, 14, 11), wh, "deco")
	var door := mat("h_door", Color(0.1, 0.11, 0.12), 0.6, 0.4, 0.0)
	for x in [-30.0, -10.0, 10.0, 30.0]:
		box(g, root, Vector3(x, 2.8, 24.45), Vector3(7, 5.6, 0.1), door, "deco")
		box(g, root, Vector3(x, 6.3, 24.4), Vector3(7.5, 0.12, 0.2), glow("h_strip", Color(1.0, 0.75, 0.4), 3.0), "deco")
		light(g, Vector3(x, 6.0, 23.0), Color(1.0, 0.78, 0.5), 3.0, 14.0, x == -10.0 or x == 10.0)
	# 東と西：外側のコンテナのかべ
	for side in [-1.0, 1.0]:
		for z in range(-22, 23, 3):
			for lv in 3:
				box(g, root, Vector3(side * 47.5, 1.3 + lv * 2.6, z), Vector3(2.44, 2.6, 3.0), tex("h_m%d" % (absi(z + lv) % cols.size()), "metal", cols[absi(z + lv) % cols.size()], 0.5, 0.35, 1.4), "deco")
	# 投光器のポール
	for p in [Vector3(-16, 0, -22.5), Vector3(16, 0, -22.5), Vector3(-36, 0, 21.5), Vector3(36, 0, 21.5), Vector3(0, 0, 21.5)]:
		box(g, root, p + Vector3(0, 5, 0), Vector3(0.35, 10, 0.35), mat("h_pole", Color(0.3, 0.3, 0.32), 0.5, 0.7, 0.0), "solid")
		box(g, root, p + Vector3(0, 10.1, 0), Vector3(1.6, 0.4, 0.8), glow("h_flood", Color(1.0, 0.95, 0.85), 6.0), "deco")
		light(g, p + Vector3(0, 9.2, signf(-p.z) * 1.0), Color(1.0, 0.9, 0.75), 4.5, 26.0, true)
	# 色のついたあかり（コンテナのすきま）
	for d in [[Vector3(-11, 3.5, -9), Color(0.0, 0.8, 1.0)], [Vector3(11, 3.5, 9), Color(1.0, 0.3, 0.5)], [Vector3(0, 4.0, 0), Color(0.6, 0.5, 1.0)]]:
		light(g, d[0], d[1], 1.6, 12.0, false)


# ------------------------------------------------------------ スノーベース（雪の基地・昼）
static func _snow(g: Node, root: Node3D) -> void:
	_sky(g, Color(0.38, 0.46, 0.6), Color(0.7, 0.74, 0.8), Color(0.6, 0.63, 0.68))
	g.sun.light_color = Color(1.0, 0.97, 0.92)
	g.sun.light_energy = 1.0
	g.sun.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	g.ambient_base = 0.55
	g.env.tonemap_exposure = 0.72 * Game.BRIGHT[Settings.brightness]
	g.env.fog_light_color = Color(0.62, 0.68, 0.76)
	g.env.fog_density = 0.0045
	g.env.glow_hdr_threshold = 2.0
	g.env.glow_intensity = 0.3
	g.env.volumetric_fog_density = 0.0015
	g.env.volumetric_fog_albedo = Color(0.8, 0.85, 0.92)
	var snow := tex("s_snow", "snow", Color(0.8, 0.83, 0.88), 0.12)
	_ground(g, root, snow)
	var conc := tex("s_conc", "concrete", Color(0.7, 0.71, 0.73), 0.3)
	var slab := mat("s_slab", Color(0.8, 0.83, 0.88), 0.9, 0.0, 0.05)
	var slit := mat("s_slit", Color(0.04, 0.045, 0.05), 0.4, 0.0, 0.0)
	var bag := tex("s_bag", "cloth", Color(0.9, 0.88, 0.8), 1.0)
	var crate := tex("s_crate", "wood", Color(0.8, 0.85, 0.7), 0.6)
	# 北と南のバンカー（コンクリートの建物）
	for side in [-1.0, 1.0]:
		for seg in [[-21.5, 12.0, 3.2], [0.0, 13.0, 4.0], [21.5, 12.0, 3.2]]:
			var c := Vector3(seg[0], seg[2] * 0.5, side * 9.4)
			box(g, root, c, Vector3(seg[1], seg[2], 5.6), conc, "wall")
			box(g, root, c + Vector3(0, seg[2] * 0.5 + 0.12, 0), Vector3(seg[1] + 0.4, 0.25, 6.0), slab, "deco")
			for k in [-1.0, 1.0]:
				box(g, root, c + Vector3(k * seg[1] * 0.25, 0.6, -side * 2.81), Vector3(seg[1] * 0.3, 0.35, 0.05), slit, "deco")
			box(g, root, c + Vector3(0, -seg[2] * 0.5 + 1.2, -side * 2.82), Vector3(1.6, 2.4, 0.06), mat("s_door", Color(0.2, 0.26, 0.22), 0.6, 0.3, 0.0), "deco")
			light(g, c + Vector3(0, -seg[2] * 0.5 + 2.8, -side * 3.3), Color(1.0, 0.8, 0.55), 1.6, 8.0, false)
		# アンテナ
		box(g, root, Vector3(3, 7.5, side * 9.4), Vector3(0.12, 7, 0.12), mat("s_metal", Color(0.3, 0.32, 0.34), 0.4, 0.8, 0.0), "deco")
		box(g, root, Vector3(3, 11.1, side * 9.4), Vector3(0.25, 0.25, 0.25), glow("s_red", Color(1.0, 0.1, 0.1), 5.0), "deco")
	# 土のうのかべ（まん中と通り）
	for d in [[Vector3(-18, 0, -2.2), 0.0], [Vector3(18, 0, 2.2), 0.0], [Vector3(-6, 0, 2.4), PI / 2], [Vector3(6, 0, -2.4), PI / 2],
			[Vector3(-23.5, 0, -17), PI / 2], [Vector3(23.5, 0, 17), PI / 2], [Vector3(-8, 0, -18.5), 0.0], [Vector3(8, 0, 18.5), 0.0],
			[Vector3(-34, 0, 14), 0.0], [Vector3(34, 0, -14), 0.0]]:
		sandbags(g, root, d[0], 3.2, d[1], bag)
	for p in [Vector3(0, 0, 0), Vector3(-12, 0, 19), Vector3(12, 0, -19), Vector3(-31, 0, 5.5), Vector3(31, 0, -5.5)]:
		box(g, root, p + Vector3(0, 0.6, 0), Vector3(1.2, 1.2, 1.2), crate, "cover")
		box(g, root, p + Vector3(0.9, 0.6, 0.3), Vector3(1.2, 1.2, 1.2), crate, "solid")
	# ジープ
	var jeep := tex("s_jeep", "metal", Color(0.32, 0.38, 0.26), 0.25, 0.3, 0.3)
	for d in [[Vector3(-30, 0, -5.2), 1.0], [Vector3(30, 0, 5.2), -1.0]]:
		box(g, root, d[0] + Vector3(0, 0.9, 0), Vector3(4.0, 1.2, 2.0), jeep, "cover")
		box(g, root, d[0] + Vector3(d[1] * -0.6, 1.8, 0), Vector3(1.6, 0.7, 1.9), jeep, "deco")
	# もみの木
	var leaf := mat("s_leaf", Color(0.08, 0.2, 0.12), 0.9, 0.0, 0.25, 0.5)
	var trunk := mat("s_trunk", Color(0.25, 0.17, 0.1), 0.9, 0.0, 0.2)
	var cap := mat("s_cap", Color(0.8, 0.83, 0.88), 0.9, 0.0, 0.0)
	var trees := [Vector3(-38, 0, -20), Vector3(-30, 0, -21.5), Vector3(-20, 0, -22), Vector3(-2, 0, -22.5), Vector3(18, 0, -21.5),
		Vector3(31, 0, -20.5), Vector3(-36, 0, 20.5), Vector3(-22, 0, 21.5), Vector3(0, 0, 22.5), Vector3(20, 0, 22), Vector3(32, 0, 21),
		Vector3(-13, 0, -14.5), Vector3(13, 0, 14.5)]
	for t in trees:
		var s := rng.randf_range(0.85, 1.2)
		cyl(g, root, t + Vector3(0, 1.0, 0), 0.25, 2.0, trunk, "cover")
		cyl(g, root, t + Vector3(0, 2.6 * s, 0), 1.5 * s, 2.6 * s, leaf, "deco", 0.0)
		cyl(g, root, t + Vector3(0, 3.9 * s, 0), 1.1 * s, 2.2 * s, leaf, "deco", 0.0)
		cyl(g, root, t + Vector3(0, 4.7 * s, 0), 0.6 * s, 1.1 * s, cap, "deco", 0.0)
	# 見はりやぐら
	var wood := tex("s_wood", "wood", Color(0.75, 0.7, 0.65), 0.8)
	for p in [Vector3(-38, 0, 19), Vector3(38, 0, -19)]:
		for o in [Vector3(-1.2, 0, -1.2), Vector3(1.2, 0, -1.2), Vector3(-1.2, 0, 1.2), Vector3(1.2, 0, 1.2)]:
			box(g, root, p + o + Vector3(0, 2.5, 0), Vector3(0.25, 5, 0.25), wood, "solid")
		box(g, root, p + Vector3(0, 5.1, 0), Vector3(3.2, 0.25, 3.2), wood, "deco")
		box(g, root, p + Vector3(0, 7.0, 0), Vector3(3.6, 0.3, 3.6), cap, "deco")
		light(g, p + Vector3(0, 6.2, 0), Color(1.0, 0.95, 0.85), 2.5, 20.0, true)
	# まわりの雪の岩山
	var rock := tex("s_rock", "rock", Color(0.8, 0.82, 0.86), 0.12)
	for i in 22:
		var a := float(i) / 22.0 * TAU
		var p := Vector3(cos(a) * 52.0, 0, sin(a) * 31.0)
		box(g, root, p + Vector3(0, 4, 0), Vector3(rng.randf_range(8, 14), rng.randf_range(7, 14), rng.randf_range(6, 10)), rock if i % 3 else cap, "deco", rng.randf() * PI)
	# ふる雪
	var parts := GPUParticles3D.new()
	parts.amount = 1800
	parts.lifetime = 9.0
	parts.preprocess = 9.0
	parts.visibility_aabb = AABB(Vector3(-50, -20, -30), Vector3(100, 40, 60))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(46, 0.5, 26)
	pm.direction = Vector3(0.2, -1, 0)
	pm.spread = 15.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0.15, -0.5, 0)
	parts.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.albedo_color = Color(1, 1, 1, 0.9)
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = qm
	parts.draw_pass_1 = q
	g.add_child(parts)
	parts.position = Vector3(0, 14, 0)
	g.extras.append(parts)


# ------------------------------------------------------------ サンセット遺跡（夕やけ）
static func _ruins(g: Node, root: Node3D) -> void:
	_sky(g, Color(0.22, 0.2, 0.42), Color(1.0, 0.55, 0.3), Color(0.55, 0.38, 0.28))
	g.sun.light_color = Color(1.0, 0.64, 0.38)
	g.sun.light_energy = 1.9
	g.sun.rotation_degrees = Vector3(-16.0, -68.0, 0.0)
	g.ambient_base = 1.2
	g.env.tonemap_exposure = 0.92 * Game.BRIGHT[Settings.brightness]
	g.env.adjustment_saturation = 1.0
	g.env.fog_light_color = Color(0.85, 0.52, 0.34)
	g.env.fog_density = 0.007
	g.env.glow_hdr_threshold = 1.4
	g.env.volumetric_fog_albedo = Color(1.0, 0.8, 0.6)
	var sand := tex("r_sand", "sand", Color(0.95, 0.9, 0.85), 0.14)
	_ground(g, root, sand)
	var stone := tex("r_stone", "bricks", Color(1.0, 0.95, 0.9), 0.55)
	var dark := tex("r_dark", "bricks", Color(0.72, 0.62, 0.55), 0.55)
	var pillar := tex("r_pillar", "concrete", Color(0.95, 0.75, 0.52), 0.6)
	var gold := mat("r_gold", Color(0.9, 0.7, 0.25), 0.3, 0.9, 0.0)
	# 北と南：こわれたかべ（高さがばらばら）
	for side in [-1.0, 1.0]:
		for seg in [[-21.5, [4.5, 3.0, 5.2]], [0.0, [5.5, 4.0, 5.5]], [21.5, [3.4, 5.0, 4.2]]]:
			var w := 4.3
			for k in 3:
				var h: float = seg[1][k]
				var x: float = seg[0] + (k - 1) * w
				box(g, root, Vector3(x, h * 0.5, side * 9.4), Vector3(w, h, 3.2), stone if k != 1 else dark, "wall")
				box(g, root, Vector3(x, h + 0.15, side * 9.4), Vector3(w + 0.3, 0.3, 3.5), dark, "deco")
		# アーチ（はしらは当たる、上はかざり）
		for x in [-11.0, 11.0]:
			for o in [-1.9, 1.9]:
				box(g, root, Vector3(x + o, 2.4, side * 9.4), Vector3(0.9, 4.8, 0.9), stone, "cover")
			box(g, root, Vector3(x, 5.1, side * 9.4), Vector3(4.8, 0.7, 1.1), dark, "deco")
	# まん中の広場：はしらの輪と祭だん
	for i in 8:
		var a := float(i) / 8.0 * TAU + PI / 8.0
		var p := Vector3(cos(a) * 6.5, 0, sin(a) * 6.5)
		var h := 4.6 if i % 3 != 0 else 2.0
		cyl(g, root, p + Vector3(0, h * 0.5, 0), 0.45, h, pillar, "cover")
		cyl(g, root, p + Vector3(0, h + 0.12, 0), 0.6, 0.24, dark, "deco")
	box(g, root, Vector3(0, 0.6, 0), Vector3(2.6, 1.2, 2.6), dark, "cover")
	box(g, root, Vector3(0, 1.55, 0), Vector3(0.9, 0.7, 0.9), gold, "deco")
	light(g, Vector3(0, 3.0, 0), Color(1.0, 0.6, 0.25), 2.0, 12.0, false)
	# ひくいかべ・たおれたはしら・岩
	for d in [[Vector3(-18, 0, -1.8), 0.0], [Vector3(18, 0, 1.8), 0.0], [Vector3(-23.5, 0, -17), PI / 2], [Vector3(23.5, 0, 17), PI / 2],
			[Vector3(-8, 0, -18.5), 0.0], [Vector3(8, 0, 18.5), 0.0], [Vector3(-33, 0, -13.5), 0.0], [Vector3(33, 0, 13.5), 0.0]]:
		box(g, root, d[0] + Vector3(0, 0.55, 0), Vector3(3.4, 1.1, 0.9), stone, "cover", d[1])
	var rock := tex("r_rock", "rock", Color(0.85, 0.62, 0.45), 0.25)
	for p in [Vector3(-14, 0, 18.5), Vector3(14, 0, -18.5), Vector3(-30, 0, 5.8), Vector3(30, 0, -5.8), Vector3(-2, 0, 20.5), Vector3(2, 0, -20.5)]:
		box(g, root, p + Vector3(0, 0.7, 0), Vector3(1.8, 1.4, 1.5), rock, "cover", rng.randf() * PI)
	for d in [[Vector3(-22, 0.45, 18), 0.3], [Vector3(22, 0.45, -18), -0.4]]:
		var col := cyl(g, root, d[0], 0.45, 4.0, stone, "deco")
		col.basis = Basis(Vector3.UP, d[1]) * Basis(Vector3.FORWARD, PI / 2)
		box(g, root, d[0], Vector3(4.0, 0.9, 0.9), stone, "cover", d[1]).visible = false
	# スタートのそばのオベリスク
	for p in [Vector3(-36, 0, -13), Vector3(-36, 0, 13), Vector3(36, 0, -13), Vector3(36, 0, 13)]:
		box(g, root, p + Vector3(0, 3.5, 0), Vector3(1.3, 7, 1.3), dark, "wall")
		box(g, root, p + Vector3(0, 7.3, 0), Vector3(0.7, 0.6, 0.7), gold, "deco")
	# たいまつ
	for p in [Vector3(-11, 2.2, -7.4), Vector3(11, 2.2, -7.4), Vector3(-11, 2.2, 7.4), Vector3(11, 2.2, 7.4)]:
		box(g, root, p, Vector3(0.15, 0.4, 0.15), glow("r_fire", Color(1.0, 0.5, 0.15), 6.0), "deco")
		light(g, p + Vector3(0, 0.3, 0), Color(1.0, 0.55, 0.2), 2.2, 10.0, false)
	# まわりのがけ
	for i in 24:
		var a := float(i) / 24.0 * TAU
		var p := Vector3(cos(a) * 53.0, 0, sin(a) * 32.0)
		box(g, root, p + Vector3(0, 5, 0), Vector3(rng.randf_range(9, 15), rng.randf_range(8, 18), rng.randf_range(7, 11)), stone if i % 2 else rock, "deco", rng.randf() * PI)
	# 布の日よけ（色のアクセント）
	var cloth := mat("r_cloth", Color(0.65, 0.15, 0.1), 0.9, 0.0, 0.1)
	var cloth2 := mat("r_cloth2", Color(0.1, 0.45, 0.45), 0.9, 0.0, 0.1)
	for d in [[Vector3(-30, 3.0, -19.5), cloth], [Vector3(30, 3.0, 19.5), cloth2], [Vector3(-2, 3.2, -21.0), cloth2], [Vector3(2, 3.2, 21.0), cloth]]:
		box(g, root, d[0], Vector3(4, 0.08, 2.5), d[1], "deco", 0.0)
		for o in [Vector3(-1.9, -1.5, -1.1), Vector3(1.9, -1.5, -1.1), Vector3(-1.9, -1.5, 1.1), Vector3(1.9, -1.5, 1.1)]:
			box(g, root, d[0] + o, Vector3(0.12, 3.0, 0.12), mat("r_pole", Color(0.35, 0.25, 0.15), 0.9, 0.0, 0.0), "solid")
