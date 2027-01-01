shader_type spatial;
// Stadtboden aus Asphalt, Pflaster und Höfen, der zum Umland hin ausläuft
uniform sampler2D land_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D land_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 land_tint : source_color = vec3(1.0);
uniform vec3 scrub : source_color = vec3(0.3, 0.32, 0.18);
uniform vec2 lo; // Stadtgrenzen
uniform vec2 hi;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = w.xz;
	float n1 = texture(noise, p / 900.0).r;
	float n2 = texture(noise, p / 170.0).r;
	float n3 = texture(noise, p / 2600.0 + 0.3).r;
	vec3 land = texture(land_c, p * 0.14).rgb * land_tint;
	vec3 landf = texture(land_c, p * 0.011).rgb * land_tint;
	land = mix(land, landf, 0.5) * (0.62 + 0.7 * n3);
	land = mix(land, scrub * (0.5 + n2), smoothstep(0.48, 0.72, n1 * 0.6 + n2 * 0.4) * 0.75);
	vec3 a = texture(asphalt_c, p * 0.2).rgb;
	vec3 city = a * 2.1 * mix(vec3(1.0), vec3(1.5, 1.42, 1.3), smoothstep(0.4, 0.55, n2));
	vec3 g = texture(grass_c, p * 0.2).rgb * vec3(0.72, 0.78, 0.62);
	city = mix(city, g, smoothstep(0.56, 0.6, n1 * 0.35 + n2 * 0.65));
	vec2 d = max(lo - p, p - hi);
	float e = max(d.x, d.y) + (n1 - 0.5) * 160.0;
	float k = smoothstep(-20.0, 50.0, e);
	ALBEDO = mix(city, land, k);
	NORMAL_MAP = texture(land_n, p * 0.14).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
