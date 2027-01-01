shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 col_a : source_color = vec3(0.75, 0.05, 0.04);
uniform vec3 col_b : source_color = vec3(0.9, 0.9, 0.9);
void fragment() {
	float f = fract(UV.y / 3.0);
	float aa = fwidth(UV.y / 3.0) + 0.0001;
	float k = smoothstep(0.5 - aa, 0.5 + aa, f) - smoothstep(1.0 - aa, 1.0, f);
	vec3 t = texture(albedo_tex, UV * 0.5).rgb;
	ALBEDO = mix(col_a, col_b, k) * (0.45 + t.g * 0.75) * 0.85;
	ROUGHNESS = 0.55;
}
