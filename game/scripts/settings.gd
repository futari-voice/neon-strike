extends Node
## ゲーム全体の設定（スキン・画質・感度）と、キー操作の登録

const SKINS := ["Default", "Woodland", "Digital", "Carbon", "Neon", "Ice", "Gold", "Lava", "Galaxy", "Prism"]
const QUALITY_NAMES := ["低", "中", "高", "ウルトラ"]
const DIFF_NAMES := ["かんたん", "ふつう", "むずかしい"]
const BRIGHT_NAMES := ["ふつう", "明るい", "とても明るい"]
const PATH := "user://settings.cfg"

var skin: String = "Default"
var weapon_skins := {"AR_Rifle": "Default", "Shotgun": "Default", "Sniper": "Default", "Knife": "Default"}
var character := "hayato"
var quality: int = 2
var sensitivity: float = 1.0
var difficulty: int = 1
var brightness: int = 1
var aim_assist: bool = true
var music_vol: int = 7
var sfx_vol: int = 8

var font_ui: Font
var font_title: Font
var font_num: Font
var font_head: Font
var is_mobile: bool = false


func _ready() -> void:
	is_mobile = OS.has_feature("mobile")
	quality = 1 if is_mobile else 2
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		skin = cf.get_value("game", "skin", skin)
		var ws = cf.get_value("game", "weapon_skins", null)
		if ws is Dictionary:
			for k in ws:
				if weapon_skins.has(k) and ws[k] in SKINS:
					weapon_skins[k] = ws[k]
		elif skin in SKINS:
			for k in weapon_skins:
				weapon_skins[k] = skin
		character = Chars.valid(str(cf.get_value("game", "character", character)))
		quality = cf.get_value("game", "quality", quality)
		sensitivity = cf.get_value("game", "sensitivity", sensitivity)
		difficulty = cf.get_value("game", "difficulty", difficulty)
		brightness = cf.get_value("game", "brightness", brightness)
		aim_assist = cf.get_value("game", "aim_assist", aim_assist)
		music_vol = cf.get_value("game", "music_vol", music_vol)
		sfx_vol = cf.get_value("game", "sfx_vol", sfx_vol)
	if not skin in SKINS:
		skin = "Default"
	quality = clampi(quality, 0, 3)
	difficulty = clampi(difficulty, 0, 2)
	brightness = clampi(brightness, 0, 2)
	_setup_inputs()
	_setup_fonts()
	_setup_audio()


func _setup_fonts() -> void:
	# 本文：M PLUS 1p ／ 見出し：Dela Gothic One ／ タイトル・数字：Orbitron
	var jp: FontFile = load("res://fonts/MPLUS1p-ExtraBold.ttf")
	var dela: FontFile = load("res://fonts/DelaGothicOne-Regular.ttf")
	var orb_black: FontFile = load("res://fonts/Orbitron-Black.ttf")
	var orb_bold: FontFile = load("res://fonts/Orbitron-Bold.ttf")
	font_ui = jp
	font_head = dela
	var t := FontVariation.new()
	t.base_font = orb_black
	t.fallbacks = [dela]
	t.spacing_glyph = 3
	font_title = t
	var n := FontVariation.new()
	n.base_font = orb_bold
	n.fallbacks = [jp]
	n.spacing_glyph = 1
	font_num = n
	ThemeDB.fallback_font = font_ui
	var th := Theme.new()
	th.default_font = font_ui
	get_tree().root.theme = th


func _setup_audio() -> void:
	for b in ["Music", "SFX"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	# 効果音を少し圧縮して、銃声が大きすぎないようにする
	var sfx_i := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx_i) == 0:
		var lim := AudioEffectLimiter.new()
		lim.threshold_db = -3.0
		AudioServer.add_bus_effect(sfx_i, lim)
	apply_volume()


func apply_volume() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(music_vol / 10.0, 0.0001)) - 6.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(sfx_vol / 10.0, 0.0001)))
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), music_vol == 0)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), sfx_vol == 0)


func skin_for(weapon_id: String) -> String:
	return weapon_skins.get(weapon_id, "Default")


func skins_string() -> String:
	var parts := []
	for k in weapon_skins:
		parts.append("%s:%s" % [k, weapon_skins[k]])
	parts.append("Char:" + character)
	return ",".join(parts)


func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "skin", skin)
	cf.set_value("game", "weapon_skins", weapon_skins)
	cf.set_value("game", "character", character)
	cf.set_value("game", "quality", quality)
	cf.set_value("game", "sensitivity", sensitivity)
	cf.set_value("game", "difficulty", difficulty)
	cf.set_value("game", "brightness", brightness)
	cf.set_value("game", "aim_assist", aim_assist)
	cf.set_value("game", "music_vol", music_vol)
	cf.set_value("game", "sfx_vol", sfx_vol)
	cf.save(PATH)


func _setup_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "crouch": [KEY_CTRL, KEY_C], "sprint": [KEY_SHIFT],
		"reload": [KEY_R], "pause": [KEY_ESCAPE, KEY_P],
		"weapon1": [KEY_1], "weapon2": [KEY_2], "weapon3": [KEY_3], "weapon4": [KEY_4],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	var mouse := {"fire": MOUSE_BUTTON_LEFT, "aim": MOUSE_BUTTON_RIGHT}
	for a in mouse:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		var mb := InputEventMouseButton.new()
		mb.button_index = mouse[a]
		InputMap.action_add_event(a, mb)
	# コントローラー（ゲームパッド）
	var pad_buttons := {"jump": JOY_BUTTON_A, "crouch": JOY_BUTTON_B, "reload": JOY_BUTTON_X,
		"weapon1": JOY_BUTTON_DPAD_UP, "weapon2": JOY_BUTTON_DPAD_RIGHT, "weapon3": JOY_BUTTON_DPAD_DOWN,
		"weapon4": JOY_BUTTON_DPAD_LEFT, "pause": JOY_BUTTON_START, "sprint": JOY_BUTTON_LEFT_STICK}
	for a in pad_buttons:
		var jb := InputEventJoypadButton.new()
		jb.button_index = pad_buttons[a]
		InputMap.action_add_event(a, jb)
	var pad_axes := [["fire", JOY_AXIS_TRIGGER_RIGHT, 1.0], ["aim", JOY_AXIS_TRIGGER_LEFT, 1.0],
		["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0],
		["move_forward", JOY_AXIS_LEFT_Y, -1.0], ["move_back", JOY_AXIS_LEFT_Y, 1.0]]
	for p in pad_axes:
		var jm := InputEventJoypadMotion.new()
		jm.axis = p[1]
		jm.axis_value = p[2]
		InputMap.action_add_event(p[0], jm)
