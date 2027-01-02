shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// UV.x: Meter quer zur Fahrbahnmitte, UV.y: Meter entlang der Strecke
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_width = 7.5;
uniform float wet = 0.0;
uniform float start_s = 0.0;

float band(float x, float c, float w) {
	float aa = fwidth(x) + 0.001;
	return 1.0 - smoothstep(w * 0.5 - aa * 0.5, w * 0.5 + aa * 0.5, abs(x - c));
}

void fragment() {
	vec2 uv = UV * 0.22;
	vec3 a = texture(albedo_tex, uv).rgb;
	vec3 big = texture(albedo_tex, UV * 0.019 + 0.37).rgb;
	float macro = clamp(dot(big, vec3(8.0)) * 0.9, 0.55, 1.7);
	vec3 col = a * 1.75 * mix(1.0, macro, 0.65);
	float s = -UV.y;
	float x = UV.x;
	// Reifenabrieb auf der Ideallinie und Nahtstelle
	float rub = exp(-pow((abs(x) - 1.6) * 0.75, 2.0)) * 0.30 + exp(-pow(x * 0.28, 2.0)) * 0.10;
	col *= 1.0 - rub;
	col *= 1.0 - band(x, 0.0, 0.05) * 0.35;
	// Markierungen mit Abnutzung
	float wear = smoothstep(0.04, 0.16, a.g * macro * 2.2) * 0.45 + 0.5;
	float dash = step(fract(s / 9.0), 0.36);
	float lane = half_width / 1.5;
	float ln = band(abs(x), half_width - 0.25, 0.16);
	ln = max(ln, band(abs(x), lane * 0.5, 0.13) * dash);
	// Zielflagge und Startplätze
	float ds = s - start_s;
	float on_line = step(0.0, ds) * step(ds, 2.0) * step(abs(x), half_width);
	float chk = mod(floor(x / 0.5) + floor(ds / 0.5), 2.0);
	float g = 0.0;
	if (ds < -2.0 && ds > -52.0) {
		float row = mod(-ds - 6.0, 8.0);
		float side = mod(floor((-ds - 6.0) / 8.0), 2.0) * 2.0 - 1.0;
		g = band(row, 0.0, 0.16) * step(abs(x - side * 2.6), 1.25);
		g = max(g, band(abs(x - side * 2.6), 1.25, 0.14) * step(row, 1.6));
	}
	ln = max(ln * (1.0 - on_line), g);
	col = mix(col, vec3(0.62, 0.62, 0.59), ln * wear);
	col = mix(col, vec3(chk * 0.62 + 0.012), on_line * 0.94);
	vec3 orm = texture(orm_tex, uv).rgb;
	float puddle = wet * smoothstep(0.95, 1.25, macro);
	ALBEDO = col * mix(1.0, 0.62, wet);
	ROUGHNESS = mix(clamp(orm.g * 0.95 - rub * 0.5, 0.35, 1.0), mix(0.38, 0.10, puddle), wet);
	SPECULAR = 0.45;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.9, 0.3, max(puddle, ln * 0.6));
}
