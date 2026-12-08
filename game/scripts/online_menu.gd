class_name OnlineMenu
extends Control
## フレンドの画面：名前・フレンドコード・フレンド・パーティ招待（クイックマッチはロビーのスタートから）

var menu: Node
var status_label: Label
var name_edit: LineEdit
var code_label: Label
var add_edit: LineEdit
var list_box: VBoxContainer
var msg_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Menu.make_theme()
	var bg := ColorRect.new()
	bg.color = Color(0.005, 0.005, 0.02, 0.8)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var panel := PanelContainer.new()
	var sb := UI.panel(UI.CYAN)
	sb.bg_color = Color(0.03, 0.035, 0.075, 0.98)
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(1000, 600)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -500
	panel.offset_right = 500
	panel.offset_top = -300
	panel.offset_bottom = 300
	add_child(panel)
	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 24)
	panel.add_child(root)

	# 左：自分
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(440, 0)
	left.add_theme_constant_override("separation", 10)
	root.add_child(left)
	left.add_child(UI.heading("PROFILE", "プロフィール", UI.CYAN))
	status_label = _label("", 17, UI.SUB)
	left.add_child(status_label)
	left.add_child(_label("プレイヤー名", 16, UI.SUB))
	var nh := HBoxContainer.new()
	name_edit = LineEdit.new()
	name_edit.text = Net.my_name
	name_edit.max_length = 12
	name_edit.custom_minimum_size = Vector2(300, 48)
	name_edit.add_theme_font_size_override("font_size", 22)
	nh.add_child(name_edit)
	nh.add_child(_btn("変更", func(): Net.set_player_name(name_edit.text), Vector2(110, 48)))
	left.add_child(nh)
	left.add_child(_label("フレンドコード（友だちに教えよう）", 16, UI.SUB))
	var cp := PanelContainer.new()
	cp.add_theme_stylebox_override("panel", UI.box(Color(0.12, 0.09, 0.02, 0.9), Color(UI.GOLD.r, UI.GOLD.g, UI.GOLD.b, 0.6), 1, 10))
	code_label = _label("------", 40, UI.GOLD, Settings.font_num)
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cp.add_child(code_label)
	left.add_child(cp)
	var tip := _label("フレンドを「パーティ」に招待すると、いっしょに同じチームで対戦できます。リーダーがロビーで PLAY を押すとスタート。", 16, UI.SUB)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.custom_minimum_size = Vector2(440, 0)
	left.add_child(tip)
	msg_label = _label("", 18, Color(1.0, 0.85, 0.4))
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.custom_minimum_size = Vector2(440, 50)
	left.add_child(msg_label)
	left.add_child(_btn("◀  戻る", func(): menu.close_online(), Vector2(440, 52)))

	# 右：フレンド
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(500, 0)
	right.add_theme_constant_override("separation", 10)
	root.add_child(right)
	right.add_child(UI.heading("FRIENDS", "フレンド", UI.PINK))
	var ah := HBoxContainer.new()
	add_edit = LineEdit.new()
	add_edit.placeholder_text = "フレンドコードを入力"
	add_edit.max_length = 6
	add_edit.custom_minimum_size = Vector2(330, 48)
	add_edit.add_theme_font_size_override("font_size", 22)
	ah.add_child(add_edit)
	var addb := _btn("追加", func():
		Net.add_friend(add_edit.text)
		add_edit.text = "", Vector2(150, 48))
	addb.theme_type_variation = "Cyan"
	ah.add_child(addb)
	right.add_child(ah)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(500, 430)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(sc)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	sc.add_child(list_box)

	Net.hub_changed.connect(_refresh)
	Net.friends_changed.connect(_refresh)
	Net.info_received.connect(_on_info)
	Net.party_changed.connect(_refresh)
	Net.connect_hub()
	_refresh()


func _exit_tree() -> void:
	for pair in [[Net.hub_changed, _refresh], [Net.friends_changed, _refresh], [Net.info_received, _on_info], [Net.party_changed, _refresh]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])


func _label(t: String, size: int, c: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	if font:
		l.add_theme_font_override("font", font)
	return l


func _btn(t: String, cb: Callable, sz := Vector2(0, 44)) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(func(): Sfx.play(self, "ui_click"))
	b.pressed.connect(cb)
	return b


func _on_info(msg: String, extra: String) -> void:
	var texts := {"request_sent": "%s にフレンド申請を送信しました", "friend_added": "%s がフレンドに追加されました",
		"error_code_not_found": "プレイヤーが見つかりません", "error_self": "自分のコードは追加できません",
		"party_invited": "%s をパーティに招待しました", "party_declined": "%s が招待をことわりました",
		"error_friend_offline": "そのフレンドはオフラインです", "error_party_full": "パーティは5人までです",
		"error_already_in_party": "すでにパーティに入っています"}
	if not texts.has(msg):
		return
	var tpl: String = texts.get(msg, msg)
	msg_label.text = tpl % extra if tpl.contains("%s") else tpl
	Sfx.play(self, "ui_select")


func _refresh() -> void:
	match Net.hub_state:
		"online":
			status_label.text = "● オンライン"
			status_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		"error":
			status_label.text = "● オフライン（サーバー未設定）" if not Net.has_server() else "● 接続できません。再接続中…"
			status_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
		_:
			status_label.text = "● 接続中…"
			status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	code_label.text = Net.my_code if Net.my_code != "" else "------"
	if not name_edit.has_focus():
		name_edit.text = Net.my_name
	for c in list_box.get_children():
		c.queue_free()
	if Net.incoming.size() > 0:
		list_box.add_child(_label("フレンド申請", 18, Color(1.0, 0.85, 0.3)))
		for f in Net.incoming:
			var row := HBoxContainer.new()
			var nl := _label(f["name"], 22, Color.WHITE)
			nl.custom_minimum_size = Vector2(240, 0)
			row.add_child(nl)
			var fid: String = f["id"]
			row.add_child(_btn("OK", func(): Net.accept_friend(fid), Vector2(110, 44)))
			row.add_child(_btn("拒否", func(): Net.remove_friend(fid), Vector2(130, 44)))
			list_box.add_child(row)
	if Net.friends.is_empty() and Net.incoming.is_empty():
		list_box.add_child(_label("フレンドはまだいません。\nフレンドコードを入力して追加できます。", 17, UI.SUB))
	var sorted := Net.friends.duplicate()
	sorted.sort_custom(func(a, b): return int(a["online"]) > int(b["online"]))
	for f in sorted:
		var row := HBoxContainer.new()
		var dot := "●" if f["online"] else "○"
		var st := ("試合中" if f["room"] else "オンライン") if f["online"] else "オフライン"
		var mate: bool = Net.in_party() and f.get("party") != null and str(f.get("party")) == Net.party_id
		if mate:
			st = "パーティ"
		var nl := _label("%s %s  (%s)" % [dot, f["name"], st], 20, Color(0.4, 1.0, 0.6) if f["online"] else Color(0.6, 0.62, 0.7))
		nl.custom_minimum_size = Vector2(220, 0)
		nl.clip_text = true
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nl)
		var fid: String = f["id"]
		if f["online"] and not mate and Net.is_party_leader():
			var pb := _btn("パーティ招待", func(): Net.party_invite(fid), Vector2(140, 44))
			pb.theme_type_variation = "Cyan"
			row.add_child(pb)
		if f["online"] and f["room"] and not Net.in_party():
			var room: String = f["room"]
			row.add_child(_btn("参加", func(): menu.main.start_online(room), Vector2(80, 44)))
		var db := _btn("削除", func(): Net.remove_friend(fid), Vector2(72, 44))
		db.add_theme_color_override("font_color", UI.DIM)
		row.add_child(db)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.card(Color(UI.PINK.r, UI.PINK.g, UI.PINK.b, 0.6) if mate else UI.LINE))
		card.add_child(row)
		list_box.add_child(card)
	for f in Net.outgoing:
		list_box.add_child(_label("%s ─ 申請中" % f["name"], 17, UI.SUB))
