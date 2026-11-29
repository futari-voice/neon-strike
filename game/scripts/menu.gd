class_name Menu
extends Node3D
## タイトル画面：武器がまわって、スキン・画質・感度をえらべる

var main: Node
var pivot: Node3D
var models: Array = []
var view_idx := 0
var skin_btn: Button
var weapon_btn: Button
var quality_btn: Button
var sens_btn: Button
var diff_btn: Button
var bright_btn: Button
var assist_btn: Button
var music_btn: Button
var sfx_btn: Button
var main_box: VBoxContainer
var set_box: VBoxContainer
var skin_title: Label
var skin_rarity: Label
var env: Environment
var online_ui: OnlineMenu
var ui_layer: CanvasLayer
var invite_popup: Control

static var _theme: Theme


static func make_theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = Settings.font_ui
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.03, 0.04, 0.08, 0.78)
	n.border_color = Color(0.0, 0.85, 1.0, 0.8)
	n.set_border_width_all(2)
	n.set_corner_radius_all(10)
	n.set_content_margin_all(10)
	var h := n.duplicate()
	h.bg_color = Color(0.0, 0.35, 0.45, 0.85)
	var p := n.duplicate()
	p.bg_color = Color(0.9, 0.1, 0.55, 0.85)
	p.border_color = Color(1.0, 0.4, 0.8)
	_theme.set_stylebox("normal", "Button", n)
	_theme.set_stylebox("hover", "Button", h)
	_theme.set_stylebox("pressed", "Button", p)
	_theme.set_stylebox("focus", "Button", h)
	_theme.set_color("font_color", "Button", Color(0.92, 0.97, 1.0))
	_theme.set_color("font_hover_color", "Button", Color.WHITE)
	return _theme


func _ready() -> void:
	_build_scene()
	_build_ui()
	_show_weapon()
	Music.play("bgm_menu")
	Music.ambience(false)
	Net.invite_received.connect(_on_invite)


func _build_scene() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.03)
	# 金属に映りこむ景色（背景は暗いまま）
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.15, 0.2, 0.45)
	sm.sky_horizon_color = Color(0.9, 0.4, 0.7)
	sm.ground_horizon_color = Color(0.3, 0.8, 1.0)
	sm.ground_bottom_color = Color(0.05, 0.05, 0.1)
	sm.sky_energy_multiplier = 1.2
	sky.sky_material = sm
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.2, 0.21, 0.3)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.9
	env.ssr_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
	we.environment = env
	add_child(we)
	var cam := Camera3D.new()
	cam.position = Vector3(0.2, 0.42, 1.55)
	cam.fov = 40.0
	add_child(cam)
	cam.look_at(Vector3(0.12, 0.12, 0.0))
	cam.current = true
	# ピカピカの床
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	floor_mi.material_override = Mats.std(Color(0.02, 0.02, 0.03), 0.6, 0.15)
	floor_mi.position.y = -0.45
	add_child(floor_mi)
	# ネオンのライト（影つき）
	var lights := [[Vector3(-1.6, 1.4, 0.8), Color(1.0, 0.1, 0.6), 6.0], [Vector3(2.2, 1.2, -0.6), Color(0.0, 0.85, 1.0), 6.0],
		[Vector3(0.6, 2.4, 1.6), Color(1.0, 0.95, 0.9), 2.5]]
	for d in lights:
		var l := OmniLight3D.new()
		l.position = d[0]
		l.light_color = d[1]
		l.light_energy = d[2]
		l.omni_range = 7.0
		l.shadow_enabled = true
		add_child(l)
	for x in [-0.3, 2.6]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.06, 3.0, 0.06)
		bar.mesh = bm
		bar.material_override = Mats.glow(Color(1.0, 0.1, 0.6) if x < 0.0 else Color(0.0, 0.85, 1.0), 6.0)
		bar.position = Vector3(x, 1.0, -2.6)
		add_child(bar)
	pivot = Node3D.new()
	pivot.position = Vector3(0.5, 0.16, 0.0)
	add_child(pivot)
	for w in Player.WEAPONS:
		var m: Node3D = load("res://assets/%s.fbx" % w["id"]).instantiate()
		pivot.add_child(m)
		var mi_list := m.find_children("*", "MeshInstance3D", true, false)
		var aabb := AABB()
		var first := true
		for mi in mi_list:
			var a: AABB = mi.transform * mi.get_aabb()
			aabb = a if first else aabb.merge(a)
			first = false
		var s := 0.95 / maxf(aabb.size.x, 0.01)
		s = minf(s, 3.5)
		m.scale = Vector3.ONE * s
		m.position = -aabb.get_center() * s
		m.visible = false
		models.append(m)


func _build_ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	ui_layer = cl
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(root)
	var title := Label.new()
	title.text = "NEON STRIKE"
	title.add_theme_font_override("font", Settings.font_title)
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(0.0, 0.92, 1.0))
	title.add_theme_color_override("font_outline_color", Color(1.0, 0.1, 0.6))
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_shadow_color", Color(1.0, 0.1, 0.6, 0.5))
	title.add_theme_constant_override("shadow_offset_x", 4)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.position = Vector2(44, 30)
	root.add_child(title)
	var sub := Label.new()
	sub.text = "ネオン・ストライク ─ 5対5 チームバトル"
	sub.add_theme_font_override("font", Settings.font_head)
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color(1.0, 0.6, 0.85))
	sub.position = Vector2(50, 126)
	root.add_child(sub)

	# メイン
	main_box = VBoxContainer.new()
	main_box.position = Vector2(48, 176)
	main_box.add_theme_constant_override("separation", 10)
	root.add_child(main_box)
	var play := _btn("▶  プレイ", func():
		Sfx.play(self, "ui_select")
		main.start_game())
	play.custom_minimum_size = Vector2(420, 76)
	play.add_theme_font_override("font", Settings.font_head)
	play.add_theme_font_size_override("font_size", 34)
	main_box.add_child(play)
	var online_btn := _btn("🌐  オンライン（野良・フレンド）", func(): open_online())
	online_btn.add_theme_font_size_override("font_size", 24)
	main_box.add_child(online_btn)
	weapon_btn = _btn("", func(): _cycle_weapon())
	main_box.add_child(weapon_btn)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 8)
	var prev := _btn("◀", func(): _cycle_skin(-1))
	prev.custom_minimum_size = Vector2(60, 52)
	prev.alignment = HORIZONTAL_ALIGNMENT_CENTER
	sh.add_child(prev)
	skin_btn = _btn("", func(): _cycle_skin(1))
	skin_btn.custom_minimum_size = Vector2(352, 52)
	sh.add_child(skin_btn)
	main_box.add_child(sh)
	diff_btn = _btn("", func(): _cycle("difficulty", 3))
	main_box.add_child(diff_btn)
	main_box.add_child(_btn("⚙  せってい", func(): _show_settings(true)))
	if not Settings.is_mobile:
		main_box.add_child(_btn("おわる", func(): get_tree().quit()))

	# せってい
	set_box = VBoxContainer.new()
	set_box.position = Vector2(48, 176)
	set_box.add_theme_constant_override("separation", 10)
	set_box.visible = false
	root.add_child(set_box)
	quality_btn = _btn("", func(): _cycle_quality())
	set_box.add_child(quality_btn)
	bright_btn = _btn("", func(): _cycle("brightness", 3))
	set_box.add_child(bright_btn)
	sens_btn = _btn("", func(): _cycle_sens())
	set_box.add_child(sens_btn)
	music_btn = _btn("", func(): _cycle_vol("music_vol"))
	set_box.add_child(music_btn)
	sfx_btn = _btn("", func(): _cycle_vol("sfx_vol"))
	set_box.add_child(sfx_btn)
	assist_btn = _btn("", func():
		Settings.aim_assist = not Settings.aim_assist
		Settings.save()
		_refresh())
	set_box.add_child(assist_btn)
	set_box.add_child(_btn("◀  もどる", func(): _show_settings(false)))

	# 右がわ：スキンの名前とレア度
	skin_rarity = Label.new()
	skin_rarity.add_theme_font_size_override("font_size", 24)
	skin_rarity.add_theme_constant_override("outline_size", 6)
	skin_rarity.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	skin_rarity.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skin_rarity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skin_rarity.position = Vector2(-560, 470)
	skin_rarity.size = Vector2(520, 40)
	root.add_child(skin_rarity)
	skin_title = Label.new()
	skin_title.add_theme_font_override("font", Settings.font_head)
	skin_title.add_theme_font_size_override("font_size", 46)
	skin_title.add_theme_constant_override("outline_size", 8)
	skin_title.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	skin_title.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	skin_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skin_title.position = Vector2(-560, 505)
	skin_title.size = Vector2(520, 64)
	root.add_child(skin_title)
	var help := Label.new()
	help.text = "PC：WASD 移動 / マウス 視点 / 左クリック うつ / 右クリック ねらう / R リロード / 1〜4 武器 / Shift ダッシュ / Ctrl しゃがむ / Esc ポーズ" if not Settings.is_mobile else "左でいどう・右でしてん・ボタンでうつ"
	help.add_theme_font_size_override("font_size", 15)
	help.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(48, -40)
	root.add_child(help)
	_refresh()


func _exit_tree() -> void:
	if Net.invite_received.is_connected(_on_invite):
		Net.invite_received.disconnect(_on_invite)


func open_online() -> void:
	if online_ui != null:
		return
	online_ui = OnlineMenu.new()
	online_ui.menu = self
	ui_layer.add_child(online_ui)


func close_online() -> void:
	if online_ui != null:
		online_ui.queue_free()
		online_ui = null


func _on_invite(from_name: String, room: String) -> void:
	# フレンドからの招待
	if invite_popup != null:
		invite_popup.queue_free()
	Sfx.play(self, "ui_select")
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.02, 0.1, 0.96)
	sb.border_color = Color(1.0, 0.3, 0.8)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	p.theme = make_theme()
	p.custom_minimum_size = Vector2(520, 0)
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.offset_left = -260
	p.offset_right = 260
	p.offset_top = 20
	var v := VBoxContainer.new()
	p.add_child(v)
	var l := Label.new()
	l.text = "%s から試合にさそわれました！" % from_name
	l.add_theme_font_size_override("font_size", 22)
	v.add_child(l)
	var h := HBoxContainer.new()
	h.add_child(_btn("参加する", func():
		p.queue_free()
		main.start_online(room)))
	h.add_child(_btn("あとで", func(): p.queue_free()))
	for b in h.get_children():
		b.custom_minimum_size = Vector2(240, 50)
	v.add_child(h)
	ui_layer.add_child(p)
	invite_popup = p


func _show_settings(on: bool) -> void:
	main_box.visible = not on
	set_box.visible = on


func _cycle_vol(prop: String) -> void:
	var v := int(Settings.get(prop)) + 1
	if v > 10:
		v = 0
	Settings.set(prop, v)
	Settings.apply_volume()
	Settings.save()
	_refresh()


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.theme = make_theme()
	b.custom_minimum_size = Vector2(420, 52)
	b.add_theme_font_size_override("font_size", 22)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func(): Sfx.play(self, "ui_click"))
	b.pressed.connect(cb)
	return b


func _refresh() -> void:
	weapon_btn.text = "ぶきを見る：%s  ▶" % Player.WEAPONS[view_idx]["name"]
	var wid: String = Player.WEAPONS[view_idx]["id"]
	var d: Dictionary = Mats.SKIN_DEFS[Settings.skin_for(wid)]
	skin_btn.text = "スキン：%s  ▶" % d["name"]
	var rc: Color = Mats.RARITY_COLORS[d["rarity"]]
	skin_title.text = d["name"]
	skin_title.add_theme_color_override("font_color", rc.lightened(0.2))
	skin_rarity.text = "★".repeat(d["rarity"] + 1) + "  " + Mats.RARITY_NAMES[d["rarity"]]
	skin_rarity.add_theme_color_override("font_color", rc)
	diff_btn.text = "てきの強さ：%s  ▶" % Settings.DIFF_NAMES[Settings.difficulty]
	quality_btn.text = "画質：%s  ▶" % Settings.QUALITY_NAMES[Settings.quality]
	bright_btn.text = "明るさ：%s  ▶" % Settings.BRIGHT_NAMES[Settings.brightness]
	sens_btn.text = "感度：%.1f  ▶" % Settings.sensitivity
	music_btn.text = "BGM の音量：%s  ▶" % _vol_bar(Settings.music_vol)
	sfx_btn.text = "効果音の音量：%s  ▶" % _vol_bar(Settings.sfx_vol)
	assist_btn.text = "ねらいアシスト：%s  ▶" % ("ON" if Settings.aim_assist else "OFF")


func _vol_bar(v: int) -> String:
	return "■".repeat(v) + "□".repeat(10 - v) if v > 0 else "OFF"


func _show_weapon() -> void:
	for i in models.size():
		models[i].visible = (i == view_idx)
		Mats.apply_skin(models[i], Settings.skin_for(Player.WEAPONS[i]["id"]))


func _cycle_weapon() -> void:
	view_idx = (view_idx + 1) % models.size()
	_show_weapon()
	_refresh()


func _cycle(prop: String, n: int) -> void:
	Settings.set(prop, (int(Settings.get(prop)) + 1) % n)
	Settings.save()
	_refresh()


func _cycle_skin(dir: int) -> void:
	var wid: String = Player.WEAPONS[view_idx]["id"]
	var i := Settings.SKINS.find(Settings.skin_for(wid))
	Settings.weapon_skins[wid] = Settings.SKINS[(i + dir + Settings.SKINS.size()) % Settings.SKINS.size()]
	Settings.save()
	_show_weapon()
	_refresh()


func _cycle_quality() -> void:
	Settings.quality = (Settings.quality + 1) % 4
	Settings.save()
	_refresh()


func _cycle_sens() -> void:
	var s := Settings.sensitivity + 0.2
	if s > 2.01:
		s = 0.4
	Settings.sensitivity = snappedf(s, 0.1)
	Settings.save()
	_refresh()


func _process(delta: float) -> void:
	pivot.rotation.y += delta * 0.6
