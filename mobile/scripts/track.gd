class_name Track
extends Node3D
## Lädt eine Hauptstadt-Strecke aus JSON und baut die komplette Stadt dazu.

const STEP := 4.0
const WALL_T := 0.35

var data: Dictionary
var id := ""
var lib := Mats.new()
var C := PackedVector3Array()      # Mittellinie
var D := PackedVector3Array()      # Richtung
var N := PackedVector3Array()      # nach rechts
var K := PackedFloat32Array()      # Krümmung (+ = Rechtskurve)
var W := PackedFloat32Array()      # Abstand der Bande von der Mitte
var line := PackedFloat32Array()   # Ideallinie (seitlicher Versatz)
var vmax := PackedFloat32Array()   # Kurventempo auf der Ideallinie
var n := 0
var length := 0.0
var hw := 7.5
var lamps: Array[Vector3] = []
var lamp_pool: Array[SpotLight3D] = []
var probes: Array[ReflectionProbe] = []
var wheel: Node3D
var cabins: Array[Node3D] = []
var rng := RandomNumberGenerator.new()
var _boxes: Array = []
var tower_count := 0               # Hochhäuser für den Hubschrauber
var towers: Array[Dictionary] = [] # {pos, top, ax}
var _box_grid := {}
var _gaps: Array[Vector3] = []     # Lücken zwischen den Häusern, Platz für Bäume
var _detail := 2

static func read(tid: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/tracks/%s.json" % tid))

func setup(tid: String, night: bool, detail: int) -> void:
	id = tid
	data = read(tid)
	lib.night = night
	lib.time = Save.opt.time
	_detail = detail
	hw = float(data.width) * 0.5
	rng.seed = hash(tid)
	_spline()
	_walls()
	_racing_line()

# ------------------------------------------------------------------ Geometrie
func _spline() -> void:
	var P: Array[Vector3] = []
	for p in data.pts:
		P.append(Vector3(p[0], 0, -p[1]))
	var o := PackedVector3Array()
	var m := P.size()
	for i in m:
		var p0 := P[(i - 1 + m) % m]
		var p1 := P[i]
		var p2 := P[(i + 1) % m]
		var p3 := P[(i + 2) % m]
		var t1 := sqrt(p0.distance_to(p1))
		var t2 := t1 + sqrt(p1.distance_to(p2))
		var t3 := t2 + sqrt(p2.distance_to(p3))
		for k in 40:
			var t := lerpf(t1, t2, k / 40.0)
			var a1 := p0.lerp(p1, t / t1)
			var a2 := p1.lerp(p2, (t - t1) / (t2 - t1))
			var a3 := p2.lerp(p3, (t - t2) / (t3 - t2))
			o.append(a1.lerp(a2, t / t2).lerp(a2.lerp(a3, (t - t1) / (t3 - t1)), (t - t1) / (t2 - t1)))
	var total := 0.0
	for i in o.size():
		total += o[i].distance_to(o[(i + 1) % o.size()])
	n = int(total / STEP)
	var st := total / n
	var acc := 0.0
	var nxt := 0.0
	for i in o.size():
		var a := o[i]
		var b := o[(i + 1) % o.size()]
		var l := a.distance_to(b)
		while nxt < acc + l and C.size() < n:
			C.append(a.lerp(b, (nxt - acc) / l))
			nxt += st
		acc += l
	for _k in 12:
		var q := C.duplicate()
		for i in n:
			q[i] = (C[(i - 1 + n) % n] + C[i] * 2.0 + C[(i + 1) % n]) * 0.25
		C = q
	D.resize(n); N.resize(n); K.resize(n); W.resize(n)
	length = 0.0
	for i in n:
		D[i] = (C[(i + 1) % n] - C[(i - 1 + n) % n]).normalized()
		N[i] = Vector3(-D[i].z, 0, D[i].x)
		length += C[i].distance_to(C[(i + 1) % n])
	for i in n:
		var a := D[(i - 1 + n) % n]
		var b := D[(i + 1) % n]
		K[i] = -a.signed_angle_to(b, Vector3.UP) / (2.0 * length / n)

func _walls() -> void:
	for i in n:
		W[i] = hw + 2.3
		for l in data.landmarks:
			if l.model == "brandenburg" and C[i].distance_to(_lp(l)) < 30.0:
				W[i] = 7.9
	for _k in 6:
		var q := W.duplicate()
		for i in n:
			q[i] = minf(W[i], (W[(i - 1 + n) % n] + W[i] + W[(i + 1) % n]) / 3.0 + 0.02)
		W = q

func _lp(l: Dictionary) -> Vector3:
	return Vector3(l.pos[0], 0, -l.pos[1])

func _racing_line() -> void:
	line.resize(n)
	line.fill(0.0)
	# grob nach fein: Punkte zur Verbindungslinie der Nachbarn ziehen
	for stride in [16, 8, 4, 2, 1]:
		for _it in (24 if stride > 1 else 10):
			for i in n:
				var a: int = (i - stride + n) % n
				var b: int = (i + stride) % n
				var pa := C[a] + N[a] * line[a]
				var pb := C[b] + N[b] * line[b]
				var target := ((pa + pb) * 0.5 - C[i]).dot(N[i])
				line[i] = clampf(lerpf(line[i], target, 0.6), -hw + 1.9, hw - 1.9)
	vmax.resize(n)
	for i in n:
		var a := (i - 3 + n) % n
		var b := (i + 3) % n
		var p0 := C[a] + N[a] * line[a]
		var p1 := C[i] + N[i] * line[i]
		var p2 := C[b] + N[b] * line[b]
		var ang := absf((p1 - p0).signed_angle_to(p2 - p1, Vector3.UP))
		var k := ang / maxf(1.0, p0.distance_to(p2) * 0.5)
		vmax[i] = minf(90.0, sqrt(21.0 / maxf(k, 0.0005)))
	for _r in 2:
		for i in range(n - 1, -1, -1):
			var nx := vmax[(i + 1) % n]
			vmax[i] = minf(vmax[i], sqrt(nx * nx + 2.0 * 15.0 * STEP))

## Nächster Streckenindex, Suche ausgehend von einem bekannten Index.
func nearest(p: Vector3, hint: int) -> int:
	var best := hint
	var bd := INF
	for k in range(-8, 13):
		var i := posmod(hint + k, n)
		var d := C[i].distance_squared_to(p)
		if d < bd:
			bd = d
			best = i
	return best

func lateral(p: Vector3, i: int) -> float:
	return (p - C[i]).dot(N[i])

func point(i: int, off: float, y := 0.0) -> Vector3:
	return C[i] + N[i] * off + Vector3(0, y, 0)

# ------------------------------------------------------------------ Aufbau
func build(progress: Callable) -> void:
	await progress.call(0.1, "Straße wird asphaltiert …")
	_build_road()
	await progress.call(0.25, "Wahrzeichen werden aufgestellt …")
	_build_landmarks()
	if tower_count > 0:
		await progress.call(0.33, "Wolkenkratzer wachsen in den Himmel …")
		_build_towers()
	await progress.call(0.4, "Häuser werden gebaut …")
	_build_city()
	await progress.call(0.7, "Bäume werden gepflanzt …")
	_build_trees()
	_build_lamps()
	await progress.call(0.85, "Licht wird eingestellt …")
	_build_probes()

func _mi(mesh: Mesh, shadow := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

func _build_road() -> void:
	var road := lib.get_mat("road") as ShaderMaterial
	road.set_shader_parameter("half_width", hw)
	var curb := lib.get_mat("curb") as ShaderMaterial
	curb.set_shader_parameter("col_a", Color(data.curb[0]))
	curb.set_shader_parameter("col_b", Color(data.curb[1]))
	var ground := PlaneMesh.new()
	ground.size = Vector2(7000, 7000)
	ground.material = _ground_mat()
	var g := _mi(ground, false)
	g.position = C[0] + Vector3(300, -0.06, -200)
	# in Abschnitten, damit Lichter und Sonden je Objekt begrenzt bleiben
	var seg := 16
	var i0 := 0
	while i0 < n:
		var cnt := mini(seg, n - i0) + 1
		var flat := MeshBuilder.new()
		var wall := MeshBuilder.new()
		var vs := PackedFloat32Array()
		var ids := PackedInt32Array()
		for k in cnt:
			ids.append((i0 + k) % n)
			vs.append((i0 + k) * length / n)
		var at := func(off: Callable, y: float) -> PackedVector3Array:
			var r := PackedVector3Array()
			for i in ids:
				r.append(point(i, off.call(i), y))
			return r
		var edge := func(i: int) -> float: return W[i] + 0.05
		flat.strip("road", at.call(func(i: int) -> float: return -edge.call(i), 0.08), at.call(edge, 0.08), -(hw + 2.3), hw + 2.3, vs, false)
		for s in [-1.0, 1.0]:
			var w0 := func(i: int) -> float: return s * W[i]
			var w1 := func(i: int) -> float: return s * (W[i] + WALL_T)
			var a0: PackedVector3Array = at.call(w0, 0.05)
			var a1: PackedVector3Array = at.call(w0, 1.0)
			var b0: PackedVector3Array = at.call(w1, 0.05)
			var b1: PackedVector3Array = at.call(w1, 1.0)
			# Gehweg
			var s1 := func(i: int) -> float: return s * (W[i] + 7.0)
			var sw: PackedVector3Array = at.call(s1, 0.2)
			var si: PackedVector3Array = at.call(w1, 0.2)
			var so: PackedVector3Array = at.call(s1, -0.05)
			if s < 0:
				flat.strip("@pave", sw, si, 0, 6.6, vs, false)
				flat.strip("concrete_dark", so, sw, 0, 0.25, vs, false)
			else:
				flat.strip("@pave", si, sw, 0, 6.6, vs, false)
				flat.strip("concrete_dark", sw, so, 0, 0.25, vs, false)
			for k in cnt - 1:
				var u0 := vs[k] / 4.0
				var u1 := vs[k + 1] / 4.0
				var row := int((i0 + k) / 4) * 7 % 4
				var bn := int(vs[k] / 16.0) % 3 != 2 # Werbebande oder blanker Beton
				var l0 := (i0 + k) % 4 / 4.0
				var l1 := l0 + 0.25
				var ra := row / 4.0
				var P := [a0[k], a0[k + 1], a1[k + 1], a1[k], b0[k], b0[k + 1], b1[k + 1], b1[k]]
				if s > 0:
					wall.quad("banner" if bn else "barrier", P[0], P[1], P[2], P[3], Vector2(l0, ra + 0.245) if bn else Vector2(u0 * 4, 1), Vector2(l1, ra + 0.245) if bn else Vector2(u1 * 4, 1), Vector2(l1, ra + 0.005) if bn else Vector2(u1 * 4, 0), Vector2(l0, ra + 0.005) if bn else Vector2(u0 * 4, 0))
					wall.quad("barrier", P[3], P[2], P[6], P[7], Vector2(u0 * 4, 0), Vector2(u1 * 4, 0), Vector2(u1 * 4, 0.35), Vector2(u0 * 4, 0.35))
					wall.quad("barrier", P[5], P[4], P[7], P[6], Vector2(u1 * 4, 1), Vector2(u0 * 4, 1), Vector2(u0 * 4, 0), Vector2(u1 * 4, 0))
				else:
					wall.quad("banner" if bn else "barrier", P[1], P[0], P[3], P[2], Vector2(1 - l1, ra + 0.245) if bn else Vector2(u1 * 4, 1), Vector2(1 - l0, ra + 0.245) if bn else Vector2(u0 * 4, 1), Vector2(1 - l0, ra + 0.005) if bn else Vector2(u0 * 4, 0), Vector2(1 - l1, ra + 0.005) if bn else Vector2(u1 * 4, 0))
					wall.quad("barrier", P[2], P[3], P[7], P[6], Vector2(u1 * 4, 0), Vector2(u0 * 4, 0), Vector2(u0 * 4, 0.35), Vector2(u1 * 4, 0.35))
					wall.quad("barrier", P[4], P[5], P[6], P[7], Vector2(u0 * 4, 1), Vector2(u1 * 4, 1), Vector2(u1 * 4, 0), Vector2(u0 * 4, 0))
				var i: int = ids[k]
				var i2: int = ids[k + 1]
				# Kurvenrand
				if absf(K[i]) > 0.008 or absf(K[i2]) > 0.008:
					var c0 := point(i, s * hw, 0.10)
					var c1 := point(i2, s * hw, 0.10)
					var d0 := point(i, s * (hw + 1.1), 0.15)
					var d1 := point(i2, s * (hw + 1.1), 0.15)
					if s > 0:
						flat.quad("curb", c0, d0, d1, c1, Vector2(0, vs[k]), Vector2(1, vs[k]), Vector2(1, vs[k + 1]), Vector2(0, vs[k + 1]))
					else:
						flat.quad("curb", d0, c0, c1, d1, Vector2(1, vs[k]), Vector2(0, vs[k]), Vector2(0, vs[k + 1]), Vector2(1, vs[k + 1]))
				# Fangzaun außen in Kurven
				if K[i] * s < -0.006 or (absf(vs[k] - 20.0) < 60.0):
					var f0 := point(i, s * (W[i] + 0.2), 1.0)
					var f1 := point(i2, s * (W[i2] + 0.2), 1.0)
					var up := Vector3(0, 2.6, 0)
					wall.quad("fence", f0, f1, f1 + up - N[i2] * s * 0.3, f0 + up - N[i] * s * 0.3, Vector2(0, 1), Vector2(1.5, 1), Vector2(1.5, 0), Vector2(0, 0))
					wall.box("pole", f0, N[i], D[i], 0.07, 0.07, 2.6, 1, 1)
			flat.v.keys()
		if flat.v.has("@pave"):
			for d in [flat.v, flat.n, flat.t, flat.uv, flat.c, flat.ix]:
				d[data.pave] = d["@pave"]
				d.erase("@pave")
		_mi(flat.build(lib), false)
		_mi(wall.build(lib))
		i0 += seg
	var gan := (load("res://assets/models/gantry.glb") as PackedScene).instantiate() as Node3D
	lib.dress(gan)
	add_child(gan)
	_orient(gan, 5)

func _extent() -> float:
	return 430.0 if tower_count > 0 else 170.0 if _detail > 0 else 90.0

func _ground_mat() -> ShaderMaterial:
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/ground.gdshader")
	var t: String = data.ground_tex
	gm.set_shader_parameter("land_c", lib.tex(t + "_c.jpg"))
	gm.set_shader_parameter("land_n", lib.tex(t + "_n.jpg"))
	gm.set_shader_parameter("asphalt_c", lib.tex("asphalt_c.jpg"))
	gm.set_shader_parameter("grass_c", lib.tex("grass_c.jpg"))
	gm.set_shader_parameter("noise", lib.tex("noise.png"))
	gm.set_shader_parameter("land_tint", Color(0.72, 0.66, 0.58) if t == "soil" else Color(0.7, 0.76, 0.6))
	gm.set_shader_parameter("scrub", Color(0.38, 0.38, 0.25) if t == "soil" else Color(0.16, 0.27, 0.11))
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in C:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	gm.set_shader_parameter("lo", lo - Vector2.ONE * _extent())
	gm.set_shader_parameter("hi", hi + Vector2.ONE * _extent())
	return gm

func _orient(node: Node3D, i: int) -> void:
	node.position = C[i]
	node.rotation.y = atan2(-D[i].x, -D[i].z)

func _build_landmarks() -> void:
	for l in data.landmarks:
		var s := (load("res://assets/models/%s.glb" % l.model) as PackedScene).instantiate() as Node3D
		lib.dress(s)
		add_child(s)
		s.position = _lp(l)
		s.rotation.y = deg_to_rad(l.rot)
		if l.model == "brandenburg":
			s.scale = Vector3.ONE * 1.25
		if l.model == "riesenrad":
			wheel = s.get_node("Wheel")
			var cab := s.get_node("Cabin") as MeshInstance3D
			for k in 15:
				var c2 := cab.duplicate() as MeshInstance3D
				s.add_child(c2)
				cabins.append(c2)
			cab.visible = false
			_spin_wheel(0.0)
		if l.has("plaza"):
			var mb := MeshBuilder.new()
			var c := _lp(l)
			var R: float = l.clear
			for k in 48:
				var a := TAU * k / 48.0
				var b := TAU * (k + 1) / 48.0
				var pa := c + Vector3(cos(a), 0, -sin(a)) * R + Vector3(0, 0.0, 0)
				var pb := c + Vector3(cos(b), 0, -sin(b)) * R + Vector3(0, 0.0, 0)
				mb.quad(l.plaza, c, pa, pb, c, Vector2(c.x, c.z), Vector2(pa.x, pa.z), Vector2(pb.x, pb.z), Vector2(c.x, c.z))
			_mi(mb.build(lib), false)
	if data.mountains != "":
		var m := (load("res://assets/models/%s.glb" % data.mountains) as PackedScene).instantiate() as Node3D
		lib.dress(m)
		for ch in m.get_children():
			if ch is MeshInstance3D:
				ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		m.position = Vector3(330, 0, -200)

func _spin_wheel(a: float) -> void:
	wheel.rotation.z = a
	for k in cabins.size():
		var t := a + TAU * k / cabins.size()
		cabins[k].position = wheel.position + Vector3(cos(t), sin(t), 0) * 30.0

# ------------------------------------------------------------------ Hochhäuser
func _build_towers() -> void:
	var tries := 0
	while towers.size() < tower_count and tries < 3000:
		tries += 1
		var i := rng.randi() % n
		var s := 1.0 if rng.randf() < 0.5 else -1.0
		var c := point(i, s * rng.randf_range(34.0, 120.0))
		var gap := 125.0 if tries < 1500 else 90.0
		var ok := true
		for t in towers:
			if c.distance_to(t.pos) < gap:
				ok = false
		var ax: Vector2 = Vector2(D[i].x, D[i].z)
		if not ok or not _free(Vector2(c.x, c.z), ax, 31.0, 31.0):
			continue
		_tower(c, Vector3(ax.x, 0, ax.y), towers.size())

func _tower(c: Vector3, ax: Vector3, k: int) -> void:
	var mb := MeshBuilder.new()
	var az := ax.cross(Vector3.UP)
	var m: String = ["f_tow_a", "f_tow_b", "f_tow_c"][k % 3]
	var floors := rng.randi_range(16, 28)
	var h := floors * 3.6
	var w := 25.6
	mb.box("concrete", c - Vector3(0, 0.1, 0), ax, az, 31, 31, 0.5, 1, 1, Color.WHITE, "concrete")
	mb.box("c_dark", c, ax, az, w - 2.0, w - 2.0, 5.2, 1, 1)
	for q in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		for e in [0.33, 1.0]:
			mb.box("steel", c + ax * q.x * (w * 0.5 - 0.6) * e + az * q.y * (w * 0.5 - 0.6), ax, az, 0.9, 0.9, 5.4, 1, 1)
			mb.box("steel", c + ax * q.x * (w * 0.5 - 0.6) + az * q.y * (w * 0.5 - 0.6) * e, ax, az, 0.9, 0.9, 5.4, 1, 1)
	var body := c + Vector3(0, 5.2, 0)
	mb.box(m, body, ax, az, w, w, h, 1 / 12.8, 1 / 28.8)
	if k % 3 == 1: # Lisenen geben Tiefe
		for q in 5:
			for s in [-1.0, 1.0]:
				var o: float = (q - 2) * 6.4 * 0.98
				mb.box("steel", body + ax * o + az * s * (w * 0.5 + 0.25), ax, az, 0.35, 0.6, h, 1, 1)
				mb.box("steel", body + az * o + ax * s * (w * 0.5 + 0.25), ax, az, 0.6, 0.35, h, 1, 1)
	var top := body + Vector3(0, h, 0)
	mb.box("metal", top, ax, az, w + 0.8, w + 0.8, 1.2, 0.5, 0.5, Color.WHITE, "roof_flat")
	var deck := top + Vector3(0, 1.2, 0)
	mb.box("concrete_dark", deck, ax, az, 21, 21, 0.9, 1, 1)
	var y := deck + Vector3(0, 0.9, 0)
	var x2 := ax * 10.5
	var z2 := az * 10.5
	mb.quad("pad", y - x2 + z2, y + x2 + z2, y + x2 - z2, y - x2 - z2, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	for q in 4: # Technik in den Ecken
		var cx := ax * (1.0 if q % 2 == 0 else -1.0) * 11.7 + az * (1.0 if q < 2 else -1.0) * 11.7
		mb.box("metal", deck + cx, ax, az, 1.5, 1.5, 1.1, 0.5, 0.5, Color.WHITE, "metal")
	for q in 16:
		var a := TAU * q / 16.0
		mb.box("lamp_green", y + (ax * cos(a) + az * sin(a)) * 9.9, ax, az, 0.22, 0.22, 0.14, 1, 1, Color.WHITE, "lamp_green")
	_mi(mb.build(lib))
	_boxes[-1].append(y.y)
	towers.append({"pos": c, "top": y.y, "ax": ax, "az": az, "w": w, "roof": top.y})

## Alle Häuser mit Höhe in ein Raster einsortieren (für den Hubschrauber).
func index_boxes() -> void:
	for b in _boxes:
		if b.size() < 7:
			continue
		var r: float = b[5] + 6.0
		for gx in range(floori((b[0].x - r) / 40.0), floori((b[0].x + r) / 40.0) + 1):
			for gz in range(floori((b[0].y - r) / 40.0), floori((b[0].y + r) / 40.0) + 1):
				var key := Vector2i(gx, gz)
				if not _box_grid.has(key):
					_box_grid[key] = []
				_box_grid[key].append(b)

func boxes_at(p: Vector3) -> Array:
	return _box_grid.get(Vector2i(floori(p.x / 40.0), floori(p.z / 40.0)), [])

## Höchstes Dach an dieser Stelle (0 = Straße).
func height_at(p: Vector3, grow := 0.0) -> float:
	var h := 0.0
	for b in boxes_at(p):
		var q := Vector2(p.x, p.z) - (b[0] as Vector2)
		if absf(q.dot(b[1])) < b[3] * 0.5 + grow and absf(q.dot(b[2])) < b[4] * 0.5 + grow:
			h = maxf(h, b[6])
	return h

# ------------------------------------------------------------------ Häuser
func _free(c: Vector2, ax: Vector2, w: float, d: float) -> bool:
	var ay := Vector2(-ax.y, ax.x)
	var r := Vector2(w, d).length() * 0.5
	for l in data.landmarks:
		if c.distance_to(Vector2(l.pos[0], -l.pos[1])) < float(l.clear) + minf(w, d) * 0.5:
			return false
	for i in range(0, n, 2):
		var p := Vector2(C[i].x, C[i].z) - c
		if p.length_squared() > 2500.0:
			continue
		var m := W[i] + 7.0
		if absf(p.dot(ax)) < w * 0.5 + m * 0.98 and absf(p.dot(ay)) < d * 0.5 + m * 0.98:
			# genauer: Abstand Punkt-Rechteck
			var q := Vector2(maxf(0, absf(p.dot(ax)) - w * 0.5), maxf(0, absf(p.dot(ay)) - d * 0.5))
			if q.length() < m:
				return false
	for b in _boxes:
		if c.distance_to(b[0]) > r + b[5]:
			continue
		var sep := false
		for e: Vector2 in [ax, ay, b[1], b[2]]:
			var dist: float = absf((b[0] - c).dot(e))
			var ra: float = absf(ax.dot(e)) * w * 0.5 + absf(ay.dot(e)) * d * 0.5
			var rb: float = absf(b[1].dot(e)) * b[3] * 0.5 + absf(b[2].dot(e)) * b[4] * 0.5
			if dist > ra + rb - 0.15:
				sep = true
				break
		if not sep:
			return false
	_boxes.append([c, ax, ay, w, d, r])
	return true

func _build_city() -> void:
	var cells := {}
	# Erste Reihe: Häuserzeile entlang der Strecke
	for s in [-1.0, 1.0]:
		var i := 0.0
		while i < n - 2:
			var bays := rng.randi_range(5, 9)
			var w := bays * 3.2
			var idx := int(i + w / STEP * 0.5) % n
			var placed := false
			for push in [0.0, 1.5, 4.0]:
				var d := 15.0
				var c := point(idx, s * (W[idx] + 7.3 + push + d * 0.5))
				var ax: Vector2 = Vector2(D[idx].x, D[idx].z) * -s
				if _free(Vector2(c.x, c.z), ax, w, d):
					_house(cells, c, ax, w, d, rng.randi_range(data.floors[0], data.floors[1]), true)
					placed = true
					break
			i += (w + (0.0 if rng.randf() < 0.8 else 5.0)) / STEP if placed else 2.0
	# Dahinter: Stadtblöcke bis in den Dunst
	var lo := Vector2(INF, INF)
	var hi := -lo
	for p in C:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	var ext := _extent()
	var gx := lo.x - ext
	while gx < hi.x + ext:
		var gz := lo.y - ext
		while gz < hi.y + ext:
			var w := rng.randi_range(5, 9) * 3.2
			var d := rng.randi_range(4, 6) * 3.2
			var ang := rng.randf_range(-0.12, 0.12) + (PI / 2 if rng.randf() < 0.5 else 0.0)
			var c := Vector2(gx + rng.randf_range(-6, 6), gz + rng.randf_range(-6, 6))
			if _free(c, Vector2.from_angle(ang), w, d):
				_gaps.append(Vector3(gx + 18.0, 0, gz + 18.0))
				_house(cells, Vector3(c.x, 0, c.y), Vector2.from_angle(ang), w, d, rng.randi_range(data.floors[0], data.floors[1]) + rng.randi_range(0, 3 if data.roof != "mansard" else 1), false)
			gz += 36.0
		gx += 36.0
	for k in cells:
		var mi := _mi(cells[k].build(lib))
		mi.visibility_range_end = 2200.0 if tower_count > 0 else 900.0

func _house(cells: Dictionary, c: Vector3, ax2: Vector2, w: float, d: float, floors: int, front: bool) -> void:
	var key := Vector2i(floori(c.x / 120.0), floori(c.z / 120.0))
	if not cells.has(key):
		cells[key] = MeshBuilder.new()
	var mb: MeshBuilder = cells[key]
	var ax := Vector3(ax2.x, 0, ax2.y)
	var az := ax.cross(Vector3.UP)
	var fi: int = rng.randi() % data.facades.size()
	var fac: String = "f_" + data.facades[fi]
	var v := rng.randf_range(0.82, 1.1)
	var tint := Color(v * rng.randf_range(0.95, 1.05), v, v * rng.randf_range(0.93, 1.04))
	var gh := 4.4
	var h := floors * 3.3
	_boxes[-1].append(gh + h + (4.0 if data.roof == "mansard" or data.roof == "mixed" else 1.4))
	var o := c - Vector3(0, 0.1, 0)
	var u_off := rng.randi() % 4 * 0.25
	var v_off := rng.randi() % 4 * 0.25
	var x := ax * w * 0.5
	var z := az * d * 0.5
	var p := [o - x + z, o + x + z, o + x - z, o - x - z]
	for k in 4:
		var a: Vector3 = p[k]
		var b: Vector3 = p[(k + 1) % 4]
		var ln := w if k % 2 == 0 else d
		var g := Vector3(0, gh, 0)
		var t := Vector3(0, gh + h, 0)
		mb.quad("f_" + data.ground, a, b, b + g, a + g, Vector2(u_off, 1), Vector2(u_off + ln / 25.6, 1), Vector2(u_off + ln / 25.6, 0), Vector2(u_off, 0), tint)
		mb.quad(fac, a + g, b + g, b + t, a + t, Vector2(u_off, v_off), Vector2(u_off + ln / 12.8, v_off), Vector2(u_off + ln / 12.8, v_off - h / 13.2), Vector2(u_off, v_off - h / 13.2), tint)
	var top := o + Vector3(0, gh + h, 0)
	var roof: String = data.roof
	if roof == "mixed":
		roof = "mansard" if fi == 0 else "flat"
	if roof == "mansard":
		mb.box("trim", top, ax, az, w + 0.9, d + 0.9, 0.55, 1, 1, tint, "trim")
		var rt := top + Vector3(0, 0.55, 0)
		var rh := 3.4
		var ins := 2.1
		var rm := "roof_slate" if rng.randf() < 0.6 else "roof_red"
		var q := [rt - x + z, rt + x + z, rt + x - z, rt - x - z]
		var ix2 := ax * (w * 0.5 - ins)
		var iz := az * (d * 0.5 - ins)
		var uu := Vector3(0, rh, 0)
		var r := [rt - ix2 + iz + uu, rt + ix2 + iz + uu, rt + ix2 - iz + uu, rt - ix2 - iz + uu]
		for k in 4:
			var ln := (w if k % 2 == 0 else d) / 2.0
			mb.quad(rm, q[k], q[(k + 1) % 4], r[(k + 1) % 4], r[k], Vector2(0, 2), Vector2(ln, 2), Vector2(ln - 1, 0), Vector2(1, 0))
		mb.quad("roof_flat", r[0], r[1], r[2], r[3], Vector2(0, d) * 0.4, Vector2(w, d) * 0.4, Vector2(w, 0) * 0.4, Vector2.ZERO)
		if front or _detail > 1:
			var cntd := int(w / 3.2)
			for k in cntd: # Gauben
				for sd in [-1.0, 1.0]:
					var g0: Vector3 = rt + ax * ((k + 0.5) * 3.2 - w * 0.5) + az * sd * (d * 0.5 - 1.3)
					mb.box("trim", g0 + Vector3(0, 0.5, 0), ax, az, 1.35, 1.7, 1.9, 1, 1, tint, "roof")
					var fw: Vector3 = ax * 0.45 * sd
					var fo: Vector3 = g0 + az * sd * 0.87 + Vector3(0, 0.85, 0)
					mb.quad("window" if rng.randf() < 0.45 else "c_dark", fo - fw, fo + fw, fo + fw + Vector3(0, 1.25, 0), fo - fw + Vector3(0, 1.25, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
			for _k in 2:
				mb.box("trim", rt + ax * rng.randf_range(-0.35, 0.35) * w + Vector3(0, rh - 0.2, 0), ax, az, 1.6, 0.8, 1.9, 1, 1, Color(0.7, 0.55, 0.5), "c_dark")
	else:
		mb.box("trim", top, ax, az, w + 0.5, d + 0.5, 0.9, 1, 1, tint, "roof_flat")
		for _k in rng.randi_range(1, 4):
			var ro: Vector3 = top + ax * rng.randf_range(-0.36, 0.36) * w + az * rng.randf_range(-0.3, 0.3) * d + Vector3(0, 0.9, 0)
			mb.box("metal" if rng.randf() < 0.6 else "trim", ro, ax, az, rng.randf_range(1.2, 3.6), rng.randf_range(1.2, 2.6), rng.randf_range(0.9, 2.4), 0.5, 0.5, Color.WHITE, "metal")

# ------------------------------------------------------------------ Bäume und Laternen
func _clear_of_landmark(p: Vector3, f: float) -> bool:
	for l in data.landmarks:
		if p.distance_to(_lp(l)) < float(l.clear) * f:
			return false
	return true

func _build_trees() -> void:
	var near := {}
	var total := 0.0
	var gap := [26.0, 17.0, 12.0][_detail] as float
	for s in [-1.0, 1.0]:
		total = rng.randf() * gap
		while total < length:
			var i := int(total / length * n) % n
			var p := point(i, s * (W[i] + 3.6), 0.15)
			if _clear_of_landmark(p, 0.75) and absf(total - 20.0) > 14.0:
				_put_tree(near, p, rng.randf_range(0.8, 1.12))
			total += gap * rng.randf_range(0.85, 1.25)
	for l in data.landmarks: # Bäume am Rand der Plätze
		if not l.has("plaza"):
			continue
		for k in 26:
			var a := TAU * k / 26.0
			var p: Vector3 = _lp(l) + Vector3(cos(a), 0, sin(a)) * (float(l.clear) - 5.0)
			if _road_dist(p) > 15.0:
				_put_tree(near, p, rng.randf_range(0.8, 1.1))
	index_boxes()
	for g in _gaps: # Höfe und Nebenstraßen
		if rng.randf() < [0.2, 0.55, 0.8][_detail] and height_at(g, 2.5) == 0.0 and _road_dist(g) > 20.0:
			_put_tree(near, g, rng.randf_range(0.75, 1.1))
	for key in near:
		var kind: String = key[1]
		for lod in 2:
			var scene := (load("res://assets/models/%s.glb" % (kind + ("_lo" if lod == 1 else ""))) as PackedScene).instantiate()
			var xs: Array = near[key]
			for ch in scene.get_children():
				if not ch is MeshInstance3D:
					continue
				var mesh: ArrayMesh = ch.mesh.duplicate()
				for q in mesh.get_surface_count():
					mesh.surface_set_material(q, lib.get_mat(ch.mesh.surface_get_material(q).resource_name))
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = mesh
				mm.instance_count = xs.size()
				for q in xs.size():
					mm.set_instance_transform(q, xs[q])
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				var far := [50.0, 75.0, 110.0][_detail] as float
				if lod == 0:
					mi.visibility_range_end = far
				else:
					mi.visibility_range_begin = far
					mi.visibility_range_end = 900.0 if tower_count > 0 else 650.0
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
			scene.free()

func _road_dist(p: Vector3) -> float:
	var b := INF
	for i in range(0, n, 2):
		b = minf(b, C[i].distance_to(p))
	return b

func _put_tree(dict: Dictionary, p: Vector3, s: float) -> void:
	var kind: String = data.tree[rng.randi() % data.tree.size()]
	var key := [Vector2i(floori(p.x / 70.0), floori(p.z / 70.0)), kind]
	if not dict.has(key):
		dict[key] = []
	dict[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), p))

func _build_lamps() -> void:
	var xf: Array[Transform3D] = []
	var k := 0
	var total := 8.0
	while total < length - 10.0:
		var i := int(total / length * n) % n
		var s := 1.0 if k % 2 == 0 else -1.0
		var p := point(i, s * (W[i] + 0.75), 0.15)
		if _clear_of_landmark(p, 0.45):
			var inward := -N[i] * s
			xf.append(Transform3D(Basis(inward, Vector3.UP, inward.cross(Vector3.UP)), p))
			lamps.append(p + inward * 2.75 + Vector3(0, 9.3, 0))
		total += 27.0
		k += 1
	var sc := (load("res://assets/models/lamp.glb") as PackedScene).instantiate()
	for ch in sc.get_children():
		if ch is MeshInstance3D:
			var mesh: ArrayMesh = ch.mesh.duplicate()
			for q in mesh.get_surface_count():
				mesh.surface_set_material(q, lib.get_mat(ch.mesh.surface_get_material(q).resource_name))
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = xf.size()
			for q in xf.size():
				mm.set_instance_transform(q, xf[q])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
	sc.free()
	if not lib.night:
		return
	# Lichtkegel auf der Straße (weit) und echte Lichter (nah)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(1.0, 0.72, 0.42) * 0.3)
	gr.set_color(1, Color(0, 0, 0))
	gr.add_point(0.45, Color(1.0, 0.7, 0.4) * 0.11)
	gt.gradient = gr
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gm.albedo_texture = gt
	gm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	gm.distance_fade_min_distance = 45.0
	gm.distance_fade_max_distance = 75.0
	var qm := PlaneMesh.new()
	qm.size = Vector2(24, 24)
	qm.material = gm
	var m2 := MultiMesh.new()
	m2.transform_format = MultiMesh.TRANSFORM_3D
	m2.mesh = qm
	m2.instance_count = lamps.size()
	for q in lamps.size():
		m2.set_instance_transform(q, Transform3D(Basis(), Vector3(lamps[q].x, 0.14, lamps[q].z)))
	var mi2 := MultiMeshInstance3D.new()
	mi2.multimesh = m2
	mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi2)
	for q in 7:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.78, 0.52)
		l.light_energy = 30.0
		l.spot_range = 24.0
		l.spot_angle = 64.0
		l.spot_attenuation = 0.9
		l.light_specular = 0.7
		l.rotation.x = -PI / 2
		add_child(l)
		lamp_pool.append(l)

func _build_probes() -> void:
	if _detail == 0:
		return
	var cnt := 16
	for k in cnt:
		var i := int(float(k) / cnt * n)
		var p := ReflectionProbe.new()
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.size = Vector3(length / cnt * 1.25, 60, length / cnt * 1.25)
		p.position = C[i] + Vector3(0, 2.5, 0)
		p.origin_offset = Vector3.ZERO
		p.max_distance = 400.0
		p.enable_shadows = false
		p.cull_mask = 1
		p.intensity = 1.0
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		add_child(p)
		probes.append(p)

func tick(dt: float, focus: Vector3, dir: Vector3) -> void:
	if wheel:
		_spin_wheel(wheel.rotation.z + dt * 0.05)
	if lamp_pool.is_empty():
		return
	var f := focus + dir * 22.0
	var order := lamps.duplicate()
	order.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(f) < b.distance_squared_to(f))
	for k in lamp_pool.size():
		lamp_pool[k].position = order[k]
		var ds := order[k].distance_to(f) as float
		lamp_pool[k].light_energy = 30.0 * clampf((95.0 - ds) / 25.0, 0.0, 1.0)
