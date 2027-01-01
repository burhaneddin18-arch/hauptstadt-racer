class_name Ui
## Bausteine für Menüs: Schrift, Flächen, Knöpfe, Auswahlreihen.

const ACCENT := Color(0.89, 0.13, 0.14)
const MUTED := Color(0.68, 0.72, 0.79)

static func box(col: Color, radius := 18, pad := 16, border := Color(0, 0, 0, 0), bw := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	if border.a > 0.0:
		s.set_border_width_all(bw)
		s.border_color = border
	return s

static func label(t: String, px: int, fnt := "SemiBold", col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", TouchHud.font(fnt))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	return l

static func style(b: Button, col: Color, col_on: Color, radius := 18, pad := 22, border := Color(0, 0, 0, 0)) -> void:
	b.add_theme_stylebox_override("normal", box(col, radius, pad, border))
	b.add_theme_stylebox_override("hover", box(col, radius, pad, border))
	b.add_theme_stylebox_override("pressed", box(col_on, radius, pad, border))
	b.add_theme_stylebox_override("hover_pressed", box(col_on, radius, pad, border))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", box(Color(col, col.a * 0.4), radius, pad, border))

static func button(t: String, px: int, cb: Callable, primary := false, min_h := 72.0) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = min_h
	b.add_theme_font_override("font", TouchHud.font("Bold" if primary else "SemiBold"))
	b.add_theme_font_size_override("font_size", px)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, Color.WHITE)
	if primary:
		style(b, ACCENT, ACCENT.darkened(0.25), 20, 30)
	else:
		style(b, Color(1, 1, 1, 0.09), Color(1, 1, 1, 0.22), 18, 24)
	b.pressed.connect(cb)
	return b

## Reihe von Auswahlknöpfen; entries: [[wert, text], ...]
static func chips(entries: Array, current: Variant, cb: Callable, px := 27, min_h := 60.0, expand := true) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var bs: Array[Button] = []
	for e in entries:
		var b := Button.new()
		b.text = e[1]
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.custom_minimum_size.y = min_h
		if expand:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", TouchHud.font("SemiBold"))
		b.add_theme_font_size_override("font_size", px)
		b.add_theme_color_override("font_color", Color(0.86, 0.88, 0.92))
		b.add_theme_color_override("font_hover_color", Color(0.86, 0.88, 0.92))
		b.add_theme_color_override("font_pressed_color", Color(0.05, 0.06, 0.08))
		b.add_theme_color_override("font_hover_pressed_color", Color(0.05, 0.06, 0.08))
		style(b, Color(1, 1, 1, 0.08), Color(0.96, 0.97, 1.0), 16, 14)
		b.button_pressed = e[0] == current
		bs.append(b)
		h.add_child(b)
		b.pressed.connect(func() -> void:
			for o in bs:
				o.set_pressed_no_signal(o == b)
			cb.call(e[0]))
	return h
