class_name Flight
extends Node3D
## Hubschrauber-Modus: auf den Hochhäusern landen und persische Buchstaben und Wörter lernen.

signal quit_race
signal restart_race

const GOAL := 8
const TOWERS := 13
## Platzbedarf der Wahrzeichen: Radius, Höhe
const SOLID := {"azadi": [34.0, 47.0], "milad": [17.0, 330.0], "fernsehturm": [18.0, 330.0], "stephansdom": [34.0, 75.0], "riesenrad": [34.0, 68.0], "brandenburg": [34.0, 30.0]}
var track := Track.new()
var env := Environment.new()
var cam := Camera3D.new()
var hud: FlightHud
var fa := Persian.new()
var heli := Node3D.new()
var tilt := Node3D.new()
var rotor: Node3D
var tail: Node3D
var _disc: MeshInstance3D
var _ring: MeshInstance3D
var vel := Vector3.ZERO
var yaw := 0.0
var state := "load"    # load, fly, land, pad, done
var pads: Array[Dictionary] = []
var at: Dictionary = {}      # Landeplatz, auf dem wir stehen
var near: Dictionary = {}    # Landeplatz unter uns
var target: Dictionary = {}
var score := 0
var tries := 0
var time := 0.0
var _pick := Vector2.ZERO
var _spin := 1.0
var _snd := {}
var _cam_yaw := 0.0
var _cam_orbit := 0.0
var _next_t := 0.0
var _traffic: Array = []
var _lo := Vector2(INF, INF)
var _hi := Vector2(-INF, -INF)
var _conf: CPUParticles3D
var _rest := Vector3.ZERO

func setup(progress: Callable) -> void:
	var o: Dictionary = Save.opt
	var night: bool = o.time == "night"
	track.tower_count = TOWERS
	track.setup(o.track, night, mini(o.quality, 1))
	add_child(track)
	add_child(fa)
	fa.load_data()
	var hz: Array = track.data.haze
	var sun := Race.make_env(env, o.time, Color(hz[0], hz[1], hz[2]))
	sun.shadow_enabled = o.quality > 0
	sun.directional_shadow_max_distance = 300.0
	sun.directional_shadow_split_1 = 0.22
	env.fog_density *= 0.75
	env.glow_enabled = o.quality > 0
	add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam.far = 4200.0
	cam.near = 0.3
	cam.fov = 60.0
	add_child(cam)
	await track.build(progress)
	for p in track.C:
		_lo = _lo.min(Vector2(p.x, p.z))
		_hi = _hi.max(Vector2(p.x, p.z))
	await progress.call(0.92, "Der Hubschrauber wird betankt …")
	var items := fa.pick(o.theme, track.towers.size() - 1)
	for i in track.towers.size():
		var t: Dictionary = track.towers[i]
		var p := {"pos": Vector3(t.pos.x, t.top, t.pos.z), "tower": t, "item": {} if i == 0 else items[i - 1], "done": false, "home": i == 0, "boards": []}
		_signs(p)
		pads.append(p)
	_make_heli(night)
	_make_traffic(night)
	_snd.heli = _player("heli.wav", true, -60)
	for f in ["correct", "wrong", "click"]:
		_snd[f] = _player(f + ".wav", false, -6)
	_snd.music = _player(track.data.music + ".ogg", true, -20, true)
	heli.position = pads[0].pos
	_rest = heli.position
	yaw = atan2(-(pads[1].pos.x - heli.position.x), -(pads[1].pos.z - heli.position.z))
	_cam_yaw = yaw
	at = pads[0]
	hud = FlightHud.new()
	hud.game = self
	var cl := CanvasLayer.new()
	add_child(cl)
	cl.add_child(hud)
	hud.quit_pressed.connect(func() -> void: quit_race.emit())
	hud.restart_pressed.connect(func() -> void: restart_race.emit())
	get_viewport().scaling_3d_scale = [0.55, 0.78, 1.0][o.quality]
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if o.quality == 0 else Viewport.MSAA_2X
	state = "pad"
	_new_target(0.6)
	_camera(1.0, true)

func _player(file: String, loop: bool, db := 0.0, music := false) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var s: AudioStream = load("res://assets/audio/" + file)
	if s is AudioStreamWAV and loop:
		s = s.duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
	elif s is AudioStreamOggVorbis:
		s.loop = loop
	p.stream = s
	p.volume_db = db + linear_to_db(maxf(0.0001, Save.opt.music if music else Save.opt.sfx))
	add_child(p)
	if loop:
		p.play()
	return p

# ------------------------------------------------------------------ Schilder auf den Türmen
func _signs(p: Dictionary) -> void:
	var t: Dictionary = p.tower
	var it: Dictionary = p.item
	var nrm := [t.az, t.ax, -t.az, -t.ax]
	var board := StandardMaterial3D.new()
	board.albedo_color = Color(0.93, 0.94, 0.96)
	board.roughness = 0.4
	board.emission_enabled = true
	board.emission = Color(0.9, 0.93, 1.0)
	board.emission_energy_multiplier = 0.75 if Save.opt.time == "night" else 0.16
	p.mat = board
	var frame := Car._flat(Color(0.05, 0.055, 0.065), 0.35, 0.7)
	for k in 4:
		var nn: Vector3 = nrm[k]
		var root := Node3D.new()
		add_child(root)
		root.position = Vector3(t.pos.x, t.roof - 7.6, t.pos.z) + nn * (t.w * 0.5 + 0.9)
		root.basis = Basis(Vector3.UP.cross(nn), Vector3.UP, nn)
		for e in [[Vector3(22.6, 12.6, 0.8), frame, 0.0], [Vector3(21.8, 11.8, 0.2), board, 0.42]]:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = e[0]
			bm.material = e[1]
			mi.mesh = bm
			mi.position.z = e[2]
			mi.visibility_range_end = 900.0
			root.add_child(mi)
		if p.home:
			_label(root, "H", 150, Vector3(0, 0, 0.6), Color(0.85, 0.12, 0.13), 0.075, "Bold")
			continue
		var big: bool = it.kind == "buchstabe"
		var s := Sprite3D.new()
		s.texture = it.tex
		s.pixel_size = (11.0 if big else 9.6) / s.texture.get_height()
		s.position = Vector3(-5.3 if big else -5.6, 0, 0.6)
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
		s.double_sided = false
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		s.visibility_range_end = 700.0
		root.add_child(s)
		var tw := TouchHud.font("Fa").get_string_size(it.fa, HORIZONTAL_ALIGNMENT_LEFT, -1, 200).x
		_label(root, it.fa, 200, Vector3(4.9, 0.4, 0.6), Color(0.05, 0.07, 0.13), minf(0.05 if big else 0.038, 10.0 / tw), "Fa")
	# Schrift auf der Landefläche
	var flat := Node3D.new()
	add_child(flat)
	flat.position = Vector3(t.pos.x, t.top + 0.05, t.pos.z)
	flat.basis = Basis(t.ax, Vector3.UP, t.az) * Basis(Vector3.RIGHT, -PI / 2)
	_label(flat, "H" if p.home else it.fa, 200, Vector3(0, 0.3, 0), Color(0.97, 0.97, 0.93), 0.05 if p.home or it.kind == "buchstabe" else 0.034, "Bold" if p.home else "Fa")

func _label(parent: Node3D, s: String, px: int, pos: Vector3, col: Color, ps: float, fnt: String) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font = TouchHud.font(fnt)
	l.font_size = px
	l.pixel_size = ps
	l.outline_size = 0
	l.modulate = col
	l.position = pos
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.visibility_range_end = 700.0
	parent.add_child(l)
	return l

# ------------------------------------------------------------------ Hubschrauber und Verkehr
static func make_heli_model(col: Color, night: bool) -> Node3D:
	var src := (load("res://assets/models/heli.glb") as PackedScene).instantiate() as Node3D
	var glass := Car._flat(Color(0.03, 0.045, 0.06, 0.62), 0.03, 0.35, Color.BLACK, 0.0, true)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mats := {
		"m_paint": Car.paint(col), "m_white": Car.paint(Color(0.78, 0.79, 0.81)), "m_accent": Car.paint(Color(0.02, 0.025, 0.04)), "m_glass": glass,
		"m_trim": Car._flat(Color(0.07, 0.072, 0.08), 0.35, 0.6), "m_black": Car._flat(Color(0.015, 0.015, 0.017), 0.6, 0.1, Color.BLACK, 0.0, true), "m_chrome": Car._flat(Color(0.5, 0.5, 0.52), 0.25, 0.9),
		"m_interior": Car._flat(Color(0.12, 0.09, 0.07), 0.7, 0.0), "m_blade": Car._flat(Color(0.035, 0.036, 0.04), 0.5, 0.1, Color.BLACK, 0.0, true), "m_tip": Car._flat(Color(0.85, 0.5, 0.03), 0.5, 0.0, Color.BLACK, 0.0, true),
		"m_green": Car._flat(Color.GREEN, 0.3, 0.0, Color(0.1, 1, 0.2), 6.0), "m_red": Car._flat(Color.RED, 0.3, 0.0, Color(1, 0.05, 0.02), 6.0), "m_beacon": Car._flat(Color.RED, 0.3, 0.0, Color(1, 0.05, 0.02), 9.0),
		"m_headlight": Car._flat(Color.WHITE, 0.1, 0.0, Color(0.9, 0.95, 1), 6.0 if night else 2.0),
	}
	var c := Car.new()
	c._dress(src, mats)
	c.free()
	return src

func _make_heli(night: bool) -> void:
	add_child(heli)
	heli.add_child(tilt)
	var src := make_heli_model(Race.COLORS[Save.opt.car], night)
	tilt.add_child(src)
	rotor = src.find_child("Rotor", true, false)
	tail = src.find_child("TailRotor", true, false)
	_disc = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10.4, 10.4)
	var dm := StandardMaterial3D.new()
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	dm.roughness = 0.4
	dm.albedo_color = Color(0.08, 0.08, 0.09, 0.3)
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 0.9))
	gr.set_color(1, Color(1, 1, 1, 0.0))
	gr.add_point(0.95, Color(1, 1, 1, 0.55))
	gr.add_point(0.975, Color(1, 0.8, 0.3, 0.8))
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	dm.albedo_texture = gt
	pm.material = dm
	_disc.mesh = pm
	_disc.position = rotor.position + Vector3(0, -0.05, 0)
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tilt.add_child(_disc)
	# Zielring: zeigt, wo der Hubschrauber aufsetzt
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.5
	tm.outer_radius = 2.9
	tm.rings = 40
	tm.ring_segments = 6
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(1, 0.85, 0.2, 0.75)
	tm.material = rm
	_ring.mesh = tm
	_ring.scale.y = 0.15
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	if night:
		var s := SpotLight3D.new()
		s.position = Vector3(0, 0.3, -2.6)
		s.rotation.x = -0.9
		s.spot_range = 70.0
		s.spot_angle = 30.0
		s.light_energy = 9.0
		tilt.add_child(s)
	_conf = CPUParticles3D.new()
	_conf.amount = 130
	_conf.lifetime = 3.0
	_conf.one_shot = true
	_conf.explosiveness = 0.95
	_conf.emitting = false
	_conf.local_coords = false
	_conf.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_conf.emission_sphere_radius = 2.0
	_conf.direction = Vector3.UP
	_conf.spread = 50.0
	_conf.initial_velocity_min = 7.0
	_conf.initial_velocity_max = 15.0
	_conf.gravity = Vector3(0, -7, 0)
	_conf.angular_velocity_min = -400.0
	_conf.angular_velocity_max = 400.0
	_conf.angle_max = 360.0
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	g.colors = PackedColorArray([Color(0.95, 0.15, 0.15), Color(1, 0.75, 0.1), Color(0.15, 0.75, 0.35), Color(0.15, 0.45, 0.95), Color(0.85, 0.3, 0.9)])
	_conf.color_initial_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(0.28, 0.42)
	var cm := StandardMaterial3D.new()
	cm.vertex_color_use_as_albedo = true
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	cm.emission_enabled = true
	cm.emission = Color(0.12, 0.12, 0.12)
	qm.material = cm
	_conf.mesh = qm
	_conf.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	add_child(_conf)

func _make_traffic(night: bool) -> void:
	for k in 10:
		var c := Car.new()
		c.create([Color(0.6, 0.61, 0.63), Color(0.05, 0.05, 0.06), Color(0.75, 0.75, 0.76), Color(0.35, 0.03, 0.03), Color(0.03, 0.08, 0.25)][k % 5], false, night)
		add_child(c)
		_traffic.append([c, k * track.length / 10.0, 15.0 + (k % 3), 3.2 if k % 2 == 0 else -0.5])

# ------------------------------------------------------------------ Aufgabe
func _new_target(delay := 0.0) -> void:
	var open := pads.filter(func(p: Dictionary) -> bool: return not p.home and not p.done and p != at)
	if open.is_empty():
		return
	# nahe Türme zuerst, damit die Wege kurz bleiben
	open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.pos.distance_squared_to(heli.position) < b.pos.distance_squared_to(heli.position))
	target = open[randi() % mini(5, open.size())]
	fa.say(target.item.say, delay)
	hud.show_task()

func repeat_task() -> void:
	if state == "pad" and not at.home and not at.is_empty():
		fa.say(at.item.spell)
	elif not target.is_empty():
		fa.say(target.item.say)

func _landed(p: Dictionary) -> void:
	state = "pad"
	at = p
	vel = Vector3.ZERO
	heli.position = p.pos
	Input.vibrate_handheld(60)
	_cam_orbit = 0.0
	if p.home:
		return
	if p == target:
		p.done = true
		score += 1
		_snd.correct.play()
		_conf.position = p.pos + Vector3(0, 4.5, 0)
		_conf.restart()
		p.mat.albedo_color = Color(0.45, 0.95, 0.6)
		p.mat.emission = Color(0.1, 0.9, 0.35)
		target = {}
		fa.say(p.item.spell, 0.9)
		hud.show_card(p.item, 1)
		if score >= GOAL:
			state = "done"
			hud.show_results()
	else:
		tries += 1
		if not p.done:
			_snd.wrong.play()
		fa.say(p.item.spell, 0.8)
		hud.show_card(p.item, 0 if not p.done else 2)

func take_off() -> void:
	if state != "pad":
		return
	state = "fly"
	hud.hide_card()
	vel = Vector3(0, 5, 0)
	_lift_t = 1.1
	if target.is_empty():
		_new_target(0.3)
	elif not at.home:
		fa.say(target.item.say, 0.3)

var _lift_t := 0.0
func land() -> void:
	if state == "fly" and not near.is_empty():
		state = "land"

# ------------------------------------------------------------------ Flug
func fwd() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func _physics_process(dt: float) -> void:
	if state == "load":
		return
	_drive_traffic(dt)
	track.tick(dt, Vector3(heli.position.x, 0, heli.position.z), fwd())
	var on_pad := state == "pad" or state == "done"
	_spin = lerpf(_spin, 0.75 if on_pad else 1.0, dt)
	if on_pad:
		heli.position = heli.position.lerp(at.pos, minf(1.0, dt * 8.0))
		tilt.rotation = tilt.rotation.lerp(Vector3.ZERO, minf(1.0, dt * 6.0))
		if state == "pad" and hud.lift > 0.5:
			take_off()
		return
	time += dt
	_lift_t = maxf(0.0, _lift_t - dt)
	var st := hud.stick
	var lift := hud.lift
	var f := fwd()
	near = {}
	for p in pads:
		var q: Vector3 = p.pos - heli.position
		if Vector2(q.x, q.z).length() < 17.0 and q.y < 1.0 and q.y > -45.0:
			near = p
	if state == "land":
		if near.is_empty() or st.length() > 0.5 or lift > 0.3: # Spieler übernimmt wieder
			state = "fly"
		else:
			var q: Vector3 = near.pos - heli.position
			var h := Vector3(q.x, 0, q.z)
			var ok := h.length() < 3.0
			vel = vel.lerp(h.limit_length(1.0) * minf(h.length() * 1.4, 9.0) + Vector3(0, -clampf(-q.y * 0.9, 1.6, 9.0) if ok else 0.0, 0), minf(1.0, dt * 4.0))
	if state == "fly":
		yaw = wrapf(yaw - st.x * 1.45 * dt, -PI, PI)
		f = fwd()
		var goal := f * (st.y * (36.0 if st.y > 0.0 else 14.0))
		if not near.is_empty() and st.length() < 0.15: # sanft über der Platzmitte halten
			var q: Vector3 = near.pos - heli.position
			goal = Vector3(q.x, 0, q.z) * 0.8
		vel.x = lerpf(vel.x, goal.x, minf(1.0, dt * 1.5))
		vel.z = lerpf(vel.z, goal.z, minf(1.0, dt * 1.5))
		var up := lift * (15.0 if lift > 0.0 else 11.0)
		if _lift_t > 0.0:
			up = maxf(up, 7.0)
		if Save.opt.assist and lift == 0.0 and st.y > 0.25: # steigt von allein über das nächste Dach
			for k in [14.0, 30.0, 48.0]:
				var hh := track.height_at(heli.position + f * k, 7.0)
				if hh + 9.0 > heli.position.y:
					up = maxf(up, clampf((hh + 10.0 - heli.position.y) * 0.9, 3.0, 17.0))
					if hh > heli.position.y + 4.0 and k < 31.0:
						vel -= f * maxf(0.0, vel.dot(f) - 6.0) * minf(1.0, dt * 3.0)
		vel.y = lerpf(vel.y, up, minf(1.0, dt * 3.2))
	var was := heli.position
	heli.position += vel * dt
	_solid(was)
	# Aufsetzen
	if not near.is_empty() and vel.y < 0.5 and heli.position.y <= near.pos.y + 0.12:
		var q: Vector3 = near.pos - heli.position
		if Vector2(q.x, q.z).length() < 9.5:
			_landed(near)
			return
	# Neigung folgt der Beschleunigung
	var vf := vel.dot(f)
	var vr := vel.dot(Vector3(-f.z, 0, f.x))
	var sx := st.x if state == "fly" else 0.0
	tilt.rotation.x = lerpf(tilt.rotation.x, clampf(-vf * 0.0075 - (st.y if state == "fly" else 0.0) * 0.07, -0.4, 0.3), minf(1.0, dt * 2.5))
	tilt.rotation.z = lerpf(tilt.rotation.z, clampf(-sx * (0.1 + absf(vf) * 0.008) - vr * 0.01, -0.45, 0.45), minf(1.0, dt * 2.5))

func _solid(_was: Vector3) -> void:
	var p := heli.position
	const R := 4.6
	var floor_y := 0.15
	for b in track.boxes_at(p):
		var q := Vector2(p.x, p.z) - (b[0] as Vector2)
		var u := q.dot(b[1])
		var v := q.dot(b[2])
		var du: float = b[3] * 0.5 + R - absf(u)
		var dv: float = b[4] * 0.5 + R - absf(v)
		if du <= 0.0 or dv <= 0.0:
			continue
		var top: float = b[6]
		if p.y > top - 2.5:
			if du > R * 0.6 and dv > R * 0.6:
				floor_y = maxf(floor_y, top)
		elif p.y < top - 2.5:
			var push: Vector2 = (b[1] as Vector2) * signf(u) * du if du < dv else (b[2] as Vector2) * signf(v) * dv
			p.x += push.x
			p.z += push.y
			var pn := Vector3(push.x, 0, push.y).normalized()
			vel -= pn * minf(0.0, vel.dot(pn)) * 1.2
	for l in track.data.landmarks:
		var s: Array = SOLID.get(l.model, [20.0, 60.0])
		var c := track._lp(l)
		var q := Vector2(p.x - c.x, p.z - c.z)
		var rad: float = s[0] + 3.0
		if q.length() < rad and p.y < s[1]:
			var nn := q.normalized()
			p.x = c.x + nn.x * rad
			p.z = c.z + nn.y * rad
	if p.y < floor_y:
		p.y = lerpf(p.y, floor_y, 0.35) if floor_y > 1.0 else floor_y
		vel.y = maxf(vel.y, 0.0)
	if p.y > 185.0:
		p.y = 185.0
		vel.y = minf(vel.y, 0.0)
	p.x = clampf(p.x, _lo.x - 160.0, _hi.x + 160.0)
	p.z = clampf(p.z, _lo.y - 160.0, _hi.y + 160.0)
	heli.position = p

func _drive_traffic(dt: float) -> void:
	for t in _traffic:
		t[1] = fposmod(t[1] + t[2] * dt, track.length)
		var c: Car = t[0]
		var s: float = t[1] / track.length * track.n
		var i := int(s) % track.n
		var j := (i + 1) % track.n
		c.position = track.point(i, t[3], 0.09).lerp(track.point(j, t[3], 0.09), s - floorf(s))
		var d := track.D[i].lerp(track.D[j], s - floorf(s))
		c.yaw = atan2(-d.x, -d.z)
		c.speed = t[2]
		c._spin = fmod(c._spin + t[2] * dt / 0.384, TAU)
		c.visual(dt)

func _process(dt: float) -> void:
	if state == "load":
		return
	heli.rotation.y = yaw
	rotor.rotate_object_local(Vector3.UP, dt * 41.0 * _spin)
	tail.rotate_object_local(Vector3.UP, dt * 60.0)
	var sm: StandardMaterial3D = (_disc.mesh as PlaneMesh).material
	sm.albedo_color.a = 0.32 * _spin
	var g := track.height_at(heli.position, 0.5)
	_ring.visible = state == "fly" or state == "land"
	_ring.position = Vector3(heli.position.x, (g if g < heli.position.y + 1.0 else 0.0) + 0.25, heli.position.z)
	((_ring.mesh as TorusMesh).material as StandardMaterial3D).albedo_color = Color(0.25, 1.0, 0.5, 0.9) if not near.is_empty() else Color(1, 0.85, 0.2, 0.6)
	var talk := fa.talking()
	var load_ := 0.55 + 0.3 * clampf(vel.length() / 36.0, 0.0, 1.0) + 0.2 * maxf(0.0, hud.lift)
	_snd.heli.pitch_scale = lerpf(_snd.heli.pitch_scale, (0.86 if state == "pad" or state == "done" else 1.0) + vel.y * 0.006, minf(1.0, dt * 3.0))
	_snd.heli.volume_db = lerpf(_snd.heli.volume_db, linear_to_db(maxf(0.0001, load_ * (0.16 if talk or state == "pad" else 0.42) * Save.opt.sfx * (0.0 if get_tree().paused else 1.0))), minf(1.0, dt * 8.0))
	_camera(dt)

func _camera(dt: float, snap := false) -> void:
	var p := heli.position
	if state == "pad" or state == "done":
		_cam_orbit += dt * 0.12
	else:
		_cam_orbit = lerpf(_cam_orbit, 0.0, minf(1.0, dt * 2.0))
	_cam_yaw = lerp_angle(_cam_yaw, yaw + _cam_orbit, 1.0 if snap else 1.0 - exp(-dt * 3.2))
	var f := Vector3(-sin(_cam_yaw), 0, -cos(_cam_yaw))
	var back := 17.0 if state != "pad" else 15.0
	var up := 6.4
	if not near.is_empty() and state != "pad":
		up = 10.0
		back = 14.0
	var goal := p - f * back + Vector3(0, up, 0)
	goal.y = maxf(goal.y, track.height_at(goal, 1.5) + 2.0)
	cam.position = goal if snap else cam.position.lerp(goal, 1.0 - exp(-dt * 6.0))
	cam.look_at(p + f * 9.0 + Vector3(0, 4.6 if state == "pad" else 1.0 if near.is_empty() else -3.0, 0))
	cam.fov = lerpf(cam.fov, 58.0 + clampf(vel.length() / 36.0, 0.0, 1.0) * 10.0, minf(1.0, dt * 2.0))
