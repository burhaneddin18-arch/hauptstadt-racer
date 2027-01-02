class_name TouchHud
extends Control
## Grundlage für die Anzeigen im Spiel: Mehrfinger-Tasten, Schriften und Zeichenhilfen.

const YELLOW := Color(1.0, 0.78, 0.16)
const RED := Color(0.89, 0.13, 0.14)
const GREEN := Color(0.16, 0.78, 0.42)
const DARK := Color(0.03, 0.04, 0.06, 0.62)
const LINE := Color(1, 1, 1, 0.22)

static var _fonts := {}
var zones := {}      # Name -> {rect, round, finger, on, tap, group}
var order: Array[String] = []
var _banner := ""
var _banner_t := 0.0
var _banner_len := 1.0
var _banner_size := 1.0
var _note := ""
var _note_t := 0.0
var margin := 46.0
var menu: Control     # offenes Fenster (Pause, Ergebnis)

static func font(nm := "Bold") -> Font:
	if not _fonts.has(nm):
		var fv := FontVariation.new()
		if nm == "Fa":
			fv.base_font = load("res://assets/fonts/Vazirmatn-Bold.ttf")
		else:
			fv.base_font = load("res://assets/fonts/BarlowSemiCondensed-%s.ttf" % nm)
			fv.fallbacks = [load("res://assets/fonts/Vazirmatn-Bold.ttf")]
		_fonts[nm] = fv
	return _fonts[nm]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	resized.connect(_relayout)
	_relayout()

func _relayout() -> void:
	# Aussparungen (Kamera) berücksichtigen
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	margin = 46.0
	if OS.has_feature("mobile") and win.x > 0 and safe.size.x > 0:
		var k := size.x / win.x
		margin = clampf(maxf(safe.position.x, win.x - safe.end.x) * k + 18.0, 46.0, 130.0)
	layout()
	queue_redraw()

func layout() -> void:
	pass

func zone(nm: String, rect: Rect2, tap := Callable(), group := "") -> void:
	var old: Dictionary = zones.get(nm, {})
	zones[nm] = {"rect": rect, "finger": old.get("finger", -1), "on": old.get("on", true), "tap": tap, "group": group, "at": Vector2.ZERO}
	if not nm in order:
		order.append(nm)

func held(nm: String) -> bool:
	return zones.has(nm) and zones[nm].on and zones[nm].finger >= 0

func show_zone(nm: String, on: bool) -> void:
	if zones.has(nm) and zones[nm].on != on:
		zones[nm].on = on
		zones[nm].finger = -1

func _release_all() -> void:
	for k in zones:
		zones[k].finger = -1

func _input(e: InputEvent) -> void:
	if menu:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			# zuletzt angelegte Zonen liegen oben; Rand großzügig
			for g in [0.0, 14.0]:
				for i in range(order.size() - 1, -1, -1):
					var z: Dictionary = zones[order[i]]
					if z.on and z.finger < 0 and z.rect.grow(g).has_point(e.position):
						z.finger = e.index
						z.at = e.position
						on_press(order[i], e.position)
						if z.tap.is_valid():
							z.tap.call()
						return
		else:
			for k in zones:
				if zones[k].finger == e.index:
					zones[k].finger = -1
					on_release(k)
	elif e is InputEventScreenDrag:
		for k in zones:
			var z: Dictionary = zones[k]
			if z.finger != e.index:
				continue
			z.at = e.position
			if z.group != "" and not z.rect.grow(10).has_point(e.position):
				for k2 in zones: # Finger rutscht zur Nachbartaste
					var z2: Dictionary = zones[k2]
					if k2 != k and z2.group == z.group and z2.on and z2.finger < 0 and z2.rect.has_point(e.position):
						z.finger = -1
						z2.finger = e.index
						return
			on_drag(k, e.position)
			return

func on_press(_nm: String, _p: Vector2) -> void: pass
func on_release(_nm: String) -> void: pass
func on_drag(_nm: String, _p: Vector2) -> void: pass

func banner(t: String, secs: float, size_factor := 1.0) -> void:
	_banner = t
	_banner_t = secs
	_banner_len = secs
	_banner_size = size_factor

func note(t: String) -> void:
	_note = t
	_note_t = 3.0

func tick_messages(dt: float) -> void:
	_banner_t = maxf(0.0, _banner_t - dt)
	_note_t = maxf(0.0, _note_t - dt)

# ------------------------------------------------------------------ Zeichnen
func text(p: Vector2, s: String, px: int, col := Color.WHITE, align := 0.5, fnt := "Bold", shadow := true) -> float:
	var f := font(fnt)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var q := p + Vector2(-w * align, (f.get_ascent(px) - f.get_descent(px)) * 0.5)
	if shadow:
		draw_string_outline(f, q + Vector2(0, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, int(px * 0.12) + 2, Color(0, 0, 0, 0.38 * col.a))
	draw_string(f, q, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	return w

static var _boxes := {}
func pill(r: Rect2, col: Color, radius := 18, border := Color(0, 0, 0, 0), bw := 2) -> void:
	var key := "%s%d%s%d" % [col.to_html(), radius, border.to_html(), bw]
	if not _boxes.has(key):
		if _boxes.size() > 300:
			_boxes.clear()
		var s := StyleBoxFlat.new()
		s.bg_color = col
		s.set_corner_radius_all(radius)
		s.corner_detail = 10
		if border.a > 0.0:
			s.set_border_width_all(bw)
			s.border_color = border
		_boxes[key] = s
	draw_style_box(_boxes[key], r)

func round_key(nm: String, col: Color, pressed_col := Color(1, 1, 1, 0.35)) -> Vector2:
	var z: Dictionary = zones[nm]
	var r: Rect2 = z.rect
	var c := r.get_center()
	var rad := r.size.x * 0.5
	var dn: bool = z.finger >= 0
	draw_circle(c, rad, pressed_col if dn else col, true, -1, true)
	draw_arc(c, rad - 1.5, 0, TAU, 64, Color(1, 1, 1, 0.55 if dn else 0.28), 2.5, true)
	return c

func arrow(c: Vector2, s: float, ang: float, col := Color.WHITE) -> void:
	var t := Transform2D(ang, c)
	var p := PackedVector2Array([t * Vector2(s, 0), t * Vector2(-s * 0.62, -s * 0.86), t * Vector2(-s * 0.62, s * 0.86)])
	draw_colored_polygon(p, col)
	draw_polyline(PackedVector2Array([p[0], p[1], p[2], p[0]]), col, 3.0, true)

func draw_messages() -> void:
	if _banner_t > 0.0:
		var k := 1.0 - _banner_t / _banner_len
		var a := clampf(_banner_t * 5.0, 0.0, 1.0)
		var sc := (1.0 + 0.5 * exp(-k * 16.0)) * _banner_size
		text(Vector2(size.x * 0.5, size.y * 0.34), _banner, int(150 * sc), Color(1, 1, 1, a), 0.5, "BoldItalic")
	if _note_t > 0.0:
		var a := clampf(_note_t * 3.0, 0.0, 1.0)
		var w := font("SemiBold").get_string_size(_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x + 60
		pill(Rect2(size.x * 0.5 - w * 0.5, size.y * 0.235 - 28, w, 56), Color(0.03, 0.04, 0.06, snappedf(0.7 * a, 0.1)), 28)
		text(Vector2(size.x * 0.5, size.y * 0.235), _note, 34, Color(1, 1, 1, a), 0.5, "SemiBold", false)

# ------------------------------------------------------------------ Fenster
func open_window(title: String, build: Callable, width := 620.0) -> void:
	close_window()
	_release_all()
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.015, 0.03, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	menu = shade
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(cc)
	var pan := PanelContainer.new()
	pan.add_theme_stylebox_override("panel", Ui.box(Color(0.055, 0.065, 0.09, 0.96), 28, 34, Color(1, 1, 1, 0.08)))
	pan.custom_minimum_size.x = width
	cc.add_child(pan)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	pan.add_child(v)
	var l := Ui.label(title, 46, "BoldItalic")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	build.call(v)

func close_window() -> void:
	if menu:
		menu.queue_free()
		menu = null
