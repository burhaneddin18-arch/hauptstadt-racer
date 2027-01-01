extends Node
## Automatische Testaufnahmen: godot -- <menu|race|heli> <stadt> <zeit> <ausgabe> [Zusatz]
var a: PackedStringArray
var m: Node

func _init(args: PackedStringArray, main: Node) -> void:
	a = args
	m = main
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	for kv in a.slice(4):
		var p := kv.split("=")
		if not Save.opt.has(p[0]):
			continue
		Save.opt[p[0]] = str_to_var(p[1])
	Save.opt.track = a[1]
	Save.opt.time = a[2]
	Save.opt.mode = "heli" if a[0] in ["heli", "hpreview"] else "race"
	call(a[0] if a[0] in ["race", "heli", "preview", "hpreview", "icon", "touch"] else "menu")

func shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [a[3], nm], 0.92)
	print("BILD ", nm)

func frames(k: int) -> void:
	for _i in k:
		await get_tree().process_frame

func menu() -> void:
	if a[0] == "menu_heli":
		Save.opt.mode = "heli"
	await m.show_menu()
	await frames(6)
	await shot("menu")
	if a[0] == "menu":
		m.scene._settings()
		await frames(4)
		await shot("settings")
	get_tree().quit()

func sim(s: Node, secs: float) -> void:
	for _i in int(secs * 60):
		s._physics_process(1.0 / 60.0)
		if s is Race:
			s.hud.tick_messages(1.0 / 60.0)
			s._camera(1.0 / 60.0)
		else:
			s._process(1.0 / 60.0)

func race() -> void:
	await m.start()
	var s: Race = m.scene
	s.set_physics_process(false)
	s.set_process(false)
	sim(s, 2.0)
	await shot("grid")
	sim(s, 2.6)
	s._demo = true
	for k in 5:
		sim(s, 9.0)
		await frames(2)
		await shot("r%d" % k)
		print("v=", s.me.speed * 3.6, " idx=", s.me.idx, " platz=", s.ranking().find(s.me) + 1)
	s._demo = false
	s.turbo = 1.0
	s.use_turbo()
	await frames(12)
	await shot("frage")
	s.answer(s.question.answer)
	s._demo = true
	sim(s, 1.2)
	await shot("nitro")
	var t := 0.0
	while s.state != "done" and t < 500:
		sim(s, 5.0)
		t += 5
	print("Ziel nach ", s.time, " Runden ", s.me.lap, " letzte ", s.me.last_lap)
	s.hud.show_results()
	await get_tree().create_timer(3.0, true).timeout
	await shot("ziel")
	get_tree().quit()

func heli() -> void:
	await m.start()
	var s: Flight = m.scene
	s.set_physics_process(false)
	s.set_process(false)
	s.hud.set_process(false)
	await frames(2)
	s.hud._process(0.01)
	await shot("start")
	print("Türme ", s.pads.size())
	for round_ in Flight.GOAL:
		s.take_off()
		var tg := s.target
		var t := 0.0
		var wrong := round_ == 1
		if wrong: # einmal absichtlich falsch landen
			for p in s.pads:
				if not p.home and not p.done and p != s.target and p != s.at:
					tg = p
		while s.state != "pad" and s.state != "done" and t < 90.0:
			var d: Vector3 = tg.pos - s.heli.position
			var h := Vector3(d.x, 0, d.z)
			var ang := s.fwd().signed_angle_to(h, Vector3.UP)
			s.hud.stick = Vector2(clampf(-ang * 2.0, -1, 1), clampf(h.length() / 60.0, 0.16, 1.0) * (1.0 if absf(ang) < 0.7 else 0.2))
			s.hud.lift = 0.0
			if s.heli.position.y < tg.pos.y + 8.0 and s.state == "fly" and h.length() > 20:
				s.hud.lift = 0.6
			elif s.heli.position.y > tg.pos.y + 22.0:
				s.hud.lift = -0.5
			if s.near == tg:
				s.hud.stick = Vector2.ZERO
				s.hud.lift = 0.0
				if s.state == "fly":
					s.land()
			s._physics_process(1.0 / 60.0)
			s._process(1.0 / 60.0)
			t += 1.0 / 60.0
			if absf(t - 3.5) < 0.009 or (s.state == "land" and absf(s.heli.position.y - tg.pos.y - 4.0) < 0.06):
				s.hud._process(0.01)
				s.hud.zones.stick.on = true
				await shot("f%d_%d" % [round_, int(t)])
		print("Landung ", round_, " nach ", snappedf(t, 0.1), " s, Zustand ", s.state, " Punkte ", s.score, " ", s.at.get("item", {}).get("de", ""))
		for _i in 30:
			s._process(1.0 / 60.0)
		for _i in 20:
			s.hud._process(1.0 / 60.0)
		if round_ < 4:
			await shot("karte%d" % round_)
		if round_ == 1 and wrong and s.state == "pad":
			pass
	while s.score < Flight.GOAL and s.state != "done":
		s.take_off()
		s.heli.position = s.target.pos + Vector3(0, 0.05, 0)
		s.vel = Vector3(0, -1, 0)
		s._lift_t = 0.0
		s.hud.lift = -1.0
		s.hud.stick = Vector2.ZERO
		s._physics_process(1.0 / 60.0)
		print("Zustand ", s.state, " ", s.score)
	await get_tree().create_timer(5.6, true).timeout
	await shot("ziel")
	get_tree().quit()

## Vorschaubilder für Menü und Ladebildschirm
func preview() -> void:
	await m.start()
	var s: Race = m.scene
	s.set_physics_process(false)
	s.set_process(false)
	s.hud.visible = false
	var l: Dictionary = s.track.data.landmarks[0]
	for q in s.track.data.landmarks:
		if q.model == "riesenrad":
			l = q
	var lp := s.track._lp(l)
	var t := s.track
	var b := 0
	for i in t.n:
		if t.C[i].distance_to(lp) < t.C[b].distance_to(lp):
			b = i
	var back := int(a[4].get_slice("=", 1)) if a.size() > 4 else 22
	var i := posmod(b - back, t.n)
	for k in s.cars.size():
		s.cars[k].place(t, i + (k * 4 if s.cars[k] != s.me else 0), -3.0 if k % 2 == 0 else 3.0)
		s.cars[k].visual(0.01)
	s.me.place(t, i, 1.0)
	s.me.visual(0.01)
	var f := s.me.fwd()
	var r := Vector3(-f.z, 0, f.x)
	s.cam.position = s.me.position - f * 7.5 - r * 2.2 + Vector3(0, 1.5, 0)
	var d := lp - s.cam.position

	s.cam.look_at(s.cam.position + (d.normalized() * 0.55 + f * 0.45) * 60.0 + Vector3(0, 8.0, 0))
	s.cam.fov = 58.0
	if l.model == "riesenrad":
		var away := (t.C[b] - lp).normalized()
		s.cam.position = t.C[b] + away * 30.0 + Vector3(0, 34, 0) + t.D[b] * 30.0
		s.cam.look_at(lp + Vector3(0, 26, 0))
	t.tick(0.01, s.me.position, f)
	await frames(3)
	await shot("")
	get_tree().quit()

func icon() -> void:
	m.show_menu()
	await frames(3)
	var s: Menu = m.scene
	s._ui.visible = false
	s.set_process(false)
	s._turn.rotation.y = 2.55
	s._cam.h_offset = 0.0
	s._cam.v_offset = 0.0
	s._cam.position = Vector3(0, 1.25, 7.0)
	s._cam.fov = 50.0
	s._cam.look_at(Vector3(0, 0.75, 0))
	await frames(4)
	await shot("icon")
	get_tree().quit()

func hpreview() -> void:
	seed(3)
	await m.start()
	var s: Flight = m.scene
	s.set_physics_process(false)
	s.hud.visible = false
	s.state = "fly"
	var p: Dictionary = s.pads[int(a[4].get_slice("=", 1))]
	var t: Dictionary = p.tower
	var n: Vector3 = ((t.az as Vector3) * 1.0 + (t.ax as Vector3) * 0.45).normalized()
	s.heli.position = p.pos + n * 30.0 + Vector3(0, 1.0, 0) + n.cross(Vector3.UP) * -14.0
	s.yaw = atan2(n.x, n.z) - 0.9
	s.tilt.rotation = Vector3(-0.12, 0, 0.12)
	await frames(2)
	s.set_process(false)
	s._ring.visible = false
	s.cam.position = p.pos + n * 52.0 + Vector3(0, 7, 0) + n.cross(Vector3.UP) * -12.0
	s.cam.look_at(p.pos + n * 15.0 + Vector3(0, -3, 0))
	s.cam.fov = 52.0
	await frames(3)
	await shot("")
	get_tree().quit()

func finger(i: int, p: Vector2, dn: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = dn
	Input.parse_input_event(e)

func drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	Input.parse_input_event(e)

func ok(t: String, b: bool) -> void:
	print("OK     " if b else "FEHLER ", t)

func secs(s: float) -> void:
	await get_tree().create_timer(s, true).timeout

## Bedienung in Echtzeit mit mehreren Fingern, vom Menü bis zurück ins Menü
func touch() -> void:
	Save.opt.quality = 0
	await m.show_menu()
	await frames(3)
	ok("Menü offen", m.scene is Menu)
	finger(0, Vector2(1380, 620), true)
	await frames(2)
	finger(0, Vector2(1380, 620), false)
	while not (m.scene is Race and m.scene.state == "race"):
		await secs(0.2)
	ok("START-Knopf startet Rennen", true)
	var s: Race = m.scene
	var c := func(n: String) -> Vector2: return s.hud.zones[n].rect.get_center()
	finger(0, c.call("gas"), true)
	await secs(2.0)
	ok("Gas beschleunigt: %.1f m/s" % s.me.speed, s.me.speed > 5.0)
	finger(1, c.call("left"), true)
	await secs(0.3)
	ok("Gas und Links gleichzeitig", s.hud.steer == -1.0 and s.hud.throttle == 1.0)
	drag(1, c.call("right"))
	await secs(0.2)
	ok("Finger rutscht nach rechts", s.hud.steer == 1.0)
	finger(1, c.call("right"), false)
	await secs(0.2)
	ok("Losgelassen", s.hud.steer == 0.0 and s.hud.throttle == 1.0)
	s.turbo = 1.0
	finger(2, c.call("turbo"), true)
	finger(2, c.call("turbo"), false)
	await secs(0.3)
	ok("Turbo fragt: %s" % s.question.get("text", ""), not s.question.is_empty())
	var right: int = s.question.choices.find(s.question.answer)
	finger(2, c.call("a%d" % right), true)
	finger(2, c.call("a%d" % right), false)
	await secs(0.3)
	ok("Richtige Antwort zündet Turbo", s.me.nitro > 0.0)
	finger(0, c.call("gas"), false)
	finger(0, c.call("pause"), true)
	finger(0, c.call("pause"), false)
	await secs(0.5)
	ok("Pause", get_tree().paused and s.hud.menu != null)
	await shot("pause")
	s.hud.quit_pressed.emit()
	await secs(1.0)
	ok("Zurück im Menü", m.scene is Menu and not get_tree().paused)
	Save.opt.mode = "heli"
	m.start()
	while not (m.scene is Flight and m.scene.state == "pad"):
		await secs(0.2)
	await secs(0.5)
	var h: Flight = m.scene
	var z := func(n: String) -> Vector2: return h.hud.zones[n].rect.get_center()
	var y0 := h.heli.position.y
	finger(0, z.call("start"), true)
	finger(0, z.call("start"), false)
	await secs(1.5)
	ok("Abheben: +%.1f m" % (h.heli.position.y - y0), h.state == "fly" and h.heli.position.y > y0 + 2.0)
	finger(0, z.call("stick"), true)
	drag(0, z.call("stick") + Vector2(0, -100))
	finger(1, z.call("up"), true)
	await secs(1.5)
	ok("Vorwärts und hoch gleichzeitig: %.1f m/s, %.1f m/s" % [h.vel.dot(h.fwd()), h.vel.y], h.vel.dot(h.fwd()) > 8.0 and h.vel.y > 5.0)
	finger(0, z.call("stick"), false)
	finger(1, z.call("up"), false)
	h.heli.position = h.target.pos + Vector3(5, 14, 3)
	h.vel = Vector3.ZERO
	await secs(0.5)
	ok("LANDEN erscheint", h.hud.zones.land.on)
	finger(0, z.call("land"), true)
	finger(0, z.call("land"), false)
	await secs(5.0)
	ok("Gelandet, Punkte %d" % h.score, h.state == "pad" and h.score == 1)
	ok("Aussprache läuft", h.fa.talking())
	get_tree().quit()
