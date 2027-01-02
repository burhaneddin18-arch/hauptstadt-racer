class_name Race
extends Node3D
## Ein Rennen: Umgebung, Gegner, Kamera, Runden, Rechen-Turbo.

signal quit_race
signal restart_race

const NAMES := ["Flitzer Rot", "Donner Blau", "Sonne Gelb", "Blitz Grün", "Eis Weiß", "Nacht Schwarz"]
const COLORS := [Color(0.62, 0.012, 0.012), Color(0.01, 0.07, 0.42), Color(0.85, 0.46, 0.01), Color(0.02, 0.26, 0.07), Color(0.78, 0.8, 0.83), Color(0.014, 0.015, 0.018)]
const SKY := {
	"day": {"az": 2.35, "el": 52.0, "sun": Color(1.0, 0.95, 0.87), "e": 2.1, "sky": 1.0, "amb": 0.95, "fog": 0.00075, "exp": 1.0},
	"sunset": {"az": -0.75, "el": 11.0, "sun": Color(1.0, 0.62, 0.34), "e": 2.9, "sky": 1.0, "amb": 2.3, "fog": 0.0009, "exp": 1.3},
	"night": {"az": 2.0, "el": 48.0, "sun": Color(0.55, 0.68, 1.0), "e": 0.3, "sky": 1.6, "amb": 0.62, "fog": 0.0009, "exp": 1.35},
}
var track := Track.new()
var cars: Array[Car] = []
var me: Car
var cam := Camera3D.new()
var hud: Hud
var env := Environment.new()
var time := 0.0
var state := "load" # load, count, race, done
var laps := 3
var turbo := 0.35       # Ladung 0..1
var question := {}
var q_timer := 0.0
var _count := 4.2
var _count_i := 4
var _cam_pos := Vector3.ZERO
var _shake := 0.0
var _hit_cool := 0.0
var _eng: Array[AudioStreamPlayer] = []
var _snd := {}
var _sparks: CPUParticles3D
var _marks: MultiMesh
var _mark_i := 0
var _ai := {}
var _demo := false      # Automatikfahrt (Ziel erreicht oder Testaufnahme)
var _fps_t := 0.0
var _scale := 0.8
var time_scale := 1.0
var best_flash := 0.0

static func make_env(env_: Environment, kind: String, haze: Color) -> DirectionalLight3D:
	var s: Dictionary = SKY[kind]
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/%s.jpg" % kind)
	sm.energy_multiplier = s.sky
	var sky := Sky.new()
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env_.background_mode = Environment.BG_SKY
	env_.sky = sky
	env_.sky_rotation = Vector3(0, s.az, 0)
	env_.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env_.ambient_light_energy = s.amb
	env_.ambient_light_sky_contribution = 1.0
	if kind == "night": # Stadtlicht hellt die Schatten auf
		env_.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env_.ambient_light_color = Color(0.42, 0.44, 0.6)
	env_.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env_.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_.tonemap_exposure = s.exp
	env_.tonemap_white = 6.0
	env_.fog_enabled = true
	env_.fog_light_color = {"day": haze, "sunset": Color(0.62, 0.42, 0.34), "night": Color(0.05, 0.045, 0.06)}[kind]
	env_.fog_light_energy = 1.0
	env_.fog_density = s.fog
	env_.fog_sky_affect = 0.0
	env_.fog_aerial_perspective = 0.35
	env_.fog_sun_scatter = 0.12 if kind != "night" else 0.0
	env_.glow_enabled = true
	env_.glow_intensity = 0.55
	env_.glow_bloom = 0.03
	env_.glow_hdr_threshold = 1.1
	env_.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT if false else Environment.GLOW_BLEND_MODE_ADDITIVE
	env_.adjustment_enabled = true
	env_.adjustment_contrast = 1.04
	env_.adjustment_saturation = 1.08
	var l := DirectionalLight3D.new()
	l.light_color = s.sun
	l.light_energy = s.e
	l.rotation = Vector3(-deg_to_rad(s.el), s.az + PI, 0)
	l.shadow_enabled = true
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	l.directional_shadow_max_distance = 130.0
	l.directional_shadow_split_1 = 0.16
	l.directional_shadow_fade_start = 0.85
	l.shadow_bias = 0.06
	l.shadow_normal_bias = 1.6
	l.shadow_blur = 1.2
	return l

func setup(progress: Callable) -> void:
	var o: Dictionary = Save.opt
	laps = o.laps
	var night: bool = o.time == "night"
	track.setup(o.track, night, o.quality)
	add_child(track)
	var hz: Array = track.data.haze
	var sun := make_env(env, o.time, Color(hz[0], hz[1], hz[2]))
	sun.shadow_enabled = o.quality > 0
	env.glow_enabled = o.quality > 0
	add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	cam.far = 4200.0
	cam.near = 0.15
	add_child(cam)
	await track.build(progress)
	await progress.call(0.92, "Autos rollen an den Start …")
	var order := range(NAMES.size())
	order.erase(o.car)
	order.append(o.car) # Spieler startet hinten
	for g in order.size():
		var k: int = order[g]
		var c := Car.new()
		c.title = NAMES[k]
		c.is_player = k == o.car
		c.create(COLORS[k], c.is_player, night)
		add_child(c)
		# Startplätze passend zu den Markierungen im Straßen-Shader
		c.place(track, -int(round((8.3 + g * 8.0) / track.length * track.n)), 2.6 if g % 2 == 1 else -2.6)
		c.position = track.point(c.idx, 2.6 if g % 2 == 1 else -2.6, 0.08)
		cars.append(c)
		if c.is_player:
			me = c
			c.add_smoke()
		else:
			_ai[c] = {"off": 0.0, "skill": [0.74, 0.88, 0.985][o.difficulty] * randf_range(0.97, 1.02), "react": randf_range(0.0, 0.35), "wob": randf() * TAU}
	if night:
		for c in cars:
			if c.is_player:
				for x in [-0.6, 0.6]:
					var s := SpotLight3D.new()
					s.position = Vector3(x, 0.7, -2.2)
					s.rotation.x = -0.06
					s.light_color = Color(0.85, 0.92, 1.0)
					s.light_energy = 26.0
					s.spot_range = 62.0
					s.spot_angle = 27.0
					s.spot_attenuation = 0.8
					c.body.add_child(s)
	_make_fx()
	_make_audio()
	hud = Hud.new()
	hud.race = self
	var cl := CanvasLayer.new()
	add_child(cl)
	cl.add_child(hud)
	hud.quit_pressed.connect(func() -> void: quit_race.emit())
	hud.restart_pressed.connect(func() -> void: restart_race.emit())
	_scale = [0.55, 0.78, 1.0][o.quality]
	get_viewport().scaling_3d_scale = _scale
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if o.quality == 0 else Viewport.MSAA_2X
	_cam_snap()
	state = "count"

func _make_fx() -> void:
	_sparks = CPUParticles3D.new()
	_sparks.amount = 28
	_sparks.lifetime = 0.45
	_sparks.one_shot = true
	_sparks.explosiveness = 0.9
	_sparks.emitting = false
	_sparks.local_coords = false
	_sparks.direction = Vector3.UP
	_sparks.spread = 70.0
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 9.0
	_sparks.gravity = Vector3(0, -14, 0)
	var b := BoxMesh.new()
	b.size = Vector3(0.018, 0.018, 0.07)
	b.material = Car._flat(Color(1, 0.6, 0.2), 0.5, 0.0, Color(1, 0.55, 0.18), 7.0)
	_sparks.mesh = b
	_sparks.particle_flag_align_y = false
	add_child(_sparks)
	_marks = MultiMesh.new()
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	var q := PlaneMesh.new()
	q.size = Vector2(0.27, 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.01, 0.01, 0.01, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.9
	q.material = m
	_marks.mesh = q
	_marks.instance_count = 360
	for i in 360:
		_marks.set_instance_transform(i, Transform3D(Basis(), Vector3(0, -50, 0)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _marks
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2000, -60, -2000), Vector3(4000, 100, 4000))
	add_child(mi)

# ------------------------------------------------------------------ Ton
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

func _make_audio() -> void:
	for f in ["engine_low.wav", "engine_mid.wav", "engine_high.wav"]:
		_eng.append(_player(f, true, -60))
	_snd.skid = _player("skid.wav", true, -60)
	_snd.wind = _player("wind.wav", true, -60)
	_snd.road = _player("road.wav", true, -60)
	_snd.rival = _player("engine_mid.wav", true, -60)
	for f in ["crash", "boost", "beep", "go", "correct", "wrong", "click"]:
		_snd[f] = _player(f + ".wav", false, -4)
	_snd.music = _player(track.data.music + ".ogg", true, -9, true)

func _db(p: AudioStreamPlayer, lin: float) -> void:
	p.volume_db = linear_to_db(maxf(0.0001, lin * Save.opt.sfx))

func _audio(_dt: float) -> void:
	var r := me.rpm
	var load_ := 0.55 + 0.45 * me.throttle
	var quiet := 0.0 if get_tree().paused else 1.0
	var a := clampf(1.0 - (r - 0.25) / 0.25, 0.0, 1.0)
	var c := clampf((r - 0.55) / 0.3, 0.0, 1.0)
	var b := clampf(1.0 - a - c, 0.0, 1.0)
	var freq := lerpf(900.0, 7600.0, r)
	_eng[0].pitch_scale = clampf(freq / 1800.0, 0.3, 3.0)
	_eng[1].pitch_scale = clampf(freq / 4200.0, 0.3, 3.0)
	_eng[2].pitch_scale = clampf(freq / 7000.0, 0.3, 3.0)
	_db(_eng[0], sqrt(a) * load_ * 0.55 * quiet)
	_db(_eng[1], sqrt(b) * load_ * 0.5 * quiet)
	_db(_eng[2], sqrt(c) * load_ * 0.42 * quiet)
	var v := clampf(absf(me.speed) / 70.0, 0.0, 1.2)
	_db(_snd.wind, v * v * 0.35 * quiet)
	_db(_snd.road, v * 0.3 * quiet)
	_db(_snd.skid, clampf(maxf(me.drift * 0.8, (absf(me.side) - 3.5) * 0.12), 0.0, 0.5) * quiet * (1.0 if me.speed > 8.0 else 0.0))
	var nd := 999.0
	var rc: Car = null
	for o in cars:
		if o != me and o.position.distance_to(me.position) < nd:
			nd = o.position.distance_to(me.position)
			rc = o
	if rc:
		_snd.rival.pitch_scale = clampf(0.45 + rc.rpm * 1.15, 0.3, 2.5)
		_db(_snd.rival, 0.3 * clampf(1.0 - nd / 45.0, 0.0, 1.0) * quiet)

# ------------------------------------------------------------------ Ablauf
func _physics_process(dt_: float) -> void:
	if state == "load":
		return
	var dt := dt_ * time_scale
	if state == "count":
		_count -= dt_
		var i := int(ceil(_count))
		if i != _count_i and i <= 3:
			_count_i = i
			if i > 0:
				_snd.beep.play()
				hud.banner(str(i), 0.9)
			else:
				_snd.go.play()
				hud.banner("LOS!", 1.0)
				state = "race"
		me.rpm = lerpf(me.rpm, 0.15 + 0.5 * hud.throttle, dt_ * 6.0)
	else:
		time += dt
		_question_tick(dt_)
		for c in cars:
			if c == me and not _demo and state == "race":
				_drive_me(dt)
			else:
				_drive_ai(c, dt)
			c.step(dt)
			_laps(c, dt)
		_collide()
		_impacts(dt)
		if state == "race":
			turbo = minf(1.0, turbo + dt / 16.0)
	for c in cars:
		c.visual(dt)
	_leave_marks()
	track.tick(dt, me.position, me.fwd())

func _process(dt: float) -> void:
	if state == "load":
		return
	_camera(dt)
	_audio(dt)
	_quality(dt)

func _drive_me(_dt: float) -> void:
	var s := hud.steer
	if Save.opt.assist: # Lenkhilfe: zieht sanft zurück auf die Strecke
		var look := (me.idx + 3 + int(absf(me.speed) * 0.22)) % track.n
		var tgt := track.point(look, clampf(track.lateral(me.position, me.idx), -track.hw + 2.0, track.hw - 2.0))
		var w := me.fwd().signed_angle_to(tgt - me.position, Vector3.UP)
		s = clampf(s - clampf(w * 2.2, -1.0, 1.0) * (0.42 if absf(s) < 0.1 else 0.22) * clampf(me.speed / 15.0, 0.0, 1.0), -1.0, 1.0)
	me.steer = s
	me.brake = hud.brake
	me.throttle = hud.throttle if hud.brake < 0.1 else 0.0

func _drive_ai(c: Car, dt: float) -> void:
	var a: Dictionary = _ai.get(c, {"off": 0.0, "skill": 0.75, "react": 0.0, "wob": 0.0})
	if a.react > 0.0:
		a.react -= dt
		return
	# Ausweichen und Überholen
	var want := 0.0
	var slow := 1.0
	for o in cars:
		if o == c:
			continue
		var rel := o.position - c.position
		var ahead := rel.dot(c.fwd())
		if ahead > -3.0 and ahead < 9.0 + c.speed * 0.35:
			var lo := track.lateral(o.position, o.idx)
			var lc := track.lateral(c.position, c.idx)
			if absf(lo - lc) < 2.9 and ahead > 0.0:
				want = (3.4 if lo < track.line[c.idx] + 0.01 else -3.4)
				if ahead < 7.0 and c.speed > o.speed:
					slow = 0.93
	a.off = lerpf(a.off, want, minf(1.0, dt * 1.6))
	a.wob += dt
	var ahead_i := (c.idx + 2 + int(maxf(0.0, c.speed) * 0.16)) % track.n
	var off := clampf(track.line[ahead_i] + a.off + sin(a.wob * 0.4) * 0.3, -track.hw + 1.5, track.hw - 1.5)
	var tgt := track.point(ahead_i, off)
	var ang := c.fwd().signed_angle_to(tgt - c.position, Vector3.UP)
	c.steer = clampf(-ang * 4.2, -1.0, 1.0)
	var band := 1.0
	if c != me and state == "race": # Gummiband hält das Feld zusammen
		band = clampf(1.0 + (me.prog - c.prog) * 0.0011, 0.90, 1.09)
	var v: float = track.vmax[(c.idx + 2) % track.n] * (0.9 + 0.12 * a.skill) * a.skill * slow * band
	v = minf(v, c.vmax * a.skill * band)
	if c.finished:
		v = minf(v, 32.0)
	c.throttle = clampf((v - c.speed) * 0.5, 0.0, 1.0)
	c.brake = clampf((c.speed - v - 1.0) * 0.25, 0.0, 1.0)

func _laps(c: Car, _dt: float) -> void:
	var L := track.length
	var along := (c.idx * L / track.n) + (c.position - track.C[c.idx]).dot(track.D[c.idx])
	var base := fposmod(c.prog, L)
	var d := wrapf(along - base, -L * 0.5, L * 0.5)
	var before := c.prog
	c.prog += d
	var lp := int(floor(c.prog / L))
	if c.prog >= 0.0 and before < 0.0 and c.lap == 0:
		c.lap = 1
		c.lap_start = time
	elif lp + 1 > c.lap and c.lap > 0:
		c.last_lap = time - c.lap_start
		c.lap_start = time
		c.lap = lp + 1
		if c == me and not _demo:
			var rec: bool = Save.report_lap(track.id, c.last_lap)
			if c.lap <= laps:
				hud.banner(("BESTZEIT  " if rec else "") + Save.fmt(c.last_lap), 2.2, 0.55)
				if c.lap == laps:
					hud.note("Letzte Runde!")
		if c.lap > laps and not c.finished:
			c.finished = true
			c.finish_time = time
			if c == me:
				_finish()

func _finish() -> void:
	state = "done"
	_demo = true
	question = {}
	time_scale = 1.0
	_snd.correct.play()
	hud.show_results()

func ranking() -> Array[Car]:
	var r := cars.duplicate()
	r.sort_custom(func(a: Car, b: Car) -> bool:
		if a.finished and b.finished: return a.finish_time < b.finish_time
		if a.finished != b.finished: return a.finished
		return a.prog > b.prog)
	return r

func _collide() -> void:
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a := cars[i]
			var b := cars[j]
			var rel := b.position - a.position
			if rel.length_squared() > 25.0:
				continue
			var f := a.fwd()
			var r := Vector3(-f.z, 0, f.x)
			var z := rel.dot(f)
			var x := rel.dot(r)
			var px := 2.12 - absf(x)
			var pz := 4.45 - absf(z)
			if px <= 0.0 or pz <= 0.0:
				continue
			var nn := r * signf(x) if px * 1.6 < pz else f * signf(z)
			var pen := minf(px, pz) if px * 1.6 >= pz else px
			a.position -= nn * pen * 0.5
			b.position += nn * pen * 0.5
			var rv := (a.vel - b.vel).dot(nn)
			if rv > 0.0:
				a.vel -= nn * rv * 0.62
				b.vel += nn * rv * 0.62
				if a == me or b == me:
					me.hit = maxf(me.hit, rv * 0.8)
					me.hit_pos = (a.position + b.position) * 0.5 + Vector3(0, 0.5, 0)

func _impacts(dt: float) -> void:
	_hit_cool -= dt
	if me.hit > 1.2 and _hit_cool <= 0.0:
		_hit_cool = 0.22
		_snd.crash.volume_db = linear_to_db(clampf(me.hit / 14.0, 0.08, 1.0) * Save.opt.sfx)
		_snd.crash.pitch_scale = randf_range(0.85, 1.15)
		_snd.crash.play()
		_shake = minf(1.0, _shake + me.hit * 0.05)
		_sparks.position = me.hit_pos
		_sparks.restart()
		if me.hit > 5.0:
			Input.vibrate_handheld(int(clampf(me.hit * 12.0, 40, 180)))
	for c in cars:
		c.hit = 0.0

func _leave_marks() -> void:
	if me.speed > 10.0 and (me.drift > 0.35 or absf(me.side) > 5.0):
		for x in [-0.95, 0.95]:
			var p := me.to_global(Vector3(x, 0, 1.35))
			p.y = 0.115
			_marks.set_instance_transform(_mark_i, Transform3D(Basis(Vector3.UP, atan2(-me.vel.x, -me.vel.z)).scaled(Vector3(1, 1, maxf(0.6, me.speed / 55.0))), p))
			_mark_i = (_mark_i + 1) % 360

# ------------------------------------------------------------------ Rechen-Turbo
func use_turbo() -> void:
	if state != "race" or turbo < 1.0 or not question.is_empty():
		return
	if Save.opt.math:
		question = make_question(Save.opt.math_level)
		q_timer = 9.0
		time_scale = 0.22
		hud.show_question()
	else:
		_boost()

static func make_question(level: int) -> Dictionary:
	var a := 0
	var b := 0
	var op := "+"
	match level:
		0:
			op = ["+", "−"][randi() % 2]
			a = randi_range(1, 6) if op == "+" else randi_range(4, 10)
			b = randi_range(1, 6) if op == "+" else randi_range(1, a - 1)
		1:
			op = ["+", "−"][randi() % 2]
			a = randi_range(4, 15) if op == "+" else randi_range(8, 25)
			b = randi_range(3, 15) if op == "+" else randi_range(2, a - 1)
		_:
			op = ["+", "−", "×"][randi() % 3]
			if op == "×":
				a = randi_range(2, 9); b = randi_range(2, 9)
			elif op == "+":
				a = randi_range(10, 45); b = randi_range(5, 35)
			else:
				a = randi_range(20, 60); b = randi_range(5, a - 1)
	var r := a + b if op == "+" else a - b if op == "−" else a * b
	var c := [r]
	while c.size() < 4:
		var x: int = r + [-3, -2, -1, 1, 2, 3, 4].pick_random()
		if x >= 0 and not x in c:
			c.append(x)
	c.shuffle()
	return {"text": "%d %s %d" % [a, op, b], "answer": r, "choices": c}

func answer(v: int) -> void:
	if question.is_empty():
		return
	var ok: bool = v == question.answer
	var txt := "%s = %d" % [question.text, question.answer]
	question = {}
	time_scale = 1.0
	if ok:
		_snd.correct.play()
		_boost()
		hud.note("Richtig! " + txt)
	else:
		turbo = 0.6
		_snd.wrong.play()
		hud.note("Fast! " + txt)

func _question_tick(dt: float) -> void:
	if question.is_empty():
		return
	q_timer -= dt
	if q_timer <= 0.0:
		question = {}
		time_scale = 1.0
		turbo = 0.7

func _boost() -> void:
	turbo = 0.0
	me.nitro = 3.5
	_snd.boost.play()
	_shake = minf(1.0, _shake + 0.25)
	Input.vibrate_handheld(120)

# ------------------------------------------------------------------ Kamera
func _cam_goal() -> Array:
	var f := me.fwd()
	var mode: int = Save.opt.camera
	if state == "done":
		var t := time * 0.25
		return [me.position + Vector3(cos(t) * 6.5, 1.7, sin(t) * 6.5), me.position + Vector3(0, 0.7, 0)]
	match mode:
		1: return [me.position - f * 4.7 + Vector3(0, 1.55, 0), me.position + f * 6.0 + Vector3(0, 0.95, 0)]
		2: return [me.position + f * 0.95 + Vector3(0, 1.12, 0), me.position + f * 20.0 + Vector3(0, 0.95, 0)]
	return [me.position - f * 6.3 + Vector3(0, 2.25, 0), me.position + f * 7.0 + Vector3(0, 0.95, 0)]

func _cam_snap() -> void:
	var g := _cam_goal()
	_cam_pos = g[0]
	cam.position = g[0]
	cam.look_at(g[1])

var _cam_yaw := INF
func _camera(dt: float) -> void:
	var k := clampf(absf(me.speed) / 70.0, 0.0, 1.25)
	_shake = maxf(0.0, _shake - dt * 2.2)
	if state == "done":
		var g := _cam_goal()
		cam.position = cam.position.lerp(g[0], minf(1.0, dt * 2.0))
		cam.look_at(g[1])
		cam.fov = lerpf(cam.fov, 55.0, dt * 2.0)
		return
	var dir := me.yaw
	if me.vel.length() > 6.0 and me.speed > 0.0 and Save.opt.camera != 2:
		dir = lerp_angle(me.yaw, atan2(-me.vel.x, -me.vel.z), 0.55)
	if _cam_yaw == INF:
		_cam_yaw = dir
	_cam_yaw = lerp_angle(_cam_yaw, dir, 1.0 - exp(-dt * (30.0 if Save.opt.camera == 2 else 7.5)))
	var f := Vector3(-sin(_cam_yaw), 0, -cos(_cam_yaw))
	var p := me.position
	var mode: int = Save.opt.camera
	var pos: Vector3
	var at: Vector3
	if mode == 2:
		pos = p + me.fwd() * 0.95 + Vector3(0, 1.12, 0)
		at = pos + f * 20.0 - Vector3(0, 0.6, 0)
	else:
		var back := (4.7 if mode == 1 else 6.1) + k * 0.5 + (0.7 if me.nitro > 0.0 else 0.0)
		pos = p - f * back + Vector3(0, (1.5 if mode == 1 else 2.1) - k * 0.2, 0)
		at = p + f * 7.0 + Vector3(0, 1.0, 0)
	var j := (0.006 * k * k + _shake * 0.09 + (0.012 if me.nitro > 0.0 else 0.0))
	pos += Vector3(randf_range(-j, j), randf_range(-j, j), randf_range(-j, j))
	cam.position = pos
	cam.look_at(at)
	cam.rotation.z += -me.steer_s * 0.018 * k
	cam.fov = lerpf(cam.fov, 56.0 + k * 13.0 + (9.0 if me.nitro > 0.0 else 0.0), minf(1.0, dt * 4.0))

## Passt die Auflösung an, damit das Spiel auch auf schwächeren Handys flüssig bleibt.
func _quality(dt: float) -> void:
	_fps_t += dt
	if _fps_t < 1.5 or state == "count":
		return
	_fps_t = 0.0
	var fps := Engine.get_frames_per_second()
	var top: float = [0.6, 0.85, 1.0][Save.opt.quality]
	var was := _scale
	if fps < 48:
		_scale = maxf(0.45, _scale - 0.07)
	elif fps > 57:
		_scale = minf(top, _scale + 0.03)
	if was != _scale and not OS.has_feature("editor") and OS.has_feature("mobile"):
		get_viewport().scaling_3d_scale = _scale
