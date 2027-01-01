class_name MaterialFactory
extends RefCounted

## Prozedurale PBR-Texturen & Materialien für realistischen Stadt- und Auto-Look.

static func make_asphalt_material() -> StandardMaterial3D:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for y in range(size):
		for x in range(size):
			var n := rng.randf_range(-0.045, 0.045)
			var base := 0.21 + n
			# Leichte Reifenspuren in der Mitte
			var lane_dist := absf((float(x) / size) - 0.5)
			if lane_dist > 0.14 and lane_dist < 0.28:
				base -= 0.028
			img.set_pixel(x, y, Color(base, base + 0.005, base + 0.012))
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.88
	mat.metallic = 0.04
	mat.uv1_scale = Vector3(1.0, 2.0, 1.0)
	return mat

static func make_ground_material(base_color: Color) -> StandardMaterial3D:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for y in range(size):
		for x in range(size):
			var n := rng.randf_range(-0.055, 0.055)
			var c := Color(
				clampf(base_color.r + n, 0.0, 1.0),
				clampf(base_color.g + n * 0.9, 0.0, 1.0),
				clampf(base_color.b + n * 0.8, 0.0, 1.0)
			)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.95
	mat.uv1_scale = Vector3(45.0, 45.0, 1.0)
	return mat

static func make_building_material(wall_color: Color, is_night: bool) -> StandardMaterial3D:
	var w := 128
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var em_img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(wall_color.r * 1000.0 + wall_color.g * 100.0)
	img.fill(wall_color)
	em_img.fill(Color.BLACK)

	var cols := 4
	var rows := 8
	var pad_x := 8
	var pad_y := 8
	var cell_w := w / cols
	var cell_h := h / rows
	for r in range(rows):
		for c in range(cols):
			var lit := rng.randf() < (0.58 if is_night else 0.08)
			var win_col := Color(0.95, 0.84, 0.56) if lit else Color(0.18, 0.25, 0.34)
			for yy in range(r * cell_h + pad_y, (r + 1) * cell_h - pad_y):
				for xx in range(c * cell_w + pad_x, (c + 1) * cell_w - pad_x):
					img.set_pixel(xx, yy, win_col)
					if lit and is_night:
						em_img.set_pixel(xx, yy, Color(1.0, 0.82, 0.45))

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.72
	if is_night:
		mat.emission_enabled = true
		mat.emission_texture = ImageTexture.create_from_image(em_img)
		mat.emission_energy_multiplier = 1.6
	return mat

static func make_car_paint(col: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = 0.72
	mat.roughness = 0.20
	mat.clearcoat_enabled = true
	mat.clearcoat = 1.0
	mat.clearcoat_roughness = 0.08
	return mat

static func make_marble_material(tint: Color = Color(0.96, 0.95, 0.93)) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.32
	mat.metallic = 0.06
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.45
	return mat
