class_name Hud
extends TouchHud
## Anzeige und Touch-Steuerung im Rennen.

signal quit_pressed
signal restart_pressed

var race: Race
var steer := 0.0
var throttle := 0.0
var brake := 0.0
var _wheel_ang := 0.0
var _wheel_ref := 0.0
var _map: PackedVector2Array
var _map_rect: Rect2
var _tilt0 := 0.0
var _tilt_n := 0
var _q_scale := 0.0
var _rank := 6
var _rank_pop := 0.0

func _ready() -> void:
	super()
	var t := race.track
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in t.C:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	var s := 170.0 / maxf(hi.x - lo.x, hi.y - lo.y)
	var off := (Vector2(170, 170) - (hi - lo) * s) * 0.5
	for i in range(0, t.n, 4):
		_map.append((Vector2(t.C[i].x, t.C[i].z) - lo) * s + off)
	_map.append(_map[0])
	_map_rect = Rect2(lo, Vector2(s, 0))
	set_meta("off", off)

func layout() -> void:
	var w := size.x
	var h := size.y
	var m := margin
	var c: int = Save.opt.control
	zone("left", Rect2(m, h - 208, 172, 172), Callable(), "steer")
	zone("right", Rect2(m + 190, h - 208, 172, 172), Callable(), "steer")
	zone("wheel", Rect2(m, h - 318, 290, 290))
	show_zone("left", c == 0)
	show_zone("right", c == 0)
	show_zone("wheel", c == 1)
	var ag: bool = Save.opt.auto_gas
	zone("gas", Rect2(w - m - 186, h - 228, 186, 186), Callable(), "pedal")
	show_zone("gas", not ag)
	zone("brake", Rect2(w - m - 186, h - 228, 186, 186) if ag else Rect2(w - m - 352, h - 186, 146, 146), Callable(), "pedal")
	zone("turbo", Rect2(w - m - 148, h - 400, 138, 138), func() -> void: race.use_turbo())
	zone("pause", Rect2(w - m - 72, 26, 72, 72), _pause)
	zone("cam", Rect2(w - m - 156, 26, 72, 72), func() -> void: Save.set_opt("camera", (Save.opt.camera + 1) % 3))
	for i in 4:
		zone("a%d" % i, Rect2(w * 0.5 - 430 + i * 220, h * 0.36, 200, 128), _answer.bind(i))
		show_zone("a%d" % i, false)

func _answer(i: int) -> void:
	if not race.question.is_empty():
		race.answer(race.question.choices[i])
		for k in 4:
			show_zone("a%d" % k, false)

func show_question() -> void:
	_q_scale = 0.0
	for k in 4:
		show_zone("a%d" % k, true)

func on_press(nm: String, p: Vector2) -> void:
	if nm == "wheel":
		_wheel_ref = (p - zones.wheel.rect.get_center()).angle() - _wheel_ang

func on_drag(nm: String, p: Vector2) -> void:
	if nm == "wheel":
		_wheel_ang = clampf(wrapf((p - zones.wheel.rect.get_center()).angle() - _wheel_ref, -PI, PI), -1.75, 1.75)

func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.is_echo():
		return
	match e.keycode:
		KEY_ESCAPE: _pause()
		KEY_SPACE: race.use_turbo()
		KEY_C: Save.set_opt("camera", (Save.opt.camera + 1) % 3)
		KEY_1, KEY_2, KEY_3, KEY_4: _answer(e.keycode - KEY_1)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_pause()

func _process(dt: float) -> void:
	tick_messages(dt)
	_q_scale = minf(1.0, _q_scale + dt * 6.0)
	if race.question.is_empty() and zones.a0.on:
		for k in 4:
			show_zone("a%d" % k, false)
	var s := 0.0
	match int(Save.opt.control):
		0:
			s = float(held("right")) - float(held("left"))
		1:
			if not held("wheel"):
				_wheel_ang = lerpf(_wheel_ang, 0.0, minf(1.0, dt * 9.0))
			s = clampf(_wheel_ang / 1.35, -1.0, 1.0)
		2:
			var g := Input.get_gravity()
			if g.length() > 1.0: # Handy im Querformat, Neigung wie ein Lenkrad
				s = clampf(rad_to_deg(asin(clampf(g.x / g.length(), -1.0, 1.0))) / 24.0, -1.0, 1.0)
				if absf(s) < 0.06:
					s = 0.0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): s = -1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): s = 1.0
	steer = s
	brake = 1.0 if held("brake") or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S) else 0.0
	throttle = 1.0 if held("gas") or Save.opt.auto_gas or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W) else 0.0
	var r := race.ranking().find(race.me) + 1
	if r != _rank:
		_rank = r
		_rank_pop = 1.0
	_rank_pop = maxf(0.0, _rank_pop - dt * 3.0)
	queue_redraw()

func _draw() -> void:
	if race.state == "load":
		return
	var w := size.x
	var h := size.y
	var me := race.me
	if race.state != "done":
		_draw_controls()
		# Platz und Runde
		pill(Rect2(margin, 26, 268, 96), DARK, 22)
		var px := int(72 * (1.0 + _rank_pop * 0.35))
		var rw := text(Vector2(margin + 24, 74), str(_rank), px, YELLOW if _rank == 1 else Color.WHITE, 0.0, "BoldItalic")
		text(Vector2(margin + 32 + rw, 86), "/%d" % race.cars.size(), 32, Color(1, 1, 1, 0.65), 0.0, "SemiBold", false)
		text(Vector2(margin + 250, 54), "RUNDE", 20, Ui.MUTED, 1.0, "SemiBold", false)
		text(Vector2(margin + 250, 90), "%d/%d" % [clampi(me.lap, 1, race.laps), race.laps], 40, Color.WHITE, 1.0, "Bold", false)
		# Zeiten
		pill(Rect2(w * 0.5 - 130, 20, 260, 84), DARK, 22)
		text(Vector2(w * 0.5, 50), Save.fmt(race.time - me.lap_start if me.lap > 0 else 0.0), 44, Color.WHITE, 0.5, "Bold", false)
		var b: float = Save.best.get(race.track.id, 0.0)
		text(Vector2(w * 0.5, 85), "Bestzeit " + (Save.fmt(b) if b > 0.0 else "–"), 20, Ui.MUTED, 0.5, "SemiBold", false)
		_draw_map(Vector2(w - margin - 184, 112))
		_draw_speed(Vector2(w * 0.5, h - 86))
	if not race.question.is_empty():
		_draw_question()
	draw_messages()

func _draw_controls() -> void:
	match int(Save.opt.control):
		0:
			var l := round_key("left", DARK)
			arrow(l, 42, PI, Color(1, 1, 1, 0.95))
			var r := round_key("right", DARK)
			arrow(r, 42, 0, Color(1, 1, 1, 0.95))
		1:
			var c: Vector2 = zones.wheel.rect.get_center()
			var a := _wheel_ang
			draw_arc(c, 124, 0, TAU, 72, Color(0.02, 0.02, 0.03, 0.75), 34, true)
			draw_arc(c, 124, 0, TAU, 72, Color(1, 1, 1, 0.16), 3, true)
			draw_arc(c, 124, a - PI / 2 - 0.12, a - PI / 2 + 0.12, 8, RED, 34, true)
			for s in [0.0, PI, PI / 2]:
				draw_line(c, c + Vector2.from_angle(a + s) * 108, Color(0.05, 0.05, 0.07, 0.85), 26, true)
			draw_circle(c, 40, Color(0.06, 0.07, 0.09, 0.95), true, -1, true)
			draw_circle(c, 15, RED, true, -1, true)
		2:
			var c := Vector2(margin + 130, size.y - 70)
			pill(Rect2(c - Vector2(130, 12), Vector2(260, 24)), DARK, 12)
			draw_circle(c + Vector2(steer * 112, 0), 20, YELLOW, true, -1, true)
	if not Save.opt.auto_gas:
		var g := round_key("gas", Color(0.05, 0.42, 0.2, 0.62), Color(0.16, 0.85, 0.42, 0.75))
		text(g, "GAS", 44, Color.WHITE, 0.5, "BoldItalic")
	var bc := round_key("brake", Color(0.5, 0.05, 0.05, 0.6), Color(0.95, 0.15, 0.13, 0.8))
	text(bc, "BREMSE", 32 if Save.opt.auto_gas else 27, Color.WHITE, 0.5, "BoldItalic")
	# Turbo
	var t := round_key("turbo", DARK, Color(1, 0.7, 0.1, 0.5))
	var full: bool = race.turbo >= 1.0
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	if full:
		draw_circle(t, 64, Color(1.0, 0.6, 0.05, 0.35 + 0.35 * pulse), true, -1, true)
	draw_arc(t, 62, -PI / 2, -PI / 2 + TAU * clampf(race.turbo if race.me.nitro <= 0.0 else race.me.nitro / 3.5, 0.0, 1.0), 64, YELLOW, 9, true)
	var k := 1.0
	draw_colored_polygon(PackedVector2Array([t + Vector2(8, -40) * k, t + Vector2(-22, 6) * k, t + Vector2(-3, 6) * k, t + Vector2(-9, 34) * k, t + Vector2(22, -10) * k, t + Vector2(3, -10) * k]), Color.WHITE if full else Color(1, 1, 1, 0.5))
	# Pause, Kamera
	var p: Rect2 = zones.pause.rect
	pill(p, DARK, 20)
	for x in [-11, 11]:
		draw_rect(Rect2(p.get_center() + Vector2(x - 5, -16), Vector2(10, 32)), Color.WHITE)
	var q: Rect2 = zones.cam.rect
	pill(q, DARK, 20)
	var cc := q.get_center()
	pill(Rect2(cc - Vector2(20, 12), Vector2(40, 28)), Color.WHITE, 6)
	pill(Rect2(cc - Vector2(9, 18), Vector2(18, 10)), Color.WHITE, 4)
	draw_circle(cc + Vector2(0, 2), 9, Color(0.08, 0.09, 0.12), true, -1, true)

func _draw_map(o: Vector2) -> void:
	pill(Rect2(o - Vector2(8, 4), Vector2(192, 186)), Color(0.03, 0.04, 0.06, 0.42), 22)
	draw_set_transform(o + Vector2(3, 4))
	draw_polyline(_map, Color(0, 0, 0, 0.5), 11, true)
	draw_polyline(_map, Color(1, 1, 1, 0.9), 5, true)
	var off: Vector2 = get_meta("off")
	for c in race.cars:
		if c != race.me:
			draw_circle((Vector2(c.position.x, c.position.z) - _map_rect.position) * _map_rect.size.x + off, 5.5, c.color.lightened(0.25), true, -1, true)
	var mp := (Vector2(race.me.position.x, race.me.position.z) - _map_rect.position) * _map_rect.size.x + off
	draw_circle(mp, 10.5, Color.WHITE, true, -1, true)
	draw_circle(mp, 7.5, RED, true, -1, true)
	draw_set_transform(Vector2.ZERO)

func _draw_speed(c: Vector2) -> void:
	var r := race.me.rpm
	pill(Rect2(c - Vector2(150, 50), Vector2(300, 108)), DARK, 26)
	var n := 22
	for i in n:
		var f := float(i) / n
		var on := f < r
		var col := Color(1, 1, 1, 0.16)
		if on:
			col = RED if f > 0.84 else YELLOW if f > 0.66 else Color(0.85, 0.9, 1.0)
		draw_rect(Rect2(c + Vector2(-130 + i * 12, -36), Vector2(8, 14)), col)
	text(c + Vector2(36, 18), str(int(absf(race.me.speed) * 3.6)), 66, Color.WHITE, 1.0, "BoldItalic", false)
	text(c + Vector2(48, 30), "km/h", 24, Ui.MUTED, 0.0, "SemiBold", false)
	text(c + Vector2(-118, 20), "R" if race.me.speed < -0.5 else str(race.me.gear), 44, YELLOW, 0.5, "Bold", false)

func _draw_question() -> void:
	var c := Vector2(size.x * 0.5, size.y * 0.36)
	var a := _q_scale
	pill(Rect2(c - Vector2(460, 142), Vector2(920, 300)), Color(0.03, 0.04, 0.07, snappedf(0.82 * a, 0.05)), 34, Color(1, 0.78, 0.16, 0.6), 3)
	text(c + Vector2(0, -74), race.question.text + " = ?", 84, Color(1, 1, 1, a), 0.5, "Bold")
	for i in 4:
		var z: Dictionary = zones["a%d" % i]
		pill(z.rect, Color(1, 1, 1, 0.92), 24)
		text(z.rect.get_center(), str(race.question.choices[i]), 74, Color(0.06, 0.07, 0.1), 0.5, "Bold", false)
	var k := clampf(race.q_timer / 9.0, 0.0, 1.0)
	draw_rect(Rect2(c + Vector2(-410, 142), Vector2(820 * k, 7)), YELLOW)

# ------------------------------------------------------------------ Fenster
func _pause() -> void:
	if menu or race.state == "done" or race.state == "load":
		return
	get_tree().paused = true
	open_window("Pause", func(v: VBoxContainer) -> void:
		v.add_child(Ui.button("Weiterfahren", 36, func() -> void:
			close_window()
			get_tree().paused = false, true, 84))
		v.add_child(Ui.button("Neu starten", 30, func() -> void:
			get_tree().paused = false
			restart_pressed.emit()))
		v.add_child(Ui.label("Lenken", 24, "SemiBold", Ui.MUTED))
		v.add_child(Ui.chips([[0, "Tasten"], [1, "Lenkrad"], [2, "Neigen"]], Save.opt.control, func(x: int) -> void:
			Save.set_opt("control", x)
			layout()))
		v.add_child(Ui.button("Zum Menü", 30, func() -> void:
			get_tree().paused = false
			quit_pressed.emit())))

func show_results() -> void:
	var rk := race.ranking()
	var place := rk.find(race.me) + 1
	banner("SIEG!" if place == 1 else "PLATZ %d" % place, 2.2)
	await get_tree().create_timer(2.3).timeout
	if not is_inside_tree():
		return
	open_window("Ziel erreicht", func(v: VBoxContainer) -> void:
		var g := GridContainer.new()
		g.columns = 3
		g.add_theme_constant_override("h_separation", 34)
		g.add_theme_constant_override("v_separation", 4)
		var rr := race.ranking()
		for i in rr.size():
			var c := rr[i]
			var col := YELLOW if c == race.me else Color(0.85, 0.88, 0.93)
			g.add_child(Ui.label("%d." % (i + 1), 30, "Bold", col))
			var nl := Ui.label(c.title + ("  (du)" if c == race.me else ""), 30, "SemiBold", col)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			g.add_child(nl)
			g.add_child(Ui.label(Save.fmt(c.finish_time) if c.finished else "unterwegs", 30, "SemiBold", col))
		v.add_child(g)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		for b: Button in [Ui.button("Nochmal", 34, func() -> void: restart_pressed.emit(), true), Ui.button("Zum Menü", 30, func() -> void: quit_pressed.emit())]:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(b)
		v.add_child(h), 720.0)
