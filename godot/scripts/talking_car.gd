class_name TalkingCar
extends Node3D

## Realistisches 3D-Rennauto mit Clearcoat-Lack, echten Scheinwerfern,
## freundlichen Augen und einem beweglichen Mund (Live-Lip-Sync).

var car_name := "Flitzer Rot"
var speed := 0.0
var heading := 0.0
var lap := 1
var next_wp := 1
var is_ai := false
var ai_speed_factor := 0.72
var finished := false

var _body_root: Node3D
var _wheels: Array[Node3D] = []
var _pupil_l: MeshInstance3D
var _pupil_r: MeshInstance3D
var _mouth_frame: MeshInstance3D
var _mouth_cavity: MeshInstance3D
var _mouth_tongue: MeshInstance3D
var _headlights: Array[SpotLight3D] = []
var _headlight_bulbs: Array[MeshInstance3D] = []
var _brake_mats: Array[StandardMaterial3D] = []
var _boost_flame: MeshInstance3D
var _blink_timer := 2.4
var _mouth_smooth := 0.0

func setup(body_color: Color, display_name: String) -> void:
	car_name = display_name
	_body_root = Node3D.new()
	add_child(_body_root)

	var paint := MaterialFactory.make_car_paint(body_color)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.11, 0.12, 0.14)
	dark.roughness = 0.55
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.97, 0.98, 1.0)
	white.roughness = 0.25

	# Tiefer, sportlicher Hauptkörper
	_add_box(_body_root, Vector3(2.15, 0.56, 4.45), Vector3(0, 0.56, 0), paint)
	# Front-Splitter & Heckdiffusor
	_add_box(_body_root, Vector3(2.22, 0.12, 0.55), Vector3(0, 0.26, 2.05), dark)
	_add_box(_body_root, Vector3(2.20, 0.16, 0.35), Vector3(0, 0.28, -2.12), dark)
	# Rennstreifen
	_add_box(_body_root, Vector3(0.36, 0.03, 4.35), Vector3(0, 0.85, 0), white)
	# Kabine
	_add_box(_body_root, Vector3(1.76, 0.62, 2.08), Vector3(0, 1.10, -0.22), paint)
	# Heckspoiler
	_add_box(_body_root, Vector3(2.12, 0.09, 0.44), Vector3(0, 1.24, -2.02), dark)
	for sx in [-0.78, 0.78]:
		_add_box(_body_root, Vector3(0.12, 0.42, 0.22), Vector3(sx, 0.98, -1.96), dark)

	# Windschutzscheibe (Augen-Hintergrund)
	var windshield := _add_box(_body_root, Vector3(1.62, 0.48, 0.08), Vector3(0, 1.10, 0.82), white)
	windshield.rotation_degrees.x = -12.0

	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(0.12, 0.46, 0.88)
	eye_mat.roughness = 0.15
	_pupil_l = _add_sphere(_body_root, 0.16, Vector3(-0.38, 1.12, 0.89), eye_mat)
	_pupil_l.scale = Vector3(1.0, 1.1, 0.35)
	_pupil_r = _add_sphere(_body_root, 0.16, Vector3(0.38, 1.12, 0.89), eye_mat)
	_pupil_r.scale = Vector3(1.0, 1.1, 0.35)

	# Animierter sprechender Mund (Lip-Sync vorne an der Stoßstange)
	_mouth_frame = _add_box(_body_root, Vector3(1.24, 0.16, 0.09), Vector3(0, 0.44, 2.24), white)
	var cav_mat := StandardMaterial3D.new()
	cav_mat.albedo_color = Color(0.32, 0.05, 0.08)
	cav_mat.roughness = 0.8
	_mouth_cavity = _add_box(_body_root, Vector3(1.08, 0.05, 0.11), Vector3(0, 0.44, 2.25), cav_mat)
	var tongue_mat := StandardMaterial3D.new()
	tongue_mat.albedo_color = Color(0.92, 0.36, 0.56)
	_mouth_tongue = _add_box(_body_root, Vector3(0.56, 0.04, 0.12), Vector3(0, 0.40, 2.26), tongue_mat)
	_mouth_tongue.visible = false

	# Scheinwerfer (mit echten SpotLight3D) & Rücklichter
	for sx in [-0.78, 0.78]:
		var bulb_mat := StandardMaterial3D.new()
		bulb_mat.albedo_color = Color(1.0, 0.96, 0.82)
		bulb_mat.emission_enabled = true
		bulb_mat.emission = Color(1.0, 0.95, 0.75)
		bulb_mat.emission_energy_multiplier = 0.4
		var bulb := _add_sphere(_body_root, 0.16, Vector3(sx, 0.62, 2.22), bulb_mat)
		bulb.scale = Vector3(1.2, 0.75, 0.4)
		_headlight_bulbs.append(bulb)

		var spot := SpotLight3D.new()
		spot.position = Vector3(sx, 0.64, 2.35)
		spot.rotation_degrees = Vector3(-6.0, 180.0, 0.0)
		spot.spot_range = 42.0
		spot.spot_angle = 36.0
		spot.light_energy = 0.0
		spot.light_color = Color(1.0, 0.95, 0.82)
		_body_root.add_child(spot)
		_headlights.append(spot)

		var brake_mat := StandardMaterial3D.new()
		brake_mat.albedo_color = Color(0.85, 0.08, 0.08)
		brake_mat.emission_enabled = true
		brake_mat.emission = Color(1.0, 0.1, 0.08)
		brake_mat.emission_energy_multiplier = 0.6
		_add_box(_body_root, Vector3(0.40, 0.16, 0.08), Vector3(sx, 0.64, -2.23), brake_mat)
		_brake_mats.append(brake_mat)

	# Turbo-Flamme
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(1.0, 0.55, 0.05)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.6, 0.1)
	flame_mat.emission_energy_multiplier = 4.0
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.24
	cone.height = 1.25
	_boost_flame = MeshInstance3D.new()
	_boost_flame.mesh = cone
	_boost_flame.material_override = flame_mat
	_boost_flame.position = Vector3(0, 0.34, -2.85)
	_boost_flame.rotation_degrees.x = -90.0
	_boost_flame.visible = false
	_body_root.add_child(_boost_flame)

	# 4 drehbare Räder mit Reifen & Alufelge
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.10, 0.10, 0.11)
	tire_mat.roughness = 0.90
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.84, 0.86, 0.88)
	rim_mat.metallic = 0.92
	rim_mat.roughness = 0.18

	var wheel_coords := [
		Vector3(-1.12, 0.38, 1.32),
		Vector3(1.12, 0.38, 1.32),
		Vector3(-1.12, 0.38, -1.32),
		Vector3(1.12, 0.38, -1.32),
	]
	for wc in wheel_coords:
		var pivot := Node3D.new()
		pivot.position = wc
		add_child(pivot)

		var tire := CylinderMesh.new()
		tire.top_radius = 0.38
		tire.bottom_radius = 0.38
		tire.height = 0.36
		var t_inst := MeshInstance3D.new()
		t_inst.mesh = tire
		t_inst.rotation_degrees.z = 90.0
		t_inst.material_override = tire_mat
		pivot.add_child(t_inst)

		var rim := CylinderMesh.new()
		rim.top_radius = 0.22
		rim.bottom_radius = 0.22
		rim.height = 0.38
		var r_inst := MeshInstance3D.new()
		r_inst.mesh = rim
		r_inst.rotation_degrees.z = 90.0
		r_inst.material_override = rim_mat
		pivot.add_child(r_inst)

		_wheels.append(pivot)

func update_visuals(delta: float, steering: float, braking: bool, mouth_level: float, headlights_on: bool, boost_active: bool) -> void:
	# Räder drehen & vorne lenken
	for i in range(_wheels.size()):
		var w := _wheels[i]
		w.rotation.x += speed * delta * 2.4
		if i < 2:
			w.rotation_degrees.y = steering * 24.0

	# Subtile Karosserieneigung in Kurven (realistisches Fahrgefühl!)
	var target_roll := clampf(-steering * (speed / 34.0) * 5.5, -6.0, 6.0)
	_body_root.rotation_degrees.z = lerpf(_body_root.rotation_degrees.z, target_roll, minf(1.0, delta * 9.0))

	# Augen blinzeln & schauen in die Lenkrichtung
	_pupil_l.position.x = -0.38 + steering * 0.14
	_pupil_r.position.x = 0.38 + steering * 0.14
	_blink_timer -= delta
	if _blink_timer < 0.0:
		_blink_timer = 3.2
	var eye_sy := 0.15 if _blink_timer < 0.12 else 1.1
	_pupil_l.scale.y = eye_sy
	_pupil_r.scale.y = eye_sy

	# Live-Lip-Sync Mundbewegung
	_mouth_smooth = lerpf(_mouth_smooth, clampf(mouth_level, 0.0, 1.0), minf(1.0, delta * 18.0))
	_mouth_frame.scale.y = 1.0 + _mouth_smooth * 1.9
	_mouth_cavity.scale.y = 1.0 + _mouth_smooth * 4.2
	_mouth_cavity.scale.x = 1.0 - _mouth_smooth * 0.15
	_mouth_tongue.visible = _mouth_smooth > 0.22
	_mouth_tongue.scale.y = 1.0 + _mouth_smooth * 1.8

	# Scheinwerfer & Bremslichter
	for spot in _headlights:
		spot.light_energy = 7.5 if headlights_on else 0.0
	for bulb in _headlight_bulbs:
		var bm := bulb.material_override as StandardMaterial3D
		bm.emission_energy_multiplier = 4.5 if headlights_on else 0.35
	for bmat in _brake_mats:
		bmat.emission_energy_multiplier = 4.8 if braking else 0.65

	# Turbo-Flamme
	_boost_flame.visible = boost_active
	if boost_active:
		_boost_flame.scale.y = 1.0 + 0.35 * sin(Time.get_ticks_msec() * 0.04)

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = sz
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)
	return inst

func _add_sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = pos
	inst.material_override = mat
	parent.add_child(inst)
	return inst
