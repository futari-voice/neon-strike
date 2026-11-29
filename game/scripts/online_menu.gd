class_name OnlineMenu
extends Control
## オンラインの画面：名前・フレンドコード・クイックマッチ・フレンド

var menu: Node
var status_label: Label
var name_edit: LineEdit
var code_label: Label
var add_edit: LineEdit
var list_box: VBoxContainer
var msg_label: Label
var match_btn: Button
var searching := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Menu.make_theme()
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.03, 0.72)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.07, 0.95)
	sb.border_color = Color(0.0, 0.85, 1.0, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(18)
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

	# 左：自分・クイックマッチ
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(440, 0)
	left.add_theme_constant_override("separation", 10)
	root.add_child(left)
	var title := _label("オンライン", 40, Color(0.0, 0.92, 1.0), Settings.font_head)
	left.add_child(title)
	status_label = _label("", 18, Color(0.7, 0.8, 0.9))
	left.add_child(status_label)
	left.add_child(_label("あなたの名前", 18, Color(0.8, 0.85, 0.95)))
	var nh := HBoxContainer.new()
	name_edit = LineEdit.new()
	name_edit.text = Net.my_name
	name_edit.max_length = 12
	name_edit.custom_minimum_size = Vector2(300, 48)
	name_edit.add_theme_font_size_override("font_size", 22)
	nh.add_child(name_edit)
	nh.add_child(_btn("決定", func(): Net.set_player_name(name_edit.text), Vector2(110, 48)))
	left.add_child(nh)
	left.add_child(_label("あなたのフレンドコード", 18, Color(0.8, 0.85, 0.95)))
	code_label = _label("------", 44, Color(1.0, 0.85, 0.3), Settings.font_num)
	left.add_child(code_label)
	match_btn = _btn("▶  クイックマッチ（野良）", func(): _quick_match(), Vector2(440, 76))
	match_btn.add_theme_font_override("font", Settings.font_head)
	match_btn.add_theme_font_size_override("font_size", 28)
	left.add_child(match_btn)
	msg_label = _label("", 18, Color(1.0, 0.85, 0.4))
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.custom_minimum_size = Vector2(440, 50)
	left.add_child(msg_label)
	left.add_child(_btn("◀  もどる", func(): menu.close_online(), Vector2(440, 52)))

	# 右：フレンド
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(500, 0)
	right.add_theme_constant_override("separation", 10)
	root.add_child(right)
	right.add_child(_label("フレンド", 30, Color(1.0, 0.5, 0.8), Settings.font_head))
	var ah := HBoxContainer.new()
	add_edit = LineEdit.new()
	add_edit.placeholder_text = "フレンドコードを入れる"
	add_edit.max_length = 6
	add_edit.custom_minimum_size = Vector2(330, 48)
	add_edit.add_theme_font_size_override("font_size", 22)
	ah.add_child(add_edit)
	ah.add_child(_btn("追加", func():
		Net.add_friend(add_edit.text)
		add_edit.text = "", Vector2(150, 48)))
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
	Net.matched.connect(_on_matched)
	Net.connect_hub()
	_refresh()


func _exit_tree() -> void:
	for pair in [[Net.hub_changed, _refresh], [Net.friends_changed, _refresh], [Net.info_received, _on_info], [Net.matched, _on_matched]]:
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


func _quick_match() -> void:
	if Net.hub_state != "online":
		msg_label.text = "まだサーバーにつながっていません"
		return
	searching = true
	msg_label.text = "対戦相手をさがしています…"
	Net.quick_match()


func _on_matched(room: String) -> void:
	if searching:
		searching = false
		menu.main.start_online(room)


func _on_info(msg: String, extra: String) -> void:
	var texts := {"request_sent": "%s にフレンド申請を送りました", "friend_added": "%s とフレンドになりました！",
		"error_code_not_found": "そのコードの人は見つかりません", "error_self": "自分のコードは追加できません"}
	var tpl: String = texts.get(msg, msg)
	msg_label.text = tpl % extra if tpl.contains("%s") else tpl
	Sfx.play(self, "ui_select")


func _refresh() -> void:
	match Net.hub_state:
		"online":
			status_label.text = "● サーバーにつながっています"
			status_label.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		"error":
			status_label.text = "● つながりません（サーバーが未設定かも）" if not Net.has_server() else "● つながりません。もう一度ためしています…"
			status_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
		_:
			status_label.text = "● つないでいます…"
			status_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	code_label.text = Net.my_code if Net.my_code != "" else "------"
	if not name_edit.has_focus():
		name_edit.text = Net.my_name
	for c in list_box.get_children():
		c.queue_free()
	if Net.incoming.size() > 0:
		list_box.add_child(_label("フレンド申請が来ています", 18, Color(1.0, 0.85, 0.3)))
		for f in Net.incoming:
			var row := HBoxContainer.new()
			var nl := _label(f["name"], 22, Color.WHITE)
			nl.custom_minimum_size = Vector2(240, 0)
			row.add_child(nl)
			var fid: String = f["id"]
			row.add_child(_btn("OK", func(): Net.accept_friend(fid), Vector2(110, 44)))
			row.add_child(_btn("ことわる", func(): Net.remove_friend(fid), Vector2(130, 44)))
			list_box.add_child(row)
	if Net.friends.is_empty() and Net.incoming.is_empty():
		list_box.add_child(_label("まだフレンドがいません。\n友だちのフレンドコードを入れて「追加」しよう！", 18, Color(0.7, 0.75, 0.85)))
	var sorted := Net.friends.duplicate()
	sorted.sort_custom(func(a, b): return int(a["online"]) > int(b["online"]))
	for f in sorted:
		var row := HBoxContainer.new()
		var dot := "●" if f["online"] else "○"
		var st := ("試合中" if f["room"] else "オンライン") if f["online"] else "オフライン"
		var nl := _label("%s %s  (%s)" % [dot, f["name"], st], 20, Color(0.4, 1.0, 0.6) if f["online"] else Color(0.6, 0.62, 0.7))
		nl.custom_minimum_size = Vector2(300, 0)
		row.add_child(nl)
		var fid: String = f["id"]
		if f["online"] and f["room"]:
			var room: String = f["room"]
			row.add_child(_btn("参加", func(): menu.main.start_online(room), Vector2(90, 44)))
		row.add_child(_btn("削除", func(): Net.remove_friend(fid), Vector2(90, 44)))
		list_box.add_child(row)
	for f in Net.outgoing:
		list_box.add_child(_label("… %s に申請中" % f["name"], 18, Color(0.7, 0.75, 0.85)))
