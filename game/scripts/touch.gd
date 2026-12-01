class_name TouchControls
extends Control
## スマホ用：左でスティック移動、右で視点、ボタンでうつ・ジャンプなど

var hud: Node
var move_vec := Vector2.ZERO
var look_acc := Vector2.ZERO
var fire_held := false
var aim_on := false
var crouch_on := false
var flags := {}
var buttons := {}

var joy_id := -1
var joy_center := Vector2.ZERO
var joy_pos := Vector2.ZERO
var look_id := -1
var fire_id := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var s := size
	var r := s.y * 0.085
	buttons = {
		"fire": [Vector2(s.x - r * 2.0, s.y - r * 2.3), r * 1.35, "FIRE"],
		"aim": [Vector2(s.x - r * 4.7, s.y - r * 1.5), r * 0.95, "ADS"],
		"jump": [Vector2(s.x - r * 1.6, s.y - r * 5.1), r * 0.85, "JUMP"],
		"crouch": [Vector2(s.x - r * 4.3, s.y - r * 4.3), r * 0.8, "CROUCH"],
		"reload": [Vector2(s.x - r * 6.9, s.y - r * 1.2), r * 0.75, "RELOAD"],
		"switch": [Vector2(s.x - r * 2.0, s.y - r * 7.6), r * 0.8, "SWAP"],
		"pause": [Vector2(r * 0.9, r * 0.9), r * 0.55, "II"],
	}
	queue_redraw()


func take(n: String) -> bool:
	var v: bool = flags.get(n, false)
	flags[n] = false
	return v


func take_look() -> Vector2:
	var v := look_acc
	look_acc = Vector2.ZERO
	return v


func _btn_at(p: Vector2) -> String:
	for k in buttons:
		if p.distance_to(buttons[k][0]) <= buttons[k][1] * 1.15:
			return k
	return ""


func _input(e: InputEvent) -> void:
	if not visible:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			var b := _btn_at(e.position)
			if b == "fire":
				fire_held = true
				fire_id = e.index
			elif b == "aim":
				aim_on = not aim_on
			elif b == "crouch":
				crouch_on = not crouch_on
			elif b != "":
				flags[b] = true
			elif e.position.x < size.x * 0.45:
				joy_id = e.index
				joy_center = e.position
				joy_pos = e.position
			else:
				look_id = e.index
		else:
			if e.index == joy_id:
				joy_id = -1
				move_vec = Vector2.ZERO
			if e.index == look_id:
				look_id = -1
			if e.index == fire_id:
				fire_id = -1
				fire_held = false
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index == joy_id:
			joy_pos = e.position
			var v: Vector2 = (joy_pos - joy_center) / (size.y * 0.12)
			move_vec = v.limit_length(1.0)
			queue_redraw()
		elif e.index == look_id or e.index == fire_id:
			look_acc += e.relative * 1.4


func _draw() -> void:
	var font := get_theme_default_font()
	# スティック
	var base := joy_center if joy_id >= 0 else Vector2(size.y * 0.25, size.y * 0.72)
	var rad := size.y * 0.12
	draw_circle(base, rad, Color(1, 1, 1, 0.08))
	draw_arc(base, rad, 0, TAU, 48, Color(1, 1, 1, 0.35), 2.0)
	var knob := base + move_vec * rad
	draw_circle(knob, rad * 0.42, Color(0.0, 0.85, 1.0, 0.45))
	# ボタン
	for k in buttons:
		var b: Array = buttons[k]
		var on: bool = (k == "fire" and fire_held) or (k == "aim" and aim_on) or (k == "crouch" and crouch_on)
		var col := Color(1.0, 0.2, 0.5, 0.45) if k == "fire" else Color(1, 1, 1, 0.12)
		if on:
			col = Color(0.0, 0.85, 1.0, 0.55)
		draw_circle(b[0], b[1], col)
		draw_arc(b[0], b[1], 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)
		var fs := int(b[1] * 0.42)
		draw_string(font, b[0] + Vector2(-b[1], fs * 0.35), b[2], HORIZONTAL_ALIGNMENT_CENTER, b[1] * 2.0, fs, Color(1, 1, 1, 0.9))
