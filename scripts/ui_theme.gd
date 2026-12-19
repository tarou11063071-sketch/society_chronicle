class_name UiTheme
extends RefCounted
## 色の定数・数値の書式・UI部品を作る共通関数。

const NAVY := Color("1e3a5f")
const GOLD := Color("c9a227")
const RED := Color("c0392b")
const BG := Color("f4f6f8")
const CARD := Color("ffffff")
const TEXT := Color("1c2833")
const SUB := Color("6b7c8f")
const LINE := Color("d5dce3")
const NAVY_LIGHT := Color("2c5282")

const FONT_NAMES := ["Yu Gothic UI", "Meiryo", "Hiragino Sans", "Noto Sans CJK JP", "sans-serif"]

static var _font: SystemFont = null
static var _bold: SystemFont = null


## 3桁区切り（例: 1,234,567 / -9,876）
static func fmt_num(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			out = "," + out
	if n < 0:
		out = "-" + out
	return out


static func fmt_money(v: float) -> String:
	return fmt_num(int(round(v))) + "円"


## 大きな金額を「兆・億」で表示（例: 39兆4,500億円）
static func fmt_yen(v: float) -> String:
	var neg := v < 0.0
	var a := absf(v)
	var s := ""
	if a >= 1.0e12:
		var cho := int(a / 1.0e12)
		var oku := int((a - float(cho) * 1.0e12) / 1.0e8)
		s = fmt_num(cho) + "兆"
		if oku > 0:
			s += fmt_num(oku) + "億"
		s += "円"
	elif a >= 1.0e8:
		s = fmt_num(int(a / 1.0e8)) + "億円"
	else:
		s = fmt_num(int(round(a))) + "円"
	return ("-" if neg else "") + s


## 短い金額表示（カード用。例: 212.5兆円 / 7,566億円）
static func fmt_yen_short(v: float) -> String:
	var a := absf(v)
	var sign := "-" if v < 0.0 else ""
	if a >= 1.0e12:
		return sign + fmt_num(int(a / 1.0e12)) + ".%d兆円" % (int(a / 1.0e11) % 10)
	if a >= 1.0e8:
		return sign + fmt_num(int(a / 1.0e8)) + "億円"
	return sign + fmt_num(int(round(a))) + "円"


static func fmt_date(year: int, month: int) -> String:
	return "%d年%d月" % [year, month]


static func font() -> SystemFont:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(FONT_NAMES)
	return _font


static func bold_font() -> SystemFont:
	if _bold == null:
		_bold = SystemFont.new()
		_bold.font_names = PackedStringArray(FONT_NAMES)
		_bold.font_weight = 700
	return _bold


static func flat(bg: Color, radius: int = 6, border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.border_color = border
		sb.set_border_width_all(border_w)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


## 画面全体のテーマ。Label の色は部品ごとに付ける（ダイアログの既定配色を壊さないため）。
static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 15
	# ボタン
	t.set_stylebox("normal", "Button", flat(CARD, 6, LINE, 1))
	t.set_stylebox("hover", "Button", flat(Color("eef2f6"), 6, NAVY_LIGHT, 1))
	t.set_stylebox("pressed", "Button", flat(Color("dde5ee"), 6, NAVY, 1))
	t.set_stylebox("disabled", "Button", flat(Color("eceff2"), 6, LINE, 1))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", NAVY)
	t.set_color("font_pressed_color", "Button", NAVY)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_hover_pressed_color", "Button", NAVY)
	t.set_color("font_disabled_color", "Button", Color("a0aab4"))
	# チェックボックス
	for st in ["normal", "hover", "pressed", "disabled", "hover_pressed", "focus"]:
		t.set_stylebox(st, "CheckBox", StyleBoxEmpty.new())
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", NAVY)
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	t.set_color("font_hover_pressed_color", "CheckBox", NAVY)
	t.set_color("font_focus_color", "CheckBox", TEXT)
	# 文字入力
	t.set_stylebox("normal", "LineEdit", flat(CARD, 4, LINE, 1))
	t.set_stylebox("focus", "LineEdit", flat(CARD, 4, NAVY, 2))
	t.set_stylebox("read_only", "LineEdit", flat(Color("eceff2"), 4, LINE, 1))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", SUB)
	t.set_color("caret_color", "LineEdit", NAVY)
	# 進捗バー
	var pb_bg := flat(Color("e3e8ee"), 4)
	var pb_fill := flat(NAVY, 4)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", TEXT)
	return t


static func label(text: String, size: int = 15, color: Color = TEXT, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	if bold:
		l.add_theme_font_override("font", bold_font())
	return l


static func heading(text: String, size: int = 18) -> Label:
	return label(text, size, NAVY, true)


static func sub_label(text: String, size: int = 13) -> Label:
	return label(text, size, SUB)


static func big_value(text: String, size: int = 26) -> Label:
	return label(text, size, TEXT, true)


## 角丸8px・薄い影の白いカード
static func card(margin: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0, 0, 0, 0.08)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	p.add_theme_stylebox_override("panel", sb)
	return p


static func button(text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	if primary:
		b.add_theme_stylebox_override("normal", flat(NAVY, 6))
		b.add_theme_stylebox_override("hover", flat(NAVY_LIGHT, 6))
		b.add_theme_stylebox_override("pressed", flat(Color("16304f"), 6))
		b.add_theme_stylebox_override("disabled", flat(Color("8d9cad"), 6))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
			b.add_theme_color_override(k, Color.WHITE)
	return b


## 左サイドバー用（紺背景・白文字、選択中は金）
static func sidebar_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(170, 40)
	b.add_theme_stylebox_override("normal", flat(NAVY, 4))
	b.add_theme_stylebox_override("hover", flat(NAVY_LIGHT, 4))
	b.add_theme_stylebox_override("pressed", flat(Color("16304f"), 4, GOLD, 0))
	b.add_theme_stylebox_override("hover_pressed", flat(Color("16304f"), 4))
	b.add_theme_stylebox_override("disabled", flat(NAVY, 4))
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", GOLD)
	b.add_theme_color_override("font_hover_pressed_color", GOLD)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	return b


## 「項目名: 値」の1行
static func kv_row(key: String, value: String, value_color: Color = TEXT) -> HBoxContainer:
	var h := HBoxContainer.new()
	var k := sub_label(key, 14)
	k.custom_minimum_size = Vector2(120, 0)
	h.add_child(k)
	var v := label(value, 15, value_color, true)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	return h
