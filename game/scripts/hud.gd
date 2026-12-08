class_name HUD
extends CanvasLayer
## 画面の表示：照準・体力・弾・点数・キルログ・スマホ用ボタン

var game: Node
var touch: TouchControls
var touch_enabled := false

var root: Control
var crosshair: Crosshair
var scope: ScopeOverlay
var vignette: ColorRect
var score_blue: Label
var score_red: Label
var timer_label: Label
var hp_bar: Bar
var hp_label: Label
var ammo_label: Label
var weapon_label: Label
var ammo_max: Label
var hp_plate: PanelContainer
var ammo_plate: PanelContainer
var goal_label: Label
var feed: VBoxContainer
var center: Label
var death_panel: Control
var death_label: Label
var pause_panel: Control
var end_panel: Control
var end_title: Label
var end_card: PanelContainer
var end_kicker: Label
var end_score: Label
var end_rewards: RichTextLabel
var quest_toast: Label

var hurt_amount := 0.0
var center_t := 0.0
var radar: Radar
var dmg_ind: DamageIndicator
var hint: Label
var countdown_label: Label
var pause_box: VBoxContainer
var invite_box: VBoxContainer


func setup(g: Node) -> void:
	game = g
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = Menu.make_theme()
	add_child(root)

	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5));
	COLOR = vec4(0.75, 0.0, 0.05, smoothstep(0.3, 0.75, d) * amount);
}"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	vignette.material = smat
	root.add_child(vignette)

	scope = ScopeOverlay.new()
	scope.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope.visible = false
	root.add_child(scope)

	crosshair = Crosshair.new()
	crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(crosshair)

	dmg_ind = DamageIndicator.new()
	dmg_ind.set_anchors_preset(Control.PRESET_FULL_RECT)
	dmg_ind.hud = self
	root.add_child(dmg_ind)

	radar = Radar.new()
	radar.hud = self
	radar.position = Vector2(16, 16) if not Settings.is_mobile else Vector2(90, 12)
	radar.size = Vector2(240, 160)
	root.add_child(radar)

	# 上：点数と時間（チームの色のプレート）
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-160, 10)
	top.custom_minimum_size = Vector2(320, 58)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 0)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var bp := _plate(Mats.team_color("blue").darkened(0.15), Vector2(84, 54), true)
	score_blue = _label("0", 34, Color.WHITE, Settings.font_num)
	score_blue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bp.add_child(score_blue)
	top.add_child(bp)
	var mid := PanelContainer.new()
	var ms := UI.box(Color(0.02, 0.025, 0.05, 0.85), Color(0, 0, 0, 0), 0, 0)
	ms.set_content_margin_all(4)
	ms.content_margin_left = 14
	ms.content_margin_right = 14
	mid.add_theme_stylebox_override("panel", ms)
	mid.custom_minimum_size = Vector2(130, 54)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mv := VBoxContainer.new()
	mv.alignment = BoxContainer.ALIGNMENT_CENTER
	mv.add_theme_constant_override("separation", -2)
	mid.add_child(mv)
	timer_label = _label("8:00", 26, Color.WHITE, Settings.font_num)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(timer_label)
	goal_label = _label("", 12, UI.SUB, null)
	goal_label.add_theme_constant_override("outline_size", 3)
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(goal_label)
	top.add_child(mid)
	var rp := _plate(Mats.team_color("red").darkened(0.15), Vector2(84, 54), false)
	score_red = _label("0", 34, Color.WHITE, Settings.font_num)
	score_red.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rp.add_child(score_red)
	top.add_child(rp)

	# 左下：体力（プレート）
	hp_plate = PanelContainer.new()
	hp_plate.add_theme_stylebox_override("panel", _hud_box())
	hp_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_plate)
	_place(hp_plate, 24, -96, 300, 72)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 12)
	hp_plate.add_child(hh)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", -4)
	hv.custom_minimum_size = Vector2(70, 0)
	hh.add_child(hv)
	var hpt := _label("HP", 12, UI.SUB, Settings.font_num)
	hpt.add_theme_constant_override("outline_size", 0)
	hv.add_child(hpt)
	hp_label = _label("100", 34, Color.WHITE, Settings.font_num)
	hv.add_child(hp_label)
	hp_bar = Bar.new()
	hp_bar.custom_minimum_size = Vector2(186, 16)
	hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hh.add_child(hp_bar)

	# 右下：武器と弾（プレート）
	ammo_plate = PanelContainer.new()
	ammo_plate.add_theme_stylebox_override("panel", _hud_box())
	ammo_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_plate.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_plate.anchor_left = 1.0
	ammo_plate.anchor_top = 1.0
	ammo_plate.offset_left = -324
	ammo_plate.offset_right = -24
	ammo_plate.offset_top = -108
	ammo_plate.offset_bottom = -24
	root.add_child(ammo_plate)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", -2)
	ammo_plate.add_child(av)
	weapon_label = _label("アサルトライフル", 17, UI.CYAN)
	weapon_label.add_theme_constant_override("outline_size", 3)
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	av.add_child(weapon_label)
	var ah := HBoxContainer.new()
	ah.alignment = BoxContainer.ALIGNMENT_END
	ah.add_theme_constant_override("separation", 8)
	av.add_child(ah)
	ammo_label = _label("30", 40, Color.WHITE, Settings.font_num)
	ah.add_child(ammo_label)
	ammo_max = _label("/ 30", 20, UI.SUB, Settings.font_num)
	ammo_max.size_flags_vertical = Control.SIZE_SHRINK_END
	ah.add_child(ammo_max)

	# 右上：キルログ
	feed = VBoxContainer.new()
	feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	feed.position = Vector2(-460, 14)
	feed.size = Vector2(440, 200)
	feed.add_theme_constant_override("separation", 4)
	feed.alignment = BoxContainer.ALIGNMENT_BEGIN
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(feed)

	hint = _label("", 22, Color(1.0, 0.85, 0.3))
	hint.set_anchors_preset(Control.PRESET_CENTER)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(-300, 120)
	hint.size = Vector2(600, 40)
	root.add_child(hint)

	center = _label("", 30, Color(1, 0.95, 0.6), Settings.font_head)
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.position = Vector2(-400, 70)
	center.size = Vector2(800, 50)
	root.add_child(center)

	death_panel = _panel()
	death_label = _label("", 44, Color(1, 0.4, 0.35), Settings.font_head)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.set_anchors_preset(Control.PRESET_CENTER)
	death_label.position = Vector2(-400, -60)
	death_label.size = Vector2(800, 120)
	death_panel.add_child(death_label)
	death_panel.visible = false

	pause_panel = _panel()
	var pv := _menu_box(pause_panel, "PAUSED" if not game.online else "MENU")
	pause_box = pv
	var resume := _button("再開", toggle_pause)
	resume.theme_type_variation = "Primary"
	resume.add_theme_font_override("font", Settings.font_head)
	pv.add_child(resume)
	pv.add_child(_button("ロビーに戻る", func(): game.back_to_menu()))
	if game.cfg["ranked"]:
		var warn := _label("ランクマッチ中に退出すると敗北扱いになります", 20, Color(1.0, 0.6, 0.4))
		warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pv.add_child(warn)
	pause_panel.visible = false

	end_panel = _panel()
	end_card = PanelContainer.new()
	end_card.add_theme_stylebox_override("panel", UI.panel(UI.CYAN))
	end_card.anchor_left = 0.5
	end_card.anchor_right = 0.5
	end_card.anchor_top = 0.5
	end_card.anchor_bottom = 0.5
	end_card.offset_left = -360
	end_card.offset_right = 360
	end_card.offset_top = -250
	end_card.offset_bottom = 250
	end_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	end_panel.add_child(end_card)
	var ev := VBoxContainer.new()
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 12)
	end_card.add_child(ev)
	end_kicker = _label("MATCH RESULT", 14, UI.SUB, Settings.font_num)
	end_kicker.add_theme_constant_override("outline_size", 0)
	end_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_kicker)
	end_title = _label("", 64, Color(0.0, 0.9, 1.0), Settings.font_title)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_title)
	end_score = _label("", 40, Color.WHITE, Settings.font_num)
	end_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_score)
	end_rewards = RichTextLabel.new()
	end_rewards.bbcode_enabled = true
	end_rewards.fit_content = true
	end_rewards.scroll_active = false
	end_rewards.custom_minimum_size = Vector2(660, 0)
	end_rewards.add_theme_font_size_override("normal_font_size", 22)
	end_rewards.add_theme_font_override("normal_font", Settings.font_ui)
	end_rewards.add_theme_font_size_override("normal_font_size", 24)
	end_rewards.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	end_rewards.add_theme_constant_override("outline_size", 6)
	end_rewards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ev.add_child(end_rewards)
	var eh := HBoxContainer.new()
	eh.alignment = BoxContainer.ALIGNMENT_CENTER
	eh.add_theme_constant_override("separation", 16)
	ev.add_child(eh)
	if not game.online:
		var again := _button("もう一度プレイ", func(): game.main.start_game(game.mode))
		again.custom_minimum_size = Vector2(300, 64)
		again.theme_type_variation = "Primary"
		again.add_theme_font_override("font", Settings.font_head)
		eh.add_child(again)
	var lobby := _button("ロビーに戻る", func(): game.back_to_menu())
	lobby.custom_minimum_size = Vector2(300, 64)
	if game.online:
		lobby.theme_type_variation = "Primary"
		lobby.add_theme_font_override("font", Settings.font_head)
	eh.add_child(lobby)
	end_panel.visible = false

	quest_toast = _label("", 26, Color(1.0, 0.85, 0.3), Settings.font_head)
	quest_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quest_toast.anchor_left = 0.5
	quest_toast.anchor_right = 0.5
	quest_toast.offset_left = -500
	quest_toast.offset_right = 500
	quest_toast.offset_top = 96
	quest_toast.offset_bottom = 136
	quest_toast.modulate.a = 0.0
	root.add_child(quest_toast)

	if Settings.is_mobile:
		# スマホ：右下はボタンがあるので、弾の数は左下へ
		_place(hp_plate, 16, -84, 250, 68)
		hp_bar.custom_minimum_size = Vector2(140, 14)
		_place(ammo_plate, 276, -100, 210, 84)

	countdown_label = _label("", 150, Color(0.0, 0.92, 1.0), Settings.font_title)
	countdown_label.add_theme_color_override("font_outline_color", Color(1.0, 0.1, 0.6))
	countdown_label.add_theme_constant_override("outline_size", 10)
	countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.position = Vector2(-300, -140)
	countdown_label.size = Vector2(600, 200)
	countdown_label.pivot_offset = Vector2(300, 100)
	root.add_child(countdown_label)

	touch = TouchControls.new()
	touch.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch.hud = self
	add_child(touch)
	touch_enabled = Settings.is_mobile
	touch.visible = touch_enabled


func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	# 画面の左下を基準に置く
	c.anchor_left = 0.0
	c.anchor_right = 0.0
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


func _hud_box() -> StyleBoxFlat:
	# 試合中のプレート：うすい黒＋左上を切る（景色が少しすけて見える）
	var sb := UI.box(Color(0.015, 0.02, 0.045, 0.72), Color(1, 1, 1, 0.1), 1, 12)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	return sb


func _plate(col: Color, sz: Vector2, left: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UI.box(Color(col.r, col.g, col.b, 0.92), col.lightened(0.4), 0, 0)
	sb.corner_detail = 1
	if left:
		sb.corner_radius_bottom_left = 16
	else:
		sb.corner_radius_bottom_right = 16
	sb.corner_radius_top_left = 0
	sb.set_content_margin_all(4)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(text: String, size: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	if font != null:
		l.add_theme_font_override("font", font)
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel() -> Control:
	var p := ColorRect.new()
	p.color = Color(0.005, 0.005, 0.02, 0.62)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(p)
	return p


func _menu_box(parent: Control, title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.panel(UI.CYAN))
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -230
	card.offset_right = 230
	card.offset_top = -190
	card.offset_bottom = 190
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	parent.add_child(card)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	var t := _label(title, 44, UI.CYAN, Settings.font_title)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	return v


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(400, 60)
	b.add_theme_font_size_override("font_size", 24)
	b.theme = Menu.make_theme()
	b.pressed.connect(cb)
	return b


func _process(delta: float) -> void:
	if game == null or game.player == null:
		return
	var p: Player = game.player
	var t := int(ceil(game.time_left))
	timer_label.text = "%d:%02d" % [t / 60, t % 60]
	score_blue.text = str(game.score["blue"])
	score_red.text = str(game.score["red"])
	hp_bar.value = clampf(p.hp / 100.0, 0.0, 1.0)
	hp_label.text = str(mini(int(ceil(p.hp)), 100))
	var w: Dictionary = Player.WEAPONS[p.cur]
	weapon_label.text = w["name"]
	if goal_label.text == "":
		goal_label.text = "%d キル先取" % int(game.cfg.get("limit", 50))
	if w.get("melee", false):
		ammo_label.text = "∞"
		ammo_max.text = ""
	elif p.reloading > 0.0:
		ammo_label.text = "RELOAD"
		ammo_max.text = ""
	else:
		ammo_label.text = str(p.ammo[p.cur])
		ammo_max.text = "/ %d" % w["mag"]
	ammo_label.add_theme_font_size_override("font_size", 26 if p.reloading > 0.0 else 40)
	var low_ammo: bool = not w.get("melee", false) and p.reloading <= 0.0 and p.ammo[p.cur] <= int(w["mag"] * 0.3)
	ammo_label.add_theme_color_override("font_color", UI.RED if low_ammo else (UI.GOLD if p.reloading > 0.0 else Color.WHITE))
	if low_ammo and p.alive:
		hint.text = ("RELOAD をタップ" if Settings.is_mobile else "[R]  リロード") if p.ammo[p.cur] > 0 else "弾切れ"
	else:
		hint.text = ""
	radar.queue_redraw()
	dmg_ind.queue_redraw()
	var spread: float = w["ads_spread"] if p.aiming else w["spread"]
	crosshair.gap = lerpf(crosshair.gap, 8.0 + spread * 6.0 + Vector2(p.velocity.x, p.velocity.z).length() * 1.5, 0.3)
	crosshair.hidden_aim = p.aiming and w["id"] != "Shotgun"
	crosshair.queue_redraw()
	hurt_amount = move_toward(hurt_amount, 0.0, delta * 0.8)
	var low := clampf((40.0 - p.hp) / 40.0, 0.0, 1.0) * 0.5 if p.alive else 0.6
	(vignette.material as ShaderMaterial).set_shader_parameter("amount", maxf(hurt_amount, low))
	center_t -= delta
	center.modulate.a = clampf(center_t * 2.0, 0.0, 1.0)
	if Input.is_action_just_pressed("pause") or (touch_enabled and touch.take("pause")):
		if game.running:
			toggle_pause()


func countdown(text: String) -> void:
	countdown_label.text = text
	countdown_label.modulate.a = 1.0
	countdown_label.scale = Vector2(1.6, 1.6)
	var tw := countdown_label.create_tween()
	tw.tween_property(countdown_label, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.45)
	tw.tween_property(countdown_label, "modulate:a", 0.0, 0.3)


func toggle_pause() -> void:
	var tree := get_tree()
	var on := not pause_panel.visible
	if not game.online:
		tree.paused = on  # オンラインでは試合は止まらない
	pause_panel.visible = on
	touch.visible = touch_enabled and not on
	if on and game.online:
		_fill_invites()
	if not Settings.is_mobile:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _fill_invites() -> void:
	# ポーズ画面に「フレンドを招待」
	if invite_box == null:
		invite_box = VBoxContainer.new()
		invite_box.add_theme_constant_override("separation", 6)
		pause_box.add_child(invite_box)
	for c in invite_box.get_children():
		c.queue_free()
	var any := false
	for f in Net.friends:
		if f["online"] and f["room"] != Net.room_id:
			var fid: String = f["id"]
			invite_box.add_child(_button("%s を招待" % f["name"], func():
				Net.invite(fid)
				center_msg("招待を送信しました", 1.5)))
			any = true
	if not any:
		invite_box.add_child(_label("招待できるフレンドがいません", 18, Color(0.7, 0.75, 0.85)))


func set_scope(on: bool) -> void:
	scope.visible = on


func hitmarker(head: bool) -> void:
	crosshair.hit_t = 0.25
	crosshair.hit_head = head
	Sfx.play(self, "head" if head else "hit", 1.0, -6.0)


func pulse_crosshair() -> void:
	crosshair.gap += 6.0


func hurt(amount: float, attacker) -> void:
	hurt_amount = clampf(hurt_amount + amount / 50.0, 0.0, 0.9)
	if attacker != null and is_instance_valid(attacker):
		dmg_ind.add(attacker.global_position)
	Sfx.play(self, "hurt", randf_range(0.9, 1.1), -8.0)


func center_msg(text: String, sec := 1.5) -> void:
	center.text = text
	center_t = sec


func killfeed(kname: String, kteam: String, vname: String, vteam: String, wname: String, headshot: bool) -> void:
	# 1行ずつ黒いプレートにのせて、明るい景色でも読めるように
	var row := PanelContainer.new()
	var mine := kname == "YOU" or vname == "YOU"
	var sb := UI.box(Color(0.015, 0.02, 0.045, 0.72), Color(UI.PINK.r, UI.PINK.g, UI.PINK.b, 0.8) if mine else Color(0, 0, 0, 0), 1 if mine else 0, 8)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	row.add_theme_stylebox_override("panel", sb)
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	row.add_child(h)
	var kl := _label(kname, 18, Mats.team_color(kteam).lightened(0.4))
	kl.add_theme_constant_override("outline_size", 3)
	h.add_child(kl)
	var wl := _label(wname, 14, UI.SUB, Settings.font_num)
	wl.add_theme_constant_override("outline_size", 0)
	wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(wl)
	if headshot:
		var hs := _label("HS", 13, UI.GOLD, Settings.font_num)
		hs.add_theme_constant_override("outline_size", 0)
		hs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(hs)
	var vl := _label(vname, 18, Mats.team_color(vteam).lightened(0.4))
	vl.add_theme_constant_override("outline_size", 3)
	h.add_child(vl)
	feed.add_child(row)
	feed.move_child(row, 0)
	while feed.get_child_count() > 5:
		var last := feed.get_child(feed.get_child_count() - 1)
		feed.remove_child(last)
		last.queue_free()
	var tw := row.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(row, "modulate:a", 0.0, 0.6)
	tw.tween_callback(row.queue_free)


func show_death(kname: String) -> void:
	death_label.text = "ELIMINATED\n%s にキルされました" % kname
	death_panel.visible = true
	touch.visible = false


func hide_death() -> void:
	death_panel.visible = false
	touch.visible = touch_enabled


func quest_done(text: String) -> void:
	quest_toast.text = "クエスト達成  ─  " + text
	Sfx.play(self, "ui_select")
	var tw := quest_toast.create_tween()
	tw.tween_property(quest_toast, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.0)
	tw.tween_property(quest_toast, "modulate:a", 0.0, 0.6)


func show_end(mine: int, theirs: int, rw := {}) -> void:
	end_title.text = "VICTORY" if mine > theirs else ("DRAW" if mine == theirs else "DEFEAT")
	var tc: Color = UI.GOLD if mine > theirs else (UI.CYAN if mine == theirs else UI.RED)
	end_title.add_theme_color_override("font_color", tc)
	end_card.add_theme_stylebox_override("panel", UI.panel(tc))
	end_score.text = "%d   -   %d" % [mine, theirs]
	var t := "[center]"
	if rw.has("rank_after"):
		var a: Dictionary = rw["rank_after"]
		var d: int = rw["rp_delta"]
		t += "[font_size=30][color=#%s]%s[/color][/font_size]   [color=#%s]%s%d RP[/color]\n" % [
			(a["color"] as Color).to_html(false), a["name"], "66ff99" if d >= 0 else "ff7766", "+" if d >= 0 else "", d]
		if a["tier"] > rw["rank_before"]["tier"]:
			t += "[color=#ffd84d]ランクアップ[/color]\n"
		elif a["tier"] < rw["rank_before"]["tier"]:
			t += "[color=#ff8866]ランクダウン[/color]\n"
	if rw.has("xp"):
		t += "[color=#7fe8ff]+%d XP[/color]   Lv.%d\n" % [rw["xp"], rw["level"]]
		if rw["levels"] > 0:
			t += "[color=#ffd84d]レベルアップ  キー +%d[/color]\n" % rw["keys"]
	var qs: Array = rw.get("quests", [])
	for q in qs:
		t += "[color=#ffd84d]クエスト達成：%s[/color]\n" % q
	if Profile.claimable() > 0:
		t += "[color=#ffb3e0]ロビーでクエスト報酬を受け取れます[/color]\n"
	end_rewards.text = t + "[/center]"
	end_panel.visible = true
	death_panel.visible = false
	touch.visible = false
	scope.visible = false


# ------------------------------------------------------------
class Crosshair extends Control:
	var enemy := false
	var gap := 10.0
	var hit_t := 0.0
	var hit_head := false
	var hidden_aim := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		if hit_t > 0.0:
			hit_t -= delta
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		if not hidden_aim:
			var col := Color(1.0, 0.25, 0.2, 1.0) if enemy else Color(1, 1, 1, 0.9)
			var l := 10.0
			# 黒いふちをつけて、雪や明るい場所でも見えるように
			for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				draw_line(c + d * (gap - 1.0), c + d * (gap + l + 1.0), Color(0, 0, 0, 0.85), 4.5)
				draw_line(c + d * gap, c + d * (gap + l), col, 2.0)
			draw_circle(c, 2.8, Color(0, 0, 0, 0.85))
			draw_circle(c, 1.6, col)
		if hit_t > 0.0:
			var hc := Color(1.0, 0.25, 0.2) if hit_head else Color.WHITE
			hc.a = clampf(hit_t * 4.0, 0.0, 1.0)
			for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				draw_line(c + d * 6.0, c + d * 16.0, Color(0, 0, 0, hc.a * 0.8), 5.0)
				draw_line(c + d * 7.0, c + d * 15.0, hc, 2.5)


class ScopeOverlay extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.44
		var w := size.length()
		draw_arc(c, r + w * 0.5, 0.0, TAU, 96, Color.BLACK, w)
		draw_arc(c, r, 0.0, TAU, 96, Color(0, 0, 0), 6.0)
		draw_line(Vector2(c.x - r, c.y), Vector2(c.x + r, c.y), Color(0, 0, 0, 0.9), 1.5)
		draw_line(Vector2(c.x, c.y - r), Vector2(c.x, c.y + r), Color(0, 0, 0, 0.9), 1.5)
		draw_circle(c, 2.0, Color(1, 0.1, 0.1))


class Bar extends Control:
	## 体力のバー：10こに区切って、へると黄色→赤
	var value := 1.0:
		set(v):
			value = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var n := 10
		var gap := 3.0
		var w := (size.x - gap * (n - 1)) / n
		var col := Color(0.3, 1.0, 0.62)
		if value < 0.6:
			col = Color(1.0, 0.82, 0.3)
		if value < 0.3:
			col = Color(1.0, 0.33, 0.3)
		for i in n:
			var x := i * (w + gap)
			var r := Rect2(Vector2(x, 0), Vector2(w, size.y))
			draw_rect(r, Color(1, 1, 1, 0.1))
			var f := clampf(value * n - i, 0.0, 1.0)
			if f > 0.0:
				draw_rect(Rect2(r.position, Vector2(w * f, size.y)), col)


class Radar extends Control:
	## ミニマップ：青＝なかま、赤＝見つかっている敵、白い矢印＝自分
	var hud: Node

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _to_map(p: Vector3) -> Vector2:
		# マップは x:-46〜46, z:-26〜26
		return Vector2((p.x + 46.0) / 92.0 * size.x, (p.z + 26.0) / 52.0 * size.y)

	func _draw() -> void:
		var g = hud.game
		if g == null:
			return
		var cut := 14.0
		var poly := PackedVector2Array([Vector2(cut, 0), Vector2(size.x, 0), Vector2(size.x, size.y - cut), Vector2(size.x - cut, size.y), Vector2(0, size.y), Vector2(0, cut)])
		draw_colored_polygon(poly, Color(0.015, 0.02, 0.045, 0.78))
		draw_rect(Rect2(Vector2(0, size.y * 0.5 - size.y * 0.19), Vector2(size.x * 0.09, size.y * 0.38)), Color(0.1, 0.3, 1.0, 0.35))
		draw_rect(Rect2(Vector2(size.x * 0.91, size.y * 0.5 - size.y * 0.19), Vector2(size.x * 0.09, size.y * 0.38)), Color(1.0, 0.15, 0.1, 0.35))
		for r in g.map_rects:
			var a: Vector2 = _to_map(Vector3(r.position.x, 0, r.position.y))
			var b: Vector2 = _to_map(Vector3(r.end.x, 0, r.end.y))
			var rr := Rect2(a, b - a).intersection(Rect2(Vector2.ZERO, size))
			if rr.size.x > 0.5 and rr.size.y > 0.5:
				draw_rect(rr, Color(0.35, 0.4, 0.55, 0.8))
		for b in g.get_tree().get_nodes_in_group("bot"):
			if not b.alive:
				continue
			var mp := _to_map(b.global_position)
			if b.team == g.player_team:
				draw_circle(mp, 4.0, Color(0.3, 0.6, 1.0))
			elif b.spotted_t > 0.0:
				draw_circle(mp, 4.5, Color(1.0, 0.25, 0.2))
		var p = g.player
		if p != null and p.alive:
			var c := _to_map(p.global_position)
			var f: Vector3 = -p.global_basis.z
			var d := Vector2(f.x, f.z).normalized()
			var s := d.orthogonal()
			draw_colored_polygon(PackedVector2Array([c + d * 9.0, c - d * 5.0 + s * 5.5, c - d * 2.0, c - d * 5.0 - s * 5.5]), Color.WHITE)
		var border := Array(poly)
		border.append(poly[0])
		draw_polyline(PackedVector2Array(border), Color(0.0, 0.85, 1.0, 0.55), 1.5, true)


class DamageIndicator extends Control:
	## どこからうたれたかを赤い矢じるしで見せる
	var hud: Node
	var hits: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func add(pos: Vector3) -> void:
		hits.append([pos, 1.2])

	func _process(delta: float) -> void:
		for h in hits:
			h[1] -= delta
		hits = hits.filter(func(h): return h[1] > 0.0)

	func _draw() -> void:
		var p = hud.game.player if hud.game else null
		if p == null:
			return
		var c := size * 0.5
		var rad := minf(size.x, size.y) * 0.22
		for h in hits:
			var to: Vector3 = h[0] - p.global_position
			var local: Vector3 = p.global_basis.inverse() * to
			var ang := atan2(local.x, -local.z)
			var dir := Vector2(sin(ang), -cos(ang))
			var side := dir.orthogonal()
			var tip := c + dir * (rad + 26.0)
			var col := Color(1.0, 0.15, 0.1, clampf(h[1], 0.0, 1.0) * 0.9)
			draw_colored_polygon(PackedVector2Array([tip, c + dir * rad + side * 22.0, c + dir * rad - side * 22.0]), col)
