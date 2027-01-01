class_name WorldBuilder
extends RefCounted

## Baut realistische 3D-Hauptstadt-Welten aus den gemeinsamen JSON-Strecken (tracks/*.json).

static func load_track_json(track_id: String) -> Dictionary:
	var path := ProjectSettings.globalize_path("res://../tracks/%s.json" % track_id)
	if not FileAccess.file_exists(path):
		path = ProjectSettings.globalize_path("res://../tracks/tehran.json")
	var txt := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(txt)
	if typeof(data) == TYPE_DICTIONARY:
		return data
	return {"id": "tehran", "name": "Teheran", "road_width": 16, "waypoints": [[0, 0], [0, 65], [60, 145], [140, 80], [95, -20], [5, -25]]}

static func sample_closed_spline(waypoints: Array, samples_per_seg: int = 10) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for wp in waypoints:
		pts.append(Vector2(float(wp[0]), float(wp[1])))
	var n := pts.size()
	var out: Array[Vector2] = []
	if n < 3:
		return pts
	for i in range(n):
		var p0 := pts[(i - 1 + n) % n]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var p3 := pts[(i + 2) % n]
		for s in range(samples_per_seg):
			var t := float(s) / float(samples_per_seg)
			var t2 := t * t
			var t3 := t2 * t
			var p := 0.5 * (
				(2.0 * p1)
				+ (-p0 + p2) * t
				+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			out.append(p)
	return out

static func build_world(root: Node3D, track_data: Dictionary, day_time: String) -> Dictionary:
	var is_night := day_time == "night"
	var road_width := float(track_data.get("road_width", 16.0))
	var centerline := sample_closed_spline(track_data.get("waypoints", []), 10)

	# Boden mit prozeduraler PBR-Textur
	var ground_col := Color.from_string(str(track_data.get("ground_color", "#c2a878")), Color(0.76, 0.66, 0.47))
	var ground_mesh := PlaneMesh.new()
	ground_mesh.size = Vector2(960, 960)
	var ground := MeshInstance3D.new()
	ground.mesh = ground_mesh
	ground.position = Vector3(65, 0, 55)
	ground.material_override = MaterialFactory.make_ground_material(ground_col)
	root.add_child(ground)

	# Materialien für Straße, Curbs, Bürgersteig & Laternen
	var asphalt_mat := MaterialFactory.make_asphalt_material()
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(0.95, 0.95, 0.93)
	var sidewalk_mat := StandardMaterial3D.new()
	sidewalk_mat.albedo_color = Color(0.74, 0.72, 0.68)
	sidewalk_mat.roughness = 0.92
	var curb_colors: Array = track_data.get("curb_colors", ["#e53935", "#f5f5f5"])
	var curb_mat_a := StandardMaterial3D.new()
	curb_mat_a.albedo_color = Color.from_string(str(curb_colors[0]), Color.RED)
	var curb_mat_b := StandardMaterial3D.new()
	curb_mat_b.albedo_color = Color.from_string(str(curb_colors[1]), Color.WHITE)
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.28, 0.30, 0.34)
	pole_mat.metallic = 0.7
	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.95, 0.72) if is_night else Color(0.88, 0.90, 0.92)
	bulb_mat.emission_enabled = is_night
	bulb_mat.emission = Color(1.0, 0.88, 0.55)
	bulb_mat.emission_energy_multiplier = 4.5

	var n := centerline.size()
	for i in range(n):
		var p1 := centerline[i]
		var p2 := centerline[(i + 1) % n]
		var d := p2 - p1
		var seg_len := d.length()
		if seg_len < 0.05:
			continue
		var mid := (p1 + p2) * 0.5
		var yaw := atan2(d.x, d.y)
		var normal := Vector2(d.y / seg_len, -d.x / seg_len)

		# Asphalt
		_box(root, Vector3(road_width, 0.10, seg_len + 1.2), Vector3(mid.x, 0.05, mid.y), Vector3(0, yaw, 0), asphalt_mat)
		# Gestrichelte Mittellinie
		if i % 2 == 0:
			_box(root, Vector3(0.32, 0.12, seg_len * 0.55), Vector3(mid.x, 0.06, mid.y), Vector3(0, yaw, 0), line_mat)
		# Curbs & Gehweg
		var cmat := curb_mat_a if i % 2 == 0 else curb_mat_b
		for side in [-1.0, 1.0]:
			var off := side * (road_width * 0.5 + 0.55)
			_box(root, Vector3(1.1, 0.24, seg_len + 0.8), Vector3(mid.x + normal.x * off, 0.12, mid.y + normal.y * off), Vector3(0, yaw, 0), cmat)
			var sw_off := side * (road_width * 0.5 + 2.6)
			_box(root, Vector3(3.0, 0.20, seg_len + 0.8), Vector3(mid.x + normal.x * sw_off, 0.10, mid.y + normal.y * sw_off), Vector3(0, yaw, 0), sidewalk_mat)

		# Straßenlaternen
		if i % 4 == 0:
			for side in [-1.0, 1.0]:
				var l_off := side * (road_width * 0.5 + 3.4)
				var lx := mid.x + normal.x * l_off
				var lz := mid.y + normal.y * l_off
				_box(root, Vector3(0.24, 6.4, 0.24), Vector3(lx, 3.2, lz), Vector3.ZERO, pole_mat)
				_sphere(root, 0.42, Vector3(lx, 6.5, lz), bulb_mat)
				if is_night and i % 8 == 0:
					var lamp := OmniLight3D.new()
					lamp.position = Vector3(lx, 6.0, lz)
					lamp.light_color = Color(1.0, 0.86, 0.58)
					lamp.omni_range = 24.0
					lamp.light_energy = 2.6
					root.add_child(lamp)

	# Start/Ziel-Bogen
	var s0 := centerline[0]
	var s1 := centerline[1]
	var syaw := atan2(s1.x - s0.x, s1.y - s0.y)
	var gate := Node3D.new()
	gate.position = Vector3(s0.x, 0, s0.y)
	gate.rotation.y = syaw
	root.add_child(gate)
	for side in [-1.0, 1.0]:
		_box(gate, Vector3(0.95, 9.2, 0.95), Vector3(side * (road_width * 0.5 + 0.8), 4.6, 0), Vector3.ZERO, line_mat)
	var banner_mat := StandardMaterial3D.new()
	banner_mat.albedo_color = Color(0.88, 0.20, 0.18)
	_box(gate, Vector3(road_width + 2.6, 1.9, 1.1), Vector3(0, 8.9, 0), Vector3.ZERO, banner_mat)
	_box(gate, Vector3(road_width, 0.14, 2.2), Vector3(0, 0.08, 0), Vector3.ZERO, line_mat)

	# Wahrzeichen (Teheran: Azadi- & Milad-Turm, Wien, Berlin)
	var landmarks: Array = track_data.get("landmarks", [])
	for lm in landmarks:
		var ltype := str(lm.get("type", ""))
		var pos_arr: Array = lm.get("pos", [0, 0])
		var lx := float(pos_arr[0])
		var lz := float(pos_arr[1])
		var lscale := float(lm.get("scale", 1.0))
		var holder := Node3D.new()
		holder.position = Vector3(lx, 0, lz)
		holder.scale = Vector3.ONE * lscale
		holder.rotation_degrees.y = float(lm.get("rotation_y", 0.0))
		root.add_child(holder)

		if ltype == "azadi_tower":
			_build_azadi_tower(holder, is_night)
		elif ltype == "milad_tower":
			_build_milad_tower(holder, is_night)
		elif ltype == "stephansdom":
			_build_stephansdom(holder)
		elif ltype == "riesenrad":
			_build_riesenrad(holder)
		elif ltype == "brandenburg_gate":
			_build_brandenburg_gate(holder)
		elif ltype == "tv_tower":
			_build_tv_tower(holder, is_night)

	# Gebirgs-Kulisse (Alborz-Gebirge in Teheran mit Schneekuppen!)
	var mcfg: Dictionary = track_data.get("mountains", {})
	if bool(mcfg.get("enabled", false)):
		var dist := float(mcfg.get("distance", 260.0))
		var hmin := float(mcfg.get("height_min", 45.0))
		var hmax := float(mcfg.get("height_max", 95.0))
		var mcol := Color.from_string(str(mcfg.get("color", "#6b7b8c")), Color(0.42, 0.48, 0.55))
		var snow_caps := bool(mcfg.get("snow_caps", true))
		var count := int(mcfg.get("count", 18))
		var a_start := float(mcfg.get("arc_start_deg", -20.0))
		var a_end := float(mcfg.get("arc_end_deg", 200.0))
		var m_mat := StandardMaterial3D.new()
		m_mat.albedo_color = mcol
		m_mat.roughness = 0.96
		var s_mat := StandardMaterial3D.new()
		s_mat.albedo_color = Color(0.95, 0.97, 1.0)
		s_mat.roughness = 0.85

		var rng := RandomNumberGenerator.new()
		rng.seed = 2027
		for i in range(count):
			var ang := deg_to_rad(a_start + (a_end - a_start) * (float(i) / maxf(1.0, float(count - 1))))
			var mx := 65.0 + cos(ang) * dist + rng.randf_range(-18.0, 18.0)
			var mz := 55.0 + sin(ang) * dist + rng.randf_range(-18.0, 18.0)
			var mh := rng.randf_range(hmin, hmax)
			var mw := rng.randf_range(42.0, 68.0)
			_cone(root, mw, mh, Vector3(mx, mh * 0.5 - 2.0, mz), m_mat)
			if snow_caps:
				_cone(root, mw * 0.36, mh * 0.34, Vector3(mx, mh * 0.82 - 2.0, mz), s_mat)

	# Stadtgebäude mit prozeduralen Fenstern (nachts beleuchtet!) & Platanen
	var palette: Array = track_data.get("building_palette", ["#e6d8c3", "#d8c3a5", "#cfc0ad"])
	var b_mats: Array[StandardMaterial3D] = []
	for hex_c in palette:
		var bc := Color.from_string(str(hex_c), Color(0.84, 0.78, 0.70))
		b_mats.append(MaterialFactory.make_building_material(bc, is_night))

	var tree_col := Color.from_string(str(track_data.get("tree_color", "#3e6b3a")), Color(0.24, 0.42, 0.22))
	var trunk_col := Color.from_string(str(track_data.get("tree_trunk", "#6d4c41")), Color(0.43, 0.30, 0.25))
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = tree_col
	leaf_mat.roughness = 0.88
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = trunk_col

	var city_rng := RandomNumberGenerator.new()
	city_rng.seed = 42
	for _i in range(62):
		var bx := city_rng.randf_range(-70.0, 205.0)
		var bz := city_rng.randf_range(-90.0, 200.0)
		if _dist_to_track(Vector2(bx, bz), centerline) < road_width * 1.48:
			continue
		if _near_landmark(Vector2(bx, bz), landmarks, 26.0):
			continue
		var bw := city_rng.randf_range(9.0, 18.0)
		var bd := city_rng.randf_range(9.0, 18.0)
		var bh := city_rng.randf_range(12.0, 38.0)
		var bmat := b_mats[city_rng.randi() % b_mats.size()]
		_box(root, Vector3(bw, bh, bd), Vector3(bx, bh * 0.5, bz), Vector3.ZERO, bmat)

	for _t in range(54):
		var tx := city_rng.randf_range(-50.0, 190.0)
		var tz := city_rng.randf_range(-70.0, 185.0)
		var d := _dist_to_track(Vector2(tx, tz), centerline)
		if d < road_width * 0.88 or d > road_width * 2.6:
			continue
		_box(root, Vector3(0.65, 3.8, 0.65), Vector3(tx, 1.9, tz), Vector3.ZERO, trunk_mat)
		_sphere(root, 2.2, Vector3(tx, 4.9, tz), leaf_mat)

	return {"centerline": centerline, "road_width": road_width, "track_data": track_data}

static func _build_azadi_tower(holder: Node3D, is_night: bool) -> void:
	var marble := MaterialFactory.make_marble_material()
	var turquoise := StandardMaterial3D.new()
	turquoise.albedo_color = Color(0.14, 0.56, 0.59)
	turquoise.roughness = 0.28
	if is_night:
		turquoise.emission_enabled = true
		turquoise.emission = Color(0.2, 0.72, 0.76)
		turquoise.emission_energy_multiplier = 1.4
	var arch_dark := StandardMaterial3D.new()
	arch_dark.albedo_color = Color(0.16, 0.24, 0.34)
	for sx in [-12.8, 12.8]:
		var pier := _box(holder, Vector3(4.8, 22.5, 6.4), Vector3(sx, 11.2, 0), Vector3.ZERO, marble)
		pier.rotation_degrees.z = -11.0 if sx < 0.0 else 11.0
		_box(holder, Vector3(1.3, 8.5, 6.6), Vector3(sx * 0.72, 4.6, 0), Vector3.ZERO, arch_dark)
	_box(holder, Vector3(25.2, 5.4, 7.0), Vector3(0, 22.8, 0), Vector3.ZERO, marble)
	_box(holder, Vector3(18.5, 1.5, 7.2), Vector3(0, 23.0, 0), Vector3.ZERO, turquoise)
	_box(holder, Vector3(8.4, 14.5, 5.6), Vector3(0, 32.0, 0), Vector3.ZERO, marble)
	_box(holder, Vector3(4.8, 6.8, 4.8), Vector3(0, 41.8, 0), Vector3.ZERO, marble)

static func _build_milad_tower(holder: Node3D, is_night: bool) -> void:
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.84, 0.86, 0.88)
	concrete.roughness = 0.65
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.28, 0.54, 0.74)
	glass.metallic = 0.75
	glass.roughness = 0.14
	if is_night:
		glass.emission_enabled = true
		glass.emission = Color(0.45, 0.72, 1.0)
		glass.emission_energy_multiplier = 1.6
	_box(holder, Vector3(10.5, 8.0, 10.5), Vector3(0, 4.0, 0), Vector3.ZERO, concrete)
	_box(holder, Vector3(4.4, 90.0, 4.4), Vector3(0, 49.0, 0), Vector3.ZERO, concrete)
	var head := _sphere(holder, 9.2, Vector3(0, 93.0, 0), glass)
	head.scale = Vector3(1.15, 0.72, 1.15)
	_box(holder, Vector3(18.5, 1.6, 18.5), Vector3(0, 97.5, 0), Vector3.ZERO, concrete)
	_box(holder, Vector3(0.8, 34.0, 0.8), Vector3(0, 115.0, 0), Vector3.ZERO, concrete)
	var beacon := StandardMaterial3D.new()
	beacon.albedo_color = Color.RED
	beacon.emission_enabled = true
	beacon.emission = Color.RED
	beacon.emission_energy_multiplier = 6.0
	_sphere(holder, 0.9, Vector3(0, 132.0, 0), beacon)

static func _build_stephansdom(holder: Node3D) -> void:
	var stone := MaterialFactory.make_marble_material(Color(0.85, 0.81, 0.74))
	_box(holder, Vector3(18, 18, 30), Vector3(0, 9, 0), Vector3.ZERO, stone)
	_box(holder, Vector3(6, 42, 6), Vector3(8, 21, 6), Vector3.ZERO, stone)
	var roof := StandardMaterial3D.new()
	roof.albedo_color = Color(0.45, 0.43, 0.39)
	_cone(holder, 4.2, 26.0, Vector3(8, 54, 6), roof)

static func _build_riesenrad(holder: Node3D) -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.32, 0.32, 0.35)
	steel.metallic = 0.8
	var red := MaterialFactory.make_car_paint(Color(0.78, 0.16, 0.16))
	for i in range(12):
		var a := float(i) * TAU / 12.0
		_box(holder, Vector3(2.1, 2.1, 2.6), Vector3(cos(a) * 14.0, 22.0 + sin(a) * 14.0, 0), Vector3.ZERO, red)
	_box(holder, Vector3(28.0, 0.7, 0.7), Vector3(0, 22.0, 0), Vector3.ZERO, steel)

static func _build_brandenburg_gate(holder: Node3D) -> void:
	var sand := MaterialFactory.make_marble_material(Color(0.86, 0.78, 0.67))
	for sx in [-12.5, -7.5, 7.5, 12.5]:
		_box(holder, Vector3(2.4, 15, 5.2), Vector3(sx, 7.5, 0), Vector3.ZERO, sand)
	_box(holder, Vector3(29, 3.8, 6.2), Vector3(0, 16.5, 0), Vector3.ZERO, sand)

static func _build_tv_tower(holder: Node3D, is_night: bool) -> void:
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.82, 0.84, 0.87)
	var ball := StandardMaterial3D.new()
	ball.albedo_color = Color(0.88, 0.90, 0.94)
	ball.metallic = 0.88
	ball.roughness = 0.16
	if is_night:
		ball.emission_enabled = true
		ball.emission = Color(0.7, 0.85, 1.0)
		ball.emission_energy_multiplier = 1.0
	_box(holder, Vector3(3.6, 82, 3.6), Vector3(0, 41, 0), Vector3.ZERO, concrete)
	_sphere(holder, 6.8, Vector3(0, 74, 0), ball)
	_box(holder, Vector3(0.8, 30, 0.8), Vector3(0, 96, 0), Vector3.ZERO, concrete)

static func _dist_to_track(p: Vector2, centerline: Array[Vector2]) -> float:
	var best := 99999.0
	for i in range(0, centerline.size(), 2):
		var d := p.distance_to(centerline[i])
		if d < best:
			best = d
	return best

static func _near_landmark(p: Vector2, landmarks: Array, radius: float) -> bool:
	for lm in landmarks:
		var arr: Array = lm.get("pos", [0, 0])
		if p.distance_to(Vector2(float(arr[0]), float(arr[1]))) < radius:
			return true
	return false

static func _box(parent: Node3D, sz: Vector3, pos: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = sz
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.position = pos
	inst.rotation = rot
	inst.material_override = mat
	parent.add_child(inst)
	return inst

static func _sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)
	return inst

static func _cone(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = 0.05
	m.bottom_radius = r
	m.height = h
	var inst := MeshInstance3D.new()
	inst.mesh = m
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)
	return inst
