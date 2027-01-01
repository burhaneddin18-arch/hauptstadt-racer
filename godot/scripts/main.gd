extends Node3D

## Hauptstadt-Racer (Godot 4.3+):
## Realistische 3D-Hauptstädte (Start: Teheran), sprechende Autos mit Lip-Sync,
## ACES-Lighting & einfache QR-Code-Handy-Kopplung (Samsung Note 20).

var bridge: BridgeClient
var world_root: Node3D
var sun: DirectionalLight3D
var env_node: WorldEnvironment
var main_cam: Camera3D

var cars: Array[TalkingCar] = []
var centerline: Array[Vector2] = []
var road_width := 16.0
var track_id := "tehran"
var day_time := "day"
var players_count := 1
var laps := 3
var music_track := "builtin:teheran_groove"
var race_status := "pairing" # pairing | racing | paused | finished
var winner_name := ""
var rules_message := ""

var _cam_pitch_smooth := 0.0
var _horn_cd := 0.0
var _bump_cd := 0.0
var _telemetry_cd := 0.0
var _hold_progress := 0.0
var _qr_loaded := false

# UI Nodes
var _hud_label: Label
var _p2_label: Label
var _banner_label: Label
var _pairing_panel: PanelContainer
var _settings_panel: PanelContainer
var _corner_dot: Button
var _hold_bar: ProgressBar
var _qr_rect_p1: TextureRect
var _qr_rect_p2: TextureRect
var _qr_rect_dir: TextureRect
var _url_label_p1: Label
var _url_label_p2: Label
var _url_label_dir: Label
var _status_p1: Label
var _status_p2: Label
var _track_btn: Button
var _day_btn: Button
var _music_btn: Button
var _players_btn: Button
var _laps_btn: Button

const MUSIC_CYCLE := [
	["builtin:teheran_groove", "Teheran Groove"],
	["builtin:froehliche_fahrt", "Fröhliche Fahrt"],
	["builtin:turbo_rennen", "Turbo-Rennen"],
	["none", "Keine Musik"],
]
const TRACK_CYCLE := ["tehran", "vienna", "berlin"]
const DAY_CYCLE := ["day", "sunset", "night"]
const LAPS_CYCLE := [1, 2, 3, 5]

func _ready() -> void:
	bridge = BridgeClient.new()
	add_child(bridge)

	_setup_lighting_and_sky()
	main_cam = Camera3D.new()
	main_cam.fov = 62.0
	main_cam.far = 900.0
	add_child(main_cam)

	world_root = Node3D.new()
	add_child(world_root)

	_build_ui()
	_rebuild_race()

func _setup_lighting_and_sky() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)

	env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.12
	env.fog_enabled = true
	env.fog_density = 0.0022
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env_node.environment = env
	add_child(env_node)

	_apply_atmosphere()

func _apply_atmosphere() -> void:
	var env := env_node.environment
	var mat := env.sky.sky_material as ProceduralSkyMaterial
	if day_time == "sunset":
		sun.rotation_degrees = Vector3(-16.0, -35.0, 0.0)
		sun.light_color = Color(1.0, 0.66, 0.38)
		sun.light_energy = 1.45
		mat.sky_top_color = Color(0.24, 0.25, 0.50)
		mat.sky_horizon_color = Color(0.95, 0.52, 0.28)
		mat.ground_horizon_color = Color(0.55, 0.32, 0.22)
		env.ambient_light_energy = 0.55
		env.fog_light_color = Color(0.92, 0.58, 0.38)
	elif day_time == "night":
		sun.rotation_degrees = Vector3(-35.0, 25.0, 0.0)
		sun.light_color = Color(0.58, 0.70, 1.0)
		sun.light_energy = 0.28
		mat.sky_top_color = Color(0.03, 0.05, 0.11)
		mat.sky_horizon_color = Color(0.08, 0.11, 0.20)
		mat.ground_horizon_color = Color(0.05, 0.06, 0.09)
		env.ambient_light_energy = 0.22
		env.fog_light_color = Color(0.07, 0.09, 0.16)
	else:
		# Sonnig & klar (Teheran Tag)
		sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
		sun.light_color = Color(1.0, 0.96, 0.88)
		sun.light_energy = 1.75
		mat.sky_top_color = Color(0.20, 0.48, 0.86)
		mat.sky_horizon_color = Color(0.76, 0.86, 0.96)
		mat.ground_horizon_color = Color(0.72, 0.65, 0.54)
		env.ambient_light_energy = 0.65
		env.fog_light_color = Color(0.76, 0.84, 0.92)

func _rebuild_race() -> void:
	for c in world_root.get_children():
		c.queue_free()
	cars.clear()

	_apply_atmosphere()
	var data := WorldBuilder.load_track_json(track_id)
	var built := WorldBuilder.build_world(world_root, data, day_time)
	centerline = built["centerline"]
	road_width = float(built["road_width"])

	var s0 := centerline[0]
	var s1 := centerline[1]
	var start_yaw := rad_to_deg(atan2(s1.x - s0.x, s1.y - s0.y))
	var d := (s1 - s0).normalized()
	var nrm := Vector2(d.y, -d.x)

	# Spieler 1: Flitzer Rot
	var c1 := TalkingCar.new()
	world_root.add_child(c1)
	c1.setup(Color(0.88, 0.15, 0.14), "Flitzer Rot")
	c1.position = Vector3(s0.x - nrm.x * 3.0, 0.1, s0.y - nrm.y * 3.0)
	c1.heading = start_yaw
	c1.rotation_degrees.y = start_yaw
	c1.is_ai = false
	cars.append(c1)

	# Spieler 2 oder KI
	var c2 := TalkingCar.new()
	world_root.add_child(c2)
	c2.setup(Color(0.11, 0.46, 0.88), "Donner Blau")
	c2.position = Vector3(s0.x + nrm.x * 3.0, 0.1, s0.y + nrm.y * 3.0)
	c2.heading = start_yaw
	c2.rotation_degrees.y = start_yaw
	c2.is_ai = players_count < 2
	c2.ai_speed_factor = 0.72
	cars.append(c2)

	# KI-Freund: Sonne Gelb
	var c3 := TalkingCar.new()
	world_root.add_child(c3)
	c3.setup(Color(0.97, 0.82, 0.16), "Sonne Gelb")
	c3.position = Vector3(s0.x - d.x * 7.5, 0.1, s0.y - d.y * 7.5)
	c3.heading = start_yaw
	c3.rotation_degrees.y = start_yaw
	c3.is_ai = true
	c3.ai_speed_factor = 0.65
	cars.append(c3)

	winner_name = ""
	rules_message = ""
	_refresh_settings_labels()

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_horn_cd = maxf(0.0, _horn_cd - dt)
	_bump_cd = maxf(0.0, _bump_cd - dt)

	_try_load_qr_codes()
	_process_director_commands()
	_handle_corner_hold(dt)

	if Input.is_key_pressed(KEY_ESCAPE):
		get_tree().quit()
		return
	if Input.is_key_pressed(KEY_R):
		bridge.request_math(1, "easy")

	var p1_in := bridge.get_player(1)
	var p2_in := bridge.get_player(2)

	_status_p1.text = "🟢 P1 Verbunden!" if p1_in.get("connected", false) else "⚪ P1 wartet auf QR-Scan …"
	_status_p2.text = "🟢 P2 Verbunden!" if p2_in.get("connected", false) else "⚪ P2 optional (2. Handy)"

	var drifting := false
	if race_status == "racing" and not _settings_panel.visible:
		for i in range(cars.size()):
			var inp := p1_in if i == 0 else (p2_in if i == 1 and not cars[i].is_ai else {})
			var st := _step_car(cars[i], i, inp, dt)
			if i == 0 and absf(st) > 0.65:
				drifting = true

	# Kamera hinter Spieler 1 (+ Pitch vom Samsung Note 20)
	if cars.size() > 0:
		var lead := cars[0]
		_cam_pitch_smooth = lerpf(_cam_pitch_smooth, float(p1_in.get("camera_pitch", 0.0)), minf(1.0, dt * 8.0))
		var rad := deg_to_rad(lead.heading)
		var dist := 13.0
		var height := maxf(2.2, 5.2 + _cam_pitch_smooth * 3.8)
		var target_pos := Vector3(
			lead.position.x - sin(rad) * dist,
			height,
			lead.position.z - cos(rad) * dist
		)
		main_cam.position = main_cam.position.lerp(target_pos, minf(1.0, dt * 8.0))
		var look_at_pt := Vector3(
			lead.position.x + sin(rad) * 7.0,
			1.6 - _cam_pitch_smooth * 1.4,
			lead.position.z + cos(rad) * 7.0
		)
		main_cam.look_at(look_at_pt, Vector3.UP)

		var p1_kmh := absf(lead.speed) * 3.6
		var p2_kmh := absf(cars[1].speed) * 3.6 if cars.size() > 1 else 0.0
		var icon := "📱" if p1_in.get("connected", false) else "⌨️"
		_hud_label.text = "%s · P1 %s %d km/h · Runde %d/%d" % [track_id.capitalize(), icon, int(p1_kmh), mini(lead.lap, laps), laps]
		_p2_label.text = ("P2 %d km/h · Runde %d/%d" % [int(p2_kmh), mini(cars[1].lap, laps), laps]) if players_count >= 2 else ""

		_telemetry_cd -= dt
		if _telemetry_cd <= 0.0:
			_telemetry_cd = 0.08
			bridge.send_telemetry(p1_kmh, mini(lead.lap, laps), p2_kmh, mini(cars[1].lap, laps), absf(lead.speed) / 34.0, drifting, race_status, winner_name, rules_message)

	var status_dict := bridge.get_status()
	var math_dict: Dictionary = status_dict.get("math_prompt", {})
	if rules_message != "":
		_banner_label.text = rules_message
	elif bool(math_dict.get("active", false)):
		_banner_label.text = "Rechen-Boost: %s" % str(math_dict.get("question", ""))
	else:
		_banner_label.text = str(status_dict.get("rules_message", ""))

func _step_car(car: TalkingCar, idx: int, inp: Dictionary, dt: float) -> float:
	var steering := 0.0
	var throttle := 0.0
	var brake := 0.0
	var mouth_level := 0.0
	var headlights := day_time == "night"
	var boost_active := false

	if car.is_ai:
		var wp := centerline[car.next_wp % centerline.size()]
		var dx := wp.x - car.position.x
		var dz := wp.y - car.position.z
		var target_yaw := rad_to_deg(atan2(dx, dz))
		var diff := wrapf(target_yaw - car.heading, -180.0, 180.0)
		steering = clampf(diff / 35.0, -1.0, 1.0)
		throttle = car.ai_speed_factor
	else:
		steering = float(inp.get("steering", 0.0))
		throttle = float(inp.get("throttle", 0.0))
		brake = float(inp.get("brake", 0.0))
		mouth_level = float(inp.get("mouth_level", 0.0))
		headlights = bool(inp.get("headlights_auto", false)) or day_time == "night"
		boost_active = float(inp.get("boost_timer", 0.0)) > 0.0
		if bool(inp.get("horn", false)) and _horn_cd <= 0.0:
			bridge.send_sfx("horn")
			_horn_cd = 0.45

		# Tastatur-Fallback (Spieler 1)
		if idx == 0:
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
				steering = -0.85
			elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
				steering = 0.85
			if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
				throttle = 1.0
			if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
				brake = 1.0
			if Input.is_key_pressed(KEY_M):
				mouth_level = maxf(mouth_level, 0.55 + 0.35 * sin(Time.get_ticks_msec() * 0.014))
			if Input.is_key_pressed(KEY_SPACE) and _horn_cd <= 0.0:
				bridge.send_sfx("horn")
				_horn_cd = 0.45

	var max_spd := 46.0 if boost_active else 34.0
	var accel := 28.0 if boost_active else 20.0
	if throttle > 0.0:
		car.speed += accel * throttle * dt
	if brake > 0.0:
		car.speed -= 34.0 * brake * dt
	if throttle == 0.0 and brake == 0.0:
		car.speed *= maxf(0.0, 1.0 - 1.35 * dt)
	car.speed = clampf(car.speed, -8.0, max_spd)

	var turn_rate := 95.0 * (0.35 + 0.65 * minf(1.0, absf(car.speed) / 14.0))
	if absf(car.speed) > 0.3:
		car.heading += steering * turn_rate * dt * (1.0 if car.speed >= 0.0 else -1.0)

	var rad := deg_to_rad(car.heading)
	car.position.x += sin(rad) * car.speed * dt
	car.position.z += cos(rad) * car.speed * dt
	car.rotation_degrees.y = car.heading

	# Streckenrand-Rückmeldung (Vibration ans Note 20!)
	var p2d := Vector2(car.position.x, car.position.z)
	if WorldBuilder._dist_to_track(p2d, centerline) > road_width * 0.95:
		car.speed *= 0.88
		if not car.is_ai and _bump_cd <= 0.0:
			bridge.send_sfx("bump")
			bridge.send_haptic(idx + 1, "bump", 100)
			_bump_cd = 0.35

	# Runden- & Ziel-Prüfung
	var wp := centerline[car.next_wp % centerline.size()]
	if p2d.distance_to(wp) < 18.0:
		car.next_wp = (car.next_wp + 1) % centerline.size()
		if car.next_wp == 0:
			car.lap += 1
			if car.lap > laps and not car.finished:
				car.finished = true
				if winner_name == "":
					winner_name = car.car_name
					rules_message = "ZIEL! %s hat gewonnen!" % car.car_name
					race_status = "finished"

	car.update_visuals(dt, steering, brake > 0.1, mouth_level, headlights, boost_active)
	return steering

func _process_director_commands() -> void:
	for cmd in bridge.pop_commands():
		var c := str(cmd.get("cmd", ""))
		if c == "start_race":
			_pairing_panel.visible = false
			race_status = "racing"
			_rebuild_race()
			bridge.send_sfx("go")
		elif c == "pause_race":
			race_status = "paused" if race_status == "racing" else "racing"
		elif c == "set_track":
			track_id = str(cmd.get("track_id", "tehran"))
			_rebuild_race()
		elif c == "set_day_time":
			day_time = str(cmd.get("day_time", "day"))
			_rebuild_race()
		elif c == "set_players":
			players_count = int(cmd.get("players", 1))
			_rebuild_race()
		elif c == "set_laps":
			laps = int(cmd.get("laps", 3))

func _try_load_qr_codes() -> void:
	if _qr_loaded:
		return
	var t1 := bridge.load_qr_texture("p1")
	var t2 := bridge.load_qr_texture("p2")
	var td := bridge.load_qr_texture("director")
	if t1 != null:
		_qr_rect_p1.texture = t1
		_url_label_p1.text = str(bridge.urls.get("p1", ""))
		_qr_loaded = true
	if t2 != null:
		_qr_rect_p2.texture = t2
		_url_label_p2.text = str(bridge.urls.get("p2", ""))
	if td != null:
		_qr_rect_dir.texture = td
		_url_label_dir.text = str(bridge.urls.get("director", ""))

func _handle_corner_hold(dt: float) -> void:
	var holding := (_corner_dot.button_pressed) or Input.is_key_pressed(KEY_F10)
	if holding and not _settings_panel.visible:
		_hold_progress = minf(1.0, _hold_progress + dt / 3.0)
		_hold_bar.visible = true
		_hold_bar.value = _hold_progress * 100.0
		if _hold_progress >= 1.0:
			_hold_progress = 0.0
			_hold_bar.visible = false
			_settings_panel.visible = true
	else:
		_hold_progress = maxf(0.0, _hold_progress - dt * 1.5)
		_hold_bar.value = _hold_progress * 100.0
		if _hold_progress <= 0.02:
			_hold_bar.visible = false

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	_hud_label = Label.new()
	_hud_label.position = Vector2(28, 22)
	_hud_label.add_theme_font_size_override("font_size", 28)
	layer.add_child(_hud_label)

	_p2_label = Label.new()
	_p2_label.position = Vector2(28, 60)
	_p2_label.add_theme_font_size_override("font_size", 22)
	layer.add_child(_p2_label)

	_banner_label = Label.new()
	_banner_label.anchor_left = 0.5
	_banner_label.anchor_right = 0.5
	_banner_label.offset_left = -360
	_banner_label.offset_right = 360
	_banner_label.offset_top = 24
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.add_theme_font_size_override("font_size", 32)
	_banner_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42))
	layer.add_child(_banner_label)

	# Versteckter Punkt oben rechts (3 Sekunden gedrückt halten -> Einstellungen!)
	_corner_dot = Button.new()
	_corner_dot.text = "●"
	_corner_dot.anchor_left = 1.0
	_corner_dot.anchor_right = 1.0
	_corner_dot.offset_left = -56
	_corner_dot.offset_right = -16
	_corner_dot.offset_top = 16
	_corner_dot.offset_bottom = 56
	_corner_dot.modulate = Color(1, 1, 1, 0.42)
	layer.add_child(_corner_dot)

	_hold_bar = ProgressBar.new()
	_hold_bar.anchor_left = 1.0
	_hold_bar.anchor_right = 1.0
	_hold_bar.offset_left = -160
	_hold_bar.offset_right = -16
	_hold_bar.offset_top = 60
	_hold_bar.offset_bottom = 76
	_hold_bar.visible = false
	layer.add_child(_hold_bar)

	# Startbildschirm mit großen scannbaren QR-Codes!
	_pairing_panel = PanelContainer.new()
	_pairing_panel.anchor_left = 0.5
	_pairing_panel.anchor_right = 0.5
	_pairing_panel.anchor_top = 0.5
	_pairing_panel.anchor_bottom = 0.5
	_pairing_panel.offset_left = -520
	_pairing_panel.offset_right = 520
	_pairing_panel.offset_top = -300
	_pairing_panel.offset_bottom = 300
	layer.add_child(_pairing_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_pairing_panel.add_child(vbox)

	var title := Label.new()
	title.text = "🏎️  Hauptstadt-Racer (Teheran 3D) · Mit Handy-QR-Code verbinden"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	vbox.add_child(title)

	var qr_row := HBoxContainer.new()
	qr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	qr_row.add_theme_constant_override("separation", 32)
	vbox.add_child(qr_row)

	var p1_box := _make_qr_card("Spieler 1 (Samsung Note 20)")
	_qr_rect_p1 = p1_box["rect"]
	_url_label_p1 = p1_box["url"]
	_status_p1 = p1_box["status"]
	qr_row.add_child(p1_box["node"])

	var p2_box := _make_qr_card("Spieler 2 (2. Handy)")
	_qr_rect_p2 = p2_box["rect"]
	_url_label_p2 = p2_box["url"]
	_status_p2 = p2_box["status"]
	qr_row.add_child(p2_box["node"])

	var d_box := _make_qr_card("Rennleitung / Eltern")
	_qr_rect_dir = d_box["rect"]
	_url_label_dir = d_box["url"]
	qr_row.add_child(d_box["node"])

	var start_btn := Button.new()
	start_btn.text = "▶  LOSFAHREN (auch mit Tastatur WASD)"
	start_btn.custom_minimum_size = Vector2(420, 62)
	start_btn.add_theme_font_size_override("font_size", 24)
	start_btn.pressed.connect(func():
		_pairing_panel.visible = false
		race_status = "racing"
		bridge.send_sfx("go")
	)
	vbox.add_child(start_btn)

	# Einstellungs-Panel (Kindersicherung)
	_settings_panel = PanelContainer.new()
	_settings_panel.anchor_left = 0.5
	_settings_panel.anchor_right = 0.5
	_settings_panel.anchor_top = 0.5
	_settings_panel.anchor_bottom = 0.5
	_settings_panel.offset_left = -360
	_settings_panel.offset_right = 360
	_settings_panel.offset_top = -240
	_settings_panel.offset_bottom = 240
	_settings_panel.visible = false
	layer.add_child(_settings_panel)

	var sbox := VBoxContainer.new()
	sbox.add_theme_constant_override("separation", 12)
	_settings_panel.add_child(sbox)

	var stitle := Label.new()
	stitle.text = "Einstellungen (Kindersicherung)"
	stitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stitle.add_theme_font_size_override("font_size", 26)
	sbox.add_child(stitle)

	_track_btn = Button.new()
	_track_btn.pressed.connect(func():
		var idx := (TRACK_CYCLE.find(track_id) + 1) % TRACK_CYCLE.size()
		track_id = TRACK_CYCLE[idx]
		_rebuild_race()
	)
	sbox.add_child(_track_btn)

	_day_btn = Button.new()
	_day_btn.pressed.connect(func():
		var idx := (DAY_CYCLE.find(day_time) + 1) % DAY_CYCLE.size()
		day_time = DAY_CYCLE[idx]
		_rebuild_race()
	)
	sbox.add_child(_day_btn)

	_music_btn = Button.new()
	_music_btn.pressed.connect(func():
		var cur := 0
		for i in range(MUSIC_CYCLE.size()):
			if MUSIC_CYCLE[i][0] == music_track:
				cur = i
		music_track = MUSIC_CYCLE[(cur + 1) % MUSIC_CYCLE.size()][0]
		_refresh_settings_labels()
	)
	sbox.add_child(_music_btn)

	_players_btn = Button.new()
	_players_btn.pressed.connect(func():
		players_count = 2 if players_count == 1 else 1
		_rebuild_race()
	)
	sbox.add_child(_players_btn)

	_laps_btn = Button.new()
	_laps_btn.pressed.connect(func():
		var idx := (LAPS_CYCLE.find(laps) + 1) % LAPS_CYCLE.size()
		laps = LAPS_CYCLE[idx]
		_refresh_settings_labels()
	)
	sbox.add_child(_laps_btn)

	var qr_btn := Button.new()
	qr_btn.text = "📱 QR-Codes wieder anzeigen"
	qr_btn.pressed.connect(func():
		_settings_panel.visible = false
		_pairing_panel.visible = true
	)
	sbox.add_child(qr_btn)

	var close_btn := Button.new()
	close_btn.text = "✔ Speichern & Schließen"
	close_btn.pressed.connect(func():
		bridge.apply_settings({
			"track": track_id,
			"day_time": day_time,
			"players": players_count,
			"laps": laps,
			"music_track": music_track,
		})
		_settings_panel.visible = false
	)
	sbox.add_child(close_btn)

	_refresh_settings_labels()

func _make_qr_card(title_text: String) -> Dictionary:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	var lbl := Label.new()
	lbl.text = title_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	box.add_child(lbl)

	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(210, 210)
	rect.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(rect)

	var url_lbl := Label.new()
	url_lbl.text = "Warte auf Brücke …"
	url_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	url_lbl.add_theme_font_size_override("font_size", 12)
	box.add_child(url_lbl)

	var st_lbl := Label.new()
	st_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st_lbl.add_theme_font_size_override("font_size", 14)
	box.add_child(st_lbl)

	return {"node": box, "rect": rect, "url": url_lbl, "status": st_lbl}

func _refresh_settings_labels() -> void:
	if _track_btn == null:
		return
	_track_btn.text = "Stadt: %s" % track_id.capitalize()
	var dmap := {"day": "Tag", "sunset": "Sonnenuntergang", "night": "Nacht"}
	_day_btn.text = "Tageszeit: %s" % str(dmap.get(day_time, "Tag"))
	var mlabel := music_track
	for pair in MUSIC_CYCLE:
		if pair[0] == music_track:
			mlabel = pair[1]
	_music_btn.text = "Musik: %s" % mlabel
	_players_btn.text = "Modus: %d Spieler" % players_count
	_laps_btn.text = "Runden: %d" % laps
