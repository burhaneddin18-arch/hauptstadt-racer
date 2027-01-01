class_name FlightHud
extends TouchHud
## Anzeige und Steuerung im Hubschrauber-Modus.

signal quit_pressed
signal restart_pressed

var game: Flight
var stick := Vector2.ZERO
var lift := 0.0
var _card := {}
var _card_kind := 0      # 0 = anderes Wort, 1 = richtig, 2 = schon gefunden
var _card_t := 0.0
var _task_t := 0.0
var _stars := 0.0

func layout() -> void:
	var w := size.x
	var h := size.y
	var m := margin
	zone("stick", Rect2(m, h - 316, 280, 280))
	zone("up", Rect2(w - m - 156, h - 372, 156, 156), Callable(), "lift")
	zone("down", Rect2(w - m - 156, h - 196, 156, 156), Callable(), "lift")
	zone("land", Rect2(w - m - 408, h - 156, 226, 116), func() -> void: game.land())
	zone("start", Rect2(w - m - 300, h - 186, 300, 126), func() -> void: game.take_off())
	zone("task", Rect2(w * 0.5 - 250, 18, 500, 128), func() -> void: game.repeat_task())
	zone("say", Rect2(w * 0.5 - 380, 150, 760, 300), func() -> void: game.repeat_task())
	zone("pause", Rect2(w - m - 72, 26, 72, 72), _pause)
	for k in ["land", "start", "say"]:
		show_zone(k, false)

func on_drag(nm: String, p: Vector2) -> void:
	if nm == "stick":
		stick = ((p - zones.stick.rect.get_center()) / 105.0).limit_length(1.0)
		stick.y = -stick.y

func on_press(nm: String, p: Vector2) -> void:
	on_drag(nm, p)

func show_task() -> void:
	_task_t = 1.0

func show_card(item: Dictionary, kind: int) -> void:
	_card = item
	_card_kind = kind
	_card_t = 0.0

func hide_card() -> void:
	_card = {}

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_pause()

func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and not e.is_echo():
		match e.keycode:
			KEY_ESCAPE: _pause()
			KEY_ENTER: game.land() if game.state == "fly" else game.take_off()
			KEY_R: game.repeat_task()

func _process(dt: float) -> void:
	tick_messages(dt)
	_card_t += dt
	_task_t = maxf(0.0, _task_t - dt * 1.5)
	if not held("stick"):
		stick = Vector2.ZERO
	var k := Vector2(float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT)), float(Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_DOWN)))
	if k != Vector2.ZERO:
		stick = k.limit_length(1.0)
	lift = float(held("up") or Input.is_key_pressed(KEY_W)) - float(held("down") or Input.is_key_pressed(KEY_S))
	var flying := game.state == "fly" or game.state == "land"
	show_zone("stick", flying)
	show_zone("up", flying)
	show_zone("down", flying)
	show_zone("land", game.state == "fly" and not game.near.is_empty())
	show_zone("start", game.state == "pad")
	show_zone("say", not _card.is_empty())
	show_zone("task", _card.is_empty() and not game.target.is_empty())
	queue_redraw()

func _tex_in(t: Texture2D, r: Rect2, a := 1.0) -> void:
	draw_texture_rect(t, r, false, Color(1, 1, 1, a))

func _speaker(c: Vector2, col: Color, s := 1.0) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(-18, -7) * s, c + Vector2(-8, -7) * s, c + Vector2(4, -18) * s, c + Vector2(4, 18) * s, c + Vector2(-8, 7) * s, c + Vector2(-18, 7) * s]), col)
	for r in [10.0, 18.0]:
		draw_arc(c + Vector2(6, 0) * s, r * s, -0.8, 0.8, 12, col, 4.0 * s, true)

func _draw() -> void:
	if game.state == "load":
		return
	var w := size.x
	var h := size.y
	# Fortschritt
	pill(Rect2(margin, 26, 292, 76), DARK, 22)
	for i in Flight.GOAL:
		var c := Vector2(margin + 32 + i * 32.5, 64)
		if i < game.score:
			_star(c, 15, YELLOW)
		else:
			_star(c, 13, Color(1, 1, 1, 0.22))
	var p: Rect2 = zones.pause.rect
	pill(p, DARK, 20)
	for x in [-11, 11]:
		draw_rect(Rect2(p.get_center() + Vector2(x - 5, -16), Vector2(10, 32)), Color.WHITE)
	if game.state == "done" and menu:
		return
	if zones.stick.on:
		_draw_controls()
	if zones.task.on:
		_draw_task()
	if not game.target.is_empty() and Save.opt.fly_help and _card.is_empty():
		_draw_pointer()
	if zones.start.on:
		var r: Rect2 = zones.start.rect
		pill(r, GREEN.darkened(0.2) if zones.start.finger < 0 else GREEN, 34)
		text(r.get_center() + Vector2(28, 0), "ABHEBEN" if game.at.home and game.score == 0 else "WEITER", 46, Color.WHITE, 0.5, "BoldItalic")
		arrow(Vector2(r.position.x + 48, r.get_center().y), 20, -PI / 2)
	if not _card.is_empty():
		_draw_card()
	draw_messages()

func _star(c: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 10:
		p.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * (r if i % 2 == 0 else r * 0.45))
	draw_colored_polygon(p, col)

func _draw_controls() -> void:
	var c: Vector2 = zones.stick.rect.get_center()
	draw_circle(c, 138, DARK, true, -1, true)
	draw_arc(c, 137, 0, TAU, 72, LINE, 2.5, true)
	for k in 4:
		arrow(c + Vector2.from_angle(k * PI / 2) * 112, 13, k * PI / 2, Color(1, 1, 1, 0.5))
	draw_circle(c + Vector2(stick.x, -stick.y) * 82, 54, Color(1, 1, 1, 0.9) if held("stick") else Color(1, 1, 1, 0.55), true, -1, true)
	arrow(round_key("up", DARK), 38, -PI / 2)
	arrow(round_key("down", DARK), 38, PI / 2)
	if zones.land.on:
		var r: Rect2 = zones.land.rect
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.007)
		pill(r.grow(4 + 4 * pulse), Color(0.2, 0.9, 0.5, 0.25), 36)
		pill(r, GREEN.darkened(0.2), 32)
		text(r.get_center(), "LANDEN", 46, Color.WHITE, 0.5, "BoldItalic")
	# Höhe und Tempo
	var q := Vector2(size.x * 0.5, size.y - 62)
	pill(Rect2(q - Vector2(170, 34), Vector2(340, 72)), DARK, 24)
	text(q + Vector2(-88, -6), "%d m" % int(game.heli.position.y), 36, Color.WHITE, 0.5, "Bold", false)
	text(q + Vector2(-88, 23), "Höhe", 18, Ui.MUTED, 0.5, "SemiBold", false)
	text(q + Vector2(80, -6), "%d km/h" % int(Vector2(game.vel.x, game.vel.z).length() * 3.6), 36, Color.WHITE, 0.5, "Bold", false)
	text(q + Vector2(80, 23), "Tempo", 18, Ui.MUTED, 0.5, "SemiBold", false)

func _draw_task() -> void:
	var it: Dictionary = game.target.item
	var r: Rect2 = zones.task.rect
	pill(r, Color(0.03, 0.04, 0.07, 0.78), 28, Color(1, 0.78, 0.16, 0.35 + 0.65 * _task_t), 3)
	var letter: bool = it.kind == "buchstabe"
	_tex_in(it.tex, Rect2(r.position + Vector2(18, 10), Vector2(108, 108)))
	var x := r.position.x + 146
	text(Vector2(x, r.position.y + 32), "Lande auf" if letter else "Wo steht", 24, Ui.MUTED, 0.0, "SemiBold", false)
	if letter:
		text(Vector2(x, r.position.y + 82), it.tr, 50, Color.WHITE, 0.0, "Bold", false)
	else:
		var px := 46 if it.de.length() < 12 else 30
		text(Vector2(x, r.position.y + 70), it.de, px, Color.WHITE, 0.0, "Bold", false)
		text(Vector2(x, r.position.y + 106), it.tr, 26, Ui.MUTED, 0.0, "SemiBold", false)
	if letter or Save.opt.fly_help:
		text(Vector2(r.end.x - 130, r.position.y + 62), it.fa, 84 if letter else 52, YELLOW, 0.5, "Fa", false)
	_speaker(Vector2(r.end.x - 42, r.get_center().y), Color(1, 1, 1, 0.95 if not game.fa.talking() else 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)))

## Pfeil zum gesuchten Turm, am Bildrand oder direkt darüber.
func _draw_pointer() -> void:
	var t: Vector3 = game.target.pos + Vector3(0, 12, 0)
	var d := game.heli.position.distance_to(game.target.pos)
	var c := size * 0.5
	var behind := game.cam.is_position_behind(t)
	var s := game.cam.unproject_position(t)
	var area := Rect2(Vector2(margin + 330, 190), size - Vector2(margin * 2 + 690, 330))
	var bob := sin(Time.get_ticks_msec() * 0.006) * 8.0
	if not behind and area.has_point(s):
		draw_circle(s + Vector2(0, bob - 20), 34, Color(0.03, 0.04, 0.07, 0.7), true, -1, true)
		arrow(s + Vector2(0, bob - 16), 20, PI / 2, YELLOW)
		text(s + Vector2(0, bob - 74), "%d m" % int(d), 28, Color.WHITE)
		return
	var v := (s - c) * (-1.0 if behind else 1.0)
	if behind:
		v.y = maxf(v.y, absf(v.x) * 0.2)
	v = v.normalized() if v.length() > 1.0 else Vector2.DOWN
	var e := area.size * 0.5
	var k := minf(e.x / maxf(absf(v.x), 0.001), e.y / maxf(absf(v.y), 0.001))
	var p := area.get_center() + v * k
	draw_circle(p, 44, Color(0.03, 0.04, 0.07, 0.7), true, -1, true)
	arrow(p + v * 3, 24, v.angle(), YELLOW)
	text(p + Vector2(0, 62), "%d m" % int(d), 26, Color.WHITE)

func _draw_card() -> void:
	var it := _card
	var a := clampf(_card_t * 4.0, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - a, 3.0)
	var wd := 820.0
	var r := Rect2(size.x * 0.5 - wd * 0.5, 120 - (1.0 - e) * 60.0, wd, 322)
	var head: String = ["Das ist", "Richtig!", "Schon gefunden"][_card_kind]
	var hc: Color = [Color(0.16, 0.45, 0.85), GREEN.darkened(0.1), Color(0.35, 0.4, 0.5)][_card_kind]
	pill(r, Color(0.97, 0.975, 0.985, snappedf(a, 0.1)), 36)
	pill(Rect2(r.position + Vector2(wd * 0.5 - 170, -30), Vector2(340, 62)), Color(hc, snappedf(a, 0.1)), 31)
	text(r.position + Vector2(wd * 0.5, 1), head, 38, Color(1, 1, 1, a), 0.5, "BoldItalic", false)
	var ink := Color(0.06, 0.07, 0.12, a)
	var grey := Color(0.36, 0.4, 0.48, a)
	if it.kind == "buchstabe":
		_tex_in(it.tex, Rect2(r.position + Vector2(36, 50), Vector2(236, 236)), a)
		text(r.position + Vector2(392, 130), it.fa, 150, ink, 0.5, "Fa", false)
		text(r.position + Vector2(392, 270), it.tr, 46, grey, 0.5, "Bold", false)
		if it.has("example"):
			var x: Dictionary = it.example
			draw_line(r.position + Vector2(510, 56), r.position + Vector2(510, 286), Color(0, 0, 0, 0.1 * a), 2)
			_tex_in(x.tex, Rect2(r.position + Vector2(590, 44), Vector2(130, 130)), a)
			text(r.position + Vector2(655, 200), x.fa, 54, ink, 0.5, "Fa", false)
			text(r.position + Vector2(655, 254), x.tr, 27, grey, 0.5, "SemiBold", false)
			text(r.position + Vector2(655, 288), x.de, 27, ink, 0.5, "Bold", false)
	else:
		_tex_in(it.tex, Rect2(r.position + Vector2(34, 44), Vector2(244, 244)), a)
		text(r.position + Vector2(430, 104), it.fa, 104, ink, 0.5, "Fa", false)
		text(r.position + Vector2(430, 206), it.tr, 38, grey, 0.5, "SemiBold", false)
		text(r.position + Vector2(430, 260), it.de, 46 if it.de.length() < 13 else 27, ink, 0.5, "Bold", false)
		# Buchstaben-Figuren, von rechts nach links wie gelesen
		for i in it.parts.size():
			var q := Rect2(r.position + Vector2(wd - 90 - i * 78, 108), Vector2(78, 78))
			_tex_in(it.figs[i], q, a)
		_speaker(r.position + Vector2(wd - 128, 252), grey, 1.3)
	if _card_kind == 0 and not game.target.is_empty():
		var t: Dictionary = game.target.item
		var s := "Gesucht: %s" % (t.tr if t.kind == "buchstabe" else "%s (%s)" % [t.de, t.tr])
		var ww := font("SemiBold").get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 56
		pill(Rect2(size.x * 0.5 - ww * 0.5, r.end.y + 14, ww, 54), Color(0.03, 0.04, 0.07, 0.8), 27)
		text(Vector2(size.x * 0.5, r.end.y + 41), s, 30, YELLOW, 0.5, "SemiBold", false)

func _pause() -> void:
	if menu or game.state == "done" or game.state == "load":
		return
	get_tree().paused = true
	open_window("Pause", func(v: VBoxContainer) -> void:
		v.add_child(Ui.button("Weiterfliegen", 36, func() -> void:
			close_window()
			get_tree().paused = false, true, 84))
		v.add_child(Ui.button("Neue Runde", 30, func() -> void:
			get_tree().paused = false
			restart_pressed.emit()))
		v.add_child(Ui.label("Hilfe mit Pfeil und Schrift", 24, "SemiBold", Ui.MUTED))
		v.add_child(Ui.chips([[true, "An"], [false, "Aus"]], Save.opt.fly_help, func(x: bool) -> void: Save.set_opt("fly_help", x)))
		v.add_child(Ui.button("Zum Menü", 30, func() -> void:
			get_tree().paused = false
			quit_pressed.emit())))

func show_results() -> void:
	await get_tree().create_timer(5.0).timeout
	if not is_inside_tree():
		return
	_card = {}
	open_window("Geschafft!", func(v: VBoxContainer) -> void:
		var l := Ui.label("%d Landungen in %s Minuten" % [game.score, Save.fmt(game.time).left(-3)], 30, "SemiBold", Ui.MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		var g := GridContainer.new()
		g.columns = 4
		g.add_theme_constant_override("h_separation", 14)
		g.add_theme_constant_override("v_separation", 14)
		for p in game.pads:
			if not p.done:
				continue
			var it: Dictionary = p.item
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(214, 132)
			Ui.style(b, Color(0.95, 0.96, 0.98), Color(0.8, 0.9, 0.84), 20, 8)
			b.icon = it.tex
			b.expand_icon = true
			b.text = it.fa + "\n" + it.tr
			b.add_theme_font_override("font", font("Fa"))
			b.add_theme_font_size_override("font_size", 26)
			for k in ["font_color", "font_hover_color", "font_pressed_color"]:
				b.add_theme_color_override(k, Color(0.06, 0.07, 0.12))
			b.pressed.connect(func() -> void: game.fa.say(it.spell))
			g.add_child(b)
		v.add_child(g)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		for b: Button in [Ui.button("Neue Runde", 34, func() -> void: restart_pressed.emit(), true), Ui.button("Zum Menü", 30, func() -> void: quit_pressed.emit())]:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(b)
		v.add_child(h), 980.0)
