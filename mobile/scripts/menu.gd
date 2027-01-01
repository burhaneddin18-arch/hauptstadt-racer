class_name Menu
extends Node3D
## Hauptmenü mit Ausstellungsraum.

signal start

const CITIES := [["tehran", "Teheran"], ["vienna", "Wien"], ["berlin", "Berlin"]]
var _ui := Control.new()
var _panel: VBoxContainer
var _turn := Node3D.new()
var _model: Node3D
var _cam := Camera3D.new()
var _window: Control
var _t := 0.0
var _rotor: Node3D

func _ready() -> void:
	_room()
	var cl := CanvasLayer.new()
	add_child(cl)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(_ui)
	_build()
	_show_model()
	var mu := AudioStreamPlayer.new()
	mu.stream = load("res://assets/audio/music_vienna.ogg")
	(mu.stream as AudioStreamOggVorbis).loop = true
	mu.volume_db = -14 + linear_to_db(maxf(0.0001, Save.opt.music))
	mu.name = "Musik"
	add_child(mu)
	mu.play()

# ------------------------------------------------------------------ Ausstellungsraum
func _room() -> void:
	var env := Environment.new()
	var l := Race.make_env(env, "sunset", Color(0.5, 0.4, 0.35))
	env.fog_enabled = false
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.022, 0.026, 0.036)
	env.ambient_light_energy = 0.55
	l.queue_free()
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	for s in [[Vector3(-4, 6, -3), Color(1, 0.93, 0.85), 22.0], [Vector3(5, 5, 3), Color(0.6, 0.75, 1.0), 16.0], [Vector3(0, 7, 5), Color.WHITE, 16.0]]:
		var sp := SpotLight3D.new()
		sp.position = s[0]
		sp.light_color = s[1]
		sp.light_energy = s[2]
		sp.spot_range = 22.0
		sp.spot_angle = 42.0
		sp.shadow_enabled = s[0].x < 0
		add_child(sp)
		sp.look_at(Vector3(0, 0.3, 0))
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	var lib := Mats.new()
	var m := lib.orm("concrete")
	m.albedo_color = Color(0.16, 0.17, 0.19)
	m.uv1_scale = Vector3(12, 12, 1)
	m.normal_scale = 0.25
	pm.material = m
	fl.mesh = pm
	add_child(fl)
	# Lichtleisten an der Rückwand
	for k in 7:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.09, 7.0, 0.09)
		bm.material = Car._flat(Color.BLACK, 0.5, 0.0, Color(1.0, 0.25, 0.2) if k % 3 == 0 else Color(0.75, 0.85, 1.0), 2.4)
		b.mesh = bm
		b.position = Vector3(-10.0 + k * 3.4, 3.5, -9.0 - absf(k - 3) * 0.4)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 3.1
	cm.bottom_radius = 3.1
	cm.height = 0.12
	cm.radial_segments = 96
	cm.material = Car._flat(Color(0.05, 0.053, 0.06), 0.18, 0.6)
	disc.mesh = cm
	disc.position.y = 0.06
	_turn.add_child(disc)
	add_child(_turn)
	add_child(_cam)
	_cam.fov = 36.0

func _show_model() -> void:
	if _model:
		_model.queue_free()
	_rotor = null
	if Save.opt.mode == "heli":
		_model = Flight.make_heli_model(Race.COLORS[Save.opt.car], false)
		_model.scale = Vector3.ONE * 0.62
		_rotor = _model.find_child("Rotor", true, false)
	else:
		var c := Car.new()
		c.create(Race.COLORS[Save.opt.car], true, false)
		_model = c
	_model.position.y = 0.12
	_turn.add_child(_model)

func _process(dt: float) -> void:
	_t += dt
	_turn.rotation.y = 0.65 + _t * 0.22
	if _rotor:
		_rotor.rotate_object_local(Vector3.UP, dt * 2.0)
	# Modell rechts neben der Bedienfläche zeigen
	var heli: bool = Save.opt.mode == "heli"
	_cam.position = Vector3(0, 2.0, 8.6) if heli else Vector3(0, 1.55, 7.6)
	_cam.look_at(Vector3(0, 1.15 if heli else 0.62, 0))
	_cam.h_offset = -2.15
	_cam.v_offset = -0.3

# ------------------------------------------------------------------ Bedienung
func _build() -> void:
	for c in _ui.get_children():
		c.queue_free()
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var m := 54.0
	if OS.has_feature("mobile") and win.x > 0:
		m = clampf(maxf(safe.position.x, win.x - safe.end.x) * 1600.0 / win.x + 20.0, 54.0, 130.0)
	var sh := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.02, 0.025, 0.04, 0.93))
	gr.set_color(1, Color(0.02, 0.025, 0.04, 0.0))
	gr.add_point(0.72, Color(0.02, 0.025, 0.04, 0.8))
	gt.gradient = gr
	sh.texture = gt
	sh.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sh.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	sh.offset_right = m + 960
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(sh)
	var left := VBoxContainer.new()
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = m
	left.offset_top = 26
	left.offset_right = m + 800
	left.offset_bottom = -24
	left.add_theme_constant_override("separation", 11)
	_ui.add_child(left)
	_panel = left
	left.add_child(Ui.label("HAUPTSTADT-RACER", 62, "BoldItalic"))
	var heli: bool = Save.opt.mode == "heli"
	if Persian.available():
		left.add_child(Ui.chips([["race", "Rennen"], ["heli", "Hubschrauber"]], Save.opt.mode, func(x: String) -> void:
			Save.set_opt("mode", x)
			_build()
			_show_model(), 32, 66))
	# Städte
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	left.add_child(row)
	for c in CITIES:
		row.add_child(_city(c[0], c[1], heli))
	_row("Tageszeit", Ui.chips([["day", "Tag"], ["sunset", "Abend"], ["night", "Nacht"]], Save.opt.time, func(x: String) -> void: Save.set_opt("time", x)))
	if heli:
		_row("Lernen", Ui.chips([["buchstaben", "Buchstaben"], ["alle", "Wörter"], ["tiere", "Tiere"], ["fruechte", "Früchte"], ["alltag", "Alltag"]], Save.opt.theme, func(x: String) -> void: Save.set_opt("theme", x), 25))
		_row("Hilfe", Ui.chips([[true, "Pfeil und Schrift"], [false, "Nur hören"]], Save.opt.fly_help, func(x: bool) -> void: Save.set_opt("fly_help", x)))
	else:
		_row("Gegner", Ui.chips([[0, "Leicht"], [1, "Mittel"], [2, "Schwer"]], Save.opt.difficulty, func(x: int) -> void: Save.set_opt("difficulty", x)))
		_row("Runden", Ui.chips([[1, "1"], [2, "2"], [3, "3"], [5, "5"]], Save.opt.laps, func(x: int) -> void: Save.set_opt("laps", x)))
	# Farben
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	for i in Race.COLORS.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(58, 58)
		var col: Color = Race.COLORS[i].linear_to_srgb()
		Ui.style(b, col, col, 29, 0, Color.WHITE if i == Save.opt.car else Color(1, 1, 1, 0.18))
		b.pressed.connect(func() -> void:
			Save.set_opt("car", i)
			_build()
			_show_model())
		cols.add_child(b)
	_row("Farbe", cols)
	# Start und Einstellungen
	var go := Ui.button("ABFLUG" if heli else "START", 58, func() -> void: start.emit(), true, 112)
	go.add_theme_font_override("font", TouchHud.font("BoldItalic"))
	go.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	go.offset_left = -m - 330
	go.offset_right = -m
	go.offset_top = -148
	go.offset_bottom = -36
	_ui.add_child(go)
	var st := Ui.button("Einstellungen", 28, _settings)
	Ui.style(st, Color(0.1, 0.11, 0.14, 0.92), Color(0.2, 0.22, 0.27, 0.95), 18, 22)
	st.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	st.offset_left = -m - 220
	st.offset_right = -m
	st.offset_top = 32
	st.offset_bottom = 102
	_ui.add_child(st)

func _row(t: String, c: Control) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var l := Ui.label(t, 25, "SemiBold", Ui.MUTED)
	l.custom_minimum_size.x = 112
	h.add_child(l)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(c)
	_panel.add_child(h)

func _city(id: String, nm: String, heli: bool) -> Control:
	var on: bool = Save.opt.track == id
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 176)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	Ui.style(b, Color(0.1, 0.11, 0.14), Color(0.1, 0.11, 0.14), 20, 0)
	var t := TextureRect.new()
	t.texture = load("res://assets/ui/%s%s.jpg" % [id, "_heli" if heli else ""])
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate = Color.WHITE if on else Color(0.62, 0.64, 0.7)
	b.add_child(t)
	var g := TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0, 0, 0, 0))
	gr.set_color(1, Color(0, 0, 0, 0.85))
	gt.gradient = gr
	gt.fill_from = Vector2(0, 0.35)
	gt.fill_to = Vector2(0, 1)
	g.texture = gt
	g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(g)
	var l := Ui.label(nm, 34, "Bold")
	l.position = Vector2(16, 104)
	b.add_child(l)
	var best: float = Save.best.get(id, 0.0)
	var l2 := Ui.label(("Bestzeit " + Save.fmt(best)) if best > 0.0 and not heli else {"tehran": "Azadi-Turm", "vienna": "Riesenrad", "berlin": "Brandenburger Tor"}[id], 20, "SemiBold", Color(0.82, 0.85, 0.9))
	l2.position = Vector2(16, 142)
	b.add_child(l2)
	if on:
		var fr := Panel.new()
		fr.add_theme_stylebox_override("panel", Ui.box(Color(0, 0, 0, 0), 20, 0, TouchHud.YELLOW, 5))
		fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(fr)
	b.pressed.connect(func() -> void:
		Save.set_opt("track", id)
		_build())
	return b

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _window:
			_close()
		else:
			get_tree().quit()

func _close() -> void:
	if _window:
		_window.queue_free()
		_window = null

func _settings() -> void:
	_close()
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.015, 0.03, 0.7)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(shade)
	_window = shade
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(cc)
	var pan := PanelContainer.new()
	pan.add_theme_stylebox_override("panel", Ui.box(Color(0.055, 0.065, 0.09, 0.98), 28, 34, Color(1, 1, 1, 0.08)))
	cc.add_child(pan)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pan.add_child(v)
	var head := HBoxContainer.new()
	var tl := Ui.label("Einstellungen", 42, "BoldItalic")
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	head.add_child(Ui.button("Fertig", 28, _close, true, 58))
	v.add_child(head)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 44)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	var onoff := [[true, "An"], [false, "Aus"]]
	var vol := [[0.0, "Aus"], [0.3, "Leise"], [0.55, "Mittel"], [0.9, "Laut"]]
	for e in [["Lenken", "control", [[0, "Tasten"], [1, "Lenkrad"], [2, "Neigen"]]], ["Grafik", "quality", [[0, "Sparsam"], [1, "Gut"], [2, "Beste"]]], ["Automatisch Gas geben", "auto_gas", onoff], ["Lenk- und Flughilfe", "assist", onoff],
			["Rechenaufgabe für Turbo", "math", onoff], ["Aufgaben", "math_level", [[0, "bis 10"], [1, "bis 30"], [2, "mit Mal"]]], ["Musik", "music", vol], ["Geräusche", "sfx", vol]]:
		var b := VBoxContainer.new()
		b.custom_minimum_size.x = 520
		b.add_child(Ui.label(e[0], 23, "SemiBold", Ui.MUTED))
		var key: String = e[1]
		b.add_child(Ui.chips(e[2], Save.opt[key], func(x: Variant) -> void:
			Save.set_opt(key, x)
			if key == "music":
				($Musik as AudioStreamPlayer).volume_db = -14 + linear_to_db(maxf(0.0001, x)), 26, 56))
		g.add_child(b)
	var cr := Ui.label("Auto: „Car Concept“, © 2022 Darmstadt Graphics Group, CC BY 4.0, verändert. Materialien: ambientCG (CC0). Bilder: Noto Emoji (Apache 2.0). Stimme: Piper (CC0). Schriften: Barlow, Vazirmatn (OFL). Engine: Godot (MIT).", 17, "Medium", Ui.MUTED)
	cr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cr.custom_minimum_size.x = 1084
	v.add_child(cr)
