class_name Mats
## Materialbibliothek: fotografierte PBR-Materialien plus einfache Farben.

var night := false
var time := "day"
var cache := {}

const T := "res://assets/tex/"
## Name im Modell -> [Textur, UV-Maßstab, Farbton]
const PBR := {
	"marble": ["marble", 0.22, Color(0.93, 0.91, 0.87)], "concrete": ["concrete", 0.16, Color(0.95, 0.94, 0.92)], "concrete_dark": ["concrete_dark", 0.3, Color(0.8, 0.8, 0.8)],
	"stone": ["stone", 0.25, Color(0.66, 0.61, 0.53)], "sandstone": ["sandstone", 0.16, Color(1.0, 0.93, 0.8)], "plaster": ["plaster", 0.3, Color(0.9, 0.85, 0.75)],
	"roof": ["roof_slate", 0.25, Color(0.9, 0.9, 0.95)], "roof_slate": ["roof_slate", 1.0, Color(1.1, 1.1, 1.15)], "roof_red": ["roof_red", 1.0, Color(0.85, 0.8, 0.78)], "roof_flat": ["gravel", 1.0, Color(0.9, 0.88, 0.85)],
	"bark_plane": ["bark_plane", 1.0, Color(0.72, 0.7, 0.62)], "bark": ["bark", 1.0, Color(0.55, 0.5, 0.45)], "metal": ["metal", 1.0, Color(0.8, 0.8, 0.82)],
	"grass": ["grass", 0.2, Color(0.82, 0.86, 0.72)], "soil": ["soil", 0.14, Color(0.82, 0.78, 0.72)], "cobble": ["cobble", 0.3, Color(0.75, 0.74, 0.72)],
	"paving_grey": ["paving_grey", 0.25, Color(0.85, 0.85, 0.85)], "paving_sand": ["paving_sand", 0.33, Color(0.78, 0.75, 0.7)], "trim": ["plaster", 0.3, Color(0.86, 0.82, 0.74)],
	"barrier": ["concrete", 0.5, Color(0.85, 0.85, 0.85)],
}
## Einfache Materialien: Farbe, Rauheit, Metall
const FLAT := {
	"white": [Color(0.82, 0.83, 0.84), 0.45, 0.1], "red": [Color(0.62, 0.05, 0.04), 0.45, 0.1], "redsteel": [Color(0.42, 0.07, 0.05), 0.5, 0.3], "cable": [Color(0.3, 0.3, 0.31), 0.4, 0.8],
	"glass": [Color(0.05, 0.07, 0.09), 0.06, 0.55], "steel": [Color(0.72, 0.73, 0.75), 0.16, 0.95], "turquoise": [Color(0.02, 0.24, 0.3), 0.25, 0.0], "bronze": [Color(0.13, 0.3, 0.24), 0.55, 0.45],
	"cabin": [Color(0.5, 0.05, 0.04), 0.35, 0.1], "pole": [Color(0.09, 0.1, 0.11), 0.4, 0.7], "black": [Color(0.015, 0.016, 0.018), 0.5, 0.2],
	"window": [Color(0.03, 0.035, 0.045), 0.1, 0.3], "c_dark": [Color(0.05, 0.05, 0.055), 0.6, 0.0],
}

func tex(nm: String) -> Texture2D:
	return load(T + nm)

func orm(base: String) -> ORMMaterial3D:
	var m := ORMMaterial3D.new()
	m.albedo_texture = tex(base + "_c.jpg")
	m.orm_texture = tex(base + "_r.jpg")
	m.normal_enabled = true
	m.normal_texture = tex(base + "_n.jpg")
	m.ao_light_affect = 0.25
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func get_mat(nm: String) -> Material:
	if not cache.has(nm):
		cache[nm] = _make(nm)
	return cache[nm]

func _make(nm: String) -> Material:
	if nm.begins_with("f_"): # Fassade
		var f := orm(nm.substr(2))
		f.vertex_color_use_as_albedo = true
		f.normal_scale = 1.3
		if night:
			f.emission_enabled = true
			f.emission_texture = tex(nm.substr(2) + "_e.jpg")
			f.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			f.emission = Color.WHITE
			f.emission_energy_multiplier = 1.5
		return f
	if PBR.has(nm):
		var d: Array = PBR[nm]
		var p := orm(d[0])
		p.uv1_scale = Vector3.ONE * d[1]
		p.albedo_color = d[2]
		if nm in ["trim", "roof_slate", "roof_red", "roof_flat", "concrete"]:
			p.vertex_color_use_as_albedo = nm == "trim"
		if night and nm in ["marble", "sandstone", "stone"]: # angestrahlte Wahrzeichen
			p.emission_enabled = true
			p.emission_texture = p.albedo_texture
			p.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			p.emission = {"marble": Color(0.62, 0.68, 0.95), "sandstone": Color(1.0, 0.72, 0.4), "stone": Color(0.5, 0.38, 0.22)}[nm]
			p.emission_energy_multiplier = 0.17
		return p
	match nm:
		"pad":
			var pd := StandardMaterial3D.new()
			pd.albedo_texture = tex("pad.jpg")
			pd.roughness = 0.85
			pd.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if night:
				pd.emission_enabled = true
				pd.emission_texture = pd.albedo_texture
				pd.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				pd.emission = Color.WHITE
				pd.emission_energy_multiplier = 0.5
			return pd
		"lamp_green":
			return Car._flat(Color(0.2, 0.9, 0.5), 0.4, 0.0, Color(0.2, 1.0, 0.5), 5.0)
		"road":
			return _shader("road", {"albedo_tex": "asphalt_c.jpg", "normal_tex": "asphalt_n.jpg", "orm_tex": "asphalt_r.jpg"}, {"wet": 1.0 if night else 0.0})
		"curb":
			return _shader("curb", {"orm_tex": "concrete_r.jpg", "albedo_tex": "concrete_c.jpg"}, {})
		"leaf_plane", "leaf_oak":
			return _shader("leaf", {"albedo_tex": nm + ".png"}, {"tint": Color(0.95, 1.0, 0.85) if nm == "leaf_plane" else Color(0.9, 0.95, 0.9)})
		"zigzag":
			return _shader("zigzag", {}, {})
		"mountain":
			var mt := StandardMaterial3D.new()
			mt.vertex_color_use_as_albedo = true
			mt.roughness = 1.0
			mt.normal_enabled = true
			mt.normal_texture = tex("rock_n.jpg")
			mt.normal_scale = 1.6
			mt.metallic_specular = 0.1
			mt.disable_fog = true # Dunst fest einrechnen, sonst verschwinden die Berge
			mt.emission_enabled = true
			mt.emission = {"day": Color(0.3, 0.36, 0.44), "sunset": Color(0.3, 0.19, 0.18), "night": Color(0.02, 0.022, 0.035)}[time]
			mt.emission_energy_multiplier = 0.3
			return mt
		"fence":
			var fe := StandardMaterial3D.new()
			fe.albedo_texture = tex("fence_c.png")
			fe.albedo_color = Color(0.5, 0.52, 0.54)
			fe.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fe.cull_mode = BaseMaterial3D.CULL_DISABLED
			fe.roughness = 0.5
			fe.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			return fe
		"banner", "startpanel":
			var b := StandardMaterial3D.new()
			b.albedo_texture = tex("banner.png" if nm == "banner" else "start.png")
			b.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			b.roughness = 0.45
			if nm == "startpanel" or night:
				b.emission_enabled = true
				b.emission_texture = b.albedo_texture
				b.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				b.emission = Color.WHITE
				b.emission_energy_multiplier = 1.6 if nm == "startpanel" else 0.35
			return b
		"lamp":
			var l := StandardMaterial3D.new()
			l.albedo_color = Color(0.9, 0.9, 0.85)
			if night:
				l.emission_enabled = true
				l.emission = Color(1.0, 0.82, 0.58)
				l.emission_energy_multiplier = 9.0
			return l
	var s := StandardMaterial3D.new()
	var f2: Array = FLAT.get(nm, [Color(0.5, 0.5, 0.5), 0.7, 0.0])
	s.albedo_color = f2[0]
	s.roughness = f2[1]
	s.metallic = f2[2]
	if night and nm in ["glass", "window", "red"]:
		s.emission_enabled = true
		s.emission = {"glass": Color(0.5, 0.62, 0.9), "window": Color(1.0, 0.66, 0.3), "red": Color(1, 0.05, 0.02)}[nm]
		s.emission_energy_multiplier = 0.9 if nm != "red" else 0.6
	return s

func _shader(file: String, texs: Dictionary, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	for k in texs:
		m.set_shader_parameter(k, tex(texs[k]))
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

## Ersetzt die Platzhalter eines GLB-Modells anhand ihrer Namen.
func dress(root: Node, prefix := "") -> void:
	if root is MeshInstance3D:
		var mi := root as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var nm := src.resource_name if src else ""
			mi.set_surface_override_material(i, get_mat(prefix + nm))
	for ch in root.get_children():
		dress(ch, prefix)
