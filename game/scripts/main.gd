extends Node
## 画面のきりかえ（タイトル ⇔ 試合）

var current: Node
var loading: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	show_menu()


func _clear() -> void:
	get_tree().paused = false
	if current != null:
		current.queue_free()
		current = null


func show_menu(online := false) -> void:
	_clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var m := Menu.new()
	m.main = self
	current = m
	add_child(m)
	if online:
		m.open_online()


func start_online(room: String, team := "", party := "") -> void:
	# 部屋に入って、メンバー表がとどいたら試合を始める（パーティは同じチームに）
	_clear()
	_show_loading("接続中…")
	Net.join_room(room, Settings.skins_string(), team, party)
	var t := 0.0
	while Net.room_state != "in" and t < 10.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		if Net.room_state == "off":
			break
	if Net.room_state != "in":
		Net.leave_room()
		loading.queue_free()
		loading = null
		show_menu()
		return
	var g := Game.new()
	g.main = self
	g.online = true
	current = g
	add_child(g)
	loading.queue_free()
	loading = null


func _show_loading(text: String) -> void:
	loading = CanvasLayer.new()
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.012, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.add_child(bg)
	var l := Label.new()
	l.add_theme_font_override("font", Settings.font_head)
	l.text = text
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.position = Vector2(-300, -30)
	l.size = Vector2(600, 60)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading.add_child(l)
	add_child(loading)


func start_game(mode := "5v5", map := "random") -> void:
	_clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	loading = CanvasLayer.new()
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.012, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.add_child(bg)
	var l := Label.new()
	l.add_theme_font_override("font", Settings.font_head)
	l.text = "読み込み中…"
	l.add_theme_font_size_override("font_size", 40)
	l.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.position = Vector2(-100, -30)
	loading.add_child(l)
	add_child(loading)
	# 1フレーム待ってから重い準備をする
	await get_tree().process_frame
	await get_tree().process_frame
	var g := Game.new()
	g.main = self
	g.mode = mode
	g.map_id = Maps.pick(map)
	current = g
	add_child(g)
	loading.queue_free()
	loading = null
