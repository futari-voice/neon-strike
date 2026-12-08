class_name Menu
extends Node3D
## ロビー：自分のキャラ・モードえらび・パーティ・ロッカー（ラップ）・ケース・デイリークエスト・フレンド・せってい

const MODE_ORDER := ["2v2", "5v5", "rank2", "rank5"]
const TILE_W := 132.0
const TILE_STEP := 140.0
const STRIP_N := 46
const STRIP_WIN := 40
const CYAN := Color(0.0, 0.9, 1.0)
const PINK := Color(1.0, 0.3, 0.75)
const GOLD := Color(1.0, 0.82, 0.3)

static var sel_mode := "5v5"
static var vs_online := -1
static var sel_map := "random"   # 0 = ボットと / 1 = オンライン（-1 = まだ決めていない）
static var _theme: Theme

var main: Node
var env: Environment
var cam: Camera3D
var char_root: Node3D
var char_model: Node3D
var stage_nodes: Array = []
var weapon_light: OmniLight3D
var pivot: Node3D
var models: Array = []
var view_idx := 0
var preview_skin := ""
var preview_char := ""
var shown_char := ""
var locker_char := true
var case_char := false
var lmode_btns: Array = []
var wtab_row: HBoxContainer
var case_strip_nodes: Array = []
var page := "home"
var anim_t := 0.0
var fov_target := 38.0

var ui_layer: CanvasLayer
var root: Control
var pages := {}
var nav_btns := {}
var name_lbl: Label
var level_lbl: Label
var xp_lbl: Label
var xp_meter: Meter
var keys_lbl: Label
var rank_lbls: Array = []
var toast: Label

var mode_cards := {}
var vs_btns: Array = []
var diff_btn: Button
var map_btn: Button
var start_btn: Button
var play_msg: Label
var searching := false
var wait_hub := false
var quest_box: VBoxContainer
var quest_timer: Label
var reroll_lbl: Label
var tick_t := 0.0

var wtab_btns: Array = []
var wrap_grid: GridContainer
var wrap_title: Label
var wrap_rarity: Label
var wrap_state: Label
var collect_lbl: Label

var case_keys: Label
var strip_clip: Control
var strip: HBoxContainer
var open_btn: Button
var equip_btn: Button
var case_result: Label
var spinning := false
var spin_last := -1
var last_item := {}

var set_btns := {}
var online_ui: OnlineMenu
var invite_popup: Control
var party_bar: PanelContainer
var party_lbl: Label
var party_add_btn: Button
var party_leave_btn: Button
var party_popup: Control
var party_list: VBoxContainer
var pinv_popup: Control
var party_slots: Array = []   # [{node, id, look, tag}]
const PARTY_SLOTS := [Vector3(0.78, 0.1, -0.85), Vector3(-0.78, 0.1, -0.85), Vector3(1.42, 0.1, -1.7), Vector3(-1.42, 0.1, -1.7)]
var ver_btn: Button
var upd_popup: Control
var upd_meter: Meter
var upd_msg: Label
var upd_btns: HBoxContainer


static func make_theme() -> Theme:
	return UI.theme()


func _ready() -> void:
	if vs_online == -1:
		vs_online = 1 if Net.has_server() else 0
	Profile.refresh_quests()
	_build_scene()
	_build_ui()
	_show_weapon()
	_set_page("home")
	Music.play("bgm_menu")
	Music.ambience(false)
	Net.invite_received.connect(_on_invite)
	Net.matched.connect(_on_matched)
	Net.hub_changed.connect(_on_hub_changed)
	Net.party_changed.connect(_on_party_changed)
	Net.party_invite_received.connect(_on_party_invite)
	Net.info_received.connect(_on_net_info)
	Net.friends_changed.connect(_refresh_party_popup)
	Profile.changed.connect(_refresh_top)
	Updater.found.connect(_on_update_found)
	Updater.progress.connect(_on_update_progress)
	Updater.failed.connect(_on_update_failed)
	Updater.ready_to_restart.connect(_on_update_ready)
	if Net.has_server():
		Net.connect_hub()
	_on_party_changed()
	if not Net.party_invites.is_empty():
		var last: Dictionary = Net.party_invites[-1]
		_on_party_invite(last["from"], last["party"])
	Updater.check.call_deferred()


func _exit_tree() -> void:
	for pair in [[Net.invite_received, _on_invite], [Net.matched, _on_matched], [Net.hub_changed, _on_hub_changed],
			[Net.party_changed, _on_party_changed], [Net.party_invite_received, _on_party_invite],
			[Net.info_received, _on_net_info], [Net.friends_changed, _refresh_party_popup],
			[Profile.changed, _refresh_top], [Updater.found, _on_update_found], [Updater.progress, _on_update_progress],
			[Updater.failed, _on_update_failed], [Updater.ready_to_restart, _on_update_ready]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])


# ============================================================ 3Dのステージ
func _build_scene() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.03)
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
	env.ambient_light_energy = 1.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 1.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.02, 0.07)
	env.fog_density = 0.045
	env.ssr_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
	we.environment = env
	add_child(we)

	cam = Camera3D.new()
	cam.position = Vector3(0, 1.25, 4.6)
	cam.fov = 38.0
	add_child(cam)
	cam.look_at(Vector3(0, 1.0, 0))
	cam.current = true

	# ピカピカの床と、光るステージ
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mi.mesh = pm
	floor_mi.material_override = Mats.std(Color(0.02, 0.02, 0.03), 0.6, 0.15)
	add_child(floor_mi)
	var stage := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.15
	cm.bottom_radius = 1.2
	cm.height = 0.1
	stage.mesh = cm
	stage.material_override = Mats.std(Color(0.05, 0.05, 0.07), 0.9, 0.3)
	stage.position.y = 0.05
	add_child(stage)
	stage_nodes.append(stage)
	for r in [[1.12, 1.19, CYAN, 0.1], [1.5, 1.54, PINK, 0.01]]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = r[0]
		tm.outer_radius = r[1]
		ring.mesh = tm
		ring.material_override = Mats.glow(r[2], 4.0)
		ring.scale.y = 0.4
		ring.position.y = r[3]
		add_child(ring)
		stage_nodes.append(ring)

	# ネオンのライト（影つき）
	var lights := [[Vector3(-2.6, 2.3, 1.4), PINK, 5.0, true], [Vector3(2.7, 2.0, 0.4), CYAN, 5.0, true],
		[Vector3(0.8, 3.4, 3.4), Color(1.0, 0.95, 0.9), 2.2, true], [Vector3(0, 2.5, -2.0), Color(0.5, 0.3, 1.0), 3.0, false]]
	for d in lights:
		var l := OmniLight3D.new()
		l.position = d[0]
		l.light_color = d[1]
		l.light_energy = d[2]
		l.omni_range = 8.0
		l.shadow_enabled = d[3]
		add_child(l)
	# うしろのネオン
	var bars := [[-4.6, PINK], [-3.0, CYAN], [3.0, PINK], [4.6, CYAN]]
	for b in bars:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 5.0, 0.08)
		bar.mesh = bm
		bar.material_override = Mats.glow(b[1], 5.0)
		bar.position = Vector3(b[0], 2.5, -4.0)
		add_child(bar)
	for y in [3.9, 0.35]:
		var hb := MeshInstance3D.new()
		var hm := BoxMesh.new()
		hm.size = Vector3(9.4, 0.06, 0.06)
		hb.mesh = hm
		hb.material_override = Mats.glow(PINK if y > 1.0 else CYAN, 3.0)
		hb.position = Vector3(0, y, -4.1)
		add_child(hb)

	# 自分のキャラ（ぶきを持って立っている）
	char_root = Node3D.new()
	char_root.position = Vector3(0, 0.1, 0)
	char_root.rotation.y = PI - 0.3
	add_child(char_root)
	_set_char_model(Settings.character)
	# パーティのなかまが立つ場所（自分のうしろの左右）
	for pos in PARTY_SLOTS:
		var n := Node3D.new()
		n.position = pos
		n.rotation.y = PI - 0.15 * signf(pos.x)
		add_child(n)
		party_slots.append({"node": n, "id": "", "look": "", "model": null, "tag": null})

	weapon_light = OmniLight3D.new()
	weapon_light.position = Vector3(0.3, 1.7, 2.3)
	weapon_light.light_energy = 1.6
	weapon_light.omni_range = 4.0
	weapon_light.visible = false
	add_child(weapon_light)

	# ロッカーとケースで見る、大きいぶき
	pivot = Node3D.new()
	pivot.position = Vector3(0.38, 1.02, 0)
	add_child(pivot)
	for w in Player.WEAPONS:
		var m: Node3D = load("res://assets/%s.fbx" % w["id"]).instantiate()
		pivot.add_child(m)
		var aabb := AABB()
		var first := true
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = mi.transform * mi.get_aabb()
			aabb = a if first else aabb.merge(a)
			first = false
		var s := minf(1.25 / maxf(aabb.size.x, 0.01), 4.5)
		m.scale = Vector3.ONE * s
		m.position = -aabb.get_center() * s
		m.visible = false
		models.append(m)


func _set_char_model(id: String) -> void:
	# ロビーに立つキャラを入れかえる（銃は持たない・うでを下ろす）
	if char_model != null:
		char_model.queue_free()
	shown_char = id
	char_model = Chars.make(id)
	char_root.add_child(char_model)
	Mats.apply_bot(char_model, "blue", false)
	char_model.relax()


func _show_weapon() -> void:
	for i in models.size():
		models[i].visible = (i == view_idx)
		var wid: String = Player.WEAPONS[i]["id"]
		var sk := preview_skin if (i == view_idx and preview_skin != "") else Settings.skin_for(wid)
		Mats.apply_skin(models[i], sk)


# ============================================================ 画面（UI）
func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = make_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(root)
	# 画面のはしを暗くして、パネルの文字を読みやすく（まん中のキャラは明るいまま）
	var side := UI.gradient_rect([[0.0, Color(0.01, 0.01, 0.03, 0.78)], [0.36, Color(0.01, 0.01, 0.03, 0.25)], [0.5, Color(0, 0, 0, 0)],
		[0.64, Color(0.01, 0.01, 0.03, 0.25)], [1.0, Color(0.01, 0.01, 0.03, 0.78)]], false)
	side.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(side)
	var topg := UI.gradient_rect([[0.0, Color(0.01, 0.01, 0.03, 0.85)], [1.0, Color(0.01, 0.01, 0.03, 0.0)]], true)
	_anchor(topg, 0, 0, 1, 0, 0, 0, 0, 120)
	root.add_child(topg)
	var botg := UI.gradient_rect([[0.0, Color(0.01, 0.01, 0.03, 0.0)], [1.0, Color(0.01, 0.01, 0.03, 0.92)]], true)
	_anchor(botg, 0, 1, 1, 1, 0, -130, 0, 0)
	root.add_child(botg)
	_build_top()
	_build_home()
	_build_locker()
	_build_case()
	_build_settings()
	_build_nav()
	toast = _lbl("", 28, GOLD, Settings.font_head)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(toast, 0.5, 0.0, 0.5, 0.0, -500, 92, 500, 134)
	toast.modulate.a = 0.0
	root.add_child(toast)
	# 右上（ランクの下）：ゲームの版（新しい版があるときは 金色になって おせる）
	ver_btn = Button.new()
	ver_btn.flat = true
	ver_btn.text = Updater.label()
	ver_btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver_btn.add_theme_font_size_override("font_size", 15)
	ver_btn.add_theme_constant_override("outline_size", 4)
	ver_btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	for st in ["normal", "hover", "pressed", "focus"]:
		ver_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	ver_btn.add_theme_color_override("font_color", Color(0.55, 0.6, 0.7))
	ver_btn.focus_mode = Control.FOCUS_NONE
	_anchor(ver_btn, 1, 0, 1, 0, -432, 66, -24, 92)
	ver_btn.pressed.connect(func():
		if Updater.has_update():
			_show_update(Updater.latest))
	root.add_child(ver_btn)


func _build_top() -> void:
	var logo := _lbl("NEON STRIKE", 32, CYAN, Settings.font_title)
	logo.add_theme_color_override("font_outline_color", Color(1.0, 0.1, 0.6))
	logo.add_theme_constant_override("outline_size", 4)
	_anchor(logo, 0, 0, 0, 0, 28, 22, 330, 66)
	root.add_child(logo)
	# プレイヤーカード：レベルのバッジ＋名前＋XPのバー
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UI.box(Color(0.0, 0.55, 0.65, 0.95), CYAN, 2, 8, 0.3, CYAN))
	_anchor(badge, 0, 0, 0, 0, 340, 16, 404, 72)
	root.add_child(badge)
	level_lbl = _lbl("", 24, Color.WHITE, Settings.font_num)
	level_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(level_lbl)
	var lv := _lbl("LV", 10, Color(0.8, 1.0, 1.0), Settings.font_num)
	_anchor(lv, 0, 0, 0, 0, 346, 17, 380, 30)
	root.add_child(lv)
	name_lbl = _lbl("", 22, Color.WHITE)
	_anchor(name_lbl, 0, 0, 0, 0, 416, 14, 760, 44)
	root.add_child(name_lbl)
	xp_meter = Meter.new()
	xp_meter.color = CYAN
	_anchor(xp_meter, 0, 0, 0, 0, 416, 50, 616, 60)
	root.add_child(xp_meter)
	xp_lbl = _lbl("", 14, UI.SUB, Settings.font_num)
	_anchor(xp_lbl, 0, 0, 0, 0, 626, 44, 800, 66)
	root.add_child(xp_lbl)

	# 右上：キーの数とランク（小さいチップにまとめる）
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UI.box(Color(0.12, 0.09, 0.02, 0.9), Color(GOLD.r, GOLD.g, GOLD.b, 0.6), 1, 8))
	_anchor(chip, 1, 0, 1, 0, -392, 22, -292, 64)
	root.add_child(chip)
	var kh := HBoxContainer.new()
	kh.alignment = BoxContainer.ALIGNMENT_CENTER
	kh.add_theme_constant_override("separation", 6)
	chip.add_child(kh)
	var ki := KeyIcon.new()
	ki.custom_minimum_size = Vector2(30, 26)
	kh.add_child(ki)
	keys_lbl = _lbl("", 22, GOLD, Settings.font_num)
	kh.add_child(keys_lbl)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 2)
	_anchor(rv, 1, 0, 1, 0, -280, 14, -28, 74)
	root.add_child(rv)
	for i in 2:
		var rl := _lbl("", 17, Color.WHITE)
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rv.add_child(rl)
		rank_lbls.append(rl)


func _build_home() -> void:
	# 左：モードをえらんでスタート
	var lp := _side_panel(true)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	lp.add_child(v)
	v.add_child(UI.heading("MODE SELECT", "モード選択", CYAN))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for m in MODE_ORDER:
		var b := Button.new()
		b.custom_minimum_size = Vector2(197, 96)
		b.pressed.connect(func():
			Sfx.play(self, "ui_click")
			if Net.in_party() and not Net.is_party_leader():
				play_msg.text = "モードはパーティリーダーが選びます"
				return
			if not searching:
				sel_mode = m
				Net.set_party_mode(m)
			_refresh_home())
		var t := _lbl(Game.MODES[m]["name"], 28 if not Game.MODES[m]["ranked"] else 24, Color.WHITE, Settings.font_head)
		_anchor(t, 0, 0, 1, 0, 12, 8, -8, 44)
		b.add_child(t)
		var sub := _lbl("", 15, UI.SUB)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_anchor(sub, 0, 0, 1, 0, 12, 46, -8, 92)
		b.add_child(sub)
		grid.add_child(b)
		mode_cards[m] = {"btn": b, "title": t, "sub": sub}
	var vh := HBoxContainer.new()
	vh.add_theme_constant_override("separation", 10)
	var vl := _lbl("対戦相手", 18, UI.SUB)
	vl.custom_minimum_size = Vector2(70, 0)
	vh.add_child(vl)
	for i in 2:
		var idx := i
		var b := _btn(["ボット", "オンライン"][i], func():
			if Net.in_party() and idx == 0:
				play_msg.text = "パーティ中はオンライン対戦になります"
				return
			if not searching:
				vs_online = idx
			_refresh_home(), Vector2(162, 48), 20)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		vh.add_child(b)
		vs_btns.append(b)
	v.add_child(vh)
	var oh := HBoxContainer.new()
	oh.add_theme_constant_override("separation", 10)
	diff_btn = _btn("", func():
		Settings.difficulty = (Settings.difficulty + 1) % 3
		Settings.save()
		_refresh_home(), Vector2(197, 48), 16)
	oh.add_child(diff_btn)
	map_btn = _btn("", func():
		var opts: Array = ["random"] + Maps.LIST
		sel_map = opts[(opts.find(sel_map) + 1) % opts.size()]
		_refresh_home(), Vector2(197, 48), 16)
	oh.add_child(map_btn)
	v.add_child(oh)
	start_btn = _btn("", func(): _start(), Vector2(404, 76), 34)
	start_btn.add_theme_font_override("font", Settings.font_title)
	start_btn.theme_type_variation = "Primary"
	start_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(start_btn)
	play_msg = _lbl("", 17, Color(1.0, 0.85, 0.45))
	play_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	play_msg.custom_minimum_size = Vector2(404, 0)
	v.add_child(play_msg)

	# 右：デイリークエスト
	var rp := _side_panel(false)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	rp.add_child(rv)
	rv.add_child(UI.heading("DAILY QUESTS", "デイリークエスト", PINK))
	quest_timer = _lbl("", 15, UI.SUB)
	rv.add_child(quest_timer)
	quest_box = VBoxContainer.new()
	quest_box.add_theme_constant_override("separation", 8)
	rv.add_child(quest_box)
	reroll_lbl = _lbl("", 15, UI.SUB)
	rv.add_child(reroll_lbl)
	_build_party_bar()
	pages["home"] = [lp, rp, party_bar]
	_build_quests()


func _build_locker() -> void:
	var lp := _side_panel(true)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	lp.add_child(v)
	v.add_child(UI.heading("LOCKER", "ロッカー", CYAN))
	var mh := HBoxContainer.new()
	mh.add_theme_constant_override("separation", 8)
	for i in 2:
		var is_char := i == 0
		var mb := _btn(["キャラクター", "武器スキン"][i], func():
			locker_char = is_char
			preview_char = ""
			preview_skin = ""
			_show_weapon()
			_update_view()
			_refresh_locker(), Vector2(198, 48), 20)
		mb.alignment = HORIZONTAL_ALIGNMENT_CENTER
		mh.add_child(mb)
		lmode_btns.append(mb)
	v.add_child(mh)
	var th := HBoxContainer.new()
	wtab_row = th
	th.add_theme_constant_override("separation", 4)
	for i in Player.WEAPONS.size():
		var idx := i
		var b := _btn(Player.WEAPONS[i]["name"], func():
			view_idx = idx
			preview_skin = ""
			_show_weapon()
			_refresh_locker(), Vector2(98, 46), 15)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		th.add_child(b)
		wtab_btns.append(b)
	v.add_child(th)
	wrap_grid = GridContainer.new()
	wrap_grid.columns = 3
	wrap_grid.add_theme_constant_override("h_separation", 6)
	wrap_grid.add_theme_constant_override("v_separation", 6)
	v.add_child(wrap_grid)
	collect_lbl = _lbl("", 16, UI.SUB)
	v.add_child(collect_lbl)

	var info := VBoxContainer.new()
	_anchor(info, 1, 1, 1, 1, -620, -230, -28, -78)
	info.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(info)
	wrap_rarity = _lbl("", 22, Color.WHITE)
	wrap_rarity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(wrap_rarity)
	wrap_title = _lbl("", 44, Color.WHITE, Settings.font_head)
	wrap_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(wrap_title)
	wrap_state = _lbl("", 19, Color(0.8, 0.85, 0.95))
	wrap_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(wrap_state)
	pages["locker"] = [lp, info]


func _build_case() -> void:
	var box := Control.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var title := _lbl("ネオンケース", 40, Color.WHITE, Settings.font_head)
	title.add_theme_color_override("font_outline_color", Color(PINK.r, PINK.g, PINK.b, 0.9))
	title.add_theme_constant_override("outline_size", 6)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(title, 0.5, 0, 0.5, 0, -400, 84, 400, 136)
	box.add_child(title)
	case_keys = _lbl("", 22, GOLD, Settings.font_num)
	case_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(case_keys, 0.5, 0, 0.5, 0, -400, 136, 400, 166)
	box.add_child(case_keys)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _style(CYAN, Color(0.01, 0.015, 0.035, 0.9), 2))
	_anchor(frame, 0.5, 0, 0.5, 0, -488, 174, 488, 310)
	box.add_child(frame)
	strip_clip = Control.new()
	strip_clip.clip_contents = true
	strip_clip.custom_minimum_size = Vector2(956, 116)
	frame.add_child(strip_clip)
	strip = HBoxContainer.new()
	strip.add_theme_constant_override("separation", int(TILE_STEP - TILE_W))
	strip.position = Vector2(0, 2)
	strip_clip.add_child(strip)
	var marker := ColorRect.new()
	marker.color = GOLD
	_anchor(marker, 0.5, 0, 0.5, 0, -2, 166, 2, 318)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(marker)
	var odds := _lbl("排出率  レア 70%  /  エピック 24%  /  レジェンド 6%    キャラクター 25%（重複時は XP に変換）", 15, UI.SUB)
	odds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_anchor(odds, 0.5, 0, 0.5, 0, -480, 316, 480, 340)
	box.add_child(odds)
	case_strip_nodes = [frame, marker, odds]
	case_result = _lbl("", 30, Color.WHITE, Settings.font_head)
	case_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	case_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_anchor(case_result, 0.5, 1, 0.5, 1, -560, -206, 560, -150)
	box.add_child(case_result)
	var bh := HBoxContainer.new()
	bh.alignment = BoxContainer.ALIGNMENT_CENTER
	bh.add_theme_constant_override("separation", 16)
	_anchor(bh, 0.5, 1, 0.5, 1, -400, -144, 400, -82)
	box.add_child(bh)
	open_btn = _btn("開封する（キー ×1）", func(): _open_case(), Vector2(320, 64), 24)
	open_btn.add_theme_font_override("font", Settings.font_head)
	open_btn.theme_type_variation = "Primary"
	open_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	bh.add_child(open_btn)
	equip_btn = _btn("装備する", func():
		if Profile.equip(last_item["weapon"], last_item["skin"]):
			Sfx.play(self, "ui_select")
			equip_btn.visible = false
			_show_weapon()
			_update_view()
			_toast("装備しました"), Vector2(220, 60), 24)
	equip_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	equip_btn.visible = false
	bh.add_child(equip_btn)
	pages["case"] = [box]
	_fill_strip_preview()


func _build_settings() -> void:
	var lp := _side_panel(true)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	lp.add_child(v)
	v.add_child(UI.heading("SETTINGS", "設定", CYAN))
	# 1行ずつ：左に名前、右に ◀ 値 ▶ や スライダー
	set_btns["quality"] = _set_row(v, "画質", "choice", func(d):
		Settings.quality = posmod(Settings.quality + d, 4))
	set_btns["bright"] = _set_row(v, "明るさ", "choice", func(d):
		Settings.brightness = posmod(Settings.brightness + d, 3))
	set_btns["sens"] = _set_row(v, "マウス感度", "slider", func(x):
		Settings.sensitivity = snappedf(x, 0.1), Vector3(0.4, 2.0, 0.1))
	set_btns["music"] = _set_row(v, "BGM", "slider", func(x):
		Settings.music_vol = int(x)
		Settings.apply_volume(), Vector3(0, 10, 1))
	set_btns["sfx"] = _set_row(v, "効果音", "slider", func(x):
		Settings.sfx_vol = int(x)
		Settings.apply_volume(), Vector3(0, 10, 1))
	set_btns["assist"] = _set_row(v, "エイムアシスト", "choice", func(_d):
		Settings.aim_assist = not Settings.aim_assist)
	var help := _lbl("操作  WASD 移動 / マウス 視点 / 左クリック 射撃 / 右クリック エイム / R リロード / 1〜4 武器切替 / Shift ダッシュ / Ctrl しゃがみ / Esc ポーズ" if not Settings.is_mobile else "操作  左スティック 移動 / 右側スワイプ 視点 / ボタン 射撃", 14, UI.SUB)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(404, 0)
	v.add_child(help)
	pages["settings"] = [lp]


func _build_nav() -> void:
	var bar := ColorRect.new()
	bar.color = Color(CYAN.r, CYAN.g, CYAN.b, 0.25)
	_anchor(bar, 0, 1, 1, 1, 0, -74, 0, -73)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)
	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", 4)
	_anchor(nav, 0.5, 1, 0.5, 1, -560, -70, 560, -10)
	root.add_child(nav)
	var items := [["home", "プレイ"], ["locker", "ロッカー"], ["case", "ケース"], ["friends", "フレンド"], ["settings", "設定"]]
	if not Settings.is_mobile:
		items.append(["quit", "終了"])
	for it in items:
		var key: String = it[0]
		var b := _btn(it[1], func(): _nav(key), Vector2(150 if key != "quit" else 110, 56), 21)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.theme_type_variation = "Tab"
		b.add_theme_font_override("font", Settings.font_head)
		if key == "quit":
			b.add_theme_font_size_override("font_size", 17)
			b.add_theme_color_override("font_color", UI.DIM)
		nav.add_child(b)
		nav_btns[key] = b


# ============================================================ ページのきりかえ
func _nav(key: String) -> void:
	if spinning:
		return
	if key == "quit":
		get_tree().quit()
	elif key == "friends":
		open_online()
	else:
		_set_page(key)


func _set_page(p: String) -> void:
	page = p
	for k in pages:
		for c in pages[k]:
			c.visible = (k == p)
	if p != "locker":
		preview_skin = ""
		preview_char = ""
		_show_weapon()
	if p != "case":
		case_char = false
		_strip_visible(true)
	_update_view()
	_refresh_top()
	_refresh_home()
	_refresh_locker()
	_refresh_case()
	_refresh_settings()


func _update_view() -> void:
	# キャラを見せるか、大きいぶきを見せるか
	var show_char := page == "home" or page == "settings" or (page == "locker" and locker_char) or (page == "case" and case_char)
	char_root.visible = show_char
	for n in stage_nodes:
		n.visible = show_char
	weapon_light.visible = not show_char
	pivot.visible = not show_char
	fov_target = 38.0 if show_char else 24.0
	var party_view := page == "home" and Net.in_party()
	if party_view:
		fov_target = 42.0 if Net.party_members.size() <= 3 else 46.0
	for sl in party_slots:
		sl["node"].visible = party_view
	pivot.position = Vector3(0.38, 1.02, 0) if page == "locker" else Vector3(0, 0.9, 0)
	char_root.position.x = 0.45 if page == "locker" else 0.0
	var cid := preview_char if preview_char != "" else Settings.character
	if cid != shown_char:
		_set_char_model(cid)


func _refresh_top() -> void:
	if name_lbl == null:
		return
	name_lbl.text = Net.my_name
	level_lbl.text = "%d" % Profile.level()
	xp_meter.value = Profile.level_frac()
	xp_lbl.text = "%d / %d XP" % [Profile.xp % Profile.XP_PER_LEVEL, Profile.XP_PER_LEVEL]
	keys_lbl.text = "%d" % Profile.keys
	for i in 2:
		var m: String = ["rank2", "rank5"][i]
		var r: Dictionary = Profile.rank_info(m)
		rank_lbls[i].text = "%s ランク   %s" % [["2v2", "5v5"][i], r["name"]]
		rank_lbls[i].add_theme_color_override("font_color", r["color"])
	var nq := Profile.claimable()
	nav_btns["home"].text = "プレイ" + ("  ●" if nq > 0 else "")
	nav_btns["case"].text = "ケース" + (" (%d)" % Profile.keys if Profile.keys > 0 else "")
	for k in nav_btns:
		nav_btns[k].theme_type_variation = "TabActive" if k == page else "Tab"


func _refresh_home() -> void:
	if start_btn == null:
		return
	if Net.in_party() and not Net.is_party_leader() and Game.MODES.has(Net.party_mode):
		sel_mode = Net.party_mode
	var ranked: bool = Game.MODES[sel_mode]["ranked"]
	for m in MODE_ORDER:
		var c: Dictionary = mode_cards[m]
		var sel: bool = m == sel_mode
		var md: Dictionary = Game.MODES[m]
		c["btn"].theme_type_variation = "Selected" if sel else ""
		if md["ranked"]:
			var r: Dictionary = Profile.rank_info(m)
			c["sub"].text = "%s\n%d RP" % [r["name"], r["rp"]]
			c["sub"].add_theme_color_override("font_color", r["color"])
		else:
			c["sub"].text = "%d vs %d\n%dキル先取" % [md["team"], md["team"], md["limit"]]
			c["sub"].add_theme_color_override("font_color", UI.SUB)
	for i in 2:
		vs_btns[i].theme_type_variation = "Selected" if vs_online == i else ""
	vs_btns[1].text = "オンライン" if Net.has_server() else "オンライン（停止中）"
	var in_party := Net.in_party()
	var follower := in_party and not Net.is_party_leader()
	if in_party:
		vs_online = 1
		if follower and Game.MODES.has(Net.party_mode):
			sel_mode = Net.party_mode
	vs_btns[0].disabled = in_party
	if ranked:
		diff_btn.text = "敵の強さ：ランク連動"
		diff_btn.disabled = true
	else:
		diff_btn.text = "敵の強さ：%s ▶" % Settings.DIFF_NAMES[Settings.difficulty]
		diff_btn.disabled = false
	if vs_online == 1:
		map_btn.text = "マップ：ランダム"
		map_btn.disabled = true
	else:
		map_btn.text = "マップ：%s ▶" % ("ランダム" if sel_map == "random" else Maps.NAMES[sel_map])
		map_btn.disabled = false
	start_btn.text = "マッチング中…（キャンセル）" if searching else "PLAY  ▶"
	start_btn.add_theme_font_size_override("font_size", 22 if searching else 34)
	start_btn.add_theme_font_override("font", Settings.font_head if searching else Settings.font_title)
	start_btn.theme_type_variation = "" if searching or follower else "Primary"
	if follower and not searching:
		start_btn.text = "リーダーの開始を待っています"
		start_btn.add_theme_font_size_override("font_size", 20)
		start_btn.add_theme_font_override("font", Settings.font_head)
	start_btn.disabled = follower and not searching
	var hint := "ランクが上がるほど、対戦するボットが強くなります"
	if not searching:
		if ranked and vs_online == 0:
			play_msg.text = hint
		elif play_msg.text == hint:
			play_msg.text = ""


func _refresh_locker() -> void:
	if wrap_grid == null:
		return
	for i in 2:
		lmode_btns[i].theme_type_variation = "Selected" if (i == 0) == locker_char else ""
	wtab_row.visible = not locker_char
	for i in wtab_btns.size():
		wtab_btns[i].theme_type_variation = "Selected" if i == view_idx else ""
	for c in wrap_grid.get_children():
		wrap_grid.remove_child(c)
		c.queue_free()
	var wid: String = "Char" if locker_char else Player.WEAPONS[view_idx]["id"]
	var equipped := Settings.character if locker_char else Settings.skin_for(wid)
	var preview := preview_char if locker_char else preview_skin
	var list: Array = Chars.ORDER if locker_char else Mats.SKIN_DEFS.keys()
	for s in list:
		var sk: String = s
		var tile := _wrap_tile(wid, sk, Vector2(132, 78), Profile.owns(wid, sk), sk == equipped, sk == preview)
		tile.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				_pick_wrap(wid, sk))
		wrap_grid.add_child(tile)
	collect_lbl.text = "コレクション  %d / %d" % [Profile.owned_count(), Profile.total_count()]
	var show := preview if preview != "" else equipped
	var rar := Profile.item_rarity(wid, show)
	var rc: Color = Mats.RARITY_COLORS[rar]
	wrap_title.text = Profile.item_name(wid, show)
	wrap_title.add_theme_color_override("font_color", rc.lightened(0.2))
	wrap_rarity.text = "%s  ─  %s  %s" % [Chars.DEFS[show]["kind"] if wid == "Char" and Chars.DEFS.has(show) else Profile.item_kind(wid, show), "★".repeat(rar + 1), Mats.RARITY_NAMES[rar]]
	wrap_rarity.add_theme_color_override("font_color", rc)
	if not Profile.owns(wid, show):
		wrap_state.text = "未所持  ─  ケースから入手"
		wrap_state.add_theme_color_override("font_color", Color(1.0, 0.6, 0.5))
	else:
		wrap_state.text = "装備中" if show == equipped else ("タップで装備" if Settings.is_mobile else "クリックで装備")
		wrap_state.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if show == equipped else Color(0.8, 0.85, 0.95))


func _pick_wrap(wid: String, sk: String) -> void:
	Sfx.play(self, "ui_click")
	if wid == "Char":
		preview_char = sk
	else:
		preview_skin = sk
	if Profile.owns(wid, sk):
		Profile.equip(wid, sk)
	_show_weapon()
	_update_view()
	_refresh_locker()


func _refresh_case() -> void:
	if case_keys == null:
		return
	case_keys.text = "所持キー  × %d" % Profile.keys
	open_btn.disabled = spinning or Profile.keys <= 0
	if Profile.keys <= 0 and not spinning and case_result.text == "":
		case_result.text = "キーがありません。レベルアップやデイリークエストで入手できます"
		case_result.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))


func _refresh_settings() -> void:
	if set_btns.is_empty():
		return
	set_btns["quality"]["value"].text = Settings.QUALITY_NAMES[Settings.quality]
	set_btns["bright"]["value"].text = Settings.BRIGHT_NAMES[Settings.brightness]
	set_btns["assist"]["value"].text = "ON" if Settings.aim_assist else "OFF"
	for k in ["sens", "music", "sfx"]:
		var val: float = Settings.sensitivity if k == "sens" else float(Settings.music_vol if k == "music" else Settings.sfx_vol)
		set_btns[k]["slider"].set_value_no_signal(val)
		set_btns[k]["value"].text = ("%.1f" % val) if k == "sens" else str(int(val * 10))


# ============================================================ デイリークエスト
func _build_quests() -> void:
	for c in quest_box.get_children():
		quest_box.remove_child(c)
		c.queue_free()
	for i in Profile.quests.size():
		var q: Dictionary = Profile.quests[i]
		var done: bool = int(q["prog"]) >= int(q["goal"])
		var claimed: bool = q["claimed"]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.selected(GOLD) if done and not claimed else UI.card())
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		card.add_child(v)
		var tl := _lbl(q["text"], 18, UI.DIM if claimed else Color.WHITE)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tl.custom_minimum_size = Vector2(340, 0)
		v.add_child(tl)
		var ph := HBoxContainer.new()
		ph.add_theme_constant_override("separation", 10)
		var mt := Meter.new()
		mt.color = GOLD if done else CYAN
		mt.custom_minimum_size = Vector2(250, 14)
		mt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mt.value = float(q["prog"]) / maxf(1.0, float(q["goal"]))
		ph.add_child(mt)
		ph.add_child(_lbl("%d / %d" % [q["prog"], q["goal"]], 15, UI.SUB, Settings.font_num))
		v.add_child(ph)
		var rh := HBoxContainer.new()
		var rl := _lbl("キー×%d   +%d XP" % [Profile.QUEST_REWARD_KEYS, Profile.QUEST_REWARD_XP], 16, GOLD)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(rl)
		var idx := i
		if claimed:
			rh.add_child(_lbl("受取済み", 16, UI.DIM))
		elif done:
			var cb := _btn("受け取る", func(): _claim(idx), Vector2(120, 40), 18)
			cb.alignment = HORIZONTAL_ALIGNMENT_CENTER
			cb.theme_type_variation = "Gold"
			rh.add_child(cb)
		elif Profile.rerolls > 0:
			var rb := _btn("交換", func():
				if Profile.reroll(idx):
					_build_quests(), Vector2(110, 40), 16)
			rb.alignment = HORIZONTAL_ALIGNMENT_CENTER
			rh.add_child(rb)
		v.add_child(rh)
		quest_box.add_child(card)
	reroll_lbl.text = "クエスト交換  残り %d 回（毎日リセット）" % Profile.rerolls
	_update_timer()


func _claim(i: int) -> void:
	var up := Profile.claim(i)
	if up < 0:
		return
	Sfx.play(self, "ui_select")
	_toast("報酬獲得  キー +%d   +%d XP%s" % [Profile.QUEST_REWARD_KEYS, Profile.QUEST_REWARD_XP, "   レベルアップ" if up > 0 else ""])
	_build_quests()
	_refresh_top()


func _update_timer() -> void:
	var s := Profile.seconds_to_reset()
	quest_timer.text = "更新まで  %d時間%02d分" % [s / 3600, (s % 3600) / 60]


# ============================================================ ケースをあける
func _fill_strip_preview() -> void:
	for c in strip.get_children():
		strip.remove_child(c)
		c.queue_free()
	for i in 8:
		var d := Profile.roll_item()
		strip.add_child(_wrap_tile(d["weapon"], d["skin"], Vector2(TILE_W, 110), true, false, false))
	strip.position.x = 0


func _open_case() -> void:
	if spinning:
		return
	if Profile.keys <= 0:
		_refresh_case()
		return
	var it := Profile.open_case()
	if it.is_empty():
		return
	last_item = it
	spinning = true
	case_char = false
	preview_char = ""
	_strip_visible(true)
	_update_view()
	equip_btn.visible = false
	case_result.text = ""
	Sfx.play(self, "ui_select")
	for c in strip.get_children():
		strip.remove_child(c)
		c.queue_free()
	for i in STRIP_N:
		var d: Dictionary = it if i == STRIP_WIN else Profile.roll_item()
		strip.add_child(_wrap_tile(d["weapon"], d["skin"], Vector2(TILE_W, 110), true, false, false))
	strip.position.x = 0.0
	spin_last = -1
	var center := strip_clip.size.x * 0.5
	var target := center - (STRIP_WIN * TILE_STEP + TILE_W * 0.5) + randf_range(-TILE_W * 0.38, TILE_W * 0.38)
	var tw := create_tween()
	tw.tween_property(strip, "position:x", target, 5.0).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.tween_callback(_case_done)
	_refresh_case()
	_refresh_top()


func _case_done() -> void:
	spinning = false
	var it := last_item
	var is_char: bool = it["weapon"] == "Char"
	var nm := Profile.item_name(it["weapon"], it["skin"])
	var rc: Color = Mats.RARITY_COLORS[it["rarity"]]
	var kind := Profile.item_kind(it["weapon"], it["skin"])
	if it["dup"]:
		case_result.text = "重複  %s（%s）→  +%d XP" % [nm, kind, it["xp"]]
	else:
		case_result.text = "NEW!  %s（%s）  %s" % [nm, kind, Mats.RARITY_NAMES[it["rarity"]]]
	case_result.add_theme_color_override("font_color", rc.lightened(0.25))
	if it["rarity"] >= 3:
		Sfx.play(self, "go")
	Sfx.play(self, "kill" if it["rarity"] >= 2 else "ui_select")
	if is_char:
		# キャラが出たら、帯を消して キャラを大きく見せる
		case_char = true
		preview_char = it["skin"]
		_strip_visible(false)
		_update_view()
		char_root.scale = Vector3.ONE * 0.5
		var tc := create_tween()
		tc.tween_property(char_root, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		view_idx = Profile.WEAPON_IDS.find(it["weapon"])
		preview_skin = it["skin"]
		_show_weapon()
		pivot.scale = Vector3.ONE * 0.5
		var tw := create_tween()
		tw.tween_property(pivot, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var win_tile: Control = strip.get_child(STRIP_WIN) as Control if strip.get_child_count() > STRIP_WIN else null
	if win_tile != null:
		win_tile.pivot_offset = win_tile.size * 0.5
		win_tile.add_theme_stylebox_override("panel", _style(Color.WHITE, rc.darkened(0.6), 4))
		var tt := win_tile.create_tween()
		tt.tween_property(win_tile, "scale", Vector2(1.12, 1.12), 0.15)
		tt.tween_property(win_tile, "scale", Vector2(1.0, 1.0), 0.25)
	equip_btn.visible = not it["dup"]
	if it["levels"] > 0:
		_toast("レベルアップ  キー +%d" % it["levels"])
	_refresh_case()
	_refresh_top()


# ============================================================ スタート・オンライン
func _start() -> void:
	if searching:
		searching = false
		wait_hub = false
		play_msg.text = "マッチングをキャンセルしました"
		_refresh_home()
		return
	Sfx.play(self, "ui_select")
	if Net.in_party():
		if not Net.is_party_leader():
			play_msg.text = "パーティリーダーが開始するまで待ってください"
			return
		vs_online = 1
	if vs_online == 1:
		if not Net.has_server():
			play_msg.text = "オンライン対戦は現在利用できません。ボット戦でプレイできます"
			return
		searching = true
		if Net.hub_state == "online":
			Net.quick_match(sel_mode)
			play_msg.text = "%s  マッチング中…" % Game.MODES[sel_mode]["name"]
		else:
			wait_hub = true
			Net.connect_hub()
			play_msg.text = "サーバーに接続中…"
		_refresh_home()
	else:
		main.start_game(sel_mode, sel_map)


func _on_hub_changed() -> void:
	_refresh_top()
	if wait_hub and Net.hub_state == "online":
		wait_hub = false
		Net.quick_match(sel_mode)
		play_msg.text = "%s  マッチング中…" % Game.MODES[sel_mode]["name"]
	elif searching and Net.hub_state == "error":
		play_msg.text = "サーバーに接続できません。再接続中…"


func _on_matched(room: String, team: String, party: String) -> void:
	# 自分でさがしたとき、またはパーティのリーダーが始めたとき
	if searching or (party != "" and party == Net.party_id):
		searching = false
		wait_hub = false
		Sfx.play(self, "go")
		main.start_online(room, team, party)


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
	_refresh_top()


func _on_invite(from_name: String, room: String) -> void:
	# フレンドからの招待
	if invite_popup != null:
		invite_popup.queue_free()
	Sfx.play(self, "ui_select")
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(Color(1.0, 0.3, 0.8), Color(0.05, 0.02, 0.1, 0.96), 3))
	p.theme = make_theme()
	_anchor(p, 0.5, 0, 0.5, 0, -280, 90, 280, 230)
	var v := VBoxContainer.new()
	p.add_child(v)
	var l := _lbl("%s から %s に招待されました" % [from_name, Game.MODES[Net.mode_of(room)]["name"]], 22, Color.WHITE)
	v.add_child(l)
	var h := HBoxContainer.new()
	h.add_child(_btn("参加", func():
		p.queue_free()
		main.start_online(room), Vector2(250, 50)))
	h.add_child(_btn("閉じる", func(): p.queue_free(), Vector2(250, 50)))
	v.add_child(h)
	ui_layer.add_child(p)
	invite_popup = p


# ============================================================ パーティ
func _build_party_bar() -> void:
	# キャラの下：パーティの人数・招待・抜ける
	party_bar = PanelContainer.new()
	party_bar.add_theme_stylebox_override("panel", UI.box(UI.PANEL, Color(PINK.r, PINK.g, PINK.b, 0.7), 1, 10))
	_anchor(party_bar, 0, 1, 1, 1, 478, -152, -442, -96)
	root.add_child(party_bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	party_bar.add_child(h)
	party_lbl = _lbl("", 17, Color.WHITE)
	party_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	party_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(party_lbl)
	party_add_btn = _btn("＋ 招待", func(): _open_party_popup(), Vector2(86, 36), 16)
	party_add_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(party_add_btn)
	party_leave_btn = _btn("抜ける", func(): Net.party_leave(), Vector2(70, 36), 16)
	party_leave_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(party_leave_btn)


func _on_party_changed() -> void:
	if party_bar == null:
		return
	if searching and not Net.is_party_leader():
		searching = false
	var n := Net.party_members.size() if Net.in_party() else 1
	party_lbl.text = "パーティ  %d / 5" % n
	if Net.in_party():
		party_lbl.text += "  ★" if Net.is_party_leader() else ""
	party_leave_btn.visible = Net.in_party()
	party_add_btn.text = "＋ 招待" if Net.is_party_leader() else "メンバー"
	_refresh_party_models()
	_refresh_party_popup()
	_update_view()
	_refresh_home()


func _refresh_party_models() -> void:
	var others := Net.party_others() if Net.in_party() else []
	for i in party_slots.size():
		var sl: Dictionary = party_slots[i]
		var want: Dictionary = others[i] if i < others.size() else {}
		var id: String = want.get("id", "")
		var look: String = Chars.valid(str(want.get("look", ""))) if id != "" else ""
		if id != sl["id"] or look != sl["look"]:
			if sl["model"] != null:
				sl["model"].queue_free()
				sl["model"] = null
			if sl["tag"] != null:
				sl["tag"].queue_free()
				sl["tag"] = null
			sl["id"] = id
			sl["look"] = look
			if id != "":
				var mdl := Chars.make(look)
				sl["node"].add_child(mdl)
				Mats.apply_bot(mdl, "blue", false)
				mdl.relax()
				sl["model"] = mdl
				var tag := Label3D.new()
				tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				tag.font = Settings.font_ui
				tag.font_size = 30
				tag.outline_size = 8
				tag.pixel_size = 0.004
				tag.position = Vector3(0, 2.02, 0)
				tag.no_depth_test = true
				sl["node"].add_child(tag)
				sl["tag"] = tag
		if sl["tag"] != null:
			var st := ""
			if not want.get("online", true):
				st = "\nオフライン"
			elif want.get("room") != null:
				st = "\n試合中"
			sl["tag"].text = ("★ " if want.get("leader", false) else "") + str(want.get("name", "")) + st
			sl["tag"].modulate = Color(1.0, 0.85, 0.3) if want.get("leader", false) else Color.WHITE
			if not want.get("online", true):
				sl["tag"].modulate = Color(0.6, 0.6, 0.65)


func _open_party_popup() -> void:
	if party_popup != null:
		party_popup.queue_free()
	if Net.has_server():
		Net.connect_hub()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(PINK, Color(0.03, 0.02, 0.07, 0.97), 3))
	p.theme = make_theme()
	_anchor(p, 0.5, 0.5, 0.5, 0.5, -300, -270, 300, 250)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	v.add_child(UI.heading("PARTY", "パーティ", PINK))
	var tip := _lbl("フレンドを招待して、いっしょにオンライン対戦。リーダーが PLAY を押すと、全員が同じチームで試合に入ります。", 15, Color(0.75, 0.85, 0.95))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(560, 0)
	v.add_child(tip)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(560, 330)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	party_list = VBoxContainer.new()
	party_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	party_list.add_theme_constant_override("separation", 6)
	sc.add_child(party_list)
	var close := _btn("閉じる", func():
		p.queue_free()
		party_popup = null
		party_list = null, Vector2(560, 48), 20)
	close.alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(close)
	ui_layer.add_child(p)
	party_popup = p
	_refresh_party_popup()


func _refresh_party_popup() -> void:
	if party_list == null or not is_instance_valid(party_list):
		return
	for c in party_list.get_children():
		c.queue_free()
	if Net.hub_state != "online":
		party_list.add_child(_lbl("サーバーに接続中…" if Net.has_server() else "オンラインは現在利用できません", 18, Color(1.0, 0.6, 0.4)))
		return
	party_list.add_child(_lbl("メンバー", 18, CYAN))
	var members: Array = Net.party_members if Net.in_party() else [{"id": Net.my_id, "name": Net.my_name, "online": true, "leader": true}]
	var leader := Net.is_party_leader()
	var in_ids := []
	for m in members:
		in_ids.append(m["id"])
		var row := HBoxContainer.new()
		var me: bool = m["id"] == Net.my_id
		var st := "" if m.get("online", true) else "（オフライン）"
		if m.get("room") != null and m.get("online", true):
			st = "（試合中）"
		var nl := _lbl("%s%s%s%s" % ["★ " if m.get("leader", false) else "　 ", m["name"], "（あなた）" if me else "", st], 20, GOLD if m.get("leader", false) else Color.WHITE)
		nl.custom_minimum_size = Vector2(440, 40)
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(nl)
		if leader and not me and Net.in_party():
			var mid: String = m["id"]
			var kb := _btn("外す", func(): Net.party_kick(mid), Vector2(100, 40), 17)
			kb.alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(kb)
		party_list.add_child(row)
	if Net.in_party() and not leader:
		party_list.add_child(_lbl("招待とスタートはリーダーが行います", 16, Color(0.7, 0.75, 0.85)))
	party_list.add_child(_lbl("フレンドを招待", 18, PINK))
	var cand := []
	for f in Net.friends:
		if not in_ids.has(f["id"]):
			cand.append(f)
	cand.sort_custom(func(a, b): return int(a["online"]) > int(b["online"]))
	if cand.is_empty():
		var e := _lbl("招待できるフレンドがいません。\n「フレンド」画面でフレンドコードを追加しましょう。", 16, Color(0.7, 0.75, 0.85))
		party_list.add_child(e)
	for f in cand:
		var row := HBoxContainer.new()
		var on: bool = f["online"]
		var nl := _lbl(("● " if on else "○ ") + str(f["name"]) + ("" if on else "（オフライン）"), 19, Color(0.4, 1.0, 0.6) if on else Color(0.55, 0.58, 0.65))
		nl.custom_minimum_size = Vector2(440, 40)
		nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(nl)
		var fid: String = f["id"]
		var ib := _btn("招待", func(): Net.party_invite(fid), Vector2(100, 40), 17)
		ib.alignment = HORIZONTAL_ALIGNMENT_CENTER
		ib.disabled = not on or (Net.in_party() and not leader) or Net.party_members.size() >= 5
		row.add_child(ib)
		party_list.add_child(row)


func _on_party_invite(from_name: String, pid: String) -> void:
	if pinv_popup != null:
		pinv_popup.queue_free()
	Sfx.play(self, "ui_select")
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(PINK, Color(0.05, 0.02, 0.1, 0.96), 3))
	p.theme = make_theme()
	_anchor(p, 0.5, 0, 0.5, 0, -290, 140, 290, 280)
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(_lbl("%s からパーティに招待されました" % from_name, 22, Color.WHITE))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var yes := _btn("参加する", func():
		Net.party_join(pid)
		p.queue_free()
		pinv_popup = null, Vector2(270, 50))
	yes.alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(yes)
	var no := _btn("ことわる", func():
		Net.party_decline(pid)
		p.queue_free()
		pinv_popup = null, Vector2(270, 50))
	no.alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(no)
	v.add_child(h)
	ui_layer.add_child(p)
	pinv_popup = p


func _on_net_info(msg: String, extra: String) -> void:
	var texts := {
		"party_invited": "%s をパーティに招待しました",
		"party_declined": "%s が招待をことわりました",
		"party_kicked": "パーティから外されました",
		"error_not_leader": "スタートできるのはパーティリーダーだけです",
		"error_party_too_big": "このモードはパーティ %s 人までです",
		"error_member_offline": "オフラインのメンバーがいます",
		"error_member_busy": "%s が試合中です。終わるまで待ってください",
		"error_friend_offline": "そのフレンドはオフラインです",
		"error_party_full": "パーティは5人までです",
		"error_invite_expired": "招待の期限が切れました",
		"error_already_in_party": "すでにパーティに入っています",
		"error_not_friend": "フレンドだけ招待できます",
	}
	if not texts.has(msg):
		return
	var tpl: String = texts[msg]
	var t := tpl % extra if tpl.contains("%s") else tpl
	if msg.begins_with("error_") and searching:
		searching = false
		wait_hub = false
		_refresh_home()
	if play_msg != null and (msg.begins_with("error_not") or msg.begins_with("error_party_too") or msg.begins_with("error_member")):
		play_msg.text = t
	else:
		_toast(t)


# ============================================================ アップデート
func _on_update_found(info: Dictionary) -> void:
	ver_btn.text = "%s  ─  アップデート v%s があります" % [Updater.label(), info["version"]]
	ver_btn.add_theme_color_override("font_color", GOLD)
	ver_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.6))
	if not Updater.popup_shown:
		Updater.popup_shown = true
		_show_update(info)


func _show_update(info: Dictionary) -> void:
	if upd_popup != null:
		upd_popup.queue_free()
	Sfx.play(self, "ui_select")
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(GOLD, Color(0.05, 0.03, 0.08, 0.97), 3))
	p.theme = make_theme()
	_anchor(p, 0.5, 0.5, 0.5, 0.5, -330, -170, 330, 170)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var t := _lbl("UPDATE AVAILABLE", 32, GOLD, Settings.font_head)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var vl := _lbl("現在のバージョン  %s　→　最新  v%s" % [Updater.label(), info["version"]], 21, Color.WHITE)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(vl)
	var how := ""
	var go_text := "公式サイトを開く"
	if Updater.can_self_update():
		how = "自動でダウンロードしてゲームを再起動します。\nセーブデータはそのまま引き継がれます。"
		go_text = "今すぐアップデート"
	elif OS.get_name() == "Android":
		how = "ダウンロードした NeonStrike.apk を開いて\nインストールしてください。"
		go_text = "ダウンロード"
	else:
		how = "公式サイトから最新版をダウンロードしてください。"
	upd_msg = _lbl(how, 17, Color(0.75, 0.82, 0.92))
	upd_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upd_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	upd_msg.custom_minimum_size = Vector2(600, 56)
	v.add_child(upd_msg)
	upd_meter = Meter.new()
	upd_meter.color = GOLD
	upd_meter.custom_minimum_size = Vector2(600, 14)
	upd_meter.visible = false
	v.add_child(upd_meter)
	upd_btns = HBoxContainer.new()
	upd_btns.add_theme_constant_override("separation", 16)
	upd_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	var go := _btn(go_text, func():
		if Updater.can_self_update():
			upd_btns.visible = false
			upd_meter.visible = true
			upd_meter.value = 0.0
			upd_msg.text = "ダウンロード中…  0%"
		Updater.start_update()
		if not Updater.can_self_update():
			p.queue_free(), Vector2(300, 54), 22)
	go.alignment = HORIZONTAL_ALIGNMENT_CENTER
	go.add_theme_stylebox_override("normal", _style(GOLD, Color(0.35, 0.25, 0.0, 0.92), 3))
	upd_btns.add_child(go)
	var later := _btn("あとで", func(): p.queue_free(), Vector2(200, 54), 22)
	later.alignment = HORIZONTAL_ALIGNMENT_CENTER
	upd_btns.add_child(later)
	v.add_child(upd_btns)
	ui_layer.add_child(p)
	upd_popup = p


func _on_update_progress(f: float) -> void:
	if upd_popup == null or not is_instance_valid(upd_popup):
		return
	upd_meter.value = f
	upd_msg.text = "ダウンロード中…  %d%%" % int(f * 100.0)


func _on_update_ready() -> void:
	if upd_popup != null and is_instance_valid(upd_popup):
		upd_msg.text = "ダウンロード完了。再起動しています…"
	await get_tree().create_timer(1.2).timeout
	Updater.restart()


func _on_update_failed(msg: String) -> void:
	if upd_popup == null or not is_instance_valid(upd_popup):
		_toast(msg)
		return
	upd_meter.visible = false
	upd_msg.text = msg
	upd_msg.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	upd_btns.visible = true


# ============================================================ 毎フレーム
func _process(delta: float) -> void:
	anim_t += delta
	cam.fov = lerpf(cam.fov, fov_target, clampf(delta * 7.0, 0.0, 1.0))
	pivot.rotation.y += delta * 0.6
	char_root.rotation.y = PI - 0.3 + sin(anim_t * 0.5) * 0.25
	char_model.position.y = sin(anim_t * 2.0) * 0.015
	if spinning:
		var idx := int((strip_clip.size.x * 0.5 - strip.position.x) / TILE_STEP)
		if idx != spin_last:
			spin_last = idx
			Sfx.play(self, "ui_click", 1.35, -10.0)
	tick_t -= delta
	if tick_t <= 0.0:
		tick_t = 1.0
		if Profile.quest_day != Profile.today():
			Profile.refresh_quests()
			_build_quests()
		elif quest_timer != null:
			_update_timer()


# ============================================================ 部品
func _toast(t: String) -> void:
	toast.text = t
	var tw := toast.create_tween()
	toast.modulate.a = 0.0
	tw.tween_property(toast, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.4)
	tw.tween_property(toast, "modulate:a", 0.0, 0.5)


func _cycle_vol(prop: String) -> void:
	var v := int(Settings.get(prop)) + 1
	if v > 10:
		v = 0
	Settings.set(prop, v)
	Settings.apply_volume()
	Settings.save()
	_refresh_settings()


func _set_row(parent: Control, title: String, kind: String, cb: Callable, rng := Vector3.ZERO) -> Dictionary:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UI.card())
	row.custom_minimum_size = Vector2(404, 46)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	row.add_child(h)
	var name_l := _lbl(title, 19, Color(0.86, 0.9, 0.98))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(name_l)
	var out := {"row": row}
	var val := _lbl("", 19, CYAN)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	out["value"] = val
	var done := func():
		Settings.save()
		_refresh_settings()
	if kind == "choice":
		for d in [-1, 1]:
			var b := _btn("◀" if d < 0 else "▶", func():
				cb.call(d)
				done.call(), Vector2(40, 40), 18)
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			if d < 0:
				h.add_child(b)
				val.custom_minimum_size = Vector2(110, 40)
				h.add_child(val)
			else:
				h.add_child(b)
	else:
		var sl := HSlider.new()
		sl.min_value = rng.x
		sl.max_value = rng.y
		sl.step = rng.z
		sl.custom_minimum_size = Vector2(150, 30)
		sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sl.focus_mode = Control.FOCUS_NONE
		sl.add_theme_stylebox_override("slider", _style(Color(0.3, 0.35, 0.45), Color(0.15, 0.17, 0.24), 1))
		var fill := StyleBoxFlat.new()
		fill.bg_color = CYAN
		fill.content_margin_top = 3
		fill.content_margin_bottom = 3
		sl.add_theme_stylebox_override("grabber_area", fill)
		sl.add_theme_stylebox_override("grabber_area_highlight", fill)
		sl.value_changed.connect(func(x):
			cb.call(x)
			done.call())
		sl.drag_ended.connect(func(_c): Sfx.play(self, "ui_click"))
		out["slider"] = sl
		h.add_child(sl)
		val.custom_minimum_size = Vector2(52, 40)
		h.add_child(val)
	parent.add_child(row)
	return out


func _side_panel(left: bool) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.panel(CYAN if left else PINK))
	if left:
		_anchor(p, 0, 0, 0, 1, 28, 96, 468, -92)
	else:
		_anchor(p, 1, 0, 1, 1, -432, 96, -28, -92)
	root.add_child(p)
	return p


func _wrap_tile(wid: String, sk: String, sz: Vector2, has: bool, equipped: bool, selected: bool) -> PanelContainer:
	var rar := Profile.item_rarity(wid, sk)
	var nm := Profile.item_name(wid, sk)
	var rc: Color = Mats.RARITY_COLORS[rar]
	var p := PanelContainer.new()
	p.custom_minimum_size = sz
	var border := Color.WHITE if selected else (rc if has else rc.darkened(0.55))
	var bg := rc.darkened(0.82) if has else Color(0.03, 0.03, 0.04)
	bg.a = 0.95
	p.add_theme_stylebox_override("panel", _style(border, bg, 4 if selected or equipped else 2))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var wl := _lbl(Chars.DEFS[sk]["kind"] if wid == "Char" and Chars.DEFS.has(sk) else Profile.item_kind(wid, sk), 13, Color(0.75, 0.8, 0.9) if wid != "Char" else Color(1.0, 0.75, 0.9))
	wl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(wl)
	var nl := _lbl(nm, 16 if nm.length() <= 7 else 13, rc.lightened(0.3) if has else Color(0.45, 0.47, 0.52))
	nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nl)
	var sl := _lbl("★".repeat(rar + 1) if has else "未所持", 13, rc if has else Color(0.45, 0.47, 0.52))
	if equipped:
		sl.text = "装備中"
		sl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sl)
	for c in v.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _strip_visible(v: bool) -> void:
	for n in case_strip_nodes:
		n.visible = v


func _style(border: Color, bg: Color, w := 2) -> StyleBoxFlat:
	# 角を切ったパネル。背景はこいめ、太い線（えらばれている）は光らせる
	var b := Color(bg.r, bg.g, bg.b, maxf(bg.a, 0.92))
	if w >= 3:
		return UI.box(b, border, 2, 10, 0.3, border)
	return UI.box(b, Color(border.r, border.g, border.b, border.a * 0.8), 1 if w <= 1 else 2, 10)


func _anchor(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _lbl(t: String, size: int, c: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 4)
	if font != null:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _btn(text: String, cb: Callable, sz := Vector2(404, 52), fs := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.theme = make_theme()
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", fs)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func(): Sfx.play(self, "ui_click"))
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------
class Meter extends Control:
	var color := Color(0.0, 0.9, 1.0)
	var value := 0.0:
		set(v):
			value = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		# うすい みぞ ＋ 色のバー ＋ 先の光
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.08))
		var w := (size.x) * clampf(value, 0.0, 1.0)
		if w > 0.5:
			draw_rect(Rect2(Vector2.ZERO, Vector2(w, size.y)), Color(color.r, color.g, color.b, 0.9))
			draw_rect(Rect2(Vector2(maxf(0.0, w - 3.0), 0), Vector2(minf(3.0, w), size.y)), color.lightened(0.6))


class KeyIcon extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Color(1.0, 0.82, 0.3)
		var h := size.y * 0.5
		draw_circle(Vector2(h * 0.8, h), h * 0.62, c)
		draw_circle(Vector2(h * 0.8, h), h * 0.26, Color(0.05, 0.04, 0.02))
		draw_rect(Rect2(Vector2(h * 1.3, h - h * 0.14), Vector2(size.x - h * 1.3, h * 0.28)), c)
		draw_rect(Rect2(Vector2(size.x - h * 0.55, h), Vector2(h * 0.22, h * 0.45)), c)
		draw_rect(Rect2(Vector2(size.x - h * 1.05, h), Vector2(h * 0.22, h * 0.32)), c)
