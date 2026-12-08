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
	# スティック
	var base := joy_center if joy_id >= 0 else Vector2(size.y * 0.25, size.y * 0.72)
	var rad := size.y * 0.12
	draw_circle(base, rad, Color(0.01, 0.015, 0.04, 0.35))
	draw_arc(base, rad, 0, TAU, 48, Color(1, 1, 1, 0.3), 2.0, true)
	var knob := base + move_vec * rad
	draw_circle(knob, rad * 0.42, Color(0.0, 0.85, 1.0, 0.5))
	draw_arc(knob, rad * 0.42, 0, TAU, 32, Color(0.6, 1.0, 1.0, 0.8), 2.0, true)
	# ボタン：まるい板 ＋ 線のアイコン（文字より見てすぐわかる）
	for k in buttons:
		var b: Array = buttons[k]
		var c: Vector2 = b[0]
		var r: float = b[1]
		var on: bool = (k == "fire" and fire_held) or (k == "aim" and aim_on) or (k == "crouch" and crouch_on)
		var fill := Color(0.01, 0.015, 0.04, 0.42)
		var ring := Color(1, 1, 1, 0.45)
		if k == "fire":
			fill = Color(1.0, 0.3, 0.72, 0.42)
			ring = Color(1.0, 0.6, 0.85, 0.85)
		if on:
			fill = Color(0.0, 0.85, 1.0, 0.5)
			ring = Color(0.7, 1.0, 1.0, 0.95)
		draw_circle(c, r, fill)
		draw_arc(c, r, 0, TAU, 48, ring, 2.5, true)
		_icon(k, c, r * 0.46, Color(1, 1, 1, 0.95))


func _icon(k: String, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(2.5, s * 0.16)
	match k:
		"fire":
			draw_arc(c, s * 0.72, 0, TAU, 32, col, w, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(c + d * s * 0.35, c + d * s * 1.05, col, w, true)
		"aim":
			draw_arc(c, s * 0.8, 0, TAU, 32, col, w, true)
			draw_circle(c, s * 0.18, col)
		"jump":
			_chev(c + Vector2(0, s * 0.25), s, -1.0, col, w)
			draw_line(c + Vector2(-s * 0.7, s * 0.8), c + Vector2(s * 0.7, s * 0.8), col, w, true)
		"crouch":
			_chev(c - Vector2(0, s * 0.25), s, 1.0, col, w)
			draw_line(c + Vector2(-s * 0.7, s * 0.8), c + Vector2(s * 0.7, s * 0.8), col, w, true)
		"reload":
			draw_arc(c, s * 0.7, -PI * 0.15, PI * 1.45, 28, col, w, true)
			var tip := c + Vector2(cos(-PI * 0.15), sin(-PI * 0.15)) * s * 0.7
			draw_colored_polygon(PackedVector2Array([tip + Vector2(-s * 0.35, -s * 0.05), tip + Vector2(s * 0.3, -s * 0.15), tip + Vector2(0, s * 0.35)]), col)
		"switch":
			draw_line(c + Vector2(-s * 0.8, -s * 0.3), c + Vector2(s * 0.8, -s * 0.3), col, w, true)
			draw_line(c + Vector2(s * 0.8, -s * 0.3), c + Vector2(s * 0.4, -s * 0.7), col, w, true)
			draw_line(c + Vector2(s * 0.8, s * 0.3), c + Vector2(-s * 0.8, s * 0.3), col, w, true)
			draw_line(c + Vector2(-s * 0.8, s * 0.3), c + Vector2(-s * 0.4, s * 0.7), col, w, true)
		"pause":
			draw_rect(Rect2(c + Vector2(-s * 0.55, -s * 0.6), Vector2(s * 0.38, s * 1.2)), col)
			draw_rect(Rect2(c + Vector2(s * 0.17, -s * 0.6), Vector2(s * 0.38, s * 1.2)), col)


func _chev(c: Vector2, s: float, dir: float, col: Color, w: float) -> void:
	# dir = -1 で上向き、+1 で下向き
	draw_polyline(PackedVector2Array([c + Vector2(-s * 0.7, -dir * s * 0.3), c + Vector2(0, dir * s * 0.4), c + Vector2(s * 0.7, -dir * s * 0.3)]), col, w, true)
