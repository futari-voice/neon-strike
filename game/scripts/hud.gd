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
var feed: VBoxContainer
var center: Label
var death_panel: Control
var death_label: Label
var pause_panel: Control
var end_panel: Control
var end_title: Label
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

	# 上：点数と時間
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-170, 12)
	top.custom_minimum_size = Vector2(340, 50)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 22)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	score_blue = _label("0", 40, Mats.team_color("blue").lightened(0.3), Settings.font_num)
	timer_label = _label("8:00", 28, Color(0.9, 0.9, 0.95), Settings.font_num)
	score_red = _label("0", 40, Mats.team_color("red").lightened(0.3), Settings.font_num)
	top.add_child(score_blue)
	top.add_child(timer_label)
	top.add_child(score_red)

	# 左下：体力
	hp_bar = Bar.new()
	hp_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hp_bar.position = Vector2(28, -60)
	hp_bar.size = Vector2(260, 18)
	root.add_child(hp_bar)
	hp_label = _label("100", 26, Color.WHITE, Settings.font_num)
	hp_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hp_label.position = Vector2(28, -100)
	root.add_child(hp_label)

	# 右下：弾
	ammo_label = _label("30 / 30", 38, Color.WHITE, Settings.font_num)
	ammo_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.position = Vector2(-300, -78)
	ammo_label.size = Vector2(270, 50)
	root.add_child(ammo_label)
	weapon_label = _label("アサルトライフル", 22, Color(0.0, 0.85, 1.0))
	weapon_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.position = Vector2(-300, -110)
	weapon_label.size = Vector2(270, 30)
	root.add_child(weapon_label)

	# 右上：キルログ
	feed = VBoxContainer.new()
	feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	feed.position = Vector2(-420, 14)
	feed.size = Vector2(400, 200)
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
	pv.add_child(_button("再開", toggle_pause))
	pv.add_child(_button("ロビーに戻る", func(): game.back_to_menu()))
	if game.cfg["ranked"]:
		var warn := _label("ランクマッチ中に退出すると敗北扱いになります", 20, Color(1.0, 0.6, 0.4))
		warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pv.add_child(warn)
	pause_panel.visible = false

	end_panel = _panel()
	var ev := VBoxContainer.new()
	ev.anchor_left = 0.5
	ev.anchor_right = 0.5
	ev.anchor_top = 0.5
	ev.anchor_bottom = 0.5
	ev.offset_left = -330
	ev.offset_right = 330
	ev.offset_top = -300
	ev.offset_bottom = 300
	ev.alignment = BoxContainer.ALIGNMENT_CENTER
	ev.add_theme_constant_override("separation", 12)
	end_panel.add_child(ev)
	end_title = _label("", 60, Color(0.0, 0.9, 1.0), Settings.font_head)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_title)
	end_score = _label("", 34, Color.WHITE, Settings.font_num)
	end_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_score)
	end_rewards = RichTextLabel.new()
	end_rewards.bbcode_enabled = true
	end_rewards.fit_content = true
	end_rewards.scroll_active = false
	end_rewards.custom_minimum_size = Vector2(660, 0)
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
		again.custom_minimum_size = Vector2(300, 66)
		eh.add_child(again)
	var lobby := _button("ロビーに戻る", func(): game.back_to_menu())
	lobby.custom_minimum_size = Vector2(300, 66)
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
		for l in [ammo_label, weapon_label]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_place(ammo_label, 300, -84, 270, 50)
		_place(weapon_label, 300, -112, 270, 30)
		_place(hp_bar, 28, -46, 260, 18)
		_place(hp_label, 28, -84, 120, 36)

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
	p.color = Color(0.0, 0.0, 0.03, 0.6)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(p)
	return p


func _menu_box(parent: Control, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.position = Vector2(-220, -170)
	v.size = Vector2(440, 340)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 18)
	var t := _label(title, 52, Color(0.0, 0.9, 1.0), Settings.font_head)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	parent.add_child(v)
	return v


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(380, 66)
	b.add_theme_font_size_override("font_size", 28)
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
	if w.get("melee", false):
		ammo_label.text = "∞"
	elif p.reloading > 0.0:
		ammo_label.text = "RELOADING"
	else:
		ammo_label.text = "%d / %d" % [p.ammo[p.cur], w["mag"]]
	var low_ammo: bool = not w.get("melee", false) and p.reloading <= 0.0 and p.ammo[p.cur] <= int(w["mag"] * 0.3)
	ammo_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.25) if low_ammo else Color.WHITE)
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
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.custom_minimum_size = Vector2(400, 0)
	r.add_theme_font_override("normal_font", Settings.font_ui)
	r.add_theme_font_size_override("normal_font_size", 20)
	r.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	r.add_theme_constant_override("outline_size", 6)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kc := Mats.team_color(kteam).lightened(0.35).to_html(false)
	var vc := Mats.team_color(vteam).lightened(0.35).to_html(false)
	r.text = "[right][color=#%s]%s[/color]  [%s%s]  [color=#%s]%s[/color][/right]" % [kc, kname, wname, " ◎" if headshot else "", vc, vname]
	feed.add_child(r)
	feed.move_child(r, 0)
	while feed.get_child_count() > 5:
		var last := feed.get_child(feed.get_child_count() - 1)
		feed.remove_child(last)
		last.queue_free()
	var tw := r.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(r, "modulate:a", 0.0, 0.6)
	tw.tween_callback(r.queue_free)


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
	end_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3) if mine > theirs else Color(0.8, 0.85, 1.0))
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
	var value := 1.0:
		set(v):
			value = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
		var col := Color(0.2, 0.95, 0.6).lerp(Color(1.0, 0.25, 0.2), 1.0 - value)
		draw_rect(Rect2(Vector2(2, 2), Vector2((size.x - 4) * value, size.y - 4)), col)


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
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.08, 0.7))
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
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.85, 1.0, 0.8), false, 2.0)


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
