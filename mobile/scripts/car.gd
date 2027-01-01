class_name Car
extends Node3D
## Rennauto: Aussehen, Fahrphysik (Arcade mit Drift) und Bandenkontakt.

const WHEELBASE := 2.8
const HALF_W := 1.08

var track: Track
var is_player := false
var title := ""
var color := Color.RED
# Eingaben
var steer := 0.0
var throttle := 0.0
var brake := 0.0
# Zustand
var vel := Vector3.ZERO
var yaw := 0.0
var speed := 0.0      # vorwärts, m/s
var side := 0.0       # seitlich, m/s
var steer_s := 0.0
var nitro := 0.0
var idx := 0
var lap := 0
var prog := 0.0       # gefahrene Strecke in Metern
var finished := false
var finish_time := 0.0
var lap_start := 0.0
var last_lap := 0.0
var vmax := 69.0
var power := 15.5
var grip := 25.0
var drift := 0.0
var hit := 0.0        # Stärke des letzten Aufpralls (von race.gd abgeholt)
var hit_pos := Vector3.ZERO
var rpm := 0.0
var gear := 1

var body: Node3D
var wheels := {}
var _base := {}
var _spin := 0.0
var _pitch := 0.0
var _roll := 0.0
var _bounce := 0.0
var _m_brake: StandardMaterial3D
var _flames: Array[MeshInstance3D] = []
var smoke: Array[CPUParticles3D] = []

static func paint(col: Color, showroom := false) -> StandardMaterial3D:
	var p := StandardMaterial3D.new()
	p.albedo_color = col
	p.metallic = 0.55
	p.roughness = 0.32
	p.clearcoat_enabled = true
	p.clearcoat = 1.0
	p.clearcoat_roughness = 0.03
	p.cull_mode = BaseMaterial3D.CULL_DISABLED
	if showroom:
		p.metallic = 0.6
	return p

static func _flat(c: Color, r: float, m: float, e := Color.BLACK, en := 0.0, dbl := false) -> StandardMaterial3D:
	var s := StandardMaterial3D.new()
	s.albedo_color = c
	s.roughness = r
	s.metallic = m
	if en > 0.0:
		s.emission_enabled = true
		s.emission = e
		s.emission_energy_multiplier = en
	if dbl:
		s.cull_mode = BaseMaterial3D.CULL_DISABLED
	return s

func create(col: Color, hi: bool, night: bool) -> void:
	color = col
	body = Node3D.new()
	add_child(body)
	var src := (load("res://assets/models/%s.glb" % ("car_hi" if hi else "car_lo")) as PackedScene).instantiate()
	src.rotation.y = PI
	body.add_child(src)
	_m_brake = _flat(Color(0.25, 0.01, 0.01), 0.3, 0.0, Color(1, 0.03, 0.01), 1.2)
	var glass := _flat(Color(0.02, 0.025, 0.03, 0.72 if hi else 1.0), 0.03, 0.3)
	if hi:
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mats := {
		"m_paint": paint(col), "m_trim": _flat(Color(0.03, 0.032, 0.036), 0.28, 0.5, Color.BLACK, 0.0, true), "m_black": _flat(Color(0.012, 0.012, 0.013), 0.6, 0.1, Color.BLACK, 0.0, true),
		"m_glass": glass, "m_interior": _flat(Color(0.02, 0.02, 0.022), 0.7, 0.0), "m_accent": _flat(col.darkened(0.35), 0.5, 0.0),
		"m_chrome": _flat(Color(0.55, 0.56, 0.58), 0.18, 0.95), "m_headlight": _flat(Color(0.8, 0.85, 0.9), 0.1, 0.0, Color(0.75, 0.87, 1.0), 5.0 if night else 2.0),
		"m_brakelight": _m_brake, "m_signal": _flat(Color(0.4, 0.15, 0.01), 0.3, 0.0, Color(1, 0.4, 0.05), 0.5), "m_rim": _flat(Color(0.32, 0.33, 0.35), 0.24, 0.95),
		"m_caliper": _flat(Color(0.75, 0.55, 0.03), 0.35, 0.1), "m_tire": _flat(Color(0.022, 0.022, 0.023), 0.82, 0.0), "m_tread": _flat(Color(0.018, 0.018, 0.019), 0.92, 0.0),
	}
	_dress(src, mats)
	for k in ["FL", "FR", "RL", "RR"]:
		var w := src.find_child("Wheel" + k, true, false) as Node3D
		wheels[k] = w
		_base[k] = w.transform
	# Kontaktschatten unter dem Auto
	var sh := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(3.1, 5.6)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0, 0, 0, 0.8)
	sm.albedo_texture = _shadow_tex()
	q.material = sm
	sh.mesh = q
	sh.position.y = 0.025
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sh)
	for x in [-0.45, 0.45]: # Turboflammen
		var f := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.13
		cm.height = 1.5
		cm.radial_segments = 10
		var fm := StandardMaterial3D.new()
		fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fm.albedo_color = Color(0.3, 0.6, 2.2)
		cm.material = fm
		f.mesh = cm
		f.rotation.x = PI / 2
		f.position = Vector3(x, 0.36, 2.7)
		f.visible = false
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(f)
		_flames.append(f)
	_set_layers(self)

func _set_layers(nd: Node) -> void:
	if nd is VisualInstance3D:
		nd.layers = 2 # nicht in Spiegelungssonden aufnehmen
	for c in nd.get_children():
		_set_layers(c)

static var _sh_tex: ImageTexture
static func _shadow_tex() -> ImageTexture:
	if _sh_tex:
		return _sh_tex
	var im := Image.create(64, 128, true, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 64:
			var dx := maxf(0.0, absf(x - 31.5) / 32.0 - 0.42) / 0.5
			var dy := maxf(0.0, absf(y - 63.5) / 64.0 - 0.62) / 0.36
			var a := clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			im.set_pixel(x, y, Color(0, 0, 0, a * a * (3.0 - 2.0 * a)))
	im.generate_mipmaps()
	_sh_tex = ImageTexture.create_from_image(im)
	return _sh_tex

func _dress(nd: Node, mats: Dictionary) -> void:
	if nd is MeshInstance3D:
		for i in nd.mesh.get_surface_count():
			var m: Material = nd.mesh.surface_get_material(i)
			nd.set_surface_override_material(i, mats.get(m.resource_name if m else "", mats["m_black"]))
	for c in nd.get_children():
		_dress(c, mats)

func add_smoke() -> void:
	for x in [-0.95, 0.95]:
		var p := CPUParticles3D.new()
		p.amount = 26
		p.lifetime = 1.1
		p.emitting = false
		p.local_coords = false
		p.position = Vector3(x, 0.15, 1.4)
		p.direction = Vector3(0, 1, 0.4)
		p.spread = 35.0
		p.gravity = Vector3(0, 0.8, 0)
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 1.8
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.3
		var cv := Curve.new()
		cv.add_point(Vector2(0, 0.25))
		cv.add_point(Vector2(1, 1.0))
		p.scale_amount_curve = cv
		var gr := Gradient.new()
		gr.set_color(0, Color(0.85, 0.85, 0.87, 0.26))
		gr.set_color(1, Color(0.85, 0.85, 0.87, 0.0))
		p.color_ramp = gr
		var q := QuadMesh.new()
		q.size = Vector2(2.2, 2.2)
		var m := StandardMaterial3D.new()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = puff_tex()
		m.roughness = 1.0
		q.material = m
		p.mesh = q
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		smoke.append(p)

static var _puff: GradientTexture2D
static func puff_tex() -> GradientTexture2D:
	if not _puff:
		_puff = GradientTexture2D.new()
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		_puff.gradient = g
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(0.5, 0.02)
	return _puff

func place(t: Track, i: int, off: float) -> void:
	track = t
	idx = posmod(i, t.n)
	position = t.point(idx, off, 0.08)
	yaw = atan2(-t.D[idx].x, -t.D[idx].z)
	rotation.y = yaw
	prog = float(i) * t.length / t.n if i < t.n / 2 else float(i - t.n) * t.length / t.n
	vel = Vector3.ZERO

func fwd() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func step(dt: float) -> void:
	var f := fwd()
	var r := Vector3(-f.z, 0, f.x)
	speed = vel.dot(f)
	side = vel.dot(r)
	var boost := nitro > 0.0
	nitro = maxf(0.0, nitro - dt)
	var top := vmax * (1.22 if boost else 1.0)
	# Längskräfte
	var a := 0.0
	if throttle > 0.0 and speed < top:
		a += throttle * power * (1.0 - pow(clampf(speed / top, 0.0, 1.0), 2.2)) * (1.7 if boost else 1.0)
	elif speed > top:
		a -= 6.0
	a -= 0.35 + speed * 0.02 + (1.6 if throttle < 0.05 else 0.0) * clampf(speed / 10.0, 0, 1)
	if brake > 0.0:
		a -= brake * (27.0 if speed > 0.5 else 7.0)
	speed += a * dt
	if brake < 0.05 and throttle < 0.05 and absf(speed) < 0.4:
		speed = 0.0
	speed = maxf(speed, -9.0)
	if brake < 0.05 and speed < 0.0:
		speed = minf(0.0, speed + 12.0 * dt)
	# Lenkung: gewünschte Krümmung, begrenzt durch Haftung
	steer_s = move_toward(steer_s, steer, dt * (4.6 if absf(steer) > absf(steer_s) else 7.0))
	var ang := steer_s * lerpf(0.56, 0.075, clampf(absf(speed) / 62.0, 0.0, 1.0) ** 0.55)
	var rate := speed * tan(ang) / WHEELBASE
	var want_drift := absf(steer_s) > 0.75 and brake > 0.3 and speed > 16.0
	if want_drift:
		drift = minf(1.0, drift + dt * 4.0)
	elif absf(steer_s) < 0.35 or speed < 12.0:
		drift = maxf(0.0, drift - dt * 2.4)
	else:
		drift = maxf(0.0, drift - dt * 0.7)
	var lim := grip * (1.0 + 0.35 * drift) / maxf(absf(speed), 6.0)
	rate = clampf(rate * (1.0 + 0.5 * drift), -lim, lim)
	yaw -= rate * dt
	yaw = wrapf(yaw, -PI, PI)
	f = fwd()
	r = Vector3(-f.z, 0, f.x)
	# beim Drehen der Karosserie bleibt Schwung in alter Richtung -> Querschlupf
	var v := vel.normalized() * speed if vel.length() > 1.0 and speed > 0.0 else f * speed
	side = lerpf(side, v.dot(r), 0.55)
	side *= exp(-dt * lerpf(9.0, 2.6, drift))
	side = clampf(side, -absf(speed) * 0.55, absf(speed) * 0.55)
	vel = f * speed + r * side
	position += vel * dt
	position.y = 0.08
	idx = track.nearest(position, idx)
	_wall(dt)
	# Aufbau neigt sich
	_pitch = lerpf(_pitch, clampf(a * 0.0022, -0.035, 0.022), dt * 7.0)
	_roll = lerpf(_roll, clampf(rate * speed * 0.0016, -0.05, 0.05), dt * 7.0)
	_spin = fmod(_spin + speed * dt / 0.384, TAU)
	_bounce += dt * speed
	# Drehzahl und Gang
	var gears := [0.0, 13.0, 23.0, 34.0, 46.0, 58.0, 90.0]
	var g := 1
	while g < 6 and absf(speed) > gears[g]:
		g += 1
	gear = g
	var x: float = (absf(speed) - gears[g - 1]) / (gears[g] - gears[g - 1])
	rpm = lerpf(rpm, lerpf(0.42 if g > 1 else 0.15, 1.0, x) * (0.9 + 0.1 * throttle), minf(1.0, dt * 9.0))

func _wall(dt: float) -> void:
	var d := track.lateral(position, idx)
	var t := track.D[idx]
	var nn := track.N[idx]
	var rel := absf(sin(yaw - atan2(-t.x, -t.z)))
	var lim := track.W[idx] - HALF_W - rel * 1.25
	if absf(d) <= lim:
		return
	var s := signf(d)
	position -= nn * s * (absf(d) - lim)
	var into := vel.dot(nn) * s
	if into > 0.0:
		vel -= nn * s * into * 1.25
		vel *= 1.0 - minf(0.35, into * 0.018)
		vel *= 1.0 - dt * 0.9
		hit = maxf(hit, into)
		hit_pos = position + nn * s * HALF_W + Vector3(0, 0.5, 0)
		# Nase sanft in Fahrtrichtung drehen
		var want := atan2(-t.x, -t.z)
		if absf(wrapf(want - yaw, -PI, PI)) < 1.5:
			yaw = lerp_angle(yaw, want, minf(1.0, dt * (3.0 + into * 0.5)))
		drift *= 0.5

func visual(dt: float) -> void:
	rotation.y = yaw
	var sh := minf(absf(speed), 60.0) / 60.0
	body.rotation = Vector3(_pitch, 0, _roll)
	body.position.y = sin(_bounce * 0.9) * 0.004 * sh + sin(_bounce * 0.37) * 0.006 * sh
	var st := steer_s * 0.42
	for k in wheels:
		var b: Transform3D = _base[k]
		var s := 1.0 if k[1] == "L" else -1.0
		var bb := b.basis * Basis(Vector3.RIGHT, _spin * s)
		if k[0] == "F":
			bb = Basis(Vector3.UP, -st) * bb
		wheels[k].transform = Transform3D(bb, b.origin)
	_m_brake.emission_energy_multiplier = 7.0 if brake > 0.1 else 1.2
	for fl in _flames:
		fl.visible = nitro > 0.0
		if fl.visible:
			fl.scale = Vector3(1, randf_range(0.6, 1.15), 1)
	var slip := (drift > 0.25 and speed > 10.0) or absf(side) > 5.0
	for p in smoke:
		p.emitting = slip
