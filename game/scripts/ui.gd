class_name UI
## 見た目のきまり（色・パネル・ボタン）をここに集める
##  ・角は「ななめに切る」（ゲームっぽいカッコよさ）
##  ・パネルはこく（うしろのネオンがまぶしくても文字が読める）
##  ・大事なボタンは色でぬる、ふつうのボタンは線だけ

# ---- 色
const INK := Color(0.024, 0.027, 0.06)            # いちばん暗い
const PANEL := Color(0.035, 0.04, 0.085, 0.93)    # パネル
const CARD := Color(0.065, 0.075, 0.145, 0.96)    # パネルの中のカード
const CARD_HI := Color(0.09, 0.11, 0.21, 0.98)    # カード（マウスが乗ったとき）
const LINE := Color(0.45, 0.58, 0.78, 0.32)       # うすい線
const TEXT := Color(0.94, 0.97, 1.0)              # ふつうの文字
const SUB := Color(0.7, 0.77, 0.88)               # 説明の文字（暗い背景で 7:1 くらい）
const DIM := Color(0.5, 0.55, 0.64)               # もっと目立たない文字
const CYAN := Color(0.0, 0.9, 1.0)
const PINK := Color(1.0, 0.3, 0.72)
const GOLD := Color(1.0, 0.82, 0.3)
const GREEN := Color(0.3, 1.0, 0.62)
const RED := Color(1.0, 0.33, 0.3)
const ON_COLOR := Color(0.05, 0.02, 0.08)         # 色でぬったボタンの上の文字

const CUT := 12   # 角を切る大きさ


static func box(bg: Color, border := Color(0, 0, 0, 0), bw := 0, cut := CUT, glow := 0.0, glow_col := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	# 左上と右下だけ ななめに切る
	sb.corner_detail = 1
	sb.corner_radius_top_left = cut
	sb.corner_radius_bottom_right = cut
	sb.corner_radius_top_right = 2
	sb.corner_radius_bottom_left = 2
	sb.anti_aliasing = true
	sb.set_content_margin_all(10)
	if glow > 0.0:
		sb.shadow_color = Color(glow_col.r, glow_col.g, glow_col.b, glow)
		sb.shadow_size = 10
	return sb


static func panel(accent := CYAN) -> StyleBoxFlat:
	# 大きいパネル：こい背景＋上に色の線
	var sb := box(PANEL, Color(accent.r, accent.g, accent.b, 0.85), 0, 16)
	sb.border_width_top = 3
	sb.set_content_margin_all(16)
	sb.content_margin_top = 14
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	return sb


static func card(border := LINE, bw := 1) -> StyleBoxFlat:
	return box(CARD, border, bw, 10)


static func selected(col := PINK) -> StyleBoxFlat:
	# えらばれているもの：色を少しうすくぬる＋色の線＋光
	return box(Color(col.r * 0.22, col.g * 0.22, col.b * 0.22 + 0.04, 0.96), col, 2, 10, 0.35, col)


static func filled(col: Color) -> StyleBoxFlat:
	# いちばん大事なボタン：色でぬる
	return box(col, col.lightened(0.35), 0, 12, 0.45, col)


static func tab(active: bool) -> StyleBoxFlat:
	# 下のメニュー：えらんでいるものは 下に光る線
	var sb := box(Color(CYAN.r, CYAN.g, CYAN.b, 0.1) if active else Color(0, 0, 0, 0), CYAN, 0, 8)
	if active:
		sb.border_width_bottom = 3
	return sb


static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = Settings.font_ui
	# ---- ふつうのボタン
	t.set_stylebox("normal", "Button", card())
	t.set_stylebox("hover", "Button", box(CARD_HI, CYAN, 2, 10, 0.25, CYAN))
	t.set_stylebox("pressed", "Button", box(Color(0.0, 0.3, 0.38, 0.98), CYAN, 2, 10, 0.35, CYAN))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), Color(CYAN.r, CYAN.g, CYAN.b, 0.7), 2, 10))
	t.set_stylebox("disabled", "Button", box(Color(0.05, 0.055, 0.09, 0.7), Color(0.3, 0.33, 0.4, 0.3), 1, 10))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", DIM)
	t.set_color("font_outline_color", "Button", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "Button", 3)
	# ---- 大事なボタン（ピンクでぬる）
	_variant(t, "Primary", PINK)
	_variant(t, "Gold", GOLD)
	_variant(t, "Cyan", CYAN)
	# ---- 下のメニュー
	t.set_type_variation("Tab", "Button")
	t.set_stylebox("normal", "Tab", tab(false))
	t.set_stylebox("hover", "Tab", box(Color(1, 1, 1, 0.06), CYAN, 0, 8))
	t.set_stylebox("pressed", "Tab", tab(true))
	t.set_stylebox("focus", "Tab", StyleBoxEmpty.new())
	t.set_color("font_color", "Tab", SUB)
	t.set_color("font_hover_color", "Tab", Color.WHITE)
	t.set_color("font_pressed_color", "Tab", CYAN)
	t.set_color("font_focus_color", "Tab", SUB)
	t.set_type_variation("TabActive", "Button")
	t.set_stylebox("normal", "TabActive", tab(true))
	t.set_stylebox("hover", "TabActive", tab(true))
	t.set_stylebox("pressed", "TabActive", tab(true))
	t.set_stylebox("focus", "TabActive", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "TabActive", CYAN)
	# ---- えらんでいるボタン
	t.set_type_variation("Selected", "Button")
	for st in ["normal", "hover", "pressed", "focus"]:
		t.set_stylebox(st, "Selected", selected(PINK))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Selected", Color.WHITE)
	# ---- 文字を入れるところ
	t.set_stylebox("normal", "LineEdit", box(Color(0.02, 0.025, 0.05, 0.95), LINE, 1, 8))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), CYAN, 2, 8))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", DIM)
	t.set_color("caret_color", "LineEdit", CYAN)
	# ---- スクロールバー
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(CYAN.r, CYAN.g, CYAN.b, 0.5)
	grab.set_corner_radius_all(3)
	grab.content_margin_left = 3
	grab.content_margin_right = 3
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.05)
	track.set_corner_radius_all(3)
	track.content_margin_left = 3
	track.content_margin_right = 3
	for sbn in ["VScrollBar"]:
		t.set_stylebox("grabber", sbn, grab)
		t.set_stylebox("grabber_highlight", sbn, grab)
		t.set_stylebox("grabber_pressed", sbn, grab)
		t.set_stylebox("scroll", sbn, track)
	_theme = t
	return t


static func _variant(t: Theme, name: String, col: Color) -> void:
	t.set_type_variation(name, "Button")
	t.set_stylebox("normal", name, filled(col))
	t.set_stylebox("hover", name, box(col.lightened(0.18), Color.WHITE, 2, 12, 0.6, col))
	t.set_stylebox("pressed", name, box(col.darkened(0.15), Color.WHITE, 2, 12, 0.3, col))
	t.set_stylebox("focus", name, box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.7), 2, 12))
	t.set_stylebox("disabled", name, box(Color(col.r, col.g, col.b, 0.25), Color(0, 0, 0, 0), 0, 12))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, name, ON_COLOR)
	t.set_color("font_disabled_color", name, Color(1, 1, 1, 0.5))
	t.set_constant("outline_size", name, 0)


static func label(text: String, size: int, col: Color, font: Font = null, outline := 4) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", outline)
	if font != null:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func heading(en: String, jp: String, col := CYAN) -> VBoxContainer:
	# 見出し：小さい英語 ＋ 大きい日本語
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var e := label(en, 12, Color(col.r, col.g, col.b, 0.9), Settings.font_num, 0)
	e.add_theme_constant_override("line_spacing", 0)
	v.add_child(e)
	v.add_child(label(jp, 24, TEXT, Settings.font_head, 0))
	return v


static func gradient_rect(stops: Array, vertical: bool) -> TextureRect:
	# 画面のはしを暗くするグラデーション（文字を読みやすく）
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s): return s[0]))
	g.colors = PackedColorArray(stops.map(func(s): return s[1]))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256 if not vertical else 4
	gt.height = 4 if not vertical else 256
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1) if vertical else Vector2(1, 0)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr
